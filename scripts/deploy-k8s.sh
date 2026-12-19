#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf 'Usage: %s local <kind-context> [image-tag] | yandex <context> <registry-prefix> <git-tag> [--existing-infra]\n' "$0" >&2
  exit 2
}

profile=${1:-}
context=${2:-}
image_prefix=${3:-}
image_tag=${4:-}
existing_infra=${5:-}
[[ -n "$context" ]] || usage

case "$profile" in
  local)
    image_tag=${3:-local}
    image_prefix=
    [[ $# -le 3 && "$context" == kind-* && "$image_tag" =~ ^[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,127}$ ]] || usage
    ;;
  yandex)
    [[ $# -eq 4 || ( $# -eq 5 && "$existing_infra" == --existing-infra ) ]] || usage
    [[ "$context" != kind-* && "$image_prefix" =~ ^cr\.yandex/[a-z0-9]+(/[a-z0-9._-]+)*$ && "$image_tag" =~ ^[a-f0-9]{7,40}$ ]] || usage
    ;;
  *) usage ;;
esac

repo_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
tmp_dir=$(mktemp -d)
trap 'rm -rf -- "$tmp_dir"' EXIT
cp -R "$repo_dir/deploy/k8s/." "$tmp_dir/"
kubectl_cmd=(kubectl --context "$context" --namespace sangel)
apps=(api-gateway user-service company-service order-service analytics-service)

for phase in apps jobs; do
  config="$tmp_dir/$profile/$phase/kustomization.yaml"
  printf '\nimages:\n' >> "$config"
  for service in "${apps[@]}"; do
    printf '  - name: sangel-%s\n    newName: %ssangel-%s\n    newTag: "%s"\n' \
      "$service" "${image_prefix:+$image_prefix/}" "$service" "$image_tag" >> "$config"
  done
done

if [[ -z "$existing_infra" ]]; then
  "${kubectl_cmd[@]}" apply -f "$tmp_dir/namespace.yaml"
  "${kubectl_cmd[@]}" get secret user-db company-db order-db sangel-jwt sangel-amqp -o name

  if [[ "$profile" == local ]]; then
    "${kubectl_cmd[@]}" get secret sangel-rabbitmq-local -o name
    "${kubectl_cmd[@]}" apply -k "$tmp_dir/local/data"
    for store in user-db company-db order-db rabbitmq; do
      "${kubectl_cmd[@]}" rollout status "statefulset/$store" --timeout=240s
    done
  else
    "${kubectl_cmd[@]}" get configmap sangel-ca -o name
    "${kubectl_cmd[@]}" get secret rabbitmq-server-tls -o name
    "${kubectl_cmd[@]}" apply -k "$tmp_dir/yandex/broker"
    "${kubectl_cmd[@]}" wait --for=condition=AllReplicasReady rabbitmqcluster/rabbitmq --timeout=360s
  fi
fi

job_suffix="-$(date +%s)-$$"
printf '\nnameSuffix: "%s"\n' "$job_suffix" >> "$tmp_dir/$profile/jobs/kustomization.yaml"
"${kubectl_cmd[@]}" create -k "$tmp_dir/$profile/jobs"
for database in user company order; do
  job="job/prepare-$database-db$job_suffix"
  if ! "${kubectl_cmd[@]}" wait --for=condition=complete "$job" --timeout=320s; then
    "${kubectl_cmd[@]}" logs "$job" --all-containers=true --tail=80 || true
    exit 1
  fi
done

"${kubectl_cmd[@]}" apply -k "$tmp_dir/$profile/apps"
for service in "${apps[@]}"; do
  "${kubectl_cmd[@]}" rollout status "deployment/$service" --timeout=240s
done
"${kubectl_cmd[@]}" get pods,svc
