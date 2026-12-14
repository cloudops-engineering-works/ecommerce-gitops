# Ecommerce Security Architecture

## Network isolation

Staging and production use separate namespaces with
default-deny ingress and egress NetworkPolicies.

Frontend workloads can communicate with their own backend.
Backend workloads can access PostgreSQL and public HTTPS
endpoints required for AWS services.

## Pod security

Application namespaces enforce the Kubernetes Restricted
Pod Security Standard.

Application containers run as non-root without privilege
escalation or unnecessary Linux capabilities.

## Credentials

Credentials are generated and stored outside Git.

Application AWS access uses temporary STS credentials
with separate IAM roles for staging and production.

PostgreSQL connections require TLS certificate verification.

## Public access

Argo CD, Grafana, PostgreSQL and Vendure administration
must not be publicly exposed.

The initial HTTP-only ALB is for synthetic lab traffic.
Do not transmit real customer or administrator credentials
over the public HTTP endpoint.

## Limitations

NetworkPolicy enforcement depends on the cluster CNI.

Public HTTPS egress is not restricted by hostname.

Temporary AWS credentials require manual rotation.

Kubernetes Secret encryption at rest must be verified.

Runtime network isolation must be tested before the
deployment is considered ready.
