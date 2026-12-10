import uuid

from django.core.validators import MaxValueValidator, MinValueValidator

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


class Review(SyncedModel):
    """Note sur 20 d'un jeu de la collection, avec un avis libre. Un seul avis par jeu."""

    MAX_SCORE = 20
    TOP_SIZE = 10

    game = models.ForeignKey("catalog.Game", on_delete=models.PROTECT, related_name="reviews")
    score = models.PositiveSmallIntegerField(validators=[MinValueValidator(0), MaxValueValidator(MAX_SCORE)])
    text = models.TextField(blank=True, default="")
    # Masqué du profil public par la modération ; reste visible pour son auteur.
    moderated = models.BooleanField("masqué par la modération", default=False)
    # Place dans le Top, rangé à la main (1 = préféré). Nul : hors du Top.
    top_rank = models.PositiveSmallIntegerField(
        null=True, blank=True, validators=[MinValueValidator(1), MaxValueValidator(TOP_SIZE)]
    )

    class Meta:
        constraints = [
            models.UniqueConstraint(fields=["user", "game"], condition=models.Q(deleted=False), name="unique_review")
        ]


class TierList(SyncedModel):
    """Tier list de jeux choisis dans la collection : cinq rangs, de S à D, renommables.

    `tiers` : [{"name": "S", "game_ids": [12, 7]}, ...], toujours cinq rangs, du meilleur au moins bon.
    `unranked_ids` : jeux choisis pour la liste mais pas encore placés dans un rang.
    """

    TIER_COUNT = 5
    DEFAULT_NAMES = ["S", "A", "B", "C", "D"]

    title = models.CharField(max_length=100)
    tiers = models.JSONField(default=list)
    unranked_ids = models.JSONField(default=list)
    # Masquée du profil public par la modération ; reste visible pour son auteur.
    moderated = models.BooleanField("masquée par la modération", default=False)


class FollowedCompany(OwnedModel):
    company = models.ForeignKey("catalog.Company", on_delete=models.PROTECT, related_name="followers")

    class Meta:
        constraints = [models.UniqueConstraint(fields=["user", "company"], name="unique_followed_company")]


class FollowedPlatform(OwnedModel):
    platform = models.ForeignKey("catalog.Platform", on_delete=models.PROTECT, related_name="followers")

    class Meta:
        constraints = [models.UniqueConstraint(fields=["user", "platform"], name="unique_followed_platform")]
