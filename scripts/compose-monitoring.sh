#!/usr/bin/env bash
set -euo pipefail

repo_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
env_file=/etc/sangel/monitoring.env

if [[ "${1:-}" == up && ! -e "$env_file" ]]; then
  if docker volume inspect sangel-monitoring_grafana_data >/dev/null 2>&1; then
    echo "Restore $env_file before starting Grafana with its existing data volume." >&2
    exit 1
  fi

  install -d -m 0700 /etc/sangel
  password=$(openssl rand -hex 24)
  (
    umask 077
    set -o noclobber
    printf 'SANGEL_GRAFANA_PASSWORD=%s\n' "$password" > "$env_file"
  )
fi

exec docker compose --env-file "$env_file" -f "$repo_dir/docker-compose.monitoring.yml" "$@"
