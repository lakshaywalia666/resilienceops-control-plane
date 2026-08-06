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

M0 through M5 have a tested local exit on the gateway K3s cluster. M6 now has an evidence-backed service-catalog increment: bounded metadata registration, seven deterministic readiness checks, audit records, backup coverage, and portal rendering without provisioning capability. Next, add one policy-gated golden-path preview and approval contract before any repository or environment creation. Do not enable a GPU or model unless a future versioned comparison demonstrates a specific quality gap. PostgreSQL, NATS, the full observability profile, physical multi-cluster validation, cloud, and GPU resources remain on demand around the working core.
