import pytest

from catalog import igdb, lists
from catalog.models import Company, Franchise, Game, Genre

from .test_services import ANSWER

pytestmark = pytest.mark.django_db
URL = "/api/v1/"


def row(pk, **extra):
    return {
        "id": pk,
        "name": f"Jeu {pk}",
        "game_type": 0,
        "first_release_date": pk * 86400,
        "genres": [{"id": 12, "name": "RPG"}],
        "platforms": [{"id": 130, "name": "Nintendo Switch", "abbreviation": "Switch"}],
        **extra,
    }


@pytest.fixture
def fake(monkeypatch):
    class Fake:
        def __init__(self):
            self.calls, self.answers = [], {}

        def query(self, endpoint, body):
            self.calls.append((endpoint, body))
            answer = self.answers.get(endpoint, [])
            if isinstance(answer, Exception):
                raise answer
            return answer

    fake = Fake()
    monkeypatch.setattr(igdb, "query", fake.query)
    return fake


def test_search_is_saved_and_cached(client, fake):
    fake.answers["games"] = [row(1), row(3, name="Autre", total_rating_count=99), row(2, total_rating_count=5)]
    fake.answers["games"].append(row(4, game_status=6))
    data = client.get(URL + "search/games?q=jeu").data
    assert [g["id"] for g in data["results"]] == [2, 1, 3]
    assert data["results"][0]["platforms"][0]["abbreviation"] == "Switch"
    assert data["next_page"] is None
    assert client.get(URL + "search/games?q=jeu").data == data
    assert len(fake.calls) == 3
    assert Game.objects.get(pk=1).genres.get().pk == 12


def test_search_text_cannot_escape_the_query(client, fake):
    client.get(URL + "search/games", {"q": 'a"; fields *; where id = 1; \\'})
    full, parts = (body for _, body in fake.calls)
    assert full.count('"') == 2 and "fields *" not in full
    assert parts.count('"') == 2 * parts.count("slug ~") and "fields *" not in parts
    assert client.get(URL + "search/games?q=").data["results"] == []
    assert len(fake.calls) == 2


def test_search_by_parts_of_words(client, fake):
    fake.answers["games"] = [
        row(1, name="Blithe Switch", total_rating_count=99),
        row(2, name="The Witcher", total_rating_count=5),
    ]
    data = client.get(URL + "search/games", {"q": "Thé wit"}).data
    assert [g["id"] for g in data["results"]] == [2, 1]
    assert 'slug ~ *"the"* & slug ~ *"wit"*' in fake.calls[1][1]


def test_search_ranks_whole_words_and_initials_first(client, fake):
    fake.answers["games"] = [
        row(1, name="Grand Theft Auto V", total_rating_count=99),
        row(2, name="The Witcher", total_rating_count=5),
        row(3, name="Ragtag", total_rating_count=500),
    ]
    found = {q: client.get(URL + "search/games", {"q": q}).data["results"][0]["id"] for q in ("the", "gta")}
    assert found == {"the": 2, "gta": 1}


def test_pagination_and_bad_parameters(client, fake):
    fake.answers["games"] = [row(i) for i in range(1, 66)]
    second = client.get(URL + "search/games?q=jeu&page=2").data
    assert second["next_page"] == 3 and second["results"][0]["id"] == 31
    last = client.get(URL + "search/games?q=jeu&page=3").data
    assert last["next_page"] is None and len(last["results"]) == 5
    client.get(URL + "news?page=2")
    assert "offset 30;" in fake.calls[-1][1]
    for bad in ("page=0", "page=abc", "page=9999"):
        assert client.get(URL + f"search/games?q=x&{bad}").status_code == 400


def test_partial_save_keeps_details(fake):
    Game.objects.create(pk=1, name="Ancien", summary="Texte", time_hastily=10)
    lists.save_list([row(1, genres=[])])
    game = Game.objects.get(pk=1)
    assert (game.name, game.summary, game.time_hastily) == ("Jeu 1", "Texte", 10)
    lists.save_list([row(1, genres=[{"id": 5, "name": "Shooter"}])])
    assert [g.pk for g in game.genres.all()] == [5]


def test_game_detail(client, monkeypatch):
    monkeypatch.setattr(igdb, "multiquery", lambda queries: ANSWER)
    data = client.get(URL + "games/10").data
    assert data["developers"][0]["name"] == data["publishers"][0]["name"] == "Studio"
    assert data["genres"] == [{"id": 12, "name": "Jeu de rôle"}]
    assert data["franchise"]["name"] == "Licence"
    assert data["release"]["precision"] == "month"
    assert data["hours"] == {"main": 10}
    assert data["editions"] == ["Gold"]


def test_igdb_down_and_unknown_game(client, fake, monkeypatch):
    fake.answers["games"] = igdb.IgdbError("secret interne")
    response = client.get(URL + "search/games?q=x")
    assert response.status_code == 503 and "secret" not in str(response.data)
    assert response.data["code"] == "catalog_unavailable"
    monkeypatch.setattr(igdb, "multiquery", lambda queries: {"game": [], "times": [], "editions": []})
    assert client.get(URL + "games/5").status_code == 404


def test_company_page(client, fake):
    fake.answers["companies"] = [{"id": 7, "name": "Studio", "developed": [1, 2], "published": []}]
    fake.answers["games"] = [row(3, first_release_date=None), row(1), row(2)]
    data = client.get(URL + "companies/7").data
    assert (data["name"], data["developer"], data["publisher"]) == ("Studio", True, False)
    assert [g["id"] for g in data["games"]] == [2, 1, 3]
    client.get(URL + "companies/7")
    assert len(fake.calls) == 2
    assert Company.objects.get().name == "Studio"
    fake.answers["companies"] = []
    assert client.get(URL + "companies/8").status_code == 404


def test_big_company_is_fetched_in_chunks(client, fake):
    fake.answers["companies"] = [{"id": 7, "name": "S", "developed": list(range(1, 1002))}]
    client.get(URL + "companies/7")
    assert len([c for c in fake.calls if c[0] == "games"]) == 3


def test_franchise_page(client, fake):
    franchise = Franchise.objects.create(kind="collection", igdb_id=5, name="Série")
    Franchise.objects.create(kind="franchise", igdb_id=9, name="Série")
    fake.answers["games"] = [row(1)]
    data = client.get(URL + f"franchises/{franchise.pk}").data
    assert data["name"] == "Série" and len(data["games"]) == 1
    # Les deux licences du même nom sont réunies.
    assert "(collections = (5) | franchises = (9) | franchise = (9))" in fake.calls[0][1]


def test_news_uses_favorites_and_hides_erotic(client, user, fake):
    Genre.objects.create(pk=12, name="RPG")
    client.patch(URL + "me", {"favorite_genre_ids": [12]}, format="json")
    fake.answers["games"] = [row(1), row(2, themes=[42])]
    data = client.get(URL + "news?period=upcoming&platform=130").data
    assert [g["id"] for g in data["results"]] == [1]
    body = fake.calls[0][1]
    assert "genres = (12)" in body and "platforms = (130)" in body and "asc" in body
    assert data["results"][0]["release_precision"] == "year"
    assert client.get(URL + "news?period=x").status_code == 400
    assert client.get(URL + "news?platform=1;").status_code == 400


def test_news_gives_the_precision_of_the_date(client, fake):
    dates = [{"date": 100, "date_format": 4}, {"date": 200, "date_format": 2}, {"date": 200, "date_format": 1}]
    fake.answers["games"] = [row(1, first_release_date=200, release_dates=dates)]
    assert client.get(URL + "news").data["results"][0]["release_precision"] == "month"


def test_genres_are_french_only(client):
    Genre.objects.create(pk=12, name="RPG")
    Genre.objects.create(pk=999, name="Unknown")
    assert client.get(URL + "genres").data == [{"id": 12, "name": "Jeu de rôle"}]


def test_company_search(client, fake):
    fake.answers["companies"] = [{"id": 7, "name": "Studio", "logo": {"id": 1, "image_id": "cl1"}}]
    results = client.get(URL + "search/companies", {"q": 'stu"dio'}).data["results"]
    assert results == [{"id": 7, "name": "Studio", "logo_image_id": "cl1"}]
    assert fake.calls[0][1].count('"') == 2
    assert client.get(URL + "search/companies?q=").data["results"] == []
    assert len(fake.calls) == 1


def test_genre_games(client, fake):
    Genre.objects.create(pk=12, name="RPG")
    fake.answers["games"] = [row(1), row(2, themes=[42])]
    assert [g["id"] for g in client.get(URL + "genres/12/games").data["results"]] == [1]
    assert "genres = (12)" in fake.calls[0][1]
    assert client.get(URL + "genres/99/games").status_code == 404


def test_theme_and_platform_games(client, fake):
    fake.answers["games"] = [row(1)]
    assert [g["id"] for g in client.get(URL + "themes/1/games").data["results"]] == [1]
    assert "themes = (1)" in fake.calls[0][1]
    assert client.get(URL + "themes/99/games").status_code == 404
    assert [g["id"] for g in client.get(URL + "platforms/508/games").data["results"]] == [1]
    assert "platforms = (508)" in fake.calls[1][1]


def test_unknown_company_is_fetched_before_being_followed(client, fake):
    fake.answers["companies"] = [{"id": 7, "name": "Studio"}]
    assert client.put(URL + "follows/companies/7").status_code < 300
    assert client.get(URL + "follows").data["companies"][0]["name"] == "Studio"
    fake.answers["companies"] = []
    assert client.put(URL + "follows/companies/8").status_code == 404
