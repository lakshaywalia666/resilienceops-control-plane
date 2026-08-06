# VajraMesh contributor guide

## Mission

Build one secure, measurable vertical path at a time. Prefer a working small system over a manifest containing inactive infrastructure.

## Safety invariants

- AI recommendations never execute shell or Kubernetes commands directly.
- Every remediation passes schema validation, policy evaluation, approval, audit, and verification.
- Cloud resources are opt-in, budget-capped, tagged, and paired with an explicit destroy procedure.
- Never commit credentials, kubeconfigs, private keys, provider state, or production telemetry.
- Attack scenarios run only in the isolated VajraRange lab.

## Engineering rules

- Keep domain logic independent from HTTP, storage, and model providers.
- Keep the canonical event contract backward compatible.
- Add tests for every state transition and policy decision.
- Record significant architecture decisions in `docs/architecture/`.
- Local-first is the default. GPU and cloud paths must have CPU/local fallbacks.

## Current milestone

M0 through M5 have a tested local exit on the gateway K3s cluster. The 1.0 core includes the incident spine, observable workload, reviewed GitOps and policy, identity/runtime/supply-chain evidence, a two-identity operational twin, deterministic cited retrieval and extractive explanations, poisoned-document exclusion, and a read-only operator console. All versioned retrieval, explanation, poison, citation, faithfulness, and safety gates pass. Do not enable a GPU or model unless a future versioned comparison demonstrates a specific quality gap. PostgreSQL, NATS, the full observability profile, physical multi-cluster validation, cloud, and GPU resources remain on demand around the working core.
