# M4 digital-twin foundation runbook

## Scope

This runbook verifies the local persisted topology and deterministic
blast-radius baseline. It does not create a second cluster, contact a cloud
provider, or treat a graph traversal as an AI prediction.

## Deploy

Create and verify a control-plane backup before changing the image:

```powershell
./scripts/backup.ps1 CreateAndVerify
./scripts/image.ps1 BuildAndLoad
./scripts/cluster.ps1 DeployControlPlane
```

## Observe the lab topology and query impact

```powershell
./scripts/cluster.ps1 TestDigitalTwin
```

The test records the gateway cluster, first-party services, control-plane
SQLite store, and checkout journey. It then models failure propagation using
explicit edge directions and checks the two-hop impact of losing the gateway
cluster.

The API endpoints are:

- `POST /api/v1/topology` to transactionally upsert observed nodes and edges;
- `GET /api/v1/topology` to read the current graph; and
- `GET /api/v1/topology/blast-radius?node_id=...&max_depth=...` to return
  deterministic shortest impact paths.

`max_depth` must be between 1 and 8. Older observations never overwrite newer
topology. Edges referencing unknown nodes reject the complete transaction.

## Verification boundary

This result is a deterministic baseline. Do not present it as learned causal
inference. The next M4 increment should observe a controlled local failure,
compare predicted and actual affected nodes, and record an accuracy score before
adding a second cluster or graph database.
