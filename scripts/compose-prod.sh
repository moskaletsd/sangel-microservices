#!/usr/bin/env bash
set -euo pipefail

repo_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)

exec docker compose \
  --project-name sangel-prod \
  --env-file /etc/sangel/production.env \
  -f "$repo_dir/docker-compose.yml" \
  -f "$repo_dir/docker-compose.prod.yml" \
  "$@"
