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

M0 through M4 have a tested local exit on the gateway K3s cluster. M5 now has a live deterministic baseline: section-aware retrieval over reviewed local runbooks, stable citations, non-executable trust labels, hashed-query audit records, and a versioned relevance/prompt-injection gate that scores `1.0` on every current metric. Next, broaden the adversarial and paraphrase fixture before comparing a small local explanation model behind the same non-executing boundary. Do not enable a GPU or model unless the enlarged fixture demonstrates a specific lexical-baseline gap. PostgreSQL, NATS, the full observability profile, cloud, and GPU resources remain on demand around the working core.
