#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

source platform/versions.env

if [[ "${1:-}" != "--deploy" ]]; then
  echo "Deployment blocked."
  echo "Usage: $0 --deploy"
  exit 1
fi

: "${KUBECONFIG:?Set the dedicated ecommerce kubeconfig}"
: "${EXPECTED_KUBE_CONTEXT:?Set the expected cluster context}"

CURRENT_CONTEXT="$(kubectl config current-context)"

if [[ "$CURRENT_CONTEXT" != "$EXPECTED_KUBE_CONTEXT" ]]; then
  echo "ERROR: Unexpected Kubernetes context"
  exit 1
fi

echo "Target context: $CURRENT_CONTEXT"

kubectl get --raw='/readyz'

kubectl get nodes

NODE_COUNT="$(kubectl get nodes --no-headers | wc -l)"

if [[ "$NODE_COUNT" -ne 3 ]]; then
  echo "ERROR: Expected exactly three Kubernetes nodes"
  exit 1
fi

kubectl wait \
  --for=condition=Ready \
  nodes --all \
  --timeout=120s

read -r -p "Type BOOTSTRAP to continue: " CONFIRM

if [[ "$CONFIRM" != "BOOTSTRAP" ]]; then
  echo "Bootstrap cancelled"
  exit 1
fi

for namespace in argocd traefik monitoring staging production; do
  kubectl create namespace "$namespace" \
    --dry-run=client -o yaml |
    kubectl apply -f -
done

# Enforce application namespace security.
for namespace in staging production; do
  kubectl label namespace "$namespace" \
    pod-security.kubernetes.io/enforce=restricted \
    pod-security.kubernetes.io/enforce-version=v1.36 \
    pod-security.kubernetes.io/audit=restricted \
    pod-security.kubernetes.io/warn=restricted \
    --overwrite
done

helm repo add argo \
  https://argoproj.github.io/argo-helm

helm repo update argo

helm upgrade --install argocd argo/argo-cd \
  --version "$ARGOCD_CHART_VERSION" \
  --namespace argocd \
  -f bootstrap/argocd-values.yaml \
  --wait \
  --timeout 15m

kubectl wait \
  --for=condition=Established \
  crd/applications.argoproj.io \
  crd/appprojects.argoproj.io \
  --timeout=120s

kubectl apply -f bootstrap/projects/

kubectl apply -f bootstrap/root-app.yaml

echo "[PASS] Argo CD bootstrap completed"
echo "Application synchronization remains manual."
