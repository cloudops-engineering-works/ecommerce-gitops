# E-Commerce GitOps Repository

## Overview

This repository manages the staging and production Kubernetes deployments of the e-commerce application using Argo CD.

It follows a GitOps approach: Kubernetes application state is declared in Git, and Argo CD continuously reconciles the cluster with the desired configuration.

## Repository Structure

```text
ecommerce-gitops/
├── argocd/
│   ├── apps/
│   │   ├── platform/
│   │   │   └── traefik.yaml
│   │   ├── staging/
│   │   │   ├── backend-staging.yaml
│   │   │   ├── frontend-staging.yaml
│   │   │   └── monitoring-staging.yaml
│   │   └── production/
│   │       ├── backend-production.yaml
│   │       ├── frontend-production.yaml
│   │       └── monitoring-production.yaml
│   ├── root-app-platform.yaml
│   ├── root-app-staging.yaml
│   └── root-app-production.yaml
└── environments/
    ├── staging/
    │   ├── backend-values.yaml
    │   ├── frontend-values.yaml
    │   └── monitoring-values.yaml
    └── production/
        ├── backend-values.yaml
        ├── frontend-values.yaml
        └── monitoring-values.yaml
```

## Deployment Architecture

Argo CD uses two independent root applications:

| Environment | Git branch | Root application path |
|---|---|---|
| Staging | `develop` | `argocd/apps/staging` |
| Production | `main` | `argocd/apps/production` |
| Platform (shared) | `main` | `argocd/apps/platform` |

Each environment deploys three applications:

- E-Commerce backend
- E-Commerce frontend
- Monitoring stack

The child applications reference Helm charts from the infrastructure repository and environment-specific values from this repository.

## Repositories

- Application repository: `https://github.com/cloudops-engineering-works/ecommerce-backend` and the corresponding frontend repository.
- Infrastructure repository: `https://github.com/cloudops-engineering-works/ecommerce-infra`
- GitOps repository: `https://github.com/cloudops-engineering-works/ecommerce-gitops`

## Synchronization Policy

Argo CD automated synchronization is configured with:

- `prune: true` — removes resources no longer declared in Git.
- `selfHeal: true` — reconciles manual cluster changes back to Git state.
- `CreateNamespace=true` — allows application namespaces to be created automatically.

## Environment Separation

Staging and production use separate namespaces and values files.

Monitoring uses separate namespaces:

- `monitoring-staging`
- `monitoring-production`

Alloy log collection is configured to collect application pod logs from the corresponding environment namespace.

## Validation

The following local validations have been completed:

- YAML syntax validation for all 14 YAML files.
- Helm rendering for all six environment/chart combinations.

These checks validate repository configuration and rendered manifests. They do not confirm a live Kubernetes deployment.

## Deployment Prerequisites

Before enabling live synchronization:

1. Configure valid AWS credentials and provision the infrastructure.
2. Install and configure Canonical Kubernetes.
3. Install Argo CD.
4. Push the required branches to GitHub.
5. Ensure the infrastructure repository's Helm charts are available on its referenced branch.
6. Verify the container image names, ports, and health-check endpoints.
7. Apply the appropriate root application manifest.

## Important Notes

Production and staging are separate GitOps environments. Changes should be reviewed and committed to the appropriate branch before Argo CD synchronizes them.

No live deployment is claimed by the local validation results.
