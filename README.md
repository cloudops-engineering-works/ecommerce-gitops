# Ecommerce GitOps

Declarative Kubernetes configuration for the AWS three-tier
ecommerce home lab.

## Architecture

- Three-node self-managed Kubernetes cluster
- External three-node PostgreSQL Patroni cluster
- Traefik ingress controller behind AWS ALB
- Argo CD App of Apps
- Vendure API and background workers
- Next.js storefront
- Prometheus, Grafana, Loki and Alloy

## Repository layout

- bootstrap/: Argo CD configuration and AppProjects
- applications/: Argo CD Applications
- charts/: Application Helm charts
- environments/: Staging and production overrides
- platform/: Shared platform configuration
- scripts/: Validation and deployment automation

## Validation

Run:

    bash scripts/validate.sh

Validation does not require an AWS account or Kubernetes cluster.
Upstream chart downloads require internet access.

## Continuous delivery

Backend and frontend CI/CD pipelines publish validated images
to GHCR and update the environment-specific image references.

Argo CD reconciles the desired Kubernetes state.

Application synchronization is initially manual.

## Security

Never commit credentials, Kubernetes Secrets, private keys,
AWS session credentials or generated kubeconfig files.

Runtime credentials must be provisioned separately.

## Deployment

Deployment is blocked until infrastructure provisioning,
database initialization, workload credentials, replacement
container images and cross-repository validation are complete.

## Availability

Production application workloads use multiple replicas.

Monitoring and Argo CD are intentionally single-instance
installations to conserve home lab resources.

Local monitoring storage is not replicated.
