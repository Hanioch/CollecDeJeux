from django.conf import settings
from django.db import models


class Block(models.Model):
    """Ni l'un ni l'autre ne voit plus le profil de l'autre dans l'app."""

    blocker = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="blocks")
    blocked = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="blocked_by")
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        verbose_name = "blocage"
        constraints = [models.UniqueConstraint(fields=["blocker", "blocked"], name="unique_block")]


class Report(models.Model):
    class Kind(models.TextChoices):
        PROFILE = "profile", "Profil"
        HANDLE = "handle", "Pseudo"
        REVIEW = "review", "Avis"
        TIER_LIST = "tierlist", "Tier list"

    class Reason(models.TextChoices):
        OFFENSIVE = "offensive", "Propos choquants ou haineux"
        HARASSMENT = "harassment", "Harcèlement"
        SEXUAL = "sexual", "Contenu sexuel"
        SPAM = "spam", "Spam ou publicité"
        IMPERSONATION = "impersonation", "Usurpation d'identité"
        OTHER = "other", "Autre"

    class Status(models.TextChoices):
        OPEN = "open", "À traiter"
        ACTIONED = "actioned", "Contenu retiré"
        DISMISSED = "dismissed", "Classé sans suite"

    reporter = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.SET_NULL, null=True, related_name="reports_sent"
    )
    target = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="reports_received")
    kind = models.CharField("type", max_length=10, choices=Kind.choices)
    # Avis ou tier list visés ; vide pour un profil ou un pseudo.
    object_id = models.UUIDField(null=True, blank=True)
    reason = models.CharField("motif", max_length=15, choices=Reason.choices)
    details = models.TextField("précisions", max_length=500, blank=True)
    # Copie de ce qui était visible au moment du signalement, si l'auteur le modifie ensuite.
    snapshot = models.TextField("contenu signalé", blank=True)
    status = models.CharField("état", max_length=10, choices=Status.choices, default=Status.OPEN)
    created_at = models.DateTimeField("signalé le", auto_now_add=True)
    resolved_at = models.DateTimeField("traité le", null=True, blank=True)

    class Meta:
        verbose_name = "signalement"
        ordering = ["-created_at"]
        indexes = [models.Index(fields=["status", "created_at"])]

    def __str__(self):
        return f"{self.get_kind_display()} de @{self.target.handle or self.target.email}"
