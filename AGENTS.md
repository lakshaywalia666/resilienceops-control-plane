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

M0 and M1 are implemented, tested, and deployed to the gateway K3s cluster. The private GitHub repository and least-privilege CI are live, and online SQLite backup with isolated restore verification is implemented. M2 now packages the control plane with Helm, moves the gateway policy boundary to fail-closed OPA, and introduces manual-sync Argo CD Core. PostgreSQL, NATS, and the full observability profile remain on-demand adapters around the working core.
