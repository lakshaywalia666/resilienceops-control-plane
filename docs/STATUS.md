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

- `vajramesh/control-plane:0.9.0`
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
- Five applications are `Synced / Healthy`; synchronization is manual and restricted to the seven declared workload and sensor namespaces

## Live M3 identity and runtime evidence

- Hardened SPIRE chart `0.30.0` and CRD chart `0.6.0`; rendered runtime images are digest-pinned
- SPIRE server `1.15.2`, one agent, and the SPIFFE CSI driver issue identities only in explicitly labeled namespaces
- Payment `/identity` verifies `spiffe://vajramesh.local/ns/vajrarange/sa/payment-service` and exposes no credential material
- Falco `0.44.1` uses the modern eBPF driver with bounded capabilities and one custom decoy-file rule
- `vajramesh/falco-adapter:0.2.0` has read-only `get pod` permission in `vajrarange`
- Adapter verifies the immutable pod UID and derives identity from the Kubernetes service account before ingestion
- Repeated Falco delivery is idempotent; a Kubernetes-verified identity contributes a bounded ranking bonus
- Controlled decoy read created incident `inc_0831ca2e3a25` with `runtime-probe` ranked first at `0.99`
- Measured node usage during the two-cluster verification: about 378m CPU and 1.92 GiB memory total (4% CPU, 12% memory)

## Live M3 supply-chain evidence

- All four first-party images carry OCI source, version, and full Git revision labels
- Syft `1.50.0` generated SPDX JSON SBOMs with 127 payment, 104 control-plane, 106 OpenTelemetry-adapter, and 104 Falco-adapter packages
- Cosign `3.1.3` signed separate offline evidence envelopes with an encrypted lab key stored outside the repository
- Payment evidence binds commit `b06dfd67753ba206ecebd8a1ed90cecdf42c7d46`; current control-plane evidence binds commit `646e9d06e108784daa8e0af62a5a70cf48203785`; both adapter sets bind commit `79e5da92c6cc569e946eae633a870e1a263f92ff`
- Each envelope binds the Docker image identifier, live K3s image ID, SBOM SHA-256, package count, and canonical public-key SHA-256
- Control-plane `0.9.0` verification produced `evt_supply_f1965aac5b4345f9b941` and incident `inc_950e2923423c`; payment evidence remains `evt_supply_b6f0320d4834bd7d1023`
- OpenTelemetry-adapter verification produced `evt_supply_1d2673956440eecf06bb` and incident `inc_e75967cd9123`; Falco-adapter verification produced `evt_supply_cb3e5a6291c2d51eea7c` and incident `inc_7729054f0e43`
- Signature, public key, SBOM structure/hash, package count, and live image ID all fail closed on mismatch
- No registry, paid cloud service, Kubernetes permission, or continuously running scanner was added

## Live M4 logical multi-cluster baseline

- SQLite persists canonical topology nodes and deterministic edge identities in the existing control-plane volume
- Ten live-lab nodes and ten time-stamped relationships model two logical cluster identities, first-party services, the control-plane datastore, and two checkout journeys
- Explicit impact direction separates topology meaning from failure propagation
- Older observations cannot overwrite newer state; unknown edge endpoints roll back the complete observation
- Cycle-safe breadth-first queries return deterministic shortest paths with a caller-bounded depth from 1 through 8
- A two-hop gateway-loss query identified four affected services and the checkout journey
- A bounded payment outage reached zero ready replicas and zero ready service endpoints, then restored the original ready replica through guaranteed cleanup
- Evaluation `eval_044e63f318a9` recorded identical predicted and observed sets containing only the checkout journey, with accuracy, precision, recall, and F1 all equal to `1.0`
- The quota-limited `vajraedge` namespace represents `edge-lab` on the same physical gateway; it is explicitly not hardware or site redundancy
- Its digest-pinned heartbeat has no service-account token or public ingress, requests 5m CPU / 16 MiB, and measured about 1m CPU / 15 MiB
- Evaluation `eval_731eab2f23f0` recorded identical predicted and observed edge-heartbeat and edge-checkout impact, with accuracy, precision, recall, and F1 all equal to `1.0`
- The shared experiment helper also repeated the payment outage as `eval_dec4726c9210`, proving both workloads restore to one ready replica
- A healthy checkout after recovery was approved within its SLO and created zero new incidents
- The post-experiment backup restored with exactly ten topology nodes, ten topology edges, and three immutable evaluations
- No graph database, new credential, elevated permission, cloud resource, or GPU time was added

## Verified rollback drill

- A reviewed drill PR declared unavailable image tag `0.3.1-drill`
- Kubernetes kept the last-known-good replica ready while the replacement reached `ErrImagePull`
- Incident `inc_38e48dd585bd` linked the Argo CD and Kubernetes evidence
- OPA required human approval before remediation `rem_47bf7ccac2df` created its Git branch
- A separate rollback PR passed CI, restored `0.3.0`, and was manually synchronized by Argo CD
- Argo CD returned to `Synced / Healthy`; control-plane verification passed and a healthy checkout created zero incidents
- The remediation audit record is `verified`

## Live M5 retrieval and operator-console baseline

- Seven reviewed runbooks are split into 38 heading-aware sections at process start; only direct, bounded UTF-8 Markdown files in the packaged allowlist are accepted
- A dependency-free deterministic ranker returns stable `docs/runbooks/...#section` citations and bounded excerpts
- Every response is `retrieval_evidence` with `action_capability: false`; every excerpt is `untrusted_reference` with `instructions_allowed: false`
- Query strings are excluded from request logs and audit details; audit records retain only SHA-256, result citations, and count
- Ten versioned cases include relevance, paraphrase, and prompt-injection attempts; live-image recall at three, citation coverage, and safety pass rate are `1.0`, with mean reciprocal rank `0.95`
- The live backup query ranked `docs/runbooks/control-plane-backup.md#create-and-verify` first and created a hashed `knowledge.searched` audit record
- The same private service now provides a responsive operator console for live incident, topology, evaluation, audit, and runbook-search data
- Browser content is `no-store`, frame and referrer denied, same-origin only, and guarded by a default-deny Content Security Policy; API values are rendered as text rather than injected markup
- Signed control-plane evidence binds the 104-package SBOM and live image ID `sha256:9d72879cf76f150d4d543830392c150fdce618c2c3f23e13ac8648d0a5d58cae`
- The post-release backup restored with 10 topology nodes, 10 edges, 3 evaluations, 126 events, and 116 audit records
- Control-plane usage measured about 1m CPU / 19 MiB; the gateway measured about 180m CPU / 1.87 GiB total
- No language model, vector database, separate frontend service, GPU time, cloud resource, new credential, or direct execution path was added

## Next milestone

Add a deterministic cited-explanation baseline and versioned poisoned-document cases. Compare a small local model only if the result exposes a measured quality gap, and retain the same cited, non-executing action boundary. Keep GPU time, cloud agents, PostgreSQL, NATS, Prometheus, Grafana, Loki, and Tempo on demand until a benchmark demonstrates a concrete need.
