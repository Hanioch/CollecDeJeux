"""Connexion depuis le site web.

Le jeton de renouvellement ne passe jamais par le JavaScript de la page : il vit dans un cookie
HttpOnly, limité aux adresses de connexion du site et jamais envoyé depuis un autre site.
La page ne garde en mémoire que le jeton d'accès, qui expire en 30 minutes.
"""

from django.conf import settings
from rest_framework import status
from rest_framework.response import Response
from rest_framework_simplejwt.exceptions import InvalidToken, TokenError
from rest_framework_simplejwt.serializers import TokenBlacklistSerializer
from rest_framework_simplejwt.settings import api_settings

from . import views
from .serializers import RefreshSerializer

COOKIE = "collessio_refresh"
PATH = "/api/v1/auth/web/"
# Simple repère, sans secret : le site sait qu'une session web existe et ouvre /u/pseudo dans l'app.
# SameSite=Lax : il suit les liens venus d'ailleurs (un profil partagé sur une messagerie).
SIGNED_IN = "collessio_web"


def with_cookie(response):
    """Déplace le jeton de renouvellement de la réponse vers le cookie."""
    refresh = response.data.pop("refresh", None) if isinstance(response.data, dict) else None
    if refresh and response.status_code < 300:
        response.set_cookie(
            COOKIE,
            refresh,
            max_age=int(api_settings.REFRESH_TOKEN_LIFETIME.total_seconds()),
            path=PATH,
            secure=settings.SESSION_COOKIE_SECURE,
            httponly=True,
            samesite="Strict",
        )
        response.set_cookie(
            SIGNED_IN,
            "1",
            max_age=int(api_settings.REFRESH_TOKEN_LIFETIME.total_seconds()),
            secure=settings.SESSION_COOKIE_SECURE,
            httponly=True,
            samesite="Lax",
        )
    return response


def without_cookie(response):
    response.delete_cookie(COOKIE, path=PATH, samesite="Strict")
    response.delete_cookie(SIGNED_IN, samesite="Lax")
    return response


class RegisterView(views.RegisterView):
    def post(self, request):
        return with_cookie(super().post(request))


class LoginView(views.LoginView):
    def post(self, request, *args, **kwargs):
        return with_cookie(super().post(request, *args, **kwargs))


class LegacyResetConfirmView(views.ResetConfirmView):
    """Ancienne étape unique (code + mot de passe, puis connexion) du site d'avant les étapes séparées.

    Un onglet ouvert avant la mise à jour garde l'ancien code jusqu'au prochain rechargement :
    sans cette route, il afficherait « Action impossible » alors que le code est bon.
    """

    def post(self, request):
        return with_cookie(Response(views.tokens(self.reset(request))))


class VerifyView(views.VerifyView):
    def post(self, request):
        return with_cookie(super().post(request))


class RefreshView(views.RefreshView):
    def post(self, request, *args, **kwargs):
        serializer = RefreshSerializer(data={"refresh": request.COOKIES.get(COOKIE, "")})
        try:
            serializer.is_valid(raise_exception=True)
        except (TokenError, InvalidToken):
            return without_cookie(Response({"detail": "Session expirée.", "code": "token_not_valid"}, status=401))
        except Exception:
            # Cookie absent ou illisible.
            return without_cookie(Response({"detail": "Non connecté.", "code": "not_authenticated"}, status=401))
        return with_cookie(Response(serializer.validated_data))


class LogoutView(views.LogoutView):
    def post(self, request, *args, **kwargs):
        serializer = TokenBlacklistSerializer(data={"refresh": request.COOKIES.get(COOKIE, "")})
        try:
            serializer.is_valid(raise_exception=True)
        except Exception:
            pass  # Déjà expiré ou absent : il suffit d'effacer le cookie.
        return without_cookie(Response(status=status.HTTP_204_NO_CONTENT))
