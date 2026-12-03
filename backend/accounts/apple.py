"""Vérification du jeton d'identité fourni par Sign in with Apple."""

import hashlib
import hmac

import jwt
from django.conf import settings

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
