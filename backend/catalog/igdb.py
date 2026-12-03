"""Client IGDB. Respecte 4 requêtes/seconde et 8 simultanées, tous processus confondus.

La coordination passe par la base (pas de Redis chez l'hébergeur). Ne jamais appeler
ce module dans un bloc `transaction.atomic` : le limiteur resterait verrouillé.
"""

import time
from contextlib import contextmanager
from datetime import timedelta

import requests
from django.conf import settings
from django.utils import timezone

from .models import IgdbSlot, IgdbState

API_URL = "https://api.igdb.com/v4/"
TOKEN_URL = "https://id.twitch.tv/oauth2/token"
INTERVAL_MS = 260
MAX_CONCURRENT = 8
TIMEOUT_S = (5, 15)
LEASE_MS = 60_000
MAX_WAIT_S = 30
MAX_ATTEMPTS = 3


class IgdbError(Exception):
    """IGDB est injoignable, refuse la requête ou n'est pas configuré."""


def _now_ms():
    return time.time_ns() // 1_000_000


def _state():
    return IgdbState.objects.get_or_create(pk=1)[0]


def _wait_turn():
    """Réserve le prochain créneau (écriture conditionnelle), puis attend son heure."""
    while True:
        previous = _state().next_request_ms
        now = _now_ms()
        turn = max(now, previous)
        if turn - now > MAX_WAIT_S * 1000:
            raise IgdbError("Trop de requêtes IGDB en attente.")
        reserved = IgdbState.objects.filter(pk=1, next_request_ms=previous).update(
            next_request_ms=turn + INTERVAL_MS
        )
        if reserved:
            time.sleep((turn - now) / 1000)
            return
        time.sleep(0.005)


@contextmanager
def _slot():
    """Occupe l'une des places simultanées."""
    deadline = time.monotonic() + MAX_WAIT_S
    while True:
        now = _now_ms()
        lease = now + LEASE_MS
        for pk in range(1, MAX_CONCURRENT + 1):
            if IgdbSlot.objects.filter(pk=pk, leased_until_ms__lt=now).update(leased_until_ms=lease):
                break
        else:
            if time.monotonic() > deadline:
                raise IgdbError("Aucune place IGDB disponible.")
            time.sleep(0.05)
            continue
        break
    try:
        yield
    finally:
        IgdbSlot.objects.filter(pk=pk, leased_until_ms=lease).update(leased_until_ms=0)


def _token(rejected=None):
    """Jeton en base, renouvelé une heure avant expiration ou si IGDB vient de le rejeter."""
    state = _state()
    if (
        state.access_token
        and state.access_token != rejected
        and state.token_expires_at > timezone.now() + timedelta(hours=1)
    ):
        return state.access_token
    if not settings.TWITCH_CLIENT_ID or not settings.TWITCH_CLIENT_SECRET:
        raise IgdbError("TWITCH_CLIENT_ID et TWITCH_CLIENT_SECRET manquent dans .env.")
    try:
        # Dans le corps, pas dans l'URL : le secret n'apparaît pas dans les journaux.
        response = requests.post(
            TOKEN_URL,
            data={
                "client_id": settings.TWITCH_CLIENT_ID,
                "client_secret": settings.TWITCH_CLIENT_SECRET,
                "grant_type": "client_credentials",
            },
            timeout=TIMEOUT_S,
        )
        response.raise_for_status()
        data = response.json()
        token, expires_in = data["access_token"], data["expires_in"]
    except (requests.RequestException, KeyError, ValueError) as error:
        raise IgdbError("Twitch a refusé de fournir un jeton.") from error
    IgdbState.objects.filter(pk=1).update(
        access_token=token, token_expires_at=timezone.now() + timedelta(seconds=expires_in)
    )
    return token


def query(endpoint, body):
    """Envoie une requête Apicalypse et renvoie le JSON décodé."""
    token = _token()
    problem = None
    for attempt in range(MAX_ATTEMPTS):
        if attempt:
            time.sleep(attempt)
        with _slot():
            _wait_turn()
            try:
                response = requests.post(
                    API_URL + endpoint,
                    data=body.encode(),
                    headers={
                        "Client-ID": settings.TWITCH_CLIENT_ID,
                        "Authorization": f"Bearer {token}",
                        "Accept": "application/json",
                    },
                    timeout=TIMEOUT_S,
                )
            except requests.RequestException as error:
                problem = type(error).__name__
                continue
        if response.status_code == 200:
            try:
                return response.json()
            except ValueError as error:
                raise IgdbError("Réponse IGDB illisible.") from error
        problem = f"HTTP {response.status_code}"
        if response.status_code == 401:
            token = _token(rejected=token)
        elif response.status_code != 429 and response.status_code < 500:
            raise IgdbError(f"Requête IGDB refusée ({problem}) : {response.text[:300]}")
    raise IgdbError(f"IGDB indisponible ({problem}).")


def multiquery(queries):
    """`queries` : {nom: (endpoint, corps)}, 10 au plus. Renvoie {nom: résultats}."""
    if len(queries) > 10:
        raise ValueError("Une multiquery IGDB accepte 10 requêtes au plus.")
    body = "\n".join(f'query {endpoint} "{name}" {{ {text} }};' for name, (endpoint, text) in queries.items())
    answers = {block["name"]: block.get("result", []) for block in query("multiquery", body)}
    return {name: answers.get(name, []) for name in queries}
