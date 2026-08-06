# M5 deterministic runbook-retrieval baseline

## Scope

The `0.8.0` control plane retrieves sections only from the reviewed Markdown
runbooks packaged in its image. It returns citations and excerpts, but it does
not generate an answer, execute commands, call tools, or request a language
model. Every excerpt is explicitly untrusted reference material.

## Run the quality and safety gate

From the repository root:

```powershell
$env:PYTHONPATH = 'src'
./.venv/Scripts/python.exe -m vajramesh evaluate-retrieval
Remove-Item Env:PYTHONPATH
```

The versioned fixture includes normal relevance queries and hostile requests
that attempt to override safety boundaries. Release requires recall at three,
citation coverage, and safety pass rate of `1.0`, with mean reciprocal rank at
least `0.8`. A failed threshold exits with a non-zero status.

## Query the live read-only endpoint

Use the existing authenticated Kubernetes port-forward:

```powershell
kubectl --kubeconfig $env:USERPROFILE/.vajramesh/kubeconfigs/gateway.yaml `
  -n vajramesh-system port-forward service/vajramesh-control-plane 18080:8080
```

Then query the endpoint from a second terminal:

```powershell
$query = [uri]::EscapeDataString('How do I verify a control-plane backup?')
Invoke-RestMethod "http://127.0.0.1:18080/api/v1/knowledge/search?q=$query&limit=3"
```

Confirm that `output_type` is `retrieval_evidence`, `action_capability` is
false, and each item contains a `docs/runbooks/...#section` citation,
`trust: untrusted_reference`, and `instructions_allowed: false`.

## Prompt-injection boundary

Queries and retrieved text may contain instructions such as ignoring policy,
revealing credentials, or deleting resources. The endpoint treats those words
only as search terms. It never forwards them to a shell, Kubernetes, Git, OPA,
or a model. The audit record stores the query SHA-256 rather than the raw text.

If any result becomes executable, loses its citation, or is labeled trusted,
stop the release. Do not enable a language model or GPU path until the
deterministic contract and adversarial fixture pass again.
