from django.contrib.auth import get_user_model
from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ValidationError as DjangoValidationError
from rest_framework import serializers, status
from rest_framework.exceptions import APIException
from rest_framework_simplejwt.exceptions import InvalidToken
from rest_framework_simplejwt.serializers import TokenObtainPairSerializer, TokenRefreshSerializer
from rest_framework_simplejwt.settings import api_settings
from rest_framework_simplejwt.utils import get_md5_hash_password

from django.utils import timezone

from catalog.models import Genre

from . import handles, services
from .models import User, UserProfile


class LowerEmailField(serializers.EmailField):
    def to_internal_value(self, data):
        return super().to_internal_value(data).lower()


def check_password_strength(password, user):
    try:
        validate_password(password, user)
    except DjangoValidationError as error:
        raise serializers.ValidationError({"password": error.messages}) from error


class HandleField(serializers.CharField):
    """Pseudo normalisé, au bon format et libre (le sien excepté)."""

    def __init__(self, **kwargs):
        super().__init__(max_length=40, **kwargs)

    def to_internal_value(self, data):
        handle = handles.normalize(super().to_internal_value(data))
        if reason := handles.problem(handle):
            raise serializers.ValidationError(reason)
        owner = self.context.get("user")
        taken = User.objects.filter(handle=handle)
        if owner:
            taken = taken.exclude(pk=owner.pk)
        if taken.exists():
            raise serializers.ValidationError("Ce pseudo est déjà pris.")
        return handle


class RegisterSerializer(serializers.Serializer):
    email = LowerEmailField(max_length=254)
    password = serializers.CharField(max_length=128, trim_whitespace=False)
    # Facultatif pour les anciennes versions de l'app, qui le demandent ensuite.
    handle = HandleField(required=False)

    def validate(self, data):
        if User.objects.filter(email=data["email"]).exists():
            raise serializers.ValidationError({"email": ["Un compte existe déjà avec cette adresse."]})
        check_password_strength(data["password"], User(email=data["email"]))
        return data


class EmailUnverified(APIException):
    """Bon mot de passe, adresse pas encore confirmée : un code vient de partir."""

    status_code = status.HTTP_403_FORBIDDEN
    default_detail = "Confirme ton adresse e-mail avec le code qu'on vient de t'envoyer."
    default_code = "email_unverified"
    expose_code = True

    def __init__(self, email):
        super().__init__()
        # L'app en a besoin pour l'écran du code, même si la personne a tapé son pseudo.
        self.email = email


class LoginSerializer(TokenObtainPairSerializer):
    """Connexion par e-mail ou par pseudo (unique lui aussi). Le champ s'appelle « email » pour les deux."""

    # La traduction française de simplejwt ne couvre pas ce message.
    default_error_messages = {"no_active_account": "E-mail, pseudo ou mot de passe incorrect."}

    def validate(self, attrs):
        login = attrs["email"].strip().lower()
        if "@" not in login or login.startswith("@"):
            # « @pseudo » ou « pseudo » : on retrouve l'adresse du compte.
            user = User.objects.filter(handle=handles.normalize(login)).only("email").first()
            login = user.email if user else login
        data = super().validate({**attrs, "email": login})
        if not self.user.email_verified:
            services.send_verification_code(self.user)
            raise EmailUnverified(self.user.email)
        return data


class RefreshSerializer(TokenRefreshSerializer):
    """Refuse aussi (401) les comptes supprimés et les mots de passe changés depuis."""

    def validate(self, attrs):
        token = self.token_class(attrs["refresh"])
        user = get_user_model().objects.filter(pk=token.payload.get(api_settings.USER_ID_CLAIM)).first()
        if not user or token.payload.get(api_settings.REVOKE_TOKEN_CLAIM) != get_md5_hash_password(user.password):
            raise InvalidToken()
        return super().validate(attrs)


class AppleSerializer(serializers.Serializer):
    identity_token = serializers.CharField(max_length=5000)
    nonce = serializers.CharField(max_length=255)
    # Absent des anciennes versions de l'app.
    authorization_code = serializers.CharField(max_length=1000, required=False, allow_blank=True)


class ResetRequestSerializer(serializers.Serializer):
    email = LowerEmailField()


class VerifySerializer(serializers.Serializer):
    email = LowerEmailField()
    code = serializers.CharField(max_length=20)


class ResendSerializer(serializers.Serializer):
    email = LowerEmailField()


class ResetCheckSerializer(serializers.Serializer):
    email = LowerEmailField()
    code = serializers.CharField(max_length=20)


class ResetConfirmSerializer(serializers.Serializer):
    email = LowerEmailField()
    code = serializers.CharField(max_length=20)
    password = serializers.CharField(max_length=128, trim_whitespace=False)


class MeSerializer(serializers.ModelSerializer):
    email = serializers.EmailField(source="user.email", read_only=True)
    handle = serializers.CharField(source="user.handle", read_only=True)
    favorite_genre_ids = serializers.PrimaryKeyRelatedField(
        source="favorite_genres", many=True, queryset=Genre.objects.all()
    )
    rules_accepted = serializers.SerializerMethodField()
    # Nil quand le pseudo peut être changé tout de suite.
    handle_change_available_at = serializers.SerializerMethodField()

    class Meta:
        model = UserProfile
        fields = [
            "email", "handle", "handle_change_available_at", "favorite_genre_ids", "is_public", "show_reviews", "show_tier_lists",
            "show_collection", "rules_accepted", "public_suspended",
        ]
        read_only_fields = ["public_suspended"]

    def get_rules_accepted(self, profile):
        return profile.rules_accepted_at is not None

    @staticmethod
    def next_handle_change(user):
        if not user.handle or not user.handle_changed_at:
            return None
        available = user.handle_changed_at + handles.CHANGE_INTERVAL
        return available if available > timezone.now() else None

    def get_handle_change_available_at(self, profile):
        available = self.next_handle_change(profile.user)
        return available and serializers.DateTimeField().to_representation(available)

    def to_internal_value(self, data):
        values = super().to_internal_value(data)
        if "handle" in data:
            field = HandleField()
            field.bind("handle", self)
            try:
                values["handle"] = field.run_validation(data["handle"])
            except serializers.ValidationError as error:
                raise serializers.ValidationError({"handle": error.detail}) from error
            user = self.instance.user
            if values["handle"] != user.handle and (available := self.next_handle_change(user)):
                day = timezone.localtime(available).strftime("%d/%m/%Y")
                raise serializers.ValidationError(
                    {"handle": [f"Tu as déjà changé de pseudo récemment. Prochain changement possible le {day}."]}
                )
        # Rendre son profil public vaut acceptation des règles de la communauté, affichées juste avant.
        if data.get("accept_rules") is True:
            values["accept_rules"] = True
        return values

    def validate(self, data):
        profile = self.instance
        if data.get("is_public"):
            if not (data.get("handle") or profile.user.handle):
                raise serializers.ValidationError({"is_public": ["Choisis d'abord un pseudo."]})
            if profile.public_suspended:
                raise serializers.ValidationError(
                    {"is_public": ["Ton profil public a été suspendu par la modération."]}
                )
            if not (profile.rules_accepted_at or data.get("accept_rules")):
                raise serializers.ValidationError({"is_public": ["Accepte d'abord les règles de la communauté."]})
        return data

    def update(self, profile, data):
        handle = data.pop("handle", None)
        if handle and handle != profile.user.handle:
            user = profile.user
            if user.handle:
                user.handle_changed_at = timezone.now()
            user.handle = handle
            user.save(update_fields=["handle", "handle_changed_at"])
        if data.pop("accept_rules", False) and not profile.rules_accepted_at:
            profile.rules_accepted_at = timezone.now()
        return super().update(profile, data)
