#!/usr/bin/env bash
set -Eeuo pipefail

umask 077

SECRET_DIR="$HOME/.ecommerce-secrets"

mkdir -p "$SECRET_DIR"
chmod 700 "$SECRET_DIR"

generate_secret() {
  local name="$1"
  local path="$SECRET_DIR/$name"

  if [[ ! -e "$path" ]]; then
    openssl rand -hex 32 > "$path"
    echo "[CREATED] $name"
  else
    echo "[EXISTS] $name"
  fi

  test -s "$path"
  chmod 600 "$path"
}

for environment in staging production; do
  generate_secret "$environment-cookie-secret"
  generate_secret "$environment-superadmin-password"
  generate_secret "$environment-revalidation-secret"
done

generate_secret grafana-admin-password

echo "[PASS] Application credentials prepared"
