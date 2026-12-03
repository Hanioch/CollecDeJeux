"""Sign in with Apple : vérification du jeton d'identité, et révocation à la suppression du compte."""

import hashlib
import hmac
import logging
import time
from pathlib import Path

import jwt
import requests
from django.conf import settings

logger = logging.getLogger(__name__)

ISSUER = "https://appleid.apple.com"
_keys = jwt.PyJWKClient(f"{ISSUER}/auth/keys", timeout=10)


class AppleError(Exception):
    pass


def verify(identity_token, nonce):
    """`nonce` est la valeur brute ; Apple a signé son SHA-256. Renvoie les claims."""
    if not settings.APPLE_BUNDLE_ID:
        raise AppleError("APPLE_BUNDLE_ID manque dans .env.")
    try:
        key = _keys.get_signing_key_from_jwt(identity_token).key
        claims = jwt.decode(
            identity_token,
            key,
            algorithms=["RS256"],
            audience=settings.APPLE_BUNDLE_ID,
            issuer=ISSUER,
            options={"require": ["exp", "iat", "sub", "aud", "iss"]},
        )
    except jwt.PyJWTError as error:
        raise AppleError("Jeton Apple invalide.") from error
    expected = hashlib.sha256(nonce.encode()).hexdigest()
    if not hmac.compare_digest(str(claims.get("nonce", "")).encode(), expected.encode()):
        raise AppleError("Nonce Apple invalide.")
    return claims


def can_revoke():
    """La révocation demande la clé .p8 créée sur le compte Apple Developer."""
    return all(
        [settings.APPLE_BUNDLE_ID, settings.APPLE_TEAM_ID, settings.APPLE_KEY_ID, settings.APPLE_PRIVATE_KEY_PATH]
    )


def _client_secret():
    now = int(time.time())
    claims = {"iss": settings.APPLE_TEAM_ID, "iat": now, "exp": now + 300, "aud": ISSUER, "sub": settings.APPLE_BUNDLE_ID}
    key = Path(settings.APPLE_PRIVATE_KEY_PATH).read_text()
    return jwt.encode(claims, key, algorithm="ES256", headers={"kid": settings.APPLE_KEY_ID})


def _post(endpoint, **data):
    data = {"client_id": settings.APPLE_BUNDLE_ID, "client_secret": _client_secret(), **data}
    return requests.post(f"{ISSUER}/auth/{endpoint}", data=data, timeout=10)


def refresh_token(code):
    """Échange le code d'autorisation contre le jeton qui permettra de révoquer l'accès. None si impossible."""
    if not can_revoke():
        return None
    try:
        response = _post("token", code=code, grant_type="authorization_code")
        if response.ok:
            return response.json().get("refresh_token")
        logger.warning("Apple refuse le code d'autorisation : %s", response.status_code)
    except (OSError, ValueError, requests.RequestException, jwt.PyJWTError) as error:
        logger.warning("Échange du code Apple impossible : %s", error)
    return None


def revoke(token):
    """Retire l'accès de l'app chez Apple. Un échec n'empêche pas la suppression du compte."""
    if not can_revoke():
        logger.warning("Révocation Apple impossible : clé .p8 non configurée.")
        return False
    try:
        response = _post("revoke", token=token, token_type_hint="refresh_token")
        if response.ok:
            return True
        logger.warning("Apple refuse la révocation : %s", response.status_code)
    except (OSError, requests.RequestException, jwt.PyJWTError) as error:
        logger.warning("Révocation Apple impossible : %s", error)
    return False
