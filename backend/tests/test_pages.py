import pytest

PAGES = ["/", "/confidentialite", "/assistance", "/suppression-du-compte", "/regles"]


@pytest.mark.parametrize("path", PAGES)
def test_pages_are_public(client, settings, path):
    settings.CONTACT_EMAIL = "contact@example.com"
    settings.PUBLISHER_NAME = "Nom Prénom"
    response = client.get(path)
    assert response.status_code == 200
    html = response.content.decode()
    assert 'lang="fr"' in html and "IGDB.com" in html
    # Aucune page ne charge de ressource extérieure.
    assert "<script" not in html and "fonts.googleapis" not in html
    assert "à compléter" not in html


def test_privacy_names_contact_and_publisher(client, settings):
    settings.CONTACT_EMAIL = "contact@example.com"
    settings.PUBLISHER_NAME = "Nom Prénom"
    html = client.get("/confidentialite").content.decode()
    assert 'href="mailto:contact@example.com"' in html and "Nom Prénom" in html


def test_missing_settings_are_visible(client, settings):
    settings.CONTACT_EMAIL = settings.PUBLISHER_NAME = ""
    html = client.get("/confidentialite").content.decode()
    assert "adresse de contact à compléter" in html and "nom du responsable à compléter" in html


def test_font_is_served_and_cached(client):
    response = client.get("/manrope.ttf")
    assert response.status_code == 200 and response["Content-Type"] == "font/ttf"
    assert "immutable" in response["Cache-Control"]


def test_pages_only_answer_get(client):
    assert client.post("/confidentialite").status_code == 405
