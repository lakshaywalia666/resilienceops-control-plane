# Project status

Updated: 2026-08-06

## Live gateway

- Ubuntu 26.04 LTS at `192.168.1.18`
- Dedicated key-only SSH; password and root SSH disabled
- K3s `v1.36.2+k3s1`, single control-plane node `gateway`
- Secrets encryption enabled; embedded SQLite and Flannel
- Traefik and ServiceLB intentionally disabled
- CoreDNS, local-path provisioner, and metrics-server healthy
- Namespaces `vajramesh-system`, `observability`, and `vajrarange` quota-limited and default-deny

## Live application

- `vajramesh/control-plane:0.3.0`
- One restricted, non-root replica
- Remediation policy evaluated by digest-pinned OPA `1.17.0`; adapter errors deny requests
- 100m CPU / 128 MiB request; 500m CPU / 256 MiB limit
- 1 GiB persistent local-path volume
- ClusterIP only; accessed through authenticated Kubernetes port-forward
- SQLite access serialized for concurrent Collector batches; retries are idempotent
- Online SQLite snapshots are copied outside the repository with SHA-256 manifests
- Restore verification uses an isolated temporary database and never overwrites the live PVC
- Complete incident/remediation path verified

## Live instrumented workload

- `vajramesh/payment-service:0.3.1` in the isolated `vajrarange` namespace
- OpenTelemetry Python SDK `1.44.0` with nested checkout, deployment, database, and SLO spans
- Standard OTLP/HTTP exports traces and metrics to an OpenTelemetry Collector
- Digest-pinned Collector `0.158.0` batches into `vajramesh/otel-adapter:0.2.0`
- A pure evaluator compares raw checkout measurements with fixed lab objectives
- Healthy checkout verification produces zero incidents
- Controlled bad-release verification produces two tagged span events and two evaluator-generated metric events on one trace
- `payment-service` ranks above the downstream PostgreSQL symptom
- Real evidence completes policy review, lab approval, GitOps proposal, and recovery verification
- All services are private `ClusterIP`; the application and telemetry footprint remains within the gateway budget

## Live GitOps controller

- Argo CD Core `v3.4.2`; API server, UI, and SSO intentionally omitted
- Four healthy controller pods use about 65 MiB combined at idle
- Repository-scoped read-only SSH deploy key; no personal access token
- Application synchronization is manual and restricted to `vajramesh-system`

## Next milestone

The private repository and least-privilege CI are live. The Helm-packaged control plane, digest-pinned OPA policy service, fail-closed adapter, Kubernetes server-side dry-run, and Argo CD Core controller are live on the gateway. Merge the declarative M2 configuration, create the manual-sync application, and demonstrate one reviewed rollback pull request followed by health/SLO verification. Keep PostgreSQL, NATS, Prometheus, Grafana, Loki, and Tempo on demand until the working path demonstrates a concrete need for each component.
