from django.contrib.auth import get_user_model
from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ValidationError as DjangoValidationError
from rest_framework import serializers
from rest_framework_simplejwt.exceptions import InvalidToken
from rest_framework_simplejwt.serializers import TokenObtainPairSerializer, TokenRefreshSerializer
from rest_framework_simplejwt.settings import api_settings
from rest_framework_simplejwt.utils import get_md5_hash_password

from catalog.models import Genre

from .models import User, UserProfile


class LowerEmailField(serializers.EmailField):
    def to_internal_value(self, data):
        return super().to_internal_value(data).lower()


def check_password_strength(password, user):
    try:
        validate_password(password, user)
    except DjangoValidationError as error:
        raise serializers.ValidationError({"password": error.messages}) from error


class RegisterSerializer(serializers.Serializer):
    email = LowerEmailField(max_length=254)
    password = serializers.CharField(max_length=128, trim_whitespace=False)

    def validate(self, data):
        if User.objects.filter(email=data["email"]).exists():
            raise serializers.ValidationError({"email": ["Un compte existe déjà avec cette adresse."]})
        check_password_strength(data["password"], User(email=data["email"]))
        return data


class LoginSerializer(TokenObtainPairSerializer):
    def validate(self, attrs):
        return super().validate({**attrs, "email": attrs["email"].strip().lower()})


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


class ResetConfirmSerializer(serializers.Serializer):
    email = LowerEmailField()
    code = serializers.CharField(max_length=20)
    password = serializers.CharField(max_length=128, trim_whitespace=False)


class MeSerializer(serializers.ModelSerializer):
    email = serializers.EmailField(source="user.email", read_only=True)
    favorite_genre_ids = serializers.PrimaryKeyRelatedField(
        source="favorite_genres", many=True, queryset=Genre.objects.all()
    )

    class Meta:
        model = UserProfile
        fields = ["email", "favorite_genre_ids"]
