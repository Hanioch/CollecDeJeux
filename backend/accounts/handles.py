"""Pseudos : format, mots réservés et filtre des propos injurieux.

Le filtre sert aussi aux contenus publics (titres de tier lists, textes d'avis).
"""

import re
import unicodedata

from datetime import timedelta

CHANGE_INTERVAL = timedelta(days=30)
MIN_LENGTH = 3
MAX_LENGTH = 20
PATTERN = re.compile(r"^[a-z0-9](?:[a-z0-9_]|\.(?!\.))*[a-z0-9_]$")

RESERVED = {
    "admin", "administrateur", "administrator", "api", "apple", "aide", "collessio", "contact", "help",
    "me", "moderateur", "moderation", "moderator", "null", "officiel", "official", "root", "staff",
    "support", "system", "systeme", "undefined", "www",
}

# Injures et termes haineux. Les mots courts ne comptent que seuls (« pute » oui, « dispute » non) ;
# les longs comptent aussi à l'intérieur d'un mot (« connard92 »).
OFFENSIVE = {
    "batard", "bougnoul", "bougnoule", "chienne", "connard", "connasse", "encule", "enculer", "enculee",
    "fdp", "nazi", "negre", "negro", "niquer", "nique", "ntm", "pd", "pede", "pedophile", "pute",
    "salope", "tapette", "youpin", "bite", "couille", "chatte", "viol", "violeur", "hitler", "suicide",
    "bitch", "cunt", "dick", "fag", "faggot", "fuck", "fucker", "nigga", "nigger", "porn", "porno",
    "rape", "rapist", "retard", "slut", "whore", "pussy", "cock", "kys",
}
_LONG = {word for word in OFFENSIVE if len(word) >= 5}
_LEET = str.maketrans("013457@$", "oieastas")


def normalize(value):
    """« @Mon.Pseudo » → « mon.pseudo »."""
    return value.strip().lstrip("@").lower()


def _plain(text):
    text = unicodedata.normalize("NFKD", text.lower())
    return "".join(c for c in text if not unicodedata.combining(c))


def is_offensive(text):
    plain = _plain(text)
    words = set(re.findall(r"[a-z]+", plain)) | set(re.findall(r"[a-z]+", plain.translate(_LEET)))
    if words & OFFENSIVE:
        return True
    squashed = re.sub(r"[^a-z]", "", plain.translate(_LEET))
    return any(word in squashed for word in _LONG)


def problem(handle):
    """Raison du refus d'un pseudo déjà normalisé, ou None."""
    if not MIN_LENGTH <= len(handle) <= MAX_LENGTH:
        return f"Entre {MIN_LENGTH} et {MAX_LENGTH} caractères."
    if not PATTERN.match(handle):
        return "Lettres sans accent, chiffres, « _ » et « . » seulement, sans commencer ni finir par un point."
    if handle.replace(".", "").replace("_", "") in RESERVED or handle in RESERVED:
        return "Ce pseudo est réservé."
    if is_offensive(handle):
        return "Ce pseudo n'est pas accepté."
    return None
