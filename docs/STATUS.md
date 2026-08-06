# Project status

Updated: 2026-08-06

## Live gateway

- Ubuntu 26.04 LTS at `192.168.1.18`
- Dedicated key-only SSH; password and root SSH disabled
- K3s `v1.36.2+k3s1`, single control-plane node `gateway`
- Secrets encryption enabled; embedded SQLite and Flannel
- Traefik and ServiceLB intentionally disabled
- CoreDNS, local-path provisioner, and metrics-server healthy
- Application namespaces `vajramesh-system`, `observability`, and `vajrarange` quota-limited and default-deny
- Dedicated quota-limited `spire-server`, `spire-system`, and `falco` namespaces; host sensors isolated from application policy

## Live application

- `vajramesh/control-plane:0.5.0`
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

- `vajramesh/payment-service:0.5.0` in the isolated `vajrarange` namespace
- OpenTelemetry Python SDK `1.44.0` with nested checkout, deployment, database, and SLO spans
- Standard OTLP/HTTP exports traces and metrics to an OpenTelemetry Collector
- Digest-pinned Collector `0.158.0` batches into `vajramesh/otel-adapter:0.3.0`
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
- Five applications are `Synced / Healthy`; synchronization is manual and restricted to the six declared workload and sensor namespaces

## Live M3 identity and runtime evidence

- Hardened SPIRE chart `0.30.0` and CRD chart `0.6.0`; rendered runtime images are digest-pinned
- SPIRE server `1.15.2`, one agent, and the SPIFFE CSI driver issue identities only in explicitly labeled namespaces
- Payment `/identity` verifies `spiffe://vajramesh.local/ns/vajrarange/sa/payment-service` and exposes no credential material
- Falco `0.44.1` uses the modern eBPF driver with bounded capabilities and one custom decoy-file rule
- `vajramesh/falco-adapter:0.2.0` has read-only `get pod` permission in `vajrarange`
- Adapter verifies the immutable pod UID and derives identity from the Kubernetes service account before ingestion
- Repeated Falco delivery is idempotent; a Kubernetes-verified identity contributes a bounded ranking bonus
- Controlled decoy read created incident `inc_0831ca2e3a25` with `runtime-probe` ranked first at `0.99`
- Measured node usage after deployment: about 214m CPU and 1.87 GiB memory total (2% CPU, 12% memory)

## Live M3 supply-chain evidence

- All four first-party images carry OCI source, version, and full Git revision labels
- Syft `1.50.0` generated SPDX JSON SBOMs with 127 payment, 104 control-plane, 106 OpenTelemetry-adapter, and 104 Falco-adapter packages
- Cosign `3.1.3` signed separate offline evidence envelopes with an encrypted lab key stored outside the repository
- Payment evidence binds commit `b06dfd67753ba206ecebd8a1ed90cecdf42c7d46`; control-plane evidence binds commit `9404e32b589b3f363a179898e03f9ad1f5a4300a`; both adapter sets bind commit `79e5da92c6cc569e946eae633a870e1a263f92ff`
- Each envelope binds the Docker image identifier, live K3s image ID, SBOM SHA-256, package count, and canonical public-key SHA-256
- Control-plane verification produced `evt_supply_65c3e96bfee1791cf6b6`; payment evidence remains `evt_supply_b6f0320d4834bd7d1023`
- OpenTelemetry-adapter verification produced `evt_supply_1d2673956440eecf06bb` and incident `inc_e75967cd9123`; Falco-adapter verification produced `evt_supply_cb3e5a6291c2d51eea7c` and incident `inc_7729054f0e43`
- Signature, public key, SBOM structure/hash, package count, and live image ID all fail closed on mismatch
- No registry, paid cloud service, Kubernetes permission, or continuously running scanner was added

## Verified rollback drill

- A reviewed drill PR declared unavailable image tag `0.3.1-drill`
- Kubernetes kept the last-known-good replica ready while the replacement reached `ErrImagePull`
- Incident `inc_38e48dd585bd` linked the Argo CD and Kubernetes evidence
- OPA required human approval before remediation `rem_47bf7ccac2df` created its Git branch
- A separate rollback PR passed CI, restored `0.3.0`, and was manually synchronized by Argo CD
- Argo CD returned to `Synced / Healthy`; control-plane verification passed and a healthy checkout created zero incidents
- The remediation audit record is `verified`

## Next milestone

The offline signed, digest-bound evidence path now covers every first-party runtime image. Consolidate the completed M3 identity, runtime, and supply-chain path before deciding whether a registry-backed signature and admission policy are justified. Keep PostgreSQL, NATS, Prometheus, Grafana, Loki, Tempo, cloud resources, and GPU time on demand until the working path demonstrates a concrete need.
