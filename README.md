# VajraMesh

VajraMesh is a resource-aware prototype of an autonomous multi-cloud resilience, security, and AI control plane. It correlates operational and security evidence into incidents, ranks likely causes, and gates remediation through policy, human approval, GitOps, and recovery verification.

This repository starts with the smallest complete path:

```text
telemetry -> incident -> root-cause ranking -> policy decision
          -> human approval -> GitOps proposal -> verification
```

It deliberately does **not** deploy the full long-term stack on day one.

## Run locally

Requirements: Python 3.11+ only. No third-party packages are needed for M0.

PowerShell:

```powershell
./scripts/vm.ps1 test
./scripts/vm.ps1 demo
./scripts/vm.ps1 serve
```

Linux/macOS/WSL:

```bash
./scripts/vm.sh test
./scripts/vm.sh demo
./scripts/vm.sh serve
```

Gateway access and preflight from the Dell:

```powershell
./scripts/gateway.ps1 Test
./scripts/gateway.ps1 Preflight
```

The gateway is intentionally not bootstrapped automatically. Review the preflight first, then run the root bootstrap only through the documented approval step in [docs/runbooks/gateway-access.md](docs/runbooks/gateway-access.md).

The API listens at `http://127.0.0.1:8080`. Useful endpoints:

- `GET /health`
- `GET /openapi.json`
- `POST /api/v1/demo`
- `POST /api/v1/events`
- `GET /api/v1/incidents`
- `GET /api/v1/incidents/{incident_id}`
- `GET /api/v1/topology`
- `GET /api/v1/topology/blast-radius?node_id=...&max_depth=...`
- `POST /api/v1/topology`
- `POST /api/v1/incidents/{incident_id}/remediations`
- `POST /api/v1/remediations/{remediation_id}/approve`
- `POST /api/v1/remediations/{remediation_id}/verify`
- `POST /api/v1/templates/python-api/preview`
- `POST /api/v1/templates/python-api/requests`
- `POST /api/v1/templates/python-api/requests/{request_id}/policy`
- `POST /api/v1/templates/python-api/requests/{request_id}/approve`
- `GET /api/v1/templates/python-api/requests/{request_id}/export`

Example:

```powershell
Invoke-RestMethod -Method Post http://127.0.0.1:8080/api/v1/demo
Invoke-RestMethod http://127.0.0.1:8080/api/v1/incidents
```

## Repository map

```text
src/vajramesh/       dependency-free M0 control plane
tests/               unit and vertical-path tests
contracts/           canonical JSON contracts
docs/architecture/   architecture decisions
docs/plans/          phased roadmap and resource placement
infrastructure/      Kubernetes, Helm, OPA, and Argo CD delivery assets
portal/              future developer portal
ai/                  future model services
agents/              narrow telemetry and runtime-security adapters
range/               isolated VajraRange workloads and decoy scenarios
```

## Cost rule

Default development cost is ₹0. AWS, GCP, Hostinger, and the L4 GPU are disabled until a named experiment has an owner, hard budget, timer, and cleanup command. See [docs/plans/resource-and-budget-plan.md](docs/plans/resource-and-budget-plan.md).

## Current status

The M0/M1 incident spine is deployed on the gateway's single-node K3s cluster in the restricted `vajramesh-system` namespace with persistent storage, resource limits, and default-deny networking. M2 adds Helm packaging, fail-closed OPA evaluation, and a resource-capped Argo CD Core controller with manual synchronization. Its rollback drill recovered an unavailable-image release through policy, approval, a reviewed PR, reconciliation, and health/SLO verification without interrupting the service. M3 adds SPIRE-issued workload identities, one Falco modern-eBPF rule, and offline signed SBOM evidence for every first-party runtime image. M4 adds persisted temporal topology and deterministic, direction-aware blast-radius queries across two logical cluster identities. M5 adds section-aware retrieval, deterministic extractive explanations with claim-level citations, poisoned-document exclusion, and a live read-only operator console. M6 adds persistent service registration, readiness scorecards, and a deterministic Python API golden path. Requests persist the complete hash-verifiable repository for 24 hours, pass fail-closed integrity and namespace policy, require single-use named human approval of the exact manifest digest, and permit only a read-only approved export. Repository and environment creation remain absent. Runtime and supply-chain observations become canonical evidence only after their identity, signature, source revision, and live image digest are independently verified. The boundaries are intentional: specialized stores and trained models can replace SQLite and deterministic baselines without changing the external contracts.

Gateway operations:

```powershell
./scripts/gateway.ps1 VerifyK3s
./scripts/cluster.ps1 Status
./scripts/cluster.ps1 OpenDashboard
./scripts/cluster.ps1 TestControlPlane
./scripts/cluster.ps1 TestDigitalTwin
$env:PYTHONPATH = 'src'; ./.venv/Scripts/python.exe -m vajramesh evaluate-retrieval
./scripts/image.ps1 BuildAndLoadAdapter
./scripts/image.ps1 BuildAndLoadPayment
./scripts/image.ps1 BuildAndLoadFalcoAdapter
./scripts/supply-chain.ps1 VerifyControlPlane
./scripts/supply-chain.ps1 VerifyOtelAdapter
./scripts/supply-chain.ps1 VerifyFalcoAdapter
./scripts/cluster.ps1 DeployOtelPipeline
./scripts/cluster.ps1 DeployPayment
./scripts/cluster.ps1 TestHealthySlo
./scripts/cluster.ps1 TestPaymentIncident
./scripts/cluster.ps1 TestWorkloadIdentity
./scripts/cluster.ps1 TestRuntimeSecurity
./scripts/backup.ps1 CreateAndVerify
./scripts/gitops.ps1 Validate
./scripts/gitops.ps1 Status
```

The gateway release is packaged in `infrastructure/helm/vajramesh-control-plane`. OPA evaluates every configured remediation request and fails closed; Argo CD Core observes the private repository but does not synchronize changes automatically. See [the completion assessment](docs/plans/completion-assessment.md), [the private-repository runbook](docs/runbooks/argocd-private-repository.md), [the M3 identity/runtime runbook](docs/runbooks/m3-identity-runtime-evidence.md), [the signed SBOM runbook](docs/runbooks/m3-signed-sbom-evidence.md), [the M4 digital-twin runbook](docs/runbooks/m4-digital-twin.md), and [the M5 retrieval runbook](docs/runbooks/m5-deterministic-retrieval.md).
