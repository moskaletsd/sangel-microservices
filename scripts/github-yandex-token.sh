#!/usr/bin/env bash
set -euo pipefail

: "${YC_CI_SERVICE_ACCOUNT_ID:?Set the YC_CI_SERVICE_ACCOUNT_ID GitHub Actions variable}"
: "${YC_OIDC_AUDIENCE:?Set the Yandex Cloud workload federation audience}"
: "${ACTIONS_ID_TOKEN_REQUEST_URL:?Enable id-token: write for this job}"
: "${ACTIONS_ID_TOKEN_REQUEST_TOKEN:?GitHub did not provide an OIDC request token}"
: "${GITHUB_ENV:?Run this script in GitHub Actions}"

oidc_token=$(curl --fail-with-body --silent --show-error --max-time 30 --get \
  --header "Authorization: Bearer $ACTIONS_ID_TOKEN_REQUEST_TOKEN" \
  --data-urlencode "audience=$YC_OIDC_AUDIENCE" \
  "$ACTIONS_ID_TOKEN_REQUEST_URL" | jq -er '.value | strings | select(length > 0)')
printf '::add-mask::%s\n' "$oidc_token"
printf '%s' "$oidc_token" | jq -Rer '
  split(".")[1]
  | gsub("-"; "+") | gsub("_"; "/")
  | . + (["", "===", "==", "="][length % 4])
  | @base64d | fromjson | .sub
  | select(test("^repo:[A-Za-z0-9._@/-]+:ref:refs/heads/cloud-deploy$"))
  | "GitHub OIDC subject: \(.)"
'

iam_token=$(curl --silent --show-error --max-time 30 \
  --data-urlencode 'grant_type=urn:ietf:params:oauth:grant-type:token-exchange' \
  --data-urlencode 'requested_token_type=urn:ietf:params:oauth:token-type:access_token' \
  --data-urlencode 'subject_token_type=urn:ietf:params:oauth:token-type:id_token' \
  --data-urlencode "audience=$YC_CI_SERVICE_ACCOUNT_ID" \
  --data-urlencode "subject_token=$oidc_token" \
  https://auth.yandex.cloud/oauth/token | jq -er '
    (.access_token | strings | select(length > 0))
    // error("Yandex IAM token exchange failed: " + ((.error_description // .error // "unexpected response") | tostring))
  ')
printf '::add-mask::%s\n' "$iam_token"
printf 'YC_IAM_TOKEN=%s\n' "$iam_token" >> "$GITHUB_ENV"
