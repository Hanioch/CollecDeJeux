import hashlib
import re
import time
from datetime import timedelta

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa
from django.core import mail
from django.utils import timezone
from rest_framework.test import APIClient

from accounts import apple
from accounts.models import PasswordResetCode, User
from catalog.models import Genre
from library.models import CollectionItem

pytestmark = pytest.mark.django_db
PASSWORD = "mot-de-passe-solide-1"
URL = "/api/v1/"


@pytest.fixture
def api():
    return APIClient()


def post(api, path, **data):
    return api.post(URL + path, data, format="json")


def me(access):
    client = APIClient()
    client.credentials(HTTP_AUTHORIZATION=f"Bearer {access}")
    return client.get(URL + "me")


def test_register_login_refresh_logout(api):
    created = post(api, "auth/register", email="New@Example.com", password=PASSWORD)
    assert created.status_code == 201
    assert me(created.data["access"]).data["email"] == "new@example.com"
    assert post(api, "auth/register", email="new@example.COM", password=PASSWORD).status_code == 400
    assert post(api, "auth/login", email="NEW@example.com", password="faux").status_code == 401
    login = post(api, "auth/login", email="NEW@example.com", password=PASSWORD)
    refreshed = post(api, "auth/refresh", refresh=login.data["refresh"])
    assert me(refreshed.data["access"]).status_code == 200
    assert post(api, "auth/logout", refresh=refreshed.data["refresh"]).status_code == 200
    assert post(api, "auth/refresh", refresh=refreshed.data["refresh"]).status_code == 401


def test_weak_password_and_anonymous(api):
    assert post(api, "auth/register", email="x@example.com", password="12345678").status_code == 400
    for path in ("me", "collection", "genres", "games/1", "planning"):
        assert api.get(URL + path).status_code == 401


def test_login_is_throttled(api):
    codes = [post(api, "auth/login", email="x@example.com", password="x").status_code for _ in range(11)]
    assert codes[-1] == 429 and 429 not in codes[:10]


def test_profile(client):
    Genre.objects.create(pk=12, name="RPG")
    assert client.get(URL + "me").data["favorite_genre_ids"] == []
    assert client.patch(URL + "me", {"favorite_genre_ids": [12]}, format="json").data["favorite_genre_ids"] == [12]
    assert client.patch(URL + "me", {"favorite_genre_ids": [99]}, format="json").status_code == 400


def test_delete_account_removes_data_and_tokens(api):
    from catalog.models import Game, Platform

    data = post(api, "auth/register", email="new@example.com", password=PASSWORD).data
    user = User.objects.get()
    CollectionItem.objects.create(
        user=user, game=Game.objects.create(pk=1, name="J"), platform=Platform.objects.create(pk=1, name="P")
    )
    client = APIClient()
    client.credentials(HTTP_AUTHORIZATION=f"Bearer {data['access']}")
    assert client.delete(URL + "me").status_code == 204
    assert not User.objects.exists() and not CollectionItem.objects.exists() and Game.objects.exists()
    assert me(data["access"]).status_code == 401
    assert post(api, "auth/refresh", refresh=data["refresh"]).status_code == 401


def test_password_reset(api):
    old = post(api, "auth/register", email="new@example.com", password=PASSWORD).data
    assert post(api, "auth/password-reset", email="inconnu@example.com").status_code == 204
    assert not mail.outbox
    post(api, "auth/password-reset", email="NEW@example.com")
    post(api, "auth/password-reset", email="new@example.com")
    assert len(mail.outbox) == 1
    code = re.search(r"\d{8}", mail.outbox[0].body).group()
    confirm = {"email": "new@example.com", "password": "autre-phrase-solide-9"}
    assert post(api, "auth/password-reset/confirm", **confirm, code="x").status_code == 400
    assert post(api, "auth/password-reset/confirm", **confirm, code=code).status_code == 200
    assert post(api, "auth/password-reset/confirm", **confirm, code=code).status_code == 400
    assert me(old["access"]).status_code == 401
    assert post(api, "auth/refresh", refresh=old["refresh"]).status_code == 401


def test_reset_code_expires_and_locks(api, user):
    def request_code():
        PasswordResetCode.objects.all().delete()
        post(api, "auth/password-reset", email=user.email)
        return re.search(r"\d{8}", mail.outbox[-1].body).group()

    from accounts.services import user_for_reset_code

    code = request_code()
    PasswordResetCode.objects.update(created_at=timezone.now() - timedelta(minutes=16))
    assert user_for_reset_code(user.email, code) is None
    code = request_code()
    for _ in range(5):
        assert user_for_reset_code(user.email, "x") is None
    assert user_for_reset_code(user.email, code) is None


@pytest.fixture
def apple_token(monkeypatch, settings):
    settings.APPLE_BUNDLE_ID = "test.app"
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)

    class Keys:
        def get_signing_key_from_jwt(self, token):
            return type("Key", (), {"key": key.public_key()})

    monkeypatch.setattr(apple, "_keys", Keys())

    def make(**changes):
        claims = {
            "iss": apple.ISSUER,
            "aud": "test.app",
            "sub": "001",
            "email": "apple@example.com",
            "iat": int(time.time()),
            "exp": int(time.time()) + 600,
            "nonce": hashlib.sha256(b"n").hexdigest(),
        }
        return jwt.encode({**claims, **changes}, key, algorithm="RS256")

    return make


def test_apple_sign_in(api, apple_token):
    first = post(api, "auth/apple", identity_token=apple_token(), nonce="n")
    assert first.status_code == 201 and first.data["created"]
    again = post(api, "auth/apple", identity_token=apple_token(email=None), nonce="n")
    assert again.status_code == 200 and "created" not in again.data and User.objects.count() == 1
    assert me(again.data["access"]).status_code == 200


def test_apple_rejects_bad_tokens(api, apple_token):
    for changes in ({"aud": "autre"}, {"iss": "x"}, {"exp": 1}, {"nonce": "x"}):
        assert post(api, "auth/apple", identity_token=apple_token(**changes), nonce="n").status_code == 401
    assert post(api, "auth/apple", identity_token="abc", nonce="n").status_code == 401
    assert not User.objects.exists()


def test_apple_never_takes_over_an_email_account(api, apple_token, user):
    response = post(api, "auth/apple", identity_token=apple_token(email=user.email), nonce="n")
    assert response.status_code == 409
    user.refresh_from_db()
    assert user.apple_sub is None


def test_mail_failure_is_not_shown(api, user, monkeypatch):
    def fail(*args):
        raise ConnectionRefusedError

    monkeypatch.setattr("accounts.services.send_mail", fail)
    assert post(api, "auth/password-reset", email=user.email).status_code == 204
