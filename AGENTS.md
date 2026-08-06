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

M0 is implemented, tested, and deployed to the gateway K3s cluster. M1 has a live instrumented payment workload whose standard OTLP spans and raw metrics flow through a private OpenTelemetry Collector and adapter. A pure SLO evaluator suppresses healthy measurements and creates breach evidence that drives the complete verified incident path. Online SQLite backup and isolated restore verification are implemented. The next increment is remote repository publication and lightweight CI after the user chooses repository visibility. PostgreSQL, NATS, and the full observability profile remain on-demand adapters around the working core.
