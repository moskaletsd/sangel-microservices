#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export COMPOSE_PROJECT_NAME=sangel-k6-lab
export COMPOSE_FILE=docker-compose.yml:load-tests/compose.yaml
case "${1:-}" in
  up) docker compose up --build --wait -d ;;
  smoke)
    # Seed only the dedicated local project. Never print the temporary credentials.
    docker compose ps --status running --services | grep -qx api-gateway
    test "$(docker compose port api-gateway 3000)" = 127.0.0.1:13010
    seed=$(SANGEL_SEED_PORT=13010 node scripts/seed.mjs)
    USER_EMAIL=$(printf '%s\n' "$seed" | grep '^customer-a\.')
    ADMIN_EMAIL=$(printf '%s\n' "$seed" | grep '^admin\.')
    TEST_PASSWORD=$(printf '%s\n' "$seed" | sed -n 's/^Пароль для всех аккаунтов набора: //p')
    export USER_EMAIL ADMIN_EMAIL TEST_PASSWORD
    docker compose run --rm --no-deps -T k6 run --quiet --no-color /tests/api.js ;;
  down) docker compose down --volumes ;;
  *) echo "Usage: bash load-tests/stack.sh up|smoke|down" >&2; exit 2 ;;
esac
