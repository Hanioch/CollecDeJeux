from datetime import date, timedelta
from io import StringIO

import pytest
from django.core.management import CommandError, call_command
from django.utils import timezone

from catalog import igdb, services
from catalog.models import Franchise, Game, Genre, Platform, ReleaseDate

pytestmark = pytest.mark.django_db

SWITCH = {"id": 130, "name": "Nintendo Switch", "abbreviation": "Switch"}
DAY = 86400
GAME = {
    "id": 10,
    "name": "Jeu test",
    "summary": "Hello",
    "cover": {"id": 1, "image_id": "co1"},
    "first_release_date": 10 * DAY,
    "game_type": 0,
    "genres": [{"id": 12, "name": "Role-playing (RPG)"}, {"id": 9999, "name": "Unknown"}],
    "platforms": [SWITCH],
    "franchises": [{"id": 5, "name": "Licence"}],
    "collections": [{"id": 5, "name": "Série"}],
    "involved_companies": [
        {"id": 1, "company": {"id": 7, "name": "Studio"}, "developer": True, "publisher": False},
        {"id": 2, "company": {"id": 7, "name": "Studio"}, "developer": False, "publisher": True},
        {"id": 3, "company": {"id": 8, "name": "Portage"}, "developer": False, "publisher": False},
    ],
    "release_dates": [
        {"id": 1, "date": 10 * DAY, "date_format": 0, "release_region": 5, "platform": SWITCH},
        {"id": 2, "date": 20 * DAY, "date_format": 0, "release_region": 8, "platform": SWITCH},
        {"id": 3, "date": 30 * DAY, "date_format": 1, "release_region": 1, "platform": SWITCH},
        {"id": 4, "date_format": 7, "release_region": 1, "platform": SWITCH},
    ],
}
ANSWER = {
    "game": [GAME],
    "times": [{"id": 1, "hastily": 36000, "count": 3}],
    "editions": [{"id": 11, "name": "Jeu test Gold", "version_parent": 10, "version_title": "Gold"}],
}


@pytest.fixture
def api(monkeypatch):
    class Api:
        calls, answer = 0, ANSWER

        def multiquery(self, queries):
            self.calls += 1
            if isinstance(self.answer, Exception):
                raise self.answer
            return self.answer

    fake = Api()
    monkeypatch.setattr(igdb, "multiquery", fake.multiquery)
    return fake


def test_full_game_is_saved(api):
    game = services.get_game(10)
    assert [g.name_fr for g in game.genres.order_by("pk")] == ["Jeu de rôle", None]
    link = game.game_companies.get()
    assert (link.company.name, link.developer, link.publisher) == ("Studio", True, True)
    assert game.main_franchise.name == "Licence"
    assert game.franchises.count() == 2
    assert game.time_hastily == 36000 and game.time_normally is None
    assert Game.objects.get(pk=11).version_title == "Gold"


def test_release_prefers_europe_then_worldwide_then_oldest(api):
    game = services.get_game(10)
    assert game.display_release().date == date(1970, 1, 31)
    ReleaseDate.objects.filter(region=1).update(status=2)  # une bêta ne compte pas
    assert game.display_release().date == date(1970, 1, 21)
    ReleaseDate.objects.filter(region=8).delete()
    assert game.display_release().date == date(1970, 1, 11)


def test_cache_fresh_stale_and_igdb_down(api):
    services.get_game(10)
    services.get_game(10)
    assert api.calls == 1
    Game.objects.filter(pk=10).update(details_synced_at=timezone.now() - timedelta(days=8))
    api.answer = igdb.IgdbError("panne")
    assert services.get_game(10).name == "Jeu test"
    assert api.calls == 2
    with pytest.raises(igdb.IgdbError):
        services.get_game(11)  # édition connue, mais jamais chargée en détail


def test_refresh_removes_what_igdb_removed(api):
    services.get_game(10)
    api.answer = {"game": [{"id": 10, "name": "Jeu test"}], "times": [], "editions": []}
    game = services.refresh_game(10)
    assert not game.genres.exists() and not game.release_dates.exists() and not game.game_companies.exists()
    assert game.main_franchise is None and game.time_hastily is None


def test_unknown_game(api):
    api.answer = {"game": [], "times": [], "editions": []}
    with pytest.raises(services.GameNotFound):
        services.get_game(10)


def test_references_command(api):
    api.answer = {
        "genres": [{"id": 12, "name": "Role-playing (RPG)"}, {"id": 9999, "name": "Unknown"}],
        "themes": [],
        "platforms": [SWITCH],
    }
    out, err = StringIO(), StringIO()
    call_command("sync_references", stdout=out, stderr=err)
    assert Genre.objects.count() == 2 and Platform.objects.get().abbreviation == "Switch"
    assert "Unknown" in err.getvalue() and "RPG" not in err.getvalue()
    api.answer = igdb.IgdbError("panne")
    with pytest.raises(CommandError, match="panne"):
        call_command("sync_references")


def test_show_game_command(api):
    out = StringIO()
    call_command("show_game", "10", stdout=out)
    assert "Titre : Jeu test" in out.getvalue() and "Durée : 10 h" in out.getvalue()
    api.answer = {"game": [], "times": [], "editions": []}
    with pytest.raises(CommandError, match="11111"):
        call_command("show_game", "11111")


@pytest.mark.parametrize(
    ("title", "names", "expected"),
    [
        ("Mario Kart 64", ["Mario", "Mario Bros.", "Mario Kart"], "Mario Kart"),
        ("Call of Duty: Black Ops II", ["Call of Duty", "Call of Duty: Black Ops"], "Call of Duty"),
        ("Final Fantasy VII Remake", ["Final Fantasy", "Final Fantasy VII"], "Final Fantasy"),
        ("Halo", ["Microsoft", "Halo"], "Microsoft"),
        ("Yoshi's Story", ["Mario", "Yoshi"], "Yoshi"),
        ("Autre", [], None),
    ],
)
def test_main_franchise(title, names, expected):
    found = services._main_franchise(title, [Franchise(name=n) for n in names])
    assert (found and found.name) == expected
