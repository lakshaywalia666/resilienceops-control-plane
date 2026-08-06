# M3 signed SBOM evidence runbook

## Scope

This runbook creates and verifies offline supply-chain evidence for the payment
service only. It does not create a registry, upload an image, expose the
gateway, scan user data, or use paid cloud resources.

The encrypted private key is stored below
`%USERPROFILE%\.vajramesh\credentials\supply-chain` and must never be copied
into the repository. The committed public key is verification material, not a
secret.

## One-time setup

Install the pinned Syft and Cosign binaries and create the lab signing key:

```powershell
./scripts/supply-chain.ps1 InstallTools
./scripts/supply-chain.ps1 InitializeLabKey
```

The installer verifies Syft `1.50.0` and Cosign `3.1.3` downloads against
hard-coded SHA-256 values before using them.

## Build and deploy the exact revision

The payment build context must be clean so the image's OCI revision label
identifies all of its source content. Evidence files and unrelated runbook
changes may be generated after that image revision.

```powershell
./scripts/image.ps1 BuildAndLoadPayment
./scripts/cluster.ps1 DeployPayment
```

Confirm the payment rollout is ready before generating evidence. The generator
will refuse an image whose revision label differs from `git rev-parse HEAD` or
a live pod that is not running version `0.5.0`.

## Generate, verify, and ingest

```powershell
./scripts/supply-chain.ps1 GeneratePayment
./scripts/supply-chain.ps1 VerifyPayment
./scripts/supply-chain.ps1 VerifyAndEmitPayment
```

The evidence directory contains:

- an SPDX JSON SBOM;
- a signed JSON evidence envelope; and
- a Sigstore bundle containing the Cosign signature.

Successful verification must report the live immutable image digest with both
`signatureVerified` and `sbomVerified` set to `true`. Repeating ingestion is
idempotent because the canonical event ID derives from the signed envelope.

## Negative verification

Verification must fail before ingestion if any of these values change:

- a byte in the SBOM or evidence envelope;
- the public key;
- the SBOM package count;
- the Docker configuration or live K3s runtime digest; or
- the Cosign signature bundle.

Do not "repair" a failed check by editing the envelope. Rebuild from a clean
revision, redeploy, and generate a new signed versioned evidence set.

## GitOps handoff

After CI and review, merge the evidence and version change, then manually sync
`vajramesh-workloads`. Confirm all Argo CD applications remain `Synced` and
`Healthy`, rerun `VerifyAndEmitPayment`, and finish with the healthy SLO test.

## Key boundary

This key is explicitly a local lab key. Do not reuse it for a public release or
production environment. A later registry-backed design must use workload OIDC,
a hardware-backed key, or a cloud KMS with explicit budget and deletion rules.
