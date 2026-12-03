# Backend

Django 5.2, PostgreSQL 14 ou plus récent, Python 3.10 ou plus récent.

## Installation

1. `python3 -m venv .venv && .venv/bin/pip install -r requirements-dev.txt`
2. `cp .env.example .env`, puis remplir `DJANGO_SECRET_KEY`, `DB_PASSWORD` et les identifiants Twitch.
3. `createuser --createdb --pwprompt collec`, avec le mot de passe de `DB_PASSWORD`, puis `createdb -O collec collec`
   (`--createdb` ne sert qu'aux tests : à retirer en production)
4. `.venv/bin/python manage.py migrate`, puis `.venv/bin/python manage.py createcachetable`
5. `.venv/bin/python manage.py sync_references` (genres, thèmes, plateformes)

## Commandes

- `.venv/bin/python manage.py show_game 1942` : affiche une fiche, depuis le cache ou IGDB.
- `.venv/bin/python manage.py daily_tasks` : à lancer une fois par jour. Met à jour les références et les
  sorties à venir des studios et consoles suivis, et supprime les jetons expirés. Exemple de cron :
  `15 5 * * * cd /chemin/backend && .venv/bin/python manage.py daily_tasks`
- `.venv/bin/pytest` : tests, dans une base `test_collec` temporaire.

## API (`/api/v1/`)

En-tête `Authorization: Bearer <access>`, sauf pour les routes `auth/`.

| Route | Rôle |
|---|---|
| `POST auth/register`, `auth/login` | e-mail et mot de passe → jetons |
| `POST auth/apple` | `identity_token`, `nonce` (brut) → jetons |
| `POST auth/refresh`, `auth/logout` | `refresh` |
| `POST auth/password-reset`, `auth/password-reset/confirm` | code à 8 chiffres par e-mail |
| `GET PATCH DELETE me` | profil, genres favoris, suppression du compte |
| `GET genres`, `genres/{id}/games`, `platforms` | références |
| `GET search/games?q=`, `search/companies?q=` | recherche |
| `GET games/{id}`, `companies/{id}`, `franchises/{id}` | fiches |
| `GET news?period=recent\|upcoming&platform=` | nouveautés des genres favoris |
| `GET POST collection`, `DELETE collection/{uuid}` | exemplaires |
| `GET POST wishlist`, `DELETE wishlist/{uuid}` | envies |
| `GET follows`, `PUT DELETE follows/companies/{id}`, `follows/platforms/{id}` | suivis |
| `GET planning`, `stats` | sorties à venir, statistiques |

- Listes paginées : `page` en entrée, `next_page` en sortie (nul à la fin).
- `POST collection` et `wishlist` prennent `{"items": [...]}`, avec des UUID créés par le client.
  Le lot est rejouable ; `modified_at` le plus récent l'emporte. Une ligne refusée (supprimée
  depuis, ou envie en double) est absente de la réponse : le client la retire.
- Filtres, tris et marquage « déjà possédé » se font dans l'app, qui a toute la collection hors ligne.
- IGDB indisponible : 503, code `catalog_unavailable`.

## À savoir

- Le limiteur IGDB (4 requêtes/s, 8 simultanées) passe par la base et vaut pour tous les processus.
  Ne pas appeler IGDB dans une transaction, ne pas activer `ATOMIC_REQUESTS`.
- Une fiche est gardée 7 jours. Si IGDB est en panne, la version périmée est servie.
- Les traductions des genres et thèmes sont dans `catalog/translations.py`.
- Le planning est rempli dès qu'on suit un studio ou une console, puis chaque jour par `daily_tasks`.
- Seuils d'intérêt (joueurs en attente sur IGDB), réglés sur les données de fin 2026 :
  nouveautés 5 (ou 5 notes) dans `catalog/lists.py` ; planning PC, mobile et web 5, jeux sans date 2 dans `catalog/upcoming.py`.
