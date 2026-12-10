"""Collection, envies, avis et tier lists : écritures idempotentes, la modification la plus récente l'emporte."""

from collections import defaultdict

from django.db import transaction
from django.db.models import Count, Q
from django.utils import timezone
from rest_framework.exceptions import NotFound, ValidationError

from accounts.models import User
from catalog.lists import ensure_games
from catalog.models import Game, Platform, ReleaseDate
from catalog.translations import GENRES_FR
from catalog.upcoming import OPEN_MIN_HYPES, OPEN_PLATFORMS, UNDATED_MIN_HYPES, upcoming_releases

from .models import CollectionItem, Review, TierList, WishlistItem


def upsert(model, user, entries):
    """Crée ou met à jour les lignes. Tout est enregistré, ou rien."""
    ensure_games({e["game_id"] for e in entries})  # appelle IGDB : hors transaction
    wanted = {e["platform_id"] for e in entries}
    unknown = wanted - set(Platform.objects.filter(pk__in=wanted).values_list("pk", flat=True))
    if unknown:
        raise ValidationError({"platform_id": [f"Plateforme inconnue : {min(unknown)}."]})
    with transaction.atomic():
        _lock(user)
        for entry in entries:
            _upsert_one(model, user, entry)


def _lock(user):
    """Une seule écriture à la fois par utilisateur : deux appareils ne se marchent pas dessus."""
    User.objects.select_for_update().get(pk=user.pk)


def _upsert_one(model, user, entry):
    now = timezone.now()
    # Une horloge en avance ne doit pas bloquer les modifications suivantes.
    values = {
        **entry,
        "added_at": min(entry["added_at"], now),
        "modified_at": min(entry["modified_at"], now),
    }
    pk = values.pop("id")
    item = model.objects.filter(pk=pk).first()
    if item and item.user_id != user.pk:
        raise NotFound()
    if item and item.modified_at >= values["modified_at"]:
        return
    pair = {"user": user, "game_id": values["game_id"], "platform_id": values["platform_id"]}

    if model is WishlistItem:
        # Déjà en envie sous un autre identifiant (autre appareil) : on garde la première.
        duplicate = WishlistItem.objects.filter(**pair, deleted=False).exclude(pk=pk).exists()
        owned_since = CollectionItem.objects.filter(
            **pair, deleted=False, added_at__gte=values["modified_at"]
        ).exists()
        values["deleted"] = duplicate or owned_since
    else:
        values["deleted"] = False
        newly_owned = not item or item.deleted or (item.game_id, item.platform_id) != (
            values["game_id"],
            values["platform_id"],
        )
        if newly_owned:
            WishlistItem.objects.filter(**pair, deleted=False).update(deleted=True, modified_at=now)

    model.objects.update_or_create(pk=pk, defaults={**values, "user": user})


def upsert_reviews(user, entries):
    """Comme `upsert`, pour les avis. On ne note qu'un jeu qu'on possède."""
    with transaction.atomic():
        _lock(user)
        for entry in entries:
            _upsert_review(user, entry)


def _upsert_review(user, entry):
    now = timezone.now()
    values = {
        **entry,
        "added_at": min(entry["added_at"], now),
        "modified_at": min(entry["modified_at"], now),
    }
    pk = values.pop("id")
    review = Review.objects.filter(pk=pk).first()
    if review and review.user_id != user.pk:
        raise NotFound()
    if review and review.game_id != values["game_id"]:
        raise ValidationError({"game_id": ["Un avis ne change pas de jeu."]})
    if review and review.modified_at >= values["modified_at"]:
        return
    if not review and not CollectionItem.objects.filter(user=user, game_id=values["game_id"], deleted=False).exists():
        raise ValidationError({"game_id": ["Ajoute d'abord ce jeu à ta collection pour le noter."]})

    # Même jeu noté depuis un autre appareil : l'avis le plus récent l'emporte.
    other = Review.objects.filter(user=user, game_id=values["game_id"], deleted=False).exclude(pk=pk).first()
    values["deleted"] = False
    if other and other.modified_at >= values["modified_at"]:
        values["deleted"] = True
    elif other:
        other.deleted, other.modified_at = True, values["modified_at"]
        other.save(update_fields=["deleted", "modified_at"])
    Review.objects.update_or_create(pk=pk, defaults={**values, "user": user})


def upsert_tier_lists(user, entries):
    """Comme `upsert`. Un jeu qui n'est plus dans la collection sort de la liste."""
    with transaction.atomic():
        _lock(user)
        owned = set(CollectionItem.objects.filter(user=user, deleted=False).values_list("game_id", flat=True))
        for entry in entries:
            now = timezone.now()
            values = {
                **entry,
                "added_at": min(entry["added_at"], now),
                "modified_at": min(entry["modified_at"], now),
                "tiers": [
                    {"name": tier["name"], "game_ids": [pk for pk in tier["game_ids"] if pk in owned]}
                    for tier in entry["tiers"]
                ],
                "unranked_ids": [pk for pk in entry["unranked_ids"] if pk in owned],
                "deleted": False,
            }
            pk = values.pop("id")
            current = TierList.objects.filter(pk=pk).first()
            if current and current.user_id != user.pk:
                raise NotFound()
            if current and current.modified_at >= values["modified_at"]:
                continue
            TierList.objects.update_or_create(pk=pk, defaults={**values, "user": user})


def delete(model, user, pk, modified_at):
    modified_at = min(modified_at, timezone.now())
    with transaction.atomic():
        _lock(user)
        model.objects.filter(pk=pk, user=user, modified_at__lte=modified_at).update(
            deleted=True, modified_at=modified_at
        )


def live(model, user):
    items = model.objects.filter(user=user, deleted=False)
    if model is TierList:
        return items.order_by("-added_at", "pk")
    items = items.select_related("game")
    if model is not Review:
        items = items.select_related("platform")
    return items.prefetch_related("game__platforms").order_by("-added_at", "pk")


def stats(user):
    items = CollectionItem.objects.filter(user=user, deleted=False)
    total = items.count()
    counts = dict(items.values_list("status").annotate(Count("pk")).order_by())
    by_status = {status: counts.get(status, 0) for status in CollectionItem.Status.values}
    by_genre = []
    genres = (
        Game.genres.through.objects.filter(game__collection_items__in=items)
        .values_list("genre_id")
        .annotate(n=Count("pk"))
        .order_by("-n", "genre_id")
    )
    for genre_id, n in genres:
        if genre_id in GENRES_FR:
            by_genre.append({"id": genre_id, "name": GENRES_FR[genre_id], "count": n})
    platforms = items.values_list("platform_id", "platform__name").annotate(n=Count("pk")).order_by("-n", "platform__name")
    return {
        "total": total,
        "wishes": WishlistItem.objects.filter(user=user, deleted=False).count(),
        "done_percent": round(100 * by_status["fini"] / total) if total else 0,
        "by_status": by_status,
        "by_platform": [{"id": pk, "name": name, "count": n} for pk, name, n in platforms],
        "by_genre": by_genre,
    }


def planning(user):
    """Sorties à venir des studios et consoles suivis, une entrée par jeu et par date."""
    today = timezone.localdate()
    companies = dict(user.followedcompany_set.values_list("company_id", "company__name"))
    platforms = dict(user.followedplatform_set.values_list("platform_id", "platform__name"))
    if not companies and not platforms:
        return {"dated": [], "to_confirm": []}

    followed_games = Game.objects.filter(
        Q(game_companies__company__in=companies, game_companies__developer=True)
        | Q(game_companies__company__in=companies, game_companies__publisher=True)
    )
    candidates = upcoming_releases().filter(Q(game__in=followed_games) | Q(platform__in=platforms))
    # Toutes les dates du jeu, même passées : une sortie européenne passée n'est plus « à venir ».
    by_pair = defaultdict(list)
    for release in (
        ReleaseDate.objects.exclude(status__in=ReleaseDate.NOT_A_RELEASE)
        .filter(game__in=candidates.values("game"))
        .select_related("game", "platform")
        .prefetch_related("game__platforms", "game__game_companies")
    ):
        by_pair[release.game_id, release.platform_id].append(release)

    entries = {}
    for releases in by_pair.values():
        release = ReleaseDate.preferred(releases) or releases[0]
        if release.date and release.date < today:
            continue
        game = release.game
        released = game.first_release_date and game.first_release_date < today
        if not release.date and (released or game.hypes < UNDATED_MIN_HYPES):
            continue
        reasons = [
            {"type": "company", "id": link.company_id, "name": companies[link.company_id]}
            for link in game.game_companies.all()
            if link.company_id in companies and (link.developer or link.publisher)
        ]
        too_obscure = release.platform_id in OPEN_PLATFORMS and game.hypes < OPEN_MIN_HYPES
        if release.platform_id in platforms and not too_obscure:
            reasons.append(
                {"type": "platform", "id": release.platform_id, "name": platforms[release.platform_id]}
            )
        if not reasons:
            continue
        entry = entries.setdefault(
            (game.pk, release.date, release.precision),
            {"game": game, "date": release.date, "precision": release.precision, "platforms": [], "reasons": []},
        )
        entry["platforms"].append(release.platform)
        entry["reasons"] += [r for r in reasons if r not in entry["reasons"]]

    exact = [e for e in entries.values() if e["date"] and e["precision"] == ReleaseDate.Precision.DAY]
    vague = [e for e in entries.values() if not (e["date"] and e["precision"] == ReleaseDate.Precision.DAY)]
    exact.sort(key=lambda e: (e["date"], e["game"].name))
    vague.sort(key=lambda e: (e["date"] is None, e["date"] or today, e["game"].name))
    return {"dated": exact, "to_confirm": vague}
