#!/bin/bash
# Envoie le serveur chez l'hébergeur et le redémarre. Réglages dans .deploy (voir MISE-EN-LIGNE.md).
set -euo pipefail
cd "$(dirname "$0")"
[[ -f .deploy ]] || { echo "Fichier .deploy absent : voir MISE-EN-LIGNE.md"; exit 1; }
source .deploy
: "${DEPLOY_HOST:?}" "${DEPLOY_PATH:?}" "${DEPLOY_VENV:?}"

echo "Tests…"
(cd backend && .venv/bin/python -m pytest -q)

echo "Site web…"
(cd web && npm ci --silent && npm run build --silent)

echo "Envoi…"
# Ce qui ne vit que sur le serveur n'est jamais écrasé ni effacé.
rsync -az --delete \
  --exclude .env --exclude '*.p8' --exclude .venv --exclude __pycache__ --exclude '*.pyc' \
  --exclude .pytest_cache --exclude staticfiles --exclude sauvegardes --exclude tmp \
  --exclude '*.log' --exclude .htaccess --exclude public \
  backend/ "$DEPLOY_HOST:$DEPLOY_PATH/"

echo "Mise à jour sur le serveur…"
ssh "$DEPLOY_HOST" bash -s -- "$DEPLOY_PATH" "$DEPLOY_VENV" <<'REMOTE'
set -euo pipefail
cd "$1"
source "$2/bin/activate"
pip install -q -r requirements.txt
python manage.py migrate --noinput
python manage.py createcachetable
python manage.py collectstatic --noinput -v0
python manage.py check --deploy --fail-level WARNING
mkdir -p tmp && touch tmp/restart.txt
REMOTE

echo "En ligne."
