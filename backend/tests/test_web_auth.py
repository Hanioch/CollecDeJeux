import pytest
from rest_framework.test import APIClient

from accounts.web import COOKIE, PATH

pytestmark = pytest.mark.django_db
PASSWORD = "mot-de-passe-solide-1"
URL = "/api/v1/auth/web/"


def me(access):
    client = APIClient()
    client.credentials(HTTP_AUTHORIZATION=f"Bearer {access}")
    return client.get("/api/v1/me")


def test_web_session_keeps_refresh_token_in_cookie():
    api = APIClient()
    created = api.post(URL + "register", {"email": "web@example.com", "password": PASSWORD}, format="json")
    assert created.status_code == 201
    assert "refresh" not in created.data
    cookie = created.cookies[COOKIE]
    assert cookie["httponly"] and cookie["samesite"] == "Strict" and cookie["path"] == PATH
    assert me(created.data["access"]).status_code == 200

    refreshed = api.post(URL + "refresh", format="json")
    assert refreshed.status_code == 200 and "refresh" not in refreshed.data
    assert me(refreshed.data["access"]).status_code == 200

    old = api.cookies[COOKIE].value
    assert api.post(URL + "logout", format="json").status_code == 204
    assert api.cookies[COOKIE].value == ""
    api.cookies[COOKIE] = old
    assert api.post(URL + "refresh", format="json").status_code == 401


def test_web_login_and_missing_cookie():
    api = APIClient()
    api.post(URL + "register", {"email": "web@example.com", "password": PASSWORD}, format="json")
    fresh = APIClient()
    assert fresh.post(URL + "refresh", format="json").status_code == 401
    assert fresh.post(URL + "login", {"email": "web@example.com", "password": "faux"}, format="json").status_code == 401
    login = fresh.post(URL + "login", {"email": "WEB@example.com", "password": PASSWORD}, format="json")
    assert login.status_code == 200 and "refresh" not in login.data and COOKIE in login.cookies
    assert fresh.post(URL + "refresh", format="json").status_code == 200


def test_public_profile_opens_in_web_app_when_signed_in(client):
    from accounts.web import SIGNED_IN

    api = APIClient()
    created = api.post(URL + "register", {"email": "web@example.com", "password": PASSWORD}, format="json")
    marker = created.cookies[SIGNED_IN]
    assert marker["httponly"] and marker["samesite"] == "Lax" and marker["path"] == "/"

    client.cookies[SIGNED_IN] = "1"
    response = client.get("/u/Luna")
    assert response.status_code == 302 and response["Location"] == "/app/u/luna"

    assert api.post(URL + "logout", format="json").cookies[SIGNED_IN].value == ""
