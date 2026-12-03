from django.contrib.auth.models import AbstractUser, BaseUserManager
from django.db import models


class UserManager(BaseUserManager):
    use_in_migrations = True

    def create_user(self, email, password=None, **extra):
        if not email:
            raise ValueError("L'adresse e-mail est obligatoire.")
        user = self.model(email=email.strip().lower(), **extra)
        user.set_password(password)
        user.save(using=self._db)
        return user

    def create_superuser(self, email, password=None, **extra):
        return self.create_user(email, password, **{**extra, "is_staff": True, "is_superuser": True})


class User(AbstractUser):
    username = None
    email = models.EmailField("adresse e-mail", unique=True)
    # Identifiant stable fourni par Sign in with Apple (claim « sub »).
    apple_sub = models.CharField(max_length=255, unique=True, null=True, blank=True)
    # Sert seulement à révoquer l'accès chez Apple quand le compte est supprimé.
    apple_refresh_token = models.CharField(max_length=1000, blank=True)

    USERNAME_FIELD = "email"
    REQUIRED_FIELDS = []
    objects = UserManager()


class UserProfile(models.Model):
    user = models.OneToOneField(User, on_delete=models.CASCADE, related_name="profile")
    favorite_genres = models.ManyToManyField("catalog.Genre", blank=True)

    def __str__(self):
        return str(self.user)


class PasswordResetCode(models.Model):
    """Un seul code actif par compte, stocké haché."""

    user = models.OneToOneField(User, on_delete=models.CASCADE, related_name="reset_code")
    code_hash = models.CharField(max_length=128)
    created_at = models.DateTimeField()
    attempts = models.PositiveSmallIntegerField(default=0)
