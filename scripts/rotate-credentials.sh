#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ "${1:-}" != "--rotate" ]]; then
  echo "Usage: $0 --rotate"
  exit 1
fi

bash "$ROOT/scripts/provision-secrets.sh" --deploy

for environment in staging production; do
  for component in api worker; do

    deployment="ecommerce-backend-$component"

    kubectl -n "$environment" rollout restart \
      "deployment/$deployment"

    kubectl -n "$environment" rollout status \
      "deployment/$deployment" \
      --timeout=300s

  done
done

echo "[PASS] Credential rotation completed"
