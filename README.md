# Collessio

Application iPhone gratuite pour tenir sa collection de jeux vidéo : recherche, fiches, collection et
liste d'envie, studios et consoles suivis, planning des sorties, nouveautés. Elle reste utilisable hors ligne.
Le projet Xcode garde le nom d'origine, CollecDeJeux.

| Dossier | Contenu |
|---|---|
| `backend/` | API Django et PostgreSQL. Seul point de contact avec IGDB. Détails dans [backend/README.md](backend/README.md) |
| `ios/` | App SwiftUI, iOS 18 minimum, iPhone uniquement, sans dépendance externe |

Aucun service payant. Les données viennent d'IGDB.com, dont l'API est gratuite pour un **usage non commercial** :
pas de publicité ni de vente sans l'accord d'IGDB.

## Il te faut

- un Mac avec Xcode 26 ou plus récent (testé avec 27.2) et un simulateur iOS 18 ou plus récent ;
- Python 3.10 ou plus récent ;
- PostgreSQL 14 ou plus récent, démarré ;
- un compte Twitch avec la double authentification activée (exigée par Twitch pour créer une application).

## 1. Identifiants IGDB

1. Sur <https://dev.twitch.tv/console/apps>, crée une application. Le nom est libre mais doit être unique.
2. URL de redirection OAuth : `https://localhost` (obligatoire, mais jamais utilisée).
3. Type de client : **Confidentiel**.
4. Note l'identifiant client et génère un secret. Ils ne vont que dans `backend/.env`, que Git ignore.

## 2. Backend

Depuis `backend/` :

```bash
python3 -m venv .venv
```

```bash
.venv/bin/pip install -r requirements-dev.txt
```

```bash
cp .env.example .env
```

Crée l'utilisateur PostgreSQL (un mot de passe est demandé), puis la base :

```bash
createuser --createdb --pwprompt collec
```

```bash
createdb -O collec collec
```

`--createdb` ne sert qu'aux tests : à retirer en production. Génère ensuite la clé Django :

```bash
python3 -c "import secrets; print(secrets.token_urlsafe(50))"
```

Dans `.env`, remplis `DJANGO_SECRET_KEY`, `DB_PASSWORD`, `TWITCH_CLIENT_ID` et `TWITCH_CLIENT_SECRET`.
Puis prépare la base et charge les genres, thèmes et plateformes :

```bash
.venv/bin/python manage.py migrate
```

```bash
.venv/bin/python manage.py createcachetable
```

```bash
.venv/bin/python manage.py sync_references
```

Vérifie qu'IGDB répond, puis lance le serveur :

```bash
.venv/bin/python manage.py show_game 1942
```

```bash
.venv/bin/python manage.py runserver
```

Sans `EMAIL_HOST`, les e-mails (code de mot de passe oublié) s'affichent dans ce terminal.

## 3. App iOS

### Simulateur

Ouvre `ios/CollecDeJeux.xcodeproj`, choisis le schéma **CollecDeJeux** et un simulateur, puis lance (⌘R).
L'app joint `http://localhost:8000`.

### iPhone

1. Cible CollecDeJeux, onglet *Signing & Capabilities* : choisis ton équipe.
2. Projet CollecDeJeux, onglet *Build Settings* : dans `API_BASE_URL`, ligne **Debug**, mets
   `http://NOM-DU-MAC.local:8000/api/v1/`. Le nom est donné par `scutil --get LocalHostName`.
3. Dans `backend/.env`, ajoute `NOM-DU-MAC.local` à `DJANGO_ALLOWED_HOSTS`.
4. Lance le serveur pour tout le réseau local, sur un Wi-Fi de confiance uniquement :
   `.venv/bin/python manage.py runserver 0.0.0.0:8000`
5. iPhone et Mac sur le même Wi-Fi. Au premier lancement, accepte l'accès au réseau local.

### Sign in with Apple

Il faut un compte Apple Developer payant. Mets l'identifiant de l'app (`be.boubker.collessio`) dans
`APPLE_BUNDLE_ID` du `.env`, et relance le serveur. Si tu changes l'identifiant dans Xcode, change-le aussi ici.

### Synopsis en français

La traduction se fait sur l'iPhone, avec les langues d'iOS. Elle ne marche pas dans le simulateur :
le synopsis n'y apparaît pas.

## Tests

Backend, depuis `backend/` (base temporaire, aucun appel à IGDB) :

```bash
.venv/bin/python -m pytest
```

iOS : ⌘U dans Xcode avec le schéma **CollecDeJeux**, sans backend. Ou depuis `ios/`, avec un simulateur installé :

```bash
xcodebuild test -project CollecDeJeux.xcodeproj -scheme CollecDeJeux -destination 'platform=iOS Simulator,name=iPhone 17'
```

Le schéma **Demo** parcourt l'app avec un vrai backend. Il lit l'e-mail et le mot de passe d'un compte de test
dans l'environnement : voir le début de `ios/CollecDeJeuxUITests/DemoTests.swift`.

## Chaque jour

`.venv/bin/python manage.py daily_tasks` met à jour les sorties des studios et consoles suivis.
En production, à confier à cron.

## Mise en production

Pas encore faite. Il restera à :

- mettre l'adresse réelle (HTTPS) dans `API_BASE_URL`, ligne **Release** ;
- garder `DJANGO_DEBUG=0`, régler `DJANGO_ALLOWED_HOSTS` et `NUM_PROXIES`, lancer `collectstatic` ;
- configurer l'envoi des e-mails (`EMAIL_*`, `DEFAULT_FROM_EMAIL`, SPF et DKIM du domaine) ;
- renseigner `CONTACT_EMAIL` et `PUBLISHER_NAME`, affichés sur les pages Confidentialité et Assistance (`/confidentialite`, `/assistance`, `/suppression-du-compte`) ;
- planifier `daily_tasks`.

## Si ça coince

| Message | Cause |
|---|---|
| « Le catalogue ne répond pas. » | Identifiants Twitch absents ou faux dans `.env`, ou IGDB en panne. `show_game 1942` donne le détail |
| « Pas de connexion. » | Serveur arrêté, ou mauvais `API_BASE_URL` |
| `KeyError: 'DJANGO_SECRET_KEY'` | `.env` absent de `backend/` |
| `relation "django_cache" does not exist` | `createcachetable` n'a pas été lancé |
| Erreur 400 depuis l'iPhone | Nom du Mac absent de `DJANGO_ALLOWED_HOSTS` |

## Crédits

Données : [IGDB.com](https://www.igdb.com). Police : Manrope, licence OFL (`ios/CollecDeJeux/Resources/Manrope-OFL.txt`).
