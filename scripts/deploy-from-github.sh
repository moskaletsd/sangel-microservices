#!/usr/bin/env bash
set -euo pipefail

if (( EUID != 0 )) || [[ "${SSH_ORIGINAL_COMMAND:-}" != deploy-sangel ]]; then
  echo 'Only the deploy-sangel SSH command is allowed.' >&2
  exit 1
fi

repo_dir=${1:?Pass the path to the Sangel checkout on the VPS}
cd -- "$repo_dir"

exec 8>/run/lock/sangel-github-deploy.lock
if ! flock --nonblock 8; then
  echo 'A GitHub deployment is already running on the VPS.' >&2
  exit 1
fi

if [[ "$(git branch --show-current)" != main ]]; then
  echo 'The server checkout must be on main.' >&2
  exit 1
fi

if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
  echo 'The server checkout has local changes. Commit or stash them before deploying.' >&2
  exit 1
fi

git fetch origin refs/heads/main
git merge --ff-only FETCH_HEAD

if [[ "$(git rev-parse HEAD)" != "$(git rev-parse FETCH_HEAD)" ]]; then
  echo 'The server checkout is ahead of origin/main.' >&2
  exit 1
fi

revision=$(git rev-parse --short HEAD)
printf 'Deploying commit %s\n' "$revision"
COMPOSE_PARALLEL_LIMIT=1 ./scripts/deploy.sh
printf 'Deployed commit %s\n' "$revision"
