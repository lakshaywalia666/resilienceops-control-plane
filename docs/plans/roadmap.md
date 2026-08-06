# Delivery roadmap

## M0 — executable incident spine (complete)

- Canonical event ingestion
- Correlation into incidents
- Deterministic, explainable root-cause ranking
- Action allowlist and risk classification
- Mandatory approval for mutating actions
- Simulated GitOps proposal and immutable-style audit trail
- Recovery verification

Exit achieved: local/API tests pass and the K3s-deployed API demo produces a verified incident.

## M1 — observable demo workload (current)

- Payment API and PostgreSQL demo
- OpenTelemetry traces and metrics
- OTel Collector, Prometheus, Grafana, Loki, and Tempo in an on-demand profile
- Real deployment and SLO events entering the M0 contract

Current increment achieved: the payment workload emits standard OTLP traces and raw metrics through a private Collector and narrow canonical adapter. A pure evaluator suppresses healthy measurements and turns measured latency and error-rate violations into evidence. A controlled bad release creates two span events and two evaluated metric events, then completes the M0 remediation path.

Exit achieved: a controlled bad release creates one evidence-linked incident and reaches verified remediation.

Operational hardening achieved: the SQLite control-plane state has a consistent online backup, external copy, SHA-256 manifest, and isolated restore-equivalence test.

## M2 — local GitOps and policy

- K3s management cluster on the gateway
- Argo CD, Helm, and a real Git repository workflow
- OPA policy adapter and Kubernetes server-side dry run
- Rollback PR followed by health/SLO verification

Completed increment: the Helm chart, digest-pinned OPA service, fail-closed adapter, manual-sync Argo CD Core application, and server-side validation path are live. A controlled unavailable-image release retained the healthy replica, generated an evidence-linked OPA-approved remediation, and recovered through a separate reviewed rollback PR.

Exit achieved: the drill completed policy, approval, Git review, manual reconciliation, health/SLO verification, and the final audit transition without a service interruption.

## M3 — security identity path

- SPIRE workload identity
- Falco plus one focused eBPF sensor prototype
- Image/SBOM/signature evidence
- Isolated VajraRange scenario

Exit: identity and runtime evidence change the root-cause ranking.

Working increments achieved: SPIRE issues scoped service-account identities, the payment workload verifies its own SVID, and one Falco modern-eBPF rule observes a fake credential read in VajraRange. A read-only adapter verifies the pod UID and service account against Kubernetes before identity-linked evidence receives a bounded ranking bonus. All four first-party runtime images carry their source revisions and have Syft SPDX SBOMs bound to their Docker and live K3s digests by Cosign-signed offline evidence envelopes. The local evidence path is complete; measure and consolidate it before considering registry admission.

## M4 — multi-cluster and digital twin

- Second local logical cluster
- Graph ingestion and temporal relationships
- Blast-radius queries and prediction baseline
- Short-lived AWS/GCP agents only after local success

Exit: loss of one simulated cluster produces a correctly predicted and measured blast radius.

Current increment achieved: control plane `0.7.0` persists canonical topology nodes and time-stamped relationships in SQLite, rejects stale or incomplete observations, and returns deterministic shortest impact paths using explicit failure-propagation direction. The live gateway graph contains seven nodes and seven edges. A bounded payment outage reached zero ready endpoints, produced identical predicted and observed checkout impact, persisted accuracy, precision, recall, and F1 of `1.0`, restored the workload, and passed a healthy checkout. Next, create a second lightweight local logical cluster and repeat the measurement across that boundary.

## M5 — evaluated AI assistance

- Runbook retrieval
- LLM explanation behind the action gateway
- Prompt-injection and poisoned-document tests
- MLflow evaluation and deterministic fallback
- Optional two-hour L4 experiment with a written benchmark

Exit: the AI path is measurably better than the baseline and cannot execute tools directly.
