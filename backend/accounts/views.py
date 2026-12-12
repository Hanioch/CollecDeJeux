from django.db import IntegrityError, transaction
from rest_framework import status
from rest_framework.exceptions import ValidationError
from rest_framework.generics import RetrieveUpdateDestroyAPIView
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView
from rest_framework_simplejwt.tokens import RefreshToken
from rest_framework_simplejwt.views import TokenBlacklistView, TokenObtainPairView, TokenRefreshView

from . import apple, services
from .models import PasswordResetCode, User, UserProfile
from .serializers import (
    AppleSerializer,
    LoginSerializer,
    MeSerializer,
    RefreshSerializer,
    RegisterSerializer,
    ResendSerializer,
    ResetCheckSerializer,
    ResetConfirmSerializer,
    ResetRequestSerializer,
    VerifySerializer,
    check_password_strength,
)


def tokens(user):
    refresh = RefreshToken.for_user(user)
    return {"refresh": str(refresh), "access": str(refresh.access_token)}


class PublicView(APIView):
    authentication_classes = []
    permission_classes = [AllowAny]
    throttle_scope = "auth"
    serializer_class = None

    def read(self, request):
        serializer = self.serializer_class(data=request.data, context={})
        serializer.is_valid(raise_exception=True)
        return serializer.validated_data


class RegisterView(PublicView):
    serializer_class = RegisterSerializer

    def post(self, request):
        data = self.read(request)
        try:
            with transaction.atomic():
                user = User.objects.create_user(data["email"], data["password"], handle=data.get("handle"))
        except IntegrityError as error:
            if data.get("handle") and User.objects.filter(handle=data["handle"]).exists():
                raise ValidationError({"handle": ["Ce pseudo est déjà pris."]}) from error
            raise ValidationError({"email": ["Un compte existe déjà avec cette adresse."]}) from error
        # Pas encore de jetons : l'app demande le code envoyé par e-mail, puis appelle auth/verify.
        services.send_verification_code(user)
        return Response({"verification_required": True, "email": user.email}, status=status.HTTP_201_CREATED)


class VerifyView(PublicView):
    """Code reçu à l'inscription : confirme l'adresse et connecte."""

    serializer_class = VerifySerializer

    def post(self, request):
        data = self.read(request)
        user = services.verify_email(data["email"], data["code"])
        if not user or not user.is_active:
            raise ValidationError({"code": ["Code incorrect ou expiré."]})
        return Response(tokens(user))


class ResendView(PublicView):
    serializer_class = ResendSerializer

    def post(self, request):
        services.resend_verification_code(self.read(request)["email"])
        return Response(status=status.HTTP_204_NO_CONTENT)


class LoginView(TokenObtainPairView):
    serializer_class = LoginSerializer
    throttle_scope = "auth"


class RefreshView(TokenRefreshView):
    serializer_class = RefreshSerializer
    throttle_scope = "refresh"


class LogoutView(TokenBlacklistView):
    throttle_scope = "refresh"


class AppleView(PublicView):
    serializer_class = AppleSerializer

    def post(self, request):
        data = self.read(request)
        try:
            claims = apple.verify(data["identity_token"], data["nonce"])
        except apple.AppleError as error:
            return Response({"detail": str(error), "code": "apple_invalid"}, status=status.HTTP_401_UNAUTHORIZED)
        user = User.objects.filter(apple_sub=claims["sub"]).first()
        if user:
            if not user.is_active:
                return Response({"detail": "Compte désactivé."}, status=status.HTTP_401_UNAUTHORIZED)
            keep_apple_token(user, data.get("authorization_code"))
            return Response(tokens(user))
        email = claims.get("email")
        if not email:
            raise ValidationError({"detail": "Apple n'a pas transmis d'adresse e-mail."})
        # Pas de rattachement automatique : l'adresse d'un compte e-mail n'est pas vérifiée,
        # quelqu'un d'autre a pu l'inscrire avant son propriétaire.
        try:
            with transaction.atomic():
                # Apple a déjà vérifié l'adresse.
                user = User.objects.create_user(email, apple_sub=claims["sub"], email_verified=True)
        except IntegrityError:
            return Response(
                {"detail": "Un compte existe déjà avec cette adresse. Connecte-toi par e-mail.", "code": "email_taken"},
                status=status.HTTP_409_CONFLICT,
            )
        keep_apple_token(user, data.get("authorization_code"))
        # L'app propose alors de choisir genres et consoles.
        return Response({**tokens(user), "created": True}, status=status.HTTP_201_CREATED)


def keep_apple_token(user, code):
    """Le code ne sert qu'une fois et vit cinq minutes : on garde le jeton qu'il donne."""
    if code and not user.apple_refresh_token and (token := apple.refresh_token(code)):
        user.apple_refresh_token = token
        user.save(update_fields=["apple_refresh_token"])


class ResetRequestView(PublicView):
    serializer_class = ResetRequestSerializer

    def post(self, request):
        services.send_reset_code(self.read(request)["email"])
        return Response(status=status.HTTP_204_NO_CONTENT)


class ResetCheckView(PublicView):
    """Étape 1 : le code est-il bon ? Il reste valable pour l'étape 2. Chaque essai compte."""

    serializer_class = ResetCheckSerializer

    def post(self, request):
        data = self.read(request)
        if not services.user_for_reset_code(data["email"], data["code"]):
            raise ValidationError({"code": ["Code incorrect ou expiré."]})
        return Response(status=status.HTTP_204_NO_CONTENT)


class ResetConfirmView(PublicView):
    """Étape 2 : nouveau mot de passe. Pas de connexion : l'app propose ensuite de se connecter."""

    serializer_class = ResetConfirmSerializer

    def post(self, request):
        self.reset(request)
        return Response(status=status.HTTP_204_NO_CONTENT)

    def reset(self, request):
        """Change le mot de passe et renvoie le compte."""
        data = self.read(request)
        check_password_strength(data["password"], User(email=data["email"]))
        user = services.user_for_reset_code(data["email"], data["code"])
        if not user:
            raise ValidationError({"code": ["Code incorrect ou expiré."]})
        with transaction.atomic():
            user.set_password(data["password"])
            user.save(update_fields=["password"])
            PasswordResetCode.objects.filter(user=user).delete()
            # Le code est arrivé dans sa boîte : l'adresse est la sienne.
            services.mark_verified(user)
        return user


class MeView(RetrieveUpdateDestroyAPIView):
    """Profil. DELETE supprime le compte et toutes ses données."""

    serializer_class = MeSerializer
    http_method_names = ["get", "patch", "delete"]

    def get_object(self):
        return UserProfile.objects.get_or_create(user=self.request.user)[0]

    def get_serializer_context(self):
        return {**super().get_serializer_context(), "user": self.request.user}

    def perform_update(self, serializer):
        try:
            with transaction.atomic():
                serializer.save()
        except IntegrityError as error:
            raise ValidationError({"handle": ["Ce pseudo est déjà pris."]}) from error

    def perform_destroy(self, profile):
        if profile.user.apple_refresh_token:
            apple.revoke(profile.user.apple_refresh_token)
        profile.user.delete()
