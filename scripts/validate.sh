#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

source platform/versions.env

command -v helm >/dev/null
command -v python3 >/dev/null

mkdir -p .rendered/platform

echo "===== APPLICATION CHARTS ====="

for environment in staging production; do
  for component in backend frontend; do
    echo "[CHECK] $environment/$component"

    helm lint "charts/$component" \
      -f "environments/$environment/$component-values.yaml" \
      --strict

    helm template "ecommerce-$component" \
      "charts/$component" \
      --namespace "$environment" \
      --kube-version 1.36.0 \
      -f "environments/$environment/$component-values.yaml" \
      > ".rendered/$environment-$component.yaml"
  done
done

echo "===== NETWORK SECURITY ====="

helm lint charts/network-security --strict

for environment in staging production; do
  helm template ecommerce-network-security \
    charts/network-security \
    --namespace "$environment" \
    --kube-version 1.36.0 \
    > ".rendered/$environment-network-security.yaml"
done

echo "===== PLATFORM REPOSITORIES ====="

helm repo add argo \
  https://argoproj.github.io/argo-helm

helm repo add traefik \
  https://traefik.github.io/charts

helm repo add prometheus-community \
  https://prometheus-community.github.io/helm-charts

helm repo add grafana \
  https://grafana.github.io/helm-charts

helm repo update

render_chart() {
  local name="$1"
  local chart="$2"
  local version="$3"
  local namespace="$4"
  local values="$5"

  echo "[CHECK] $name/$version"

  helm template "$name" "$chart" \
    --version "$version" \
    --namespace "$namespace" \
    --kube-version 1.36.0 \
    --include-crds \
    -f "$values" \
    > ".rendered/platform/$name.yaml"

  test -s ".rendered/platform/$name.yaml"
}

render_chart argocd argo/argo-cd \
  "$ARGOCD_CHART_VERSION" argocd \
  bootstrap/argocd-values.yaml

render_chart traefik traefik/traefik \
  "$TRAEFIK_CHART_VERSION" traefik \
  platform/traefik/values.yaml

render_chart monitoring \
  prometheus-community/kube-prometheus-stack \
  "$MONITORING_CHART_VERSION" monitoring \
  platform/monitoring/values.yaml

render_chart loki grafana/loki \
  "$LOKI_CHART_VERSION" monitoring \
  platform/loki/values.yaml

render_chart alloy grafana/alloy \
  "$ALLOY_CHART_VERSION" monitoring \
  platform/alloy/values.yaml

echo "===== SHELL VALIDATION ====="

for script in scripts/*.sh; do
  bash -n "$script"
done

python3 scripts/validate-manifests.py

git diff --check

echo "[PASS] GitOps Helm validation completed"
