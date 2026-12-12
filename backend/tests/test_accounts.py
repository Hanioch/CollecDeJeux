import hashlib
import re
import time
from datetime import timedelta

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa
from django.core import mail
from django.core.cache import cache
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


def last_code():
    return re.search(r"\d{8}", mail.outbox[-1].body).group()


def register(api, email, prefix="auth/"):
    """Inscription puis code reçu par e-mail : renvoie les jetons."""
    created = post(api, prefix + "register", email=email, password=PASSWORD)
    assert created.status_code == 201 and created.data["verification_required"] and "access" not in created.data
    verified = post(api, prefix + "verify", email=email, code=last_code())
    assert verified.status_code == 200
    return verified


def me(access):
    client = APIClient()
    client.credentials(HTTP_AUTHORIZATION=f"Bearer {access}")
    return client.get(URL + "me")


def test_register_login_refresh_logout(api):
    created = register(api, "New@Example.com")
    assert me(created.data["access"]).data["email"] == "new@example.com"
    assert post(api, "auth/register", email="new@example.COM", password=PASSWORD).status_code == 400
    refused = post(api, "auth/login", email="NEW@example.com", password="faux")
    assert refused.status_code == 401 and refused.data["detail"] == "E-mail, pseudo ou mot de passe incorrect."
    login = post(api, "auth/login", email="NEW@example.com", password=PASSWORD)
    refreshed = post(api, "auth/refresh", refresh=login.data["refresh"])
    assert me(refreshed.data["access"]).status_code == 200
    assert post(api, "auth/logout", refresh=refreshed.data["refresh"]).status_code == 200
    assert post(api, "auth/refresh", refresh=refreshed.data["refresh"]).status_code == 401


def test_weak_password_and_anonymous(api):
    assert post(api, "auth/register", email="x@example.com", password="12345678").status_code == 400
    for path in ("me", "collection", "wishlist", "reviews", "stats", "follows", "planning"):
        assert api.get(URL + path).status_code == 401
    # Le catalogue se consulte sans compte.
    assert api.get(URL + "genres").status_code == 200


def test_email_verification(api):
    assert post(api, "auth/register", email="new@example.com", password=PASSWORD).status_code == 201
    assert len(mail.outbox) == 1 and "confirmation" in mail.outbox[0].subject
    first = last_code()
    # Pas de connexion tant que l'adresse n'est pas confirmée ; le code n'est pas renvoyé dans la minute.
    login = post(api, "auth/login", email="new@example.com", password=PASSWORD)
    assert login.status_code == 403 and login.data["code"] == "email_unverified"
    assert len(mail.outbox) == 1
    assert post(api, "auth/verify", email="new@example.com", code="00000000").status_code == 400
    assert post(api, "auth/verify", email="new@example.com", code=first).status_code == 200
    assert User.objects.get().email_verified
    assert post(api, "auth/login", email="new@example.com", password=PASSWORD).status_code == 200
    assert post(api, "auth/verify/resend", email="new@example.com").status_code == 204
    assert len(mail.outbox) == 1


def test_password_reset_verifies_email(api):
    post(api, "auth/register", email="new@example.com", password=PASSWORD)
    post(api, "auth/password-reset", email="new@example.com")
    confirm = {"email": "new@example.com", "password": "autre-phrase-solide-9", "code": last_code()}
    assert post(api, "auth/password-reset/confirm", **confirm).status_code == 204
    assert User.objects.get().email_verified


def test_unverified_signups_are_purged(db):
    from accounts.services import purge_unverified

    User.objects.create_user("old@example.com", PASSWORD, date_joined=timezone.now() - timedelta(days=8))
    User.objects.create_user("new@example.com", PASSWORD)
    User.objects.create_user("kept@example.com", PASSWORD, email_verified=True, date_joined=timezone.now() - timedelta(days=30))
    assert purge_unverified() == 1
    assert set(User.objects.values_list("email", flat=True)) == {"new@example.com", "kept@example.com"}


def test_login_with_handle(api, user):
    user.handle = "luna.k"
    user.save(update_fields=["handle"])
    for login in ("luna.k", "@Luna.K", " LUNA.K "):
        assert post(api, "auth/login", email=login, password=PASSWORD).status_code == 200
    assert post(api, "auth/login", email="luna.k", password="faux").status_code == 401
    assert post(api, "auth/login", email="inconnu", password=PASSWORD).status_code == 401


def test_unverified_login_by_handle_gives_the_email(api):
    post(api, "auth/register", email="new@example.com", password=PASSWORD, handle="nouveau")
    refused = post(api, "auth/login", email="nouveau", password=PASSWORD)
    assert refused.status_code == 403 and refused.data["email"] == "new@example.com"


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

    data = register(api, "new@example.com").data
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
    old = register(api, "new@example.com").data
    mail.outbox.clear()
    assert post(api, "auth/password-reset", email="inconnu@example.com").status_code == 204
    assert not mail.outbox
    post(api, "auth/password-reset", email="NEW@example.com")
    post(api, "auth/password-reset", email="new@example.com")
    assert len(mail.outbox) == 1
    code = re.search(r"\d{8}", mail.outbox[0].body).group()
    confirm = {"email": "new@example.com", "password": "autre-phrase-solide-9"}
    # Étape 1 : le code est vérifié sans être consommé.
    assert post(api, "auth/password-reset/check", email="new@example.com", code="x").status_code == 400
    assert post(api, "auth/password-reset/check", email="new@example.com", code=code).status_code == 204
    # Étape 2 : nouveau mot de passe, sans connexion automatique.
    assert post(api, "auth/password-reset/confirm", **confirm, code="x").status_code == 400
    done = post(api, "auth/password-reset/confirm", **confirm, code=code)
    assert done.status_code == 204 and not done.data
    assert post(api, "auth/password-reset/confirm", **confirm, code=code).status_code == 400
    cache.clear()  # Limite de 10 essais par minute atteinte par ce test.
    assert post(api, "auth/login", email="new@example.com", password="autre-phrase-solide-9").status_code == 200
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


@pytest.fixture
def apple_key(settings, tmp_path, monkeypatch):
    """Clé .p8 de test et faux serveur Apple."""
    from cryptography.hazmat.primitives import serialization
    from cryptography.hazmat.primitives.asymmetric import ec

    key = ec.generate_private_key(ec.SECP256R1())
    path = tmp_path / "AuthKey.p8"
    path.write_bytes(
        key.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8, serialization.NoEncryption())
    )
    settings.APPLE_TEAM_ID, settings.APPLE_KEY_ID, settings.APPLE_PRIVATE_KEY_PATH = "TEAM", "KEY", str(path)
    calls = []

    class Answer:
        def __init__(self, status, body):
            self.status_code, self.ok, self.body = status, status == 200, body

        def json(self):
            return self.body

    def fake_post(url, data, timeout):
        calls.append((url, data))
        secret = jwt.decode(data["client_secret"], key.public_key(), algorithms=["ES256"], audience=apple.ISSUER)
        assert secret["iss"] == "TEAM" and secret["sub"] == "test.app"
        assert jwt.get_unverified_header(data["client_secret"])["kid"] == "KEY"
        if url.endswith("/auth/token"):
            return Answer(200, {"refresh_token": "rt-" + data["code"]})
        return Answer(200, {})

    monkeypatch.setattr(apple.requests, "post", fake_post)
    return calls


def test_apple_access_is_revoked_with_the_account(api, apple_token, apple_key):
    first = post(api, "auth/apple", identity_token=apple_token(), nonce="n", authorization_code="c1")
    user = User.objects.get(apple_sub="001")
    assert user.apple_refresh_token == "rt-c1"
    # Un jeton déjà gardé n'est pas remplacé.
    post(api, "auth/apple", identity_token=apple_token(), nonce="n", authorization_code="c2")
    assert len(apple_key) == 1
    client = APIClient()
    client.credentials(HTTP_AUTHORIZATION=f"Bearer {first.data['access']}")
    assert client.delete(URL + "me").status_code == 204
    url, data = apple_key[-1]
    assert url == "https://appleid.apple.com/auth/revoke" and data["token"] == "rt-c1"
    assert not User.objects.filter(apple_sub="001").exists()


def test_apple_failures_never_block(api, apple_token, apple_key, monkeypatch):
    def down(*args, **kwargs):
        raise apple.requests.ConnectionError("hors ligne")

    monkeypatch.setattr(apple.requests, "post", down)
    first = post(api, "auth/apple", identity_token=apple_token(), nonce="n", authorization_code="c1")
    assert first.status_code == 201
    user = User.objects.get(apple_sub="001")
    user.apple_refresh_token = "rt"
    user.save()
    client = APIClient()
    client.credentials(HTTP_AUTHORIZATION=f"Bearer {first.data['access']}")
    assert client.delete(URL + "me").status_code == 204


def test_apple_without_key_keeps_nothing(api, apple_token, settings):
    settings.APPLE_PRIVATE_KEY_PATH = ""
    post(api, "auth/apple", identity_token=apple_token(), nonce="n", authorization_code="c1")
    assert User.objects.get(apple_sub="001").apple_refresh_token == ""
