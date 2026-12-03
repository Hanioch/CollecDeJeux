from datetime import UTC, datetime, time, timedelta

import pytest
from django.core.management import CommandError, call_command
from django.utils import timezone

from catalog import igdb, upcoming
from catalog.models import Company, Game, Platform, ReleaseDate
from library.models import FollowedCompany, FollowedPlatform

pytestmark = pytest.mark.django_db
URL = "/api/v1/"
SWITCH2 = {"id": 508, "name": "Nintendo Switch 2", "abbreviation": "Switch 2"}


def row(pk, days=10, **extra):
    stamp = datetime.combine(timezone.localdate() + timedelta(days=days), time(), UTC).timestamp()
    return {
        "id": pk,
        "name": f"Jeu {pk}",
        "game_type": 0,
        "first_release_date": stamp,
        "platforms": [SWITCH2],
        "involved_companies": [{"id": pk, "company": {"id": 7, "name": "Studio"}, "developer": True}],
        "release_dates": [{"id": pk, "date": stamp, "date_format": 0, "release_region": 8, "platform": SWITCH2}],
        **extra,
    }


@pytest.fixture
def fake(monkeypatch):
    class Fake:
        def __init__(self):
            self.bodies, self.reply = [], lambda body: []

        def query(self, endpoint, body):
            self.bodies.append(body)
            return self.reply(body)

    fake = Fake()
    monkeypatch.setattr(igdb, "query", fake.query)
    monkeypatch.setattr(igdb, "multiquery", lambda queries: {name: [] for name in queries})
    Company.objects.create(pk=7, name="Studio")
    Platform.objects.create(pk=508, name="Nintendo Switch 2")
    Platform.objects.create(pk=6, name="PC")
    return fake


def test_follow_fills_planning_once_a_day(client, fake):
    fake.reply = lambda body: [row(1)]
    client.put(URL + "follows/companies/7")
    assert client.get(URL + "planning").data["dated"][0]["game"]["id"] == 1
    client.put(URL + "follows/companies/7")
    assert len(fake.bodies) == 1


def test_follow_survives_igdb_failure(client, fake):
    def fail(body):
        raise igdb.IgdbError("panne")

    fake.reply = fail
    assert client.put(URL + "follows/platforms/508").status_code == 204
    assert len(client.get(URL + "follows").data["platforms"]) == 1
    assert Platform.objects.get(pk=508).upcoming_synced_at is None


def test_pages_are_followed_to_the_end(fake):
    fake.reply = lambda body: [row(i) for i in range(1, 501)] if "id > 0;" in body else [row(501)]
    assert len(upcoming.sync_platforms([508])) == 501
    assert "id > 500;" in fake.bodies[1]
    assert ReleaseDate.objects.count() == 501


def test_pc_needs_interest(client, fake):
    upcoming.sync_platforms([6, 508])
    pc = next(b for b in fake.bodies if "platform = (6)" in b)
    console = next(b for b in fake.bodies if "platform = (508)" in b)
    assert "& hypes >= 5 &" in pc and "hypes >= 5" not in console
    client.put(URL + "follows/platforms/6")
    for pk, hypes in ((1, 4), (2, 5)):
        Game.objects.create(pk=pk, name=f"Jeu {pk}", game_type=0, hypes=hypes)
        ReleaseDate.objects.create(pk=pk, game_id=pk, platform_id=6, date=timezone.localdate(), precision=0)
    assert [e["game"]["id"] for e in client.get(URL + "planning").data["dated"]] == [2]


def test_daily_task_fixes_postponed_cancelled_and_removed_games(user, client, fake):
    FollowedPlatform.objects.create(user=user, platform_id=508)
    FollowedCompany.objects.create(user=user, company_id=7)
    fake.reply = lambda body: [row(i) for i in (1, 2, 3, 4)]
    call_command("daily_tasks")
    assert len(client.get(URL + "planning").data["dated"]) == 4

    postponed = row(2, release_dates=[{"id": 2, "date_format": 7, "platform": SWITCH2}], hypes=0)
    del postponed["first_release_date"]
    # Le 4 a disparu d'IGDB.
    fake.reply = lambda body: [postponed, row(3, game_status=6)] if "where id = (2,3,4)" in body else [row(1, days=12)]
    call_command("daily_tasks")
    planning = client.get(URL + "planning").data
    assert [e["game"]["id"] for e in planning["dated"]] == [1]
    assert planning["dated"][0]["date"] == timezone.localdate() + timedelta(days=12)
    assert planning["to_confirm"] == []


def test_daily_task_reports_failure(user, fake):
    FollowedPlatform.objects.create(user=user, platform_id=508)

    def fail(body):
        raise igdb.IgdbError("panne")

    fake.reply = fail
    with pytest.raises(CommandError, match="panne"):
        call_command("daily_tasks")
