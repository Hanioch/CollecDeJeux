"""Sorties à venir des studios et consoles suivis, pour le planning."""

from datetime import timedelta

from django.db import transaction
from django.db.models import Q
from django.utils import timezone

from . import igdb
from .lists import EROTIC_THEME, IGDB_MAX, LIST_FIELDS, MAIN_TYPES, PLAYABLE, _ids, _timestamp, save_list
from .models import Company, Platform, ReleaseDate
from .services import save_companies, save_release_dates

FIELDS = (
    LIST_FIELDS.removesuffix(";") + ",involved_companies.developer,involved_companies.publisher,"
    "involved_companies.company.name,involved_companies.company.logo.image_id,"
    "release_dates.date,release_dates.date_format,release_dates.release_region,"
    "release_dates.status,release_dates.platform.name,release_dates.platform.abbreviation,"
    "release_dates.platform.platform_logo.image_id;"
)

# Linux, PC, Mac, Android, iOS, navigateur : des dizaines de milliers de jeux à venir.
OPEN_PLATFORMS = (3, 6, 14, 34, 39, 82)
OPEN_MIN_HYPES = 5
NOT_EROTIC = f" & themes != ({EROTIC_THEME})"
# Sans date, IGDB mélange vrais projets et vieux prototypes jamais sortis.
UNDATED_MIN_HYPES = 2
# Hors ligne, annulé, rumeur, retiré de la vente (référence IGDB game_statuses).
NOT_COMING = (5, 6, 7, 8)


def upcoming_releases():
    """Dates en base qui peuvent figurer au planning."""
    today = timezone.localdate()
    undated = Q(date=None, game__hypes__gte=UNDATED_MIN_HYPES)
    unreleased = Q(game__first_release_date=None) | Q(game__first_release_date__gte=today)
    return (
        ReleaseDate.objects.filter(Q(date__gte=today) | undated & unreleased)
        .filter(game__game_type__in=MAIN_TYPES, game__version_parent_igdb_id=None)
        .exclude(status__in=ReleaseDate.NOT_A_RELEASE)
        .exclude(game__game_status__in=NOT_COMING)
    )


def sync_companies(ids):
    """Renvoie les identifiants des jeux reçus."""
    return _sync(Company, ids, "involved_companies.company", "")


def sync_platforms(ids):
    consoles = [pk for pk in ids if pk not in OPEN_PLATFORMS]
    others = [pk for pk in ids if pk in OPEN_PLATFORMS]
    return _sync(Platform, consoles, "release_dates.platform", NOT_EROTIC) | _sync(
        Platform, others, "release_dates.platform", f"{NOT_EROTIC} & hypes >= {OPEN_MIN_HYPES}"
    )


def _sync(model, ids, field, extra):
    seen, ids = set(), sorted(ids)
    today = _timestamp(timezone.localdate())
    for start in range(0, len(ids), 50):
        chunk = ids[start : start + 50]
        where = (
            f"{field} = {_ids(chunk)} & {PLAYABLE} & game_type = {_ids(MAIN_TYPES)}{extra}"
            f" & (release_dates.date >= {today} | (first_release_date = null & hypes >= {UNDATED_MIN_HYPES}))"
        )
        last = 0
        while True:
            rows = igdb.query("games", f"{FIELDS} where {where} & id > {last}; sort id asc; limit {IGDB_MAX};")
            _save(rows)
            seen |= {r["id"] for r in rows}
            if len(rows) < IGDB_MAX:
                break
            last = rows[-1]["id"]
        model.objects.filter(pk__in=chunk).update(upcoming_synced_at=timezone.now())
    return seen


def _save(rows):
    if rows:
        with transaction.atomic():
            save_list(rows)
            save_companies(rows)
            save_release_dates(rows)


def refresh_followed():
    """Tous les studios et consoles suivis, puis les jeux qui ont disparu des réponses."""
    companies = Company.objects.filter(followers__isnull=False).distinct()
    platforms = Platform.objects.filter(followers__isnull=False).distinct()
    company_ids = list(companies.values_list("pk", flat=True))
    platform_ids = list(platforms.values_list("pk", flat=True))
    seen = sync_companies(company_ids) | sync_platforms(platform_ids)

    # Reporté sans date, annulé ou supprimé d'IGDB : la base annoncerait encore l'ancienne date.
    stale = set(
        upcoming_releases()
        .filter(Q(platform__in=platform_ids) | Q(game__game_companies__company__in=company_ids))
        .exclude(game__in=seen)
        .values_list("game_id", flat=True)
    )
    stale = sorted(stale)
    for start in range(0, len(stale), IGDB_MAX):
        chunk = stale[start : start + IGDB_MAX]
        rows = igdb.query("games", f"{FIELDS} where id = {_ids(chunk)}; limit {IGDB_MAX};")
        _save(rows)
        ReleaseDate.objects.filter(game__in=set(chunk) - {r["id"] for r in rows}).delete()
    return {"companies": len(company_ids), "platforms": len(platform_ids), "games": len(seen), "stale": len(stale)}


def sync_if_needed(entity):
    """Au moment du suivi, pour un planning rempli tout de suite. Une panne attendra la tâche du jour."""
    limit = timezone.now() - timedelta(days=1)
    if entity.upcoming_synced_at and entity.upcoming_synced_at > limit:
        return
    try:
        (sync_companies if isinstance(entity, Company) else sync_platforms)([entity.pk])
    except igdb.IgdbError:
        pass
