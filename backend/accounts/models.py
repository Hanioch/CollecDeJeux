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
    # Pseudo public, unique, en minuscules. Vide pour les comptes créés avant les pseudos :
    # l'app le demande alors à la connexion.
    handle = models.CharField("pseudo", max_length=20, unique=True, null=True, blank=True)
    # Dernier changement de pseudo par l'utilisateur. Le premier choix ne compte pas :
    # une faute de frappe se corrige tout de suite, les changements suivants sont espacés.
    handle_changed_at = models.DateTimeField("pseudo changé le", null=True, blank=True)
    # Adresse prouvée par un code reçu par e-mail (ou par Apple). Sans elle, pas de connexion.
    email_verified = models.BooleanField("e-mail vérifié", default=False)

    USERNAME_FIELD = "email"
    REQUIRED_FIELDS = []
    objects = UserManager()


class UserProfile(models.Model):
    user = models.OneToOneField(User, on_delete=models.CASCADE, related_name="profile")
    favorite_genres = models.ManyToManyField("catalog.Genre", blank=True)
    # Profil public, consultable par lien : désactivé tant que l'utilisateur ne l'a pas choisi.
    is_public = models.BooleanField("profil public", default=False)
    show_reviews = models.BooleanField("montre ses avis", default=True)
    show_tier_lists = models.BooleanField("montre ses tier lists", default=True)
    show_collection = models.BooleanField("montre sa collection", default=False)
    rules_accepted_at = models.DateTimeField("règles acceptées le", null=True, blank=True)
    # Posé par la modération : le profil n'est plus visible, quel que soit `is_public`.
    public_suspended = models.BooleanField("profil public suspendu", default=False)

    def __str__(self):
        return str(self.user)


class EmailCode(models.Model):
    """Un seul code actif par compte et par usage, stocké haché."""

    code_hash = models.CharField(max_length=128)
    created_at = models.DateTimeField()
    attempts = models.PositiveSmallIntegerField(default=0)

    class Meta:
        abstract = True


class PasswordResetCode(EmailCode):
    user = models.OneToOneField(User, on_delete=models.CASCADE, related_name="reset_code")


class VerificationCode(EmailCode):
    """Code envoyé à l'inscription pour prouver que l'adresse est bien la sienne."""

    user = models.OneToOneField(User, on_delete=models.CASCADE, related_name="verification_code")
