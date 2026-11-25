# ResilienceOps project identity

The application package, CLI, UI, environment names, policies, Helm chart and CI commands use ResilienceOps. The repository is `resilienceops-control-plane`.

Historical signed attestations in `evidence/` retain their original bytes and identities. They describe the builds they originally signed; they do not attest to the renamed portfolio image. Current builds are verified separately.

The verifier accepts both version 1 supply-chain evidence identifiers and applies the same signature, digest, and schema checks to each.
