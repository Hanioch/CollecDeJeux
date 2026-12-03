"""Remplissage du cache local à partir d'IGDB."""

import re
from datetime import UTC, datetime, timedelta

from django.conf import settings
from django.db import transaction
from django.utils import timezone

from . import igdb
from .models import Company, Franchise, Game, GameCompany, Genre, Platform, ReleaseDate, Theme

GAME_FIELDS = (
    "fields name,summary,storyline,url,cover.image_id,first_release_date,game_type,game_status,hypes,"
    "version_parent,version_title,genres.name,themes.name,"
    "platforms.name,platforms.abbreviation,platforms.platform_logo.image_id,"
    "franchise.name,franchises.name,collections.name,"
    "involved_companies.developer,involved_companies.publisher,"
    "involved_companies.company.name,involved_companies.company.logo.image_id,"
    "release_dates.date,release_dates.date_format,release_dates.release_region,"
    "release_dates.status,release_dates.platform.name,release_dates.platform.abbreviation,"
    "release_dates.platform.platform_logo.image_id;"
)
EDITION_FIELDS = "fields name,version_parent,version_title,cover.image_id,first_release_date,game_type,game_status,hypes,url;"


class GameNotFound(Exception):
    pass


def get_game(igdb_id):
    """Fiche complète : depuis le cache si elle est récente, sinon depuis IGDB.

    Si IGDB est indisponible, une fiche périmée vaut mieux que rien.
    """
    igdb_id = int(igdb_id)
    game = Game.objects.filter(pk=igdb_id, details_synced_at__isnull=False).first()
    limit = timezone.now() - timedelta(days=settings.IGDB_GAME_TTL_DAYS)
    if game and game.details_synced_at > limit:
        return game
    try:
        return refresh_game(igdb_id)
    except igdb.IgdbError:
        if game:
            return game
        raise


def refresh_game(igdb_id):
    data = igdb.multiquery(
        {
            "game": ("games", f"{GAME_FIELDS} where id = {igdb_id};"),
            "times": (
                "game_time_to_beats",
                f"fields hastily,normally,completely,count; where game_id = {igdb_id};",
            ),
            "editions": (
                "games",
                f"{EDITION_FIELDS} where version_parent = {igdb_id}; limit 50;",
            ),
        }
    )
    if not data["game"]:
        raise GameNotFound(igdb_id)
    times = data["times"][0] if data["times"] else {}
    with transaction.atomic():
        game = save_game(data["game"][0], times)
        for edition in data["editions"]:
            Game.objects.update_or_create(pk=edition["id"], defaults=_base_fields(edition))
    return game


def save_game(data, times):
    """Enregistre une réponse contenant tous les champs de GAME_FIELDS."""
    game, _ = Game.objects.update_or_create(
        pk=data["id"],
        defaults={
            **_base_fields(data),
            "summary": data.get("summary", ""),
            "storyline": data.get("storyline", ""),
            "time_hastily": times.get("hastily"),
            "time_normally": times.get("normally"),
            "time_completely": times.get("completely"),
            "time_count": times.get("count"),
            "details_synced_at": timezone.now(),
        },
    )
    game.genres.set([_named(Genre, g) for g in data.get("genres", [])])
    game.themes.set([_named(Theme, t) for t in data.get("themes", [])])
    game.platforms.set([_platform(p) for p in data.get("platforms", [])])

    # Ordre de préférence pour la licence affichée.
    # `franchise` est l'ancien champ d'IGDB, souvent dépassé : en dernier.
    old = data.get("franchise")
    current = [f for f in data.get("franchises", []) if not old or f["id"] != old["id"]]
    franchises = [_franchise(Franchise.Kind.FRANCHISE, f) for f in current + ([old] if old else [])]
    franchises += [_franchise(Franchise.Kind.COLLECTION, c) for c in data.get("collections", [])]
    game.franchises.set(franchises)
    game.main_franchise = _main_franchise(game.name, franchises)
    game.save(update_fields=["main_franchise"])

    save_companies([data])
    save_release_dates([data])
    return game


def _base_fields(data):
    return {
        "name": data["name"][:255],
        "cover_image_id": _image(data.get("cover")),
        "igdb_url": data.get("url", ""),
        "first_release_date": _date(data.get("first_release_date")),
        "game_type": data.get("game_type"),
        "game_status": data.get("game_status"),
        "hypes": data.get("hypes", 0),
        "version_parent_igdb_id": data.get("version_parent"),
        "version_title": data.get("version_title", "")[:255],
    }


def save_companies(rows):
    """Développeurs et éditeurs de plusieurs jeux déjà en base."""
    companies, roles = {}, {}
    for row in rows:
        for entry in row.get("involved_companies", []):
            # IGDB peut citer deux fois la même société : on cumule ses rôles.
            company = entry.get("company")
            if not company or not (entry.get("developer") or entry.get("publisher")):
                continue
            companies[company["id"]] = company
            role = roles.setdefault((row["id"], company["id"]), {"developer": False, "publisher": False})
            role["developer"] |= entry.get("developer", False)
            role["publisher"] |= entry.get("publisher", False)
    now = timezone.now()
    Company.objects.bulk_create(
        [
            Company(pk=k, name=companies[k]["name"][:255], logo_image_id=_image(companies[k].get("logo")), synced_at=now)
            for k in sorted(companies)
        ],
        update_conflicts=True,
        unique_fields=["id"],
        update_fields=["name", "logo_image_id", "synced_at"],
    )
    existing = GameCompany.objects.filter(game_id__in=[r["id"] for r in rows])
    gone = [pk for pk, *pair in existing.values_list("pk", "game_id", "company_id") if tuple(pair) not in roles]
    GameCompany.objects.filter(pk__in=gone).delete()
    GameCompany.objects.bulk_create(
        [GameCompany(game_id=g, company_id=c, **roles[g, c]) for g, c in sorted(roles)],
        update_conflicts=True,
        unique_fields=["game", "company"],
        update_fields=["developer", "publisher"],
    )


def save_release_dates(rows):
    """Dates de sortie de plusieurs jeux déjà en base."""
    releases = {r["id"]: (row["id"], r) for row in rows for r in row.get("release_dates", []) if r.get("platform")}
    save_platforms([r["platform"] for _, r in releases.values()])
    ReleaseDate.objects.filter(game_id__in=[r["id"] for r in rows]).exclude(pk__in=releases).delete()
    ReleaseDate.objects.bulk_create(
        [
            ReleaseDate(
                pk=pk,
                game_id=game_id,
                platform_id=r["platform"]["id"],
                date=_date(r.get("date")),
                precision=r.get("date_format", ReleaseDate.Precision.TBD),
                region=r.get("release_region"),
                status=r.get("status"),
            )
            for pk, (game_id, r) in sorted(releases.items())
        ],
        update_conflicts=True,
        unique_fields=["id"],
        update_fields=["game", "platform", "date", "precision", "region", "status"],
    )


def save_platforms(items):
    """Crée les plateformes manquantes. sync_references rafraîchit les autres."""
    platforms = {p["id"]: p for p in items}
    now = timezone.now()
    Platform.objects.bulk_create(
        [
            Platform(
                pk=k,
                name=platforms[k]["name"][:255],
                abbreviation=platforms[k].get("abbreviation", "")[:64],
                logo_image_id=_image(platforms[k].get("platform_logo")),
                synced_at=now,
            )
            for k in sorted(platforms)
        ],
        ignore_conflicts=True,
    )


def _named(model, data):
    return model.objects.update_or_create(pk=data["id"], defaults={"name": data["name"][:255]})[0]


def _platform(data):
    return Platform.objects.update_or_create(
        pk=data["id"],
        defaults={
            "name": data["name"][:255],
            "abbreviation": data.get("abbreviation", "")[:64],
            "logo_image_id": _image(data.get("platform_logo")),
        },
    )[0]


def _main_franchise(title, franchises):
    """La plus précise citée dans le titre (« Mario Kart » avant « Mario »), sinon la première.

    Ne comptent pas : le titre lui-même, les sous-séries (« Call of Duty: Black Ops ») et les
    épisodes (« Final Fantasy VII »), trop étroits pour retrouver toute la série.
    """
    title = title.lower()
    series = [
        f
        for f in franchises
        if re.search(rf"(?<!\w){re.escape(f.name.lower())}(?!\w)", title)
        and f.name.lower() != title
        and ":" not in f.name
        and not re.search(r" ([IVX]+|\d+)$", f.name)
    ]
    return max(series, key=lambda f: len(f.name), default=franchises[0] if franchises else None)


def _franchise(kind, data):
    return Franchise.objects.update_or_create(
        kind=kind, igdb_id=data["id"], defaults={"name": data["name"][:255]}
    )[0]


def _image(data):
    return data.get("image_id", "") if data else ""


def _date(timestamp):
    return datetime.fromtimestamp(timestamp, UTC).date() if timestamp is not None else None


def sync_references():
    """Charge genres, thèmes et plateformes. Renvoie les noms sans traduction française."""
    data = igdb.multiquery(
        {
            "genres": ("genres", "fields name; limit 500;"),
            "themes": ("themes", "fields name; limit 500;"),
            "platforms": ("platforms", "fields name,abbreviation,platform_logo.image_id; limit 500;"),
        }
    )
    with transaction.atomic():
        named = [_named(Genre, g) for g in data["genres"]] + [_named(Theme, t) for t in data["themes"]]
        for platform in data["platforms"]:
            _platform(platform)
    return [f"{type(n).__name__} {n.pk} : {n.name}" for n in named if not n.name_fr]
