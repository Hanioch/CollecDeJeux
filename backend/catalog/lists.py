"""Listes de jeux venant d'IGDB : recherche, studios, licences, nouveautés.

Chaque jeu listé est enregistré en base (fiche partielle), pour pouvoir être ajouté
à une collection sans nouvelle requête. L'ordre des résultats est gardé en cache.
"""

import hashlib
import re
import unicodedata
from datetime import UTC, date, datetime, time, timedelta

from django.core.cache import cache
from django.db import transaction
from django.utils import timezone

from . import igdb
from .models import Company, Franchise, Game, Genre, ReleaseDate
from .services import GameNotFound, _base_fields, _image, save_platforms

PAGE_SIZE = 30
IGDB_MAX = 500
HOUR = 3600
EROTIC_THEME = 42
# Joueurs en attente, ou notes : sans ce seuil, 4 000 sorties en deux mois (mesuré fin 2026).
NEWS_MIN_INTEREST = 5

# Référence IGDB game_types.
MAIN_TYPES = (0, 4, 8, 9)  # jeu principal, extension autonome, remake, remaster
SEARCH_TYPES = (0, 3, 4, 8, 9, 10, 11)  # + compilation, version enrichie, portage
CANCELLED = 6  # référence IGDB game_statuses
# Ni éditions, ni jeux annulés. IGDB garde les jeux sans statut, sauf avec `search` :
# ne pas utiliser ce filtre dans une recherche.
PLAYABLE = f"version_parent = null & game_status != ({CANCELLED})"

LIST_FIELDS = (
    "fields name,url,cover.image_id,first_release_date,game_type,game_status,hypes,"
    "version_parent,version_title,genres.name,themes,"
    "platforms.name,platforms.abbreviation,platforms.platform_logo.image_id;"
)

NEWS_FIELDS = LIST_FIELDS.removesuffix(";") + ",release_dates.date,release_dates.date_format;"


def _ids(values):
    return "(" + ",".join(str(int(v)) for v in values) + ")"


# Ni DLC, ni mods, ni éditions.
MAIN_GAMES = f"{PLAYABLE} & game_type = {_ids(MAIN_TYPES)}"


def _clean(text):
    """Retire ce qui pourrait sortir de la chaîne Apicalypse."""
    return re.sub(r'["\\*;\x00-\x1f]', " ", text).strip()[:100]


def save_list(rows):
    """Enregistre en bloc des jeux partiels, sans toucher aux champs de la fiche complète."""
    rows = sorted({r["id"]: r for r in rows}.values(), key=lambda r: r["id"])
    if not rows:
        return
    genres = {g["id"]: g for r in rows for g in r.get("genres", [])}
    now = timezone.now()
    with transaction.atomic():
        # sync_references et les fiches complètes rafraîchissent genres et plateformes.
        Genre.objects.bulk_create(
            [Genre(pk=k, name=genres[k]["name"][:255], synced_at=now) for k in sorted(genres)], ignore_conflicts=True
        )
        save_platforms([p for r in rows for p in r.get("platforms", [])])
        games = [Game(pk=r["id"], **_base_fields(r)) for r in rows]
        Game.objects.bulk_create(
            games, update_conflicts=True, unique_fields=["id"], update_fields=list(_base_fields(rows[0]))
        )
        ids = [g.pk for g in games]
        for through, column, key in (
            (Game.genres.through, "genre_id", "genres"),
            (Game.platforms.through, "platform_id", "platforms"),
        ):
            wanted = {(r["id"], item["id"]) for r in rows for item in r.get(key, [])}
            existing = {
                (link.game_id, getattr(link, column)): link.pk for link in through.objects.filter(game_id__in=ids)
            }
            through.objects.filter(pk__in=[pk for pair, pk in existing.items() if pair not in wanted]).delete()
            through.objects.bulk_create(
                [through(game_id=g, **{column: x}) for g, x in sorted(wanted - existing.keys())],
                ignore_conflicts=True,
            )


def load_games(ids):
    """Jeux en base, dans l'ordre des identifiants."""
    found = Game.objects.prefetch_related("platforms").in_bulk(ids)
    return [found[pk] for pk in ids if pk in found]


def _page(body, page, ttl, adult=True, fields=LIST_FIELDS):
    """Une page de résultats. Renvoie (jeux, page suivante ou None)."""
    body = f"{fields} {body} limit {PAGE_SIZE}; offset {(page - 1) * PAGE_SIZE};"
    key = "games:" + hashlib.sha256(f"{adult}{body}".encode()).hexdigest()
    cached = cache.get(key)
    if cached is None:
        rows = igdb.query("games", body)
        kept = [r for r in rows if adult or EROTIC_THEME not in r.get("themes", [])]
        save_list(kept)
        cached = ({r["id"]: _precision(r) for r in kept}, page + 1 if len(rows) == PAGE_SIZE else None)
        cache.set(key, cached, ttl)
    precisions, next_page = cached
    games = load_games(precisions)
    for game in games:
        game.release_precision = precisions[game.pk]
    return games, next_page


def _precision(row):
    """Précision de `first_release_date` : IGDB met le 31 décembre quand il ne connaît que l'année."""
    formats = [
        r.get("date_format", ReleaseDate.Precision.TBD)
        for r in row.get("release_dates", [])
        if r.get("date") == row.get("first_release_date")
    ]
    # Sans date correspondante, seule l'année est sûre.
    return min(formats, default=ReleaseDate.Precision.YEAR)


def search_games(text, page):
    text = _clean(text)
    if not text:
        return [], None
    ids = _ranked_search(text)
    start = (page - 1) * PAGE_SIZE
    wanted = ids[start : start + PAGE_SIZE]
    if not wanted:
        return [], None
    key = "games:" + hashlib.sha256(repr(wanted).encode()).hexdigest()
    if not cache.get(key):
        save_list(igdb.query("games", f"{LIST_FIELDS} where id = {_ids(wanted)}; limit {PAGE_SIZE};"))
        cache.set(key, True, HOUR)
    return load_games(wanted), page + 1 if len(ids) > start + PAGE_SIZE else None


def _fold(text):
    """Minuscules sans accents."""
    return "".join(c for c in unicodedata.normalize("NFKD", text.lower()) if not unicodedata.combining(c))


def _words(text):
    """Mots sans accents ni ponctuation, comme dans les `slug` d'IGDB."""
    return re.findall(r"[a-z0-9]+", _fold(text))


def _ranked_search(text):
    """Jeux trouvés par IGDB, qui ne connaît que les mots entiers, et par morceaux de mots (« the wit »).

    Classement : titre exact, mots qui commencent comme la recherche, mots entiers, mots contenus, puis les plus notés.
    """
    folded, words = _fold(text), _words(text)[:10]
    key = "search6:" + hashlib.sha256(folded.encode()).hexdigest()
    ids = cache.get(key)
    if ids is None:
        fields = "fields name,total_rating_count,game_status;"
        where = f"where version_parent = null & game_type = {_ids(SEARCH_TYPES)}"
        # Deux requêtes à la suite : IGDB ne renvoie rien pour un `search` dans une multiquery.
        found = igdb.query("games", f'{fields} search "{text}"; {where}; limit {IGDB_MAX};')
        if words:
            # Le slug n'a pas d'accents : « pokemon » trouve « Pokémon ».
            parts = " & ".join(f'slug ~ *"{word}"*' for word in words)
            found = found + igdb.query(
                "games", f"{fields} {where} & {parts}; sort total_rating_count desc; limit {IGDB_MAX};"
            )
        rows = {r["id"]: r for r in found}.values()
        rows = [r for r in rows if r.get("game_status") != CANCELLED]

        def rank(row):
            name = _fold(row["name"])
            tokens = _words(name)
            # « gta » : Grand Theft Auto.
            short = len(words) == 1 and len(words[0]) > 2 and "".join(t[0] for t in tokens).startswith(words[0])
            return (
                name != folded,
                not (short or all(any(token.startswith(word) for token in tokens) for word in words)),
                # « the » : « The Witcher » avant « Grand Theft Auto ». Le dernier mot est peut-être inachevé.
                not (short or all(word in tokens for word in words[:-1] or words if len(word) > 2)),
                not (short or all(word in name for word in words)),
                -row.get("total_rating_count", 0),
            )

        ids = [r["id"] for r in sorted(rows, key=rank)]
        cache.set(key, ids, HOUR)
    return ids


def _popular(field, pk, page):
    """Jeux les plus notés d'un genre, d'un thème ou d'une plateforme."""
    return _page(
        f"where {field} = ({int(pk)}) & {PLAYABLE} & game_type = {_ids(MAIN_TYPES)}"
        " & total_rating_count != null; sort total_rating_count desc;",
        page,
        24 * HOUR,
        adult=False,
    )


def genre_games(genre_id, page):
    return _popular("genres", genre_id, page)


def theme_games(theme_id, page):
    return _popular("themes", theme_id, page)


def platform_games(platform_id, page):
    return _popular("platforms", platform_id, page)


def news(genre_ids, platform_id, upcoming, page):
    """Sorties des 60 derniers jours (récentes d'abord) ou des 180 prochains."""
    today = timezone.localdate()
    start, end = (today, today + timedelta(days=180)) if upcoming else (today - timedelta(days=60), today)
    where = (
        f"first_release_date >= {_timestamp(start)} & first_release_date < {_timestamp(end)}"
        f" & {PLAYABLE} & game_type = {_ids(MAIN_TYPES)} & cover != null"
        f" & (hypes >= {NEWS_MIN_INTEREST} | total_rating_count >= {NEWS_MIN_INTEREST})"
    )
    if genre_ids:
        where += f" & genres = {_ids(sorted(genre_ids))}"
    if platform_id:
        where += f" & platforms = ({int(platform_id)})"
    order = "asc" if upcoming else "desc"
    return _page(f"where {where}; sort first_release_date {order};", page, 6 * HOUR, False, NEWS_FIELDS)


def _timestamp(day):
    return int(datetime.combine(day, time(), UTC).timestamp())


def search_companies(text):
    text = _clean(text)
    if not text:
        return []
    rows = igdb.query(
        "companies",
        f'fields name,logo.image_id; where name ~ *"{text}"* & (developed != null | published != null);'
        " sort name asc; limit 50;",
    )
    return [_save_company(r) for r in rows]


def _save_company(data):
    return Company.objects.update_or_create(
        pk=data["id"], defaults={"name": data["name"][:255], "logo_image_id": _image(data.get("logo"))}
    )[0]


def ensure_company(pk):
    company = Company.objects.filter(pk=pk).first()
    if company:
        return company
    rows = igdb.query("companies", f"fields name,logo.image_id; where id = {int(pk)};")
    if not rows:
        return None
    return _save_company(rows[0])


def company_page(pk):
    """Renvoie (studio, rôles, jeux) ou None."""
    key = f"company:{int(pk)}"
    cached = cache.get(key)
    if cached is None:
        rows = igdb.query("companies", f"fields name,logo.image_id,developed,published; where id = {int(pk)};")
        if not rows:
            return None
        data = rows[0]
        _save_company(data)
        developed, published = data.get("developed", []), data.get("published", [])
        ids = _fetch_main_games({*developed, *published})
        cached = {"developer": bool(developed), "publisher": bool(published), "ids": ids}
        cache.set(key, cached, 24 * HOUR)
    roles = {"developer": cached["developer"], "publisher": cached["publisher"]}
    return Company.objects.get(pk=pk), roles, _by_date(load_games(cached["ids"]))


def franchise_games(franchise):
    # IGDB a souvent deux fois la même licence (« Mario Kart »), avec des jeux différents : on les réunit.
    same = list(Franchise.objects.filter(name=franchise.name).order_by("pk"))
    key = "franchise2:" + ",".join(str(f.pk) for f in same)
    ids = cache.get(key)
    if ids is None:
        # Par les jeux : la liste `games` de certaines licences (« Mario Bros. ») est vide chez IGDB.
        # `franchise` est l'ancien champ, parfois le seul rempli.
        links = []
        for f in same:
            fields = ["franchises", "franchise"] if f.kind == Franchise.Kind.FRANCHISE else ["collections"]
            links += [f"{field} = ({f.igdb_id})" for field in fields]
        where = f"({' | '.join(links)}) & {MAIN_GAMES}"
        body = f"{LIST_FIELDS} where {where}; sort id asc; limit {IGDB_MAX};"
        rows, last = [], IGDB_MAX
        while last == IGDB_MAX:
            part = igdb.query("games", f"{body} offset {len(rows)};")
            rows, last = rows + part, len(part)
        save_list(rows)
        ids = [r["id"] for r in rows]
        cache.set(key, ids, 24 * HOUR)
    return _by_date(load_games(ids))


def _fetch_main_games(ids):
    """Parmi ces jeux, garde les principaux : ni DLC, ni mods, ni éditions."""
    ids, kept = sorted(ids), []
    for start in range(0, len(ids), IGDB_MAX):
        kept += igdb.query(
            "games",
            f"{LIST_FIELDS} where id = {_ids(ids[start : start + IGDB_MAX])} & {MAIN_GAMES}; limit {IGDB_MAX};",
        )
    save_list(kept)
    return [r["id"] for r in kept]


def _by_date(games):
    """Du plus récent au plus ancien, les jeux sans date à la fin."""
    return sorted(games, key=lambda g: g.first_release_date or date.min, reverse=True)


def ensure_games(ids):
    """Garantit que ces jeux sont en base. Lève GameNotFound pour un identifiant inconnu."""
    ids = set(ids)
    missing = sorted(ids - set(Game.objects.filter(pk__in=ids).values_list("pk", flat=True)))
    for start in range(0, len(missing), IGDB_MAX):
        chunk = missing[start : start + IGDB_MAX]
        rows = igdb.query("games", f"{LIST_FIELDS} where id = {_ids(chunk)}; limit {IGDB_MAX};")
        save_list(rows)
        unknown = set(chunk) - {r["id"] for r in rows}
        if unknown:
            raise GameNotFound(min(unknown))
