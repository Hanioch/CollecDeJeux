# Mise en ligne chez PlanetHoster

Adresse prévue : **https://collessio.boubker.be** (site et API). Les noms des menus du panneau
peuvent varier un peu : cherche le plus proche.

Les mots de passe et clés vont seulement dans le panneau ou dans le fichier `.env` du serveur, jamais dans
la conversation ni dans Git.

## 1. Dans le panneau PlanetHoster

1. **Sous-domaine** `collessio.boubker.be`. Si le domaine `boubker.be` est géré ailleurs, ajoute-y l'enregistrement
   DNS que PlanetHoster indique.
2. **Certificat HTTPS** (Let's Encrypt, gratuit) pour ce sous-domaine.
3. **Base PostgreSQL** : une base et un utilisateur. Note le nom, l'utilisateur et le mot de passe.
4. **Application Python** :
   - version **3.11** (ou la plus proche au-dessus) ;
   - dossier de l'application : `collessio` ;
   - adresse : `collessio.boubker.be` ;
   - fichier de démarrage : `passenger_wsgi.py`, point d'entrée : `application`.
   Note le chemin de l'environnement Python affiché par le panneau.
5. **Accès SSH** : ajoute la clé publique de ton Mac (`~/.ssh/id_ed25519.pub`). Note l'hôte, le port et
   l'utilisateur.
6. **Adresses e-mail** : `info_pv@collessio.boubker.be` (contact) et `noreply@collessio.boubker.be` (envois de
   l'app). Active **SPF** et **DKIM** pour le domaine.
7. **Sauvegardes de PlanetHoster** : note combien de temps elles sont gardées. Au-delà de 30 jours, il faudra
   changer la phrase des pages Confidentialité et Suppression du compte.

## 2. Sur le compte Apple Developer

**Certificates, IDs & Profiles → Keys → +** : coche **Sign in with Apple**, rattache-la à
`be.boubker.collessio`, enregistre. Télécharge le fichier `.p8` (une seule fois possible) et note le **Key ID**.
Le Team ID est `5XL7F3V4J2`.

## 3. Sur ton Mac

Ajoute l'accès SSH dans `~/.ssh/config` :

```
Host collessio
    HostName HÔTE
    Port PORT
    User UTILISATEUR
```

Puis copie `.deploy.example` en `.deploy` et remplis-le.

## 4. Premier envoi

```bash
scp ~/Downloads/AuthKey_KEYID.p8 collessio:collessio/apple-key.p8
```

Sur le serveur (`ssh collessio`), dans `collessio/`, crée `.env` à partir de `.env.example` :

| Réglage | Valeur |
|---|---|
| `DJANGO_SECRET_KEY` | nouvelle, jamais celle du Mac |
| `DJANGO_DEBUG` | `0` |
| `DJANGO_ALLOWED_HOSTS` | `collessio.boubker.be` |
| `DJANGO_HTTPS` | `1` |
| `DB_*` | ceux de l'étape 1.3 |
| `TWITCH_*` | les mêmes que sur le Mac |
| `APPLE_BUNDLE_ID` | `be.boubker.collessio` |
| `APPLE_TEAM_ID`, `APPLE_KEY_ID` | `5XL7F3V4J2`, Key ID de l'étape 2 |
| `APPLE_PRIVATE_KEY_PATH` | chemin complet de `apple-key.p8` |
| `EMAIL_*`, `DEFAULT_FROM_EMAIL` | boîte `noreply@collessio.boubker.be` |
| `CONTACT_EMAIL`, `PUBLISHER_NAME` | comme sur le Mac |
| `BACKUP_DIR` | `/home/UTILISATEUR/sauvegardes-collessio`, hors du site |

Nouvelle clé secrète, sans l'afficher :

```bash
python -c "import secrets; print('DJANGO_SECRET_KEY=' + secrets.token_urlsafe(50))" >> .env
```

Puis, depuis le Mac :

```bash
./deploy.sh
```

Si une page affiche une boucle de redirection, ajoute `DJANGO_PROXY_SSL_HEADER=1` dans le `.env` du serveur et
relance `./deploy.sh`.

## 5. Tâches planifiées (cron du panneau)

Remplace `VENV` et `APP` par les chemins de `.deploy` :

```
30 3 * * *  cd APP && VENV/bin/python manage.py backup_database
0 4 * * *   cd APP && VENV/bin/python manage.py daily_tasks
```

Puis une première fois à la main : `python manage.py sync_references`.

## 6. Vérifications

- https://collessio.boubker.be/confidentialite s'affiche, avec le cadenas.
- L'app installée depuis Xcode en **Release** (ou TestFlight) se connecte, cherche un jeu, l'ajoute.
- « Mot de passe oublié » envoie bien un e-mail, qui n'arrive pas dans les indésirables.
- Un compte créé avec Apple puis supprimé disparaît de « Se connecter avec Apple » dans les réglages de l'iPhone.

## Mettre à jour

`./deploy.sh` : il lance les tests, envoie le code, met la base à jour et redémarre l'application.
Le `.env`, la clé Apple et les sauvegardes du serveur ne sont jamais touchés.
