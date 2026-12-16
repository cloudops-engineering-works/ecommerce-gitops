#!/usr/bin/env bash
set -Eeuo pipefail

umask 077

SECRET_DIR="$HOME/.ecommerce-secrets"

if [[ "${1:-}" != "--deploy" ]]; then
  echo "Usage: $0 --deploy"
  exit 1
fi

source "$SECRET_DIR/runtime.env"

: "${KUBECONFIG:?KUBECONFIG is required}"
: "${EXPECTED_AWS_ACCOUNT_ID:?Account ID is required}"
: "${EXPECTED_KUBE_CONTEXT:?Context is required}"
: "${INFRA_DIR:?Infrastructure directory is required}"
: "${POSTGRES_CA_FILE:?PostgreSQL CA is required}"

[[ "$AWS_PROFILE" == "ecommerce-lab" ]]
[[ "$AWS_REGION" == "eu-north-1" ]]

export AWS_PROFILE AWS_REGION

unset AWS_ACCESS_KEY_ID
unset AWS_SECRET_ACCESS_KEY
unset AWS_SESSION_TOKEN

ACCOUNT="$(aws sts get-caller-identity \
  --query Account --output text)"

[[ "$ACCOUNT" == "$EXPECTED_AWS_ACCOUNT_ID" ]]

[[ "$(kubectl config current-context)" \
  == "$EXPECTED_KUBE_CONTEXT" ]]

test -s "$POSTGRES_CA_FILE"

openssl x509 \
  -in "$POSTGRES_CA_FILE" \
  -noout -checkend 86400

kubectl get --raw='/readyz' >/dev/null

TF_ROOT="$INFRA_DIR/terraform/environments/lab"

OUTPUTS="$(terraform -chdir="$TF_ROOT" output -json)"

DB_HOST="$(jq -er \
  '.postgresql_endpoint.value' <<< "$OUTPUTS")"

[[ "$DB_HOST" != *:* ]]
[[ "$DB_HOST" != */* ]]

TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT

# Generate private GHCR authentication locally.
# Credentials are never committed or passed as CLI arguments.

python3 - "$TEMP_DIR/ghcr-config.json" <<'GHCR_PY'
import base64
import getpass
import json
import os
import sys

with open("/dev/tty", "r+") as tty:
    tty.write("GitHub username: ")
    tty.flush()
    username = tty.readline().strip()

token = getpass.getpass("GHCR read:packages PAT: ")

if not username or not token:
    raise SystemExit("GHCR credentials are required")

auth = base64.b64encode(
    f"{username}:{token}".encode()
).decode()

config = {
    "auths": {
        "ghcr.io": {
            "auth": auth
        }
    }
}

fd = os.open(
    sys.argv[1],
    os.O_WRONLY | os.O_CREAT | os.O_EXCL,
    0o600
)

with os.fdopen(fd, "w") as file:
    json.dump(config, file)

print("[PASS] Temporary GHCR configuration prepared")
GHCR_PY


read_secret() {
  local path="$SECRET_DIR/$1"
  test -s "$path"
  cat "$path"
}

for environment in staging production; do

  echo "[CONFIGURE] $environment"

  kubectl get namespace "$environment" >/dev/null

  kubectl -n "$environment" create secret generic \
    ghcr-pull-secret \
    --type=kubernetes.io/dockerconfigjson \
    --from-file=".dockerconfigjson=$TEMP_DIR/ghcr-config.json" \
    --dry-run=client -o yaml |
    kubectl apply --server-side -f -

  echo "[PASS] $environment GHCR pull secret provisioned"


  BUCKET="$(jq -er --arg env "$environment" \
    '.application_asset_buckets.value[$env]' \
    <<< "$OUTPUTS")"

  ROLE_ARN="$(jq -er --arg env "$environment" \
    '.application_asset_role_arns.value[$env]' \
    <<< "$OUTPUTS")"

  PREFIX="${environment^^}"

  URL_VARIABLE="${PREFIX}_STOREFRONT_URL"
  ASSET_VARIABLE="${PREFIX}_ASSET_URL_PREFIX"

  STOREFRONT_URL="${!URL_VARIABLE}"
  ASSET_URL_PREFIX="${!ASSET_VARIABLE}"

  test -n "$STOREFRONT_URL"
  test -n "$ASSET_URL_PREFIX"

  SESSION="$(aws sts assume-role \
    --role-arn "$ROLE_ARN" \
    --role-session-name "ecommerce-$environment" \
    --duration-seconds 3600 \
    --output json)"

  {
    printf 'DB_HOST=%s\n' "$DB_HOST"
    printf 'DB_PASSWORD=%s\n' \
      "$(read_secret "postgres-$environment")"

    printf 'S3_BUCKET=%s\n' "$BUCKET"

    printf 'COOKIE_SECRET=%s\n' \
      "$(read_secret "$environment-cookie-secret")"

    printf 'SUPERADMIN_USERNAME=%s-admin\n' "$environment"

    printf 'SUPERADMIN_PASSWORD=%s\n' \
      "$(read_secret "$environment-superadmin-password")"

    printf 'STOREFRONT_URL=%s\n' "$STOREFRONT_URL"
    printf 'CORS_ORIGINS=%s\n' "$STOREFRONT_URL"
    printf 'ASSET_URL_PREFIX=%s\n' "$ASSET_URL_PREFIX"
    printf 'EMAIL_FROM_ADDRESS=%s\n' "$EMAIL_FROM_ADDRESS"

    printf 'AWS_ACCESS_KEY_ID=%s\n' \
      "$(jq -er '.Credentials.AccessKeyId' <<< "$SESSION")"

    printf 'AWS_SECRET_ACCESS_KEY=%s\n' \
      "$(jq -er '.Credentials.SecretAccessKey' <<< "$SESSION")"

    printf 'AWS_SESSION_TOKEN=%s\n' \
      "$(jq -er '.Credentials.SessionToken' <<< "$SESSION")"

  } > "$TEMP_DIR/backend.env"

  printf 'REVALIDATION_SECRET=%s\n' \
    "$(read_secret "$environment-revalidation-secret")" \
    > "$TEMP_DIR/frontend.env"

  kubectl -n "$environment" create secret generic \
    ecommerce-backend-secret \
    --from-env-file="$TEMP_DIR/backend.env" \
    --dry-run=client -o yaml |
    kubectl apply --server-side -f -

  kubectl -n "$environment" create secret generic \
    ecommerce-frontend-secret \
    --from-env-file="$TEMP_DIR/frontend.env" \
    --dry-run=client -o yaml |
    kubectl apply --server-side -f -

  kubectl -n "$environment" create secret generic \
    ecommerce-postgres-ca \
    --from-file="ca.crt=$POSTGRES_CA_FILE" \
    --dry-run=client -o yaml |
    kubectl apply --server-side -f -

  jq -r '.Credentials.Expiration' <<< "$SESSION" \
    > "$SECRET_DIR/$environment-aws-expiration"

  unset SESSION

  rm -f "$TEMP_DIR/backend.env" "$TEMP_DIR/frontend.env"

  echo "[PASS] $environment secrets provisioned"

done

{
  printf 'admin-user=admin\n'
  printf 'admin-password=%s\n' \
    "$(read_secret grafana-admin-password)"
} > "$TEMP_DIR/grafana.env"

kubectl -n monitoring create secret generic \
  grafana-admin-secret \
  --from-env-file="$TEMP_DIR/grafana.env" \
  --dry-run=client -o yaml |
  kubectl apply --server-side -f -

echo "[PASS] Runtime secrets provisioned"
