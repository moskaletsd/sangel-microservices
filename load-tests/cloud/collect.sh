#!/usr/bin/env bash
# Run until Ctrl-C in a separate terminal with the target kubectl context.
set -eu
dest=${1:?pass an empty results directory}
mkdir -p "$dest"
while true; do
  kubectl --request-timeout=15s get --raw '/apis/metrics.k8s.io/v1beta1/namespaces/sangel/pods?labelSelector=app%3Dcompany-service' |
    jq -c '[.items[]|[.timestamp,.metadata.name,.containers[0].usage.cpu,.containers[0].usage.memory]]' >> "$dest/metrics"
  kubectl --request-timeout=15s -n sangel get deployment company-service -o json |
    jq -c '[(now|floor),.status.readyReplicas // 0,.spec.replicas]' >> "$dest/scale"
  sleep 6
done
