#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf 'Usage: %s local <kind-context> [image-tag] | yandex|yandex-demo <context> <registry-prefix> <git-tag> [--existing-infra]\n' "$0" >&2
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
  yandex|yandex-demo)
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
network_errors='Unable to connect to the server|i/o timeout|TLS handshake timeout|Client.Timeout exceeded|unexpected EOF|connection reset by peer|context deadline exceeded|ServiceUnavailable|Too Many Requests|net/http: request canceled'

kubectl_retry() {
  if [[ -z "$existing_infra" ]]; then
    "${kubectl_cmd[@]}" "$@"
    return
  fi

  local attempt status stderr_file="$tmp_dir/kubectl.stderr"
  local -a options=(--request-timeout=12s)
  # Watches have their own timeout and can stay open throughout the rollout.
  case "$1" in
    wait|rollout) options=() ;;
  esac
  for attempt in {1..8}; do
    if "${kubectl_cmd[@]}" "${options[@]}" "$@" 2> "$stderr_file"; then
      cat "$stderr_file" >&2
      return 0
    else
      status=$?
    fi
    cat "$stderr_file" >&2
    if (( attempt == 8 )) || ! grep -Eq "$network_errors" "$stderr_file"; then
      return "$status"
    fi
    printf 'Temporary Kubernetes API failure during %s. Retrying (%s/7).\n' "$1" "$attempt" >&2
    sleep "$attempt"
  done
}

phases=(apps jobs)
if [[ -n "$existing_infra" ]]; then
  phases+=(verify)
  if [[ "$profile" == yandex-demo ]]; then
    cp -R "$tmp_dir/yandex/verify" "$tmp_dir/yandex-demo/"
    # Services are provisioned once. CI can patch only the five existing Deployments.
    cat >> "$tmp_dir/yandex-demo/apps/kustomization.yaml" <<'EOF'
  - target:
      kind: Service
    patch: |-
      $patch: delete
      apiVersion: v1
      kind: Service
      metadata:
        name: unused
EOF
  fi
fi
for phase in "${phases[@]}"; do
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

  if [[ "$profile" != yandex ]]; then
    "${kubectl_cmd[@]}" get secret sangel-rabbitmq-local -o name
    "${kubectl_cmd[@]}" apply -k "$tmp_dir/$profile/data"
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
jobs=("job/prepare-user-db$job_suffix" "job/prepare-company-db$job_suffix" "job/prepare-order-db$job_suffix")
create_jobs() {
  local directory=$1
  shift
  if ! kubectl_retry create -k "$directory" 2> "$tmp_dir/create.stderr"; then
    cat "$tmp_dir/create.stderr" >&2
    if ! grep -Eq "AlreadyExists|$network_errors" "$tmp_dir/create.stderr"; then
      exit 1
    fi
    kubectl_retry get "$@" -o name
  else
    cat "$tmp_dir/create.stderr" >&2
  fi
}

create_jobs "$tmp_dir/$profile/jobs" "${jobs[@]}"
if ! kubectl_retry wait --for=condition=complete "${jobs[@]}" --timeout=320s; then
  for job in "${jobs[@]}"; do
    kubectl_retry logs "$job" --all-containers=true --tail=80 || true
  done
  exit 1
fi

kubectl_retry apply -k "$tmp_dir/$profile/apps"
kubectl_retry rollout status "${apps[@]/#/deployment/}" --timeout=240s
kubectl_retry get pods,svc

if [[ -n "$existing_infra" ]]; then
  kubectl_retry get deployment "${apps[@]}" -o json |
    jq -er --arg registry "$image_prefix" --arg tag "$image_tag" --arg profile "$profile" '
      if (.items | length) != 5 then error("Expected five Deployments") else .items[] end
      | if $profile == "yandex-demo" and
          (.spec.replicas != 3 or .status.updatedReplicas != 3 or .status.availableReplicas != 3)
        then error("Expected three available replicas for " + .metadata.name) else . end
      | .metadata.name as $service
      | (.spec.template.spec.containers[] | select(.name == "app") | .image) as $image
      | if $image == "\($registry)/sangel-\($service):\($tag)" then
          "\($service) \(.status.availableReplicas)/\(.spec.replicas) \($image)"
        else
          error("Unexpected image for \($service): \($image)")
        end
    '

  verify_dir="$tmp_dir/$profile/verify"
  printf '\nnameSuffix: "%s"\n' "$job_suffix" >> "$verify_dir/kustomization.yaml"
  verify_job="job/verify-sangel-api$job_suffix"
  create_jobs "$verify_dir" "$verify_job"
  if ! kubectl_retry wait --for=condition=complete "$verify_job" --timeout=150s; then
    kubectl_retry logs "$verify_job" --tail=50 || true
    exit 1
  fi
  kubectl_retry logs "$verify_job"
fi
