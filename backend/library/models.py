import uuid

from django.conf import settings
from django.db import models
from django.utils import timezone


class OwnedModel(models.Model):
    """Ligne appartenant à un utilisateur. L'UUID peut être créé par l'iPhone hors ligne."""

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="%(class)s_set")
    added_at = models.DateTimeField(default=timezone.now)
    # Date de la modification côté client : la plus récente l'emporte.
    modified_at = models.DateTimeField(default=timezone.now)

    class Meta:
        abstract = True


class SyncedModel(OwnedModel):
    """Une ligne supprimée est gardée, pour qu'une vieille modification hors ligne ne la recrée pas."""

    deleted = models.BooleanField(default=False)

    class Meta:
        abstract = True


class CollectionItem(SyncedModel):
    """Un exemplaire possédé. Le même jeu peut en avoir plusieurs."""

    class Status(models.TextChoices):
        DONE = "fini", "Fini"
        PLAYING = "en_cours", "En cours"
        TODO = "a_faire", "À faire"

    class Format(models.TextChoices):
        PHYSICAL = "physique", "Physique"
        DIGITAL = "digital", "Digital"

    game = models.ForeignKey("catalog.Game", on_delete=models.PROTECT, related_name="collection_items")
    platform = models.ForeignKey("catalog.Platform", on_delete=models.PROTECT, related_name="+")
    format = models.CharField(max_length=10, choices=Format.choices)
    edition = models.CharField(max_length=255, default="Standard")
    status = models.CharField(max_length=10, choices=Status.choices, default=Status.TODO)

    class Meta:
        indexes = [models.Index(fields=["user", "status"])]


class WishlistItem(SyncedModel):
    game = models.ForeignKey("catalog.Game", on_delete=models.PROTECT, related_name="wishlist_items")
    platform = models.ForeignKey("catalog.Platform", on_delete=models.PROTECT, related_name="+")

    class Meta:
        constraints = [
            models.UniqueConstraint(
                fields=["user", "game", "platform"], condition=models.Q(deleted=False), name="unique_wish"
            )
        ]


class FollowedCompany(OwnedModel):
    company = models.ForeignKey("catalog.Company", on_delete=models.PROTECT, related_name="followers")

    class Meta:
        constraints = [models.UniqueConstraint(fields=["user", "company"], name="unique_followed_company")]


class FollowedPlatform(OwnedModel):
    platform = models.ForeignKey("catalog.Platform", on_delete=models.PROTECT, related_name="followers")

    class Meta:
        constraints = [models.UniqueConstraint(fields=["user", "platform"], name="unique_followed_platform")]
