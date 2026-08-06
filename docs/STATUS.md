# Project status

Updated: 2026-08-05

## Live gateway

- Ubuntu 26.04 LTS at `192.168.1.18`
- Dedicated key-only SSH; password and root SSH disabled
- K3s `v1.36.2+k3s1`, single control-plane node `gateway`
- Secrets encryption enabled; embedded SQLite and Flannel
- Traefik and ServiceLB intentionally disabled
- CoreDNS, local-path provisioner, and metrics-server healthy
- Namespaces `vajramesh-system`, `observability`, and `vajrarange` quota-limited and default-deny

## Live application

- `vajramesh/control-plane:0.2.0`
- One restricted, non-root replica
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
- All services are private `ClusterIP`; the four application and telemetry pods use about 100 MiB combined

## Next milestone

Publish the clean local history after repository visibility is chosen, then add lightweight CI. Keep PostgreSQL, NATS, Prometheus, Grafana, Loki, and Tempo on demand until the working path demonstrates a concrete need for each component.
