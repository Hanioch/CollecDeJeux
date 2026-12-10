from datetime import timedelta
from uuid import uuid4

import pytest
from django.utils import timezone

from catalog import igdb
from catalog.models import Company, Game, GameCompany, Genre, Platform, ReleaseDate
from library.models import CollectionItem, WishlistItem

pytestmark = pytest.mark.django_db
URL = "/api/v1/"


@pytest.fixture(autouse=True)
def data(monkeypatch):
    monkeypatch.setattr(igdb, "query", lambda endpoint, body: [])
    for pk, name in ((130, "Switch"), (167, "PS5")):
        Platform.objects.create(pk=pk, name=name)
    rpg = Genre.objects.create(pk=12, name="RPG")
    for pk in (1, 2):
        Game.objects.create(pk=pk, name=f"Jeu {pk}", game_type=0).genres.add(rpg)


def wish(game=1, platform=130, pk=None, ago=0, **extra):
    when = (timezone.now() - timedelta(minutes=ago)).isoformat()
    return {
        "id": str(pk or uuid4()),
        "game_id": game,
        "platform_id": platform,
        "added_at": when,
        "modified_at": when,
        **extra,
    }


def item(**kwargs):
    return wish(**{"format": "physique", "status": "a_faire", **kwargs})


def send(client, path, *items):
    return client.post(URL + path, {"items": items}, format="json")


def test_batch_is_idempotent_and_game_can_be_owned_twice(client):
    items = [item(platform=130), item(platform=167, edition="Gold")]
    for _ in range(2):
        response = send(client, "collection", *items)
        assert response.status_code == 200 and len(response.data) == 2
    listed = client.get(URL + "collection").data
    assert {(i["platform"]["name"], i["edition"]) for i in listed} == {("Switch", "Standard"), ("PS5", "Gold")}


def test_last_change_wins(client):
    pk = uuid4()
    send(client, "collection", item(pk=pk, ago=10, status="en_cours"))
    send(client, "collection", item(pk=pk, ago=5, status="fini"))
    send(client, "collection", item(pk=pk, ago=8, status="a_faire"))
    assert CollectionItem.objects.get().status == "fini"


def test_clock_ahead_does_not_block(client):
    pk = uuid4()
    send(client, "collection", item(pk=pk, ago=-600, status="en_cours"))
    send(client, "collection", item(pk=pk, status="fini"))
    assert CollectionItem.objects.get().status == "fini"


def test_delete_beats_older_change_but_not_newer(client):
    pk = uuid4()
    send(client, "collection", item(pk=pk, ago=10))
    when = (timezone.now() - timedelta(minutes=5)).isoformat()
    path = f"{URL}collection/{pk}"
    assert client.delete(path, QUERY_STRING=f"modified_at={when.replace('+', '%2B')}").status_code == 204
    assert client.get(URL + "collection").data == []
    send(client, "collection", item(pk=pk, ago=7))
    assert client.get(URL + "collection").data == []
    send(client, "collection", item(pk=pk, ago=2))
    assert len(client.get(URL + "collection").data) == 1
    assert client.delete(f"{URL}collection/{uuid4()}").status_code == 204


def test_users_are_isolated(client, other_client):
    pk = uuid4()
    send(client, "collection", item(pk=pk, ago=10))
    assert other_client.get(URL + "collection").data == []
    assert send(other_client, "collection", item(pk=pk)).status_code == 404
    other_client.delete(f"{URL}collection/{pk}")
    assert len(client.get(URL + "collection").data) == 1


def test_validation_saves_nothing(client):
    assert send(client, "collection", item(), item(platform=9)).status_code == 400
    assert send(client, "collection", item(), item(game=99)).status_code == 404
    assert send(client, "collection", item(status="x")).status_code == 400
    assert send(client, "collection").status_code == 400
    assert client.post(URL + "collection", [], format="json").status_code == 400
    assert not CollectionItem.objects.exists()


def test_unknown_game_is_fetched(client, monkeypatch):
    monkeypatch.setattr(igdb, "query", lambda endpoint, body: [{"id": 50, "name": "Nouveau", "game_type": 0}])
    assert send(client, "collection", item(game=50)).data[0]["game"]["name"] == "Nouveau"


def test_owning_removes_wish_on_same_platform_only(client):
    send(client, "wishlist", wish(platform=130, ago=5), wish(platform=167, ago=5))
    send(client, "collection", item(platform=130))
    assert [w["platform"]["name"] for w in client.get(URL + "wishlist").data] == ["PS5"]
    # Une envie plus ancienne que l'achat, synchronisée en retard, ne revient pas.
    assert send(client, "wishlist", wish(platform=130, ago=3)).data == []


def test_duplicate_wish_from_another_device(client):
    send(client, "wishlist", wish(ago=2))
    assert send(client, "wishlist", wish(ago=1)).data == []
    assert WishlistItem.objects.filter(deleted=False).count() == 1


def test_stats(client):
    assert client.get(URL + "stats").data["done_percent"] == 0
    gone = uuid4()
    send(client, "collection", item(status="fini"), item(platform=167), item(game=2), item(pk=gone))
    client.delete(f"{URL}collection/{gone}")
    send(client, "wishlist", wish(game=2, platform=167))
    data = client.get(URL + "stats").data
    assert (data["total"], data["wishes"], data["done_percent"]) == (3, 1, 33)
    assert data["by_status"] == {"fini": 1, "en_cours": 0, "a_faire": 2}
    assert data["by_platform"][0] == {"id": 130, "name": "Switch", "count": 2}
    assert data["by_genre"] == [{"id": 12, "name": "Jeu de rôle", "count": 3}]


def test_follows(client):
    Company.objects.create(pk=7, name="Studio")
    for _ in range(2):
        assert client.put(URL + "follows/companies/7").status_code == 204
    client.put(URL + "follows/platforms/130")
    assert client.put(URL + "follows/companies/8").status_code == 404
    data = client.get(URL + "follows").data
    assert data["companies"][0]["name"] == "Studio" and data["platforms"][0]["id"] == 130
    client.delete(URL + "follows/companies/7")
    assert client.get(URL + "follows").data["companies"] == []


def release(pk, game, platform, days, region=8, precision=0, **extra):
    when = None if days is None else timezone.localdate() + timedelta(days=days)
    ReleaseDate.objects.create(
        pk=pk, game_id=game, platform_id=platform, date=when, region=region, precision=precision, **extra
    )


def test_planning(client):
    GameCompany.objects.create(game_id=1, company=Company.objects.create(pk=7, name="Studio"), developer=True)
    release(1, 1, 130, 10)
    release(2, 1, 167, 10)
    release(3, 2, 130, 40, precision=2)
    release(4, 2, 167, 5)
    assert client.get(URL + "planning").data == {"dated": [], "to_confirm": []}
    client.put(URL + "follows/companies/7")
    client.put(URL + "follows/platforms/130")
    data = client.get(URL + "planning").data
    (dated,), (vague,) = data["dated"], data["to_confirm"]
    assert dated["game"]["id"] == 1 and len(dated["platforms"]) == 2
    assert {r["name"] for r in dated["reasons"]} == {"Studio", "Switch"} and len(dated["reasons"]) == 2
    assert vague["game"]["id"] == 2 and vague["precision"] == "year"
    assert [p["id"] for p in vague["platforms"]] == [130]


def test_planning_skips_released_in_europe_cancelled_and_dlc(client):
    client.put(URL + "follows/platforms/130")
    release(1, 1, 130, -5, region=1)
    release(2, 1, 130, 5, region=5)
    release(3, 2, 130, 5, status=5)
    Game.objects.create(pk=3, name="DLC", game_type=1)
    release(4, 3, 130, 5)
    assert client.get(URL + "planning").data == {"dated": [], "to_confirm": []}
    Game.objects.create(pk=4, name="Sans date", game_type=0, hypes=2)
    release(5, 4, 130, None, precision=7)
    Game.objects.create(pk=5, name="Prototype", game_type=0, hypes=1)
    release(6, 5, 130, None, precision=7)
    Game.objects.create(pk=6, name="Rumeur", game_type=0, game_status=7, hypes=50)
    release(7, 6, 130, 5)
    assert len(client.get(URL + "planning").data["to_confirm"]) == 1


def review(game=1, pk=None, ago=0, **extra):
    when = (timezone.now() - timedelta(minutes=ago)).isoformat()
    return {"id": str(pk or uuid4()), "game_id": game, "score": 15, "added_at": when, "modified_at": when, **extra}


def test_review_needs_the_game_in_the_collection(client):
    response = client.post(URL + "reviews", {"items": [review()]}, format="json")
    assert response.status_code == 400
    client.post(URL + "collection", {"items": [item()]}, format="json")
    first = review(text="Superbe", top_rank=1)
    saved = client.post(URL + "reviews", {"items": [first]}, format="json").data
    assert [(r["score"], r["text"], r["top_rank"], r["game"]["id"]) for r in saved] == [(15, "Superbe", 1, 1)]
    assert len(client.get(URL + "reviews").data) == 1


def test_review_validation(client):
    client.post(URL + "collection", {"items": [item()]}, format="json")
    for bad in ({"score": 21}, {"score": -1}, {"top_rank": 11}, {"top_rank": 0}):
        assert client.post(URL + "reviews", {"items": [review(**bad)]}, format="json").status_code == 400


def test_review_last_change_wins_and_one_per_game(client):
    client.post(URL + "collection", {"items": [item(), item(game=2)]}, format="json")
    pk = uuid4()
    client.post(URL + "reviews", {"items": [review(pk=pk, score=18)]}, format="json")
    client.post(URL + "reviews", {"items": [review(pk=pk, score=5, ago=5)]}, format="json")
    assert [r["score"] for r in client.get(URL + "reviews").data] == [18]
    # Autre appareil, même jeu : le plus récent remplace l'autre, l'ancien est ignoré.
    client.post(URL + "reviews", {"items": [review(score=12, ago=10)]}, format="json")
    assert [r["score"] for r in client.get(URL + "reviews").data] == [18]
    client.post(URL + "reviews", {"items": [review(score=9)]}, format="json")
    assert [r["score"] for r in client.get(URL + "reviews").data] == [9]
    moved = client.post(URL + "reviews", {"items": [review(pk=pk, game=2)]}, format="json")
    assert moved.status_code == 400


def test_review_delete_and_isolation(client, other_client):
    client.post(URL + "collection", {"items": [item()]}, format="json")
    pk = uuid4()
    client.post(URL + "reviews", {"items": [review(pk=pk)]}, format="json")
    assert other_client.get(URL + "reviews").data == []
    assert other_client.post(URL + "reviews", {"items": [review(pk=pk)]}, format="json").status_code in (400, 404)
    assert client.delete(URL + f"reviews/{pk}").status_code == 204
    assert client.get(URL + "reviews").data == []


def tier_list(pk=None, ago=0, tiers=None, unranked=(), **extra):
    when = (timezone.now() - timedelta(minutes=ago)).isoformat()
    names = ["S", "A", "B", "C", "D"]
    tiers = tiers or [[] for _ in names]
    return {
        "id": str(pk or uuid4()),
        "title": "Mes RPG",
        "tiers": [{"name": n, "game_ids": ids} for n, ids in zip(names, tiers)],
        "unranked_ids": list(unranked),
        "added_at": when,
        "modified_at": when,
        **extra,
    }


def test_tier_list_keeps_only_owned_games(client):
    client.post(URL + "collection", {"items": [item(), item(game=2)]}, format="json")
    entry = tier_list(tiers=[[1], [3], [], [], []], unranked=[2, 4])
    saved = client.post(URL + "tierlists", {"items": [entry]}, format="json").data
    assert saved[0]["title"] == "Mes RPG"
    assert [[g["id"] for g in t["games"]] for t in saved[0]["tiers"]] == [[1], [], [], [], []]
    assert [g["id"] for g in saved[0]["unranked"]] == [2]
    assert [t["name"] for t in client.get(URL + "tierlists").data[0]["tiers"]] == ["S", "A", "B", "C", "D"]


def test_tier_list_validation(client):
    bad = [
        tier_list(tiers=[[1], [1], [], [], []]),
        tier_list(tiers=[[1], [], [], [], []], unranked=[1]),
        {**tier_list(), "tiers": tier_list()["tiers"][:4]},
        tier_list(title=""),
    ]
    for entry in bad:
        assert client.post(URL + "tierlists", {"items": [entry]}, format="json").status_code == 400


def test_tier_list_last_change_wins_and_delete(client, other_client):
    pk = uuid4()
    client.post(URL + "tierlists", {"items": [tier_list(pk=pk, title="Nouveau")]}, format="json")
    client.post(URL + "tierlists", {"items": [tier_list(pk=pk, title="Ancien", ago=5)]}, format="json")
    assert [t["title"] for t in client.get(URL + "tierlists").data] == ["Nouveau"]
    assert other_client.get(URL + "tierlists").data == []
    assert other_client.post(URL + "tierlists", {"items": [tier_list(pk=pk)]}, format="json").status_code == 404
    assert client.delete(URL + f"tierlists/{pk}").status_code == 204
    assert client.get(URL + "tierlists").data == []
