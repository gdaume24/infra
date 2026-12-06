#!/usr/bin/env bash
# Met la stack à jour sur le serveur : récupère les dernières images et relance ce qui a changé.
set -euo pipefail
# Verrou : si deux dépôts déploient en même temps (ex. plusieurs PR mergées d'affilée),
# le second attend que le premier ait fini au lieu de se marcher dessus (conflit de conteneurs).
exec 9>/tmp/stack-deploy.lock
flock -w 600 9 || { echo "Un autre déploiement tourne depuis plus de 10 min, abandon."; exit 1; }
cd "$(dirname "$0")/.."
[ -f .env ] || { echo "Fichier .env manquant dans $(pwd) (voir .env.example)"; exit 1; }
docker compose pull --quiet
docker compose up -d --remove-orphans --wait
# Caddy ne relit pas sa config tout seul : on la recharge (sans coupure) pour prendre en compte un nouveau site
docker compose exec -T caddy caddy reload --config /etc/caddy/Caddyfile --force
docker image prune -f >/dev/null
docker compose ps
