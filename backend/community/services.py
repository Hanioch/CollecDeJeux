"""Profils publics, blocages et signalements."""

from django.conf import settings
from django.core.mail import send_mail
from django.db import transaction
from django.db.models import Q
from django.utils import timezone

from accounts import handles
from accounts.models import User, UserProfile
from catalog.models import Game
from library.models import CollectionItem, Review, TierList

from .models import Block, Report

# Au-delà, le contenu est masqué en attendant la modération.
AUTO_HIDE_REPORTERS = 3


def visible_owner(handle, viewer=None):
    """Compte dont le profil public peut être montré à `viewer` (anonyme sur le site), sinon None."""
    handle = handles.normalize(handle or "")
    if not handle:
        return None
    user = (
        User.objects.filter(handle=handle, is_active=True, profile__is_public=True, profile__public_suspended=False)
        .select_related("profile")
        .first()
    )
    if not user:
        return None
    if viewer is not None and viewer.is_authenticated and viewer.pk != user.pk and is_blocked_between(viewer, user):
        return None
    return user


def is_blocked_between(a, b):
    return Block.objects.filter(Q(blocker=a, blocked=b) | Q(blocker=b, blocked=a)).exists()


def public_reviews(user):
    return (
        Review.objects.filter(user=user, deleted=False, moderated=False)
        .select_related("game")
        .prefetch_related("game__platforms")
        .order_by("-score", "game__name")
    )


def public_tier_lists(user):
    return TierList.objects.filter(user=user, deleted=False, moderated=False).order_by("-added_at", "pk")


def public_collection(user):
    """Un exemplaire par jeu et console, le plus récent d'abord."""
    items = (
        CollectionItem.objects.filter(user=user, deleted=False)
        .select_related("game", "platform")
        .prefetch_related("game__platforms")
        .order_by("-added_at", "pk")
    )
    seen, unique = set(), []
    for item in items:
        if (item.game_id, item.platform_id) not in seen:
            seen.add((item.game_id, item.platform_id))
            unique.append(item)
    return unique


def clean_text(text):
    """Texte montré au public : rien s'il contient des propos injurieux."""
    return "" if handles.is_offensive(text) else text


def clean_title(title):
    return "Tier list" if handles.is_offensive(title) else title


def profile_data(user):
    """Ce que le profil public montre, selon les choix de son propriétaire."""
    profile = user.profile
    data = {"handle": user.handle, "member_since": user.date_joined}
    if profile.show_reviews:
        reviews = list(public_reviews(user))
        data["reviews"] = reviews
        data["top"] = sorted((r for r in reviews if r.top_rank), key=lambda r: r.top_rank)
    if profile.show_tier_lists:
        lists = list(public_tier_lists(user))
        ids = {pk for t in lists for tier in t.tiers for pk in tier["game_ids"]} | {
            pk for t in lists for pk in t.unranked_ids
        }
        games = Game.objects.prefetch_related("platforms").in_bulk(ids)
        data["tier_lists"] = [
            {
                "id": t.id,
                "title": clean_title(t.title),
                "tiers": [
                    {
                        "name": "?" if handles.is_offensive(tier["name"]) else tier["name"],
                        "games": [games[pk] for pk in tier["game_ids"] if pk in games],
                    }
                    for tier in t.tiers
                ],
                "unranked": [games[pk] for pk in t.unranked_ids if pk in games],
            }
            for t in lists
        ]
    if profile.show_collection:
        data["collection"] = public_collection(user)
    return data


def block(blocker, handle):
    target = User.objects.filter(handle=handles.normalize(handle)).first()
    if not target or target.pk == blocker.pk:
        return None
    Block.objects.get_or_create(blocker=blocker, blocked=target)
    return target


def unblock(blocker, handle):
    Block.objects.filter(blocker=blocker, blocked__handle=handles.normalize(handle)).delete()


def _snapshot(target, kind, object_id):
    if kind == Report.Kind.REVIEW:
        review = Review.objects.filter(pk=object_id, user=target, deleted=False).select_related("game").first()
        return review and f"{review.game.name} — {review.score}/20\n{review.text}"
    if kind == Report.Kind.TIER_LIST:
        tier_list = TierList.objects.filter(pk=object_id, user=target, deleted=False).first()
        return tier_list and f"{tier_list.title} — rangs : {', '.join(t['name'] for t in tier_list.tiers)}"
    return f"@{target.handle}"


def report(reporter, target, kind, object_id, reason, details):
    """Enregistre le signalement. Renvoie None si le contenu visé n'existe pas."""
    if kind in (Report.Kind.PROFILE, Report.Kind.HANDLE):
        object_id = None
    snapshot = _snapshot(target, kind, object_id)
    if snapshot is None:
        return None
    with transaction.atomic():
        existing = Report.objects.filter(
            reporter=reporter, target=target, kind=kind, object_id=object_id, status=Report.Status.OPEN
        ).first()
        if existing:
            return existing
        created = Report.objects.create(
            reporter=reporter, target=target, kind=kind, object_id=object_id,
            reason=reason, details=details, snapshot=snapshot,
        )
        reporters = (
            Report.objects.filter(target=target, kind=kind, object_id=object_id, status=Report.Status.OPEN)
            .values("reporter").distinct().count()
        )
        if reporters >= AUTO_HIDE_REPORTERS:
            hide(created)
    _notify(created)
    return created


def hide(report):
    """Retire le contenu visé du profil public."""
    if report.kind == Report.Kind.REVIEW:
        Review.objects.filter(pk=report.object_id, user=report.target).update(moderated=True)
    elif report.kind == Report.Kind.TIER_LIST:
        TierList.objects.filter(pk=report.object_id, user=report.target).update(moderated=True)
    elif report.kind == Report.Kind.HANDLE:
        # Le pseudo est libéré : l'app en redemande un à la prochaine ouverture.
        User.objects.filter(pk=report.target_id).update(handle=None)
        UserProfile.objects.filter(user=report.target).update(is_public=False)
    else:
        UserProfile.objects.filter(user=report.target).update(public_suspended=True)


def restore(report):
    if report.kind == Report.Kind.REVIEW:
        Review.objects.filter(pk=report.object_id, user=report.target).update(moderated=False)
    elif report.kind == Report.Kind.TIER_LIST:
        TierList.objects.filter(pk=report.object_id, user=report.target).update(moderated=False)
    elif report.kind == Report.Kind.PROFILE:
        UserProfile.objects.filter(user=report.target).update(public_suspended=False)


def resolve(reports, status):
    """Clôt les signalements, et ceux des autres utilisateurs sur le même contenu."""
    now = timezone.now()
    for report in reports:
        Report.objects.filter(
            target=report.target, kind=report.kind, object_id=report.object_id, status=Report.Status.OPEN
        ).update(status=status, resolved_at=now)


def _notify(report):
    if not settings.CONTACT_EMAIL:
        return
    send_mail(
        f"[Collessio] Signalement : {report}",
        f"Motif : {report.get_reason_display()}\nPrécisions : {report.details or '—'}\n\n{report.snapshot}\n\n"
        "À traiter dans l'administration, rubrique Signalements.",
        None,
        [settings.CONTACT_EMAIL],
        fail_silently=True,
    )
