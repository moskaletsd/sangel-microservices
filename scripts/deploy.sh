#!/usr/bin/env bash
set -euo pipefail

if (( EUID != 0 )); then
  echo "Run this script with sudo." >&2
  exit 1
fi

if ! command -v nginx >/dev/null || ! docker compose version >/dev/null 2>&1; then
  echo "Run scripts/setup-server.sh first." >&2
  exit 1
fi

repo_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
compose="$repo_dir/scripts/compose-prod.sh"

exec 9>/run/lock/sangel-deploy.lock
if ! flock --nonblock 9; then
  echo "A Sangel deployment is already running." >&2
  exit 1
fi

env_file=/etc/sangel/production.env
install -d -m 0700 /etc/sangel
if [[ ! -e "$env_file" ]]; then
  volumes=$(docker volume ls --quiet --filter label=com.docker.compose.project=sangel-prod)
  if [[ -n "$volumes" ]]; then
    echo "Restore $env_file from backup before deploying with existing volumes." >&2
    exit 1
  fi

  tmp_env=$(mktemp /etc/sangel/production.env.XXXXXX)
  trap 'rm -f -- "$tmp_env"' EXIT
  for key in SANGEL_USER_DB_PASSWORD SANGEL_COMPANY_DB_PASSWORD SANGEL_ORDER_DB_PASSWORD \
    SANGEL_RABBITMQ_PASSWORD SANGEL_JWT_ACCESS_SECRET SANGEL_JWT_REFRESH_SECRET; do
    value=$(openssl rand -hex 32)
    printf '%s=%s\n' "$key" "$value"
  done > "$tmp_env"
  mv -- "$tmp_env" "$env_file"
  trap - EXIT
fi

if ! "$compose" up --build --detach --wait --wait-timeout 180; then
  "$compose" ps --all
  echo "Inspect service logs with sudo ./scripts/compose-prod.sh logs --tail=100" >&2
  exit 1
fi

curl --noproxy '*' --fail --silent --show-error --max-time 10 http://127.0.0.1:3000/health
printf '\n'

nginx_template="$repo_dir/deploy/nginx/sangel.conf"
nginx_config=/etc/nginx/sites-available/sangel
nginx_enabled=/etc/nginx/sites-enabled/sangel
nginx_default=/etc/nginx/sites-enabled/default

if [[ ! -e "$nginx_config" ]]; then
  install -m 0644 "$nginx_template" "$nginx_config"
fi

enabled_site=false
if [[ ! -L "$nginx_enabled" && ! -e "$nginx_enabled" ]]; then
  ln -s "$nginx_config" "$nginx_enabled"
  enabled_site=true
fi

default_target=''
if [[ -L "$nginx_default" && "$(readlink -f "$nginx_default")" == /etc/nginx/sites-available/default ]]; then
  default_target=$(readlink "$nginx_default")
  rm -- "$nginx_default"
fi

if ! nginx -t; then
  if [[ "$enabled_site" == true ]]; then
    rm -- "$nginx_enabled"
  fi
  if [[ -n "$default_target" ]]; then
    ln -s "$default_target" "$nginx_default"
  fi
  exit 1
fi
systemctl reload nginx

if cmp -s "$nginx_template" "$nginx_config"; then
  curl --noproxy '*' --fail --silent --show-error --max-time 10 --retry 3 \
    --retry-connrefused http://127.0.0.1/api/v1/categories >/dev/null
  echo "API is responding through nginx on port 80."
fi

"$compose" ps
