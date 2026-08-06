param(
    [Parameter(Position = 0)]
    [ValidateSet('Status', 'ApplyFoundation', 'DeployControlPlane', 'TestControlPlane', 'TestDigitalTwin', 'TestBlastRadiusExperiment', 'DeployOtelPipeline', 'DeployPayment', 'TestWorkloadIdentity', 'TestRuntimeSecurity', 'TestHealthySlo', 'TestPaymentIncident')]
    [string]$Command = 'Status'
)

$ErrorActionPreference = 'Stop'
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$Kubeconfig = Join-Path $env:USERPROFILE '.vajramesh\kubeconfigs\gateway.yaml'

function Get-HelmPath {
    $CommandInfo = Get-Command helm -ErrorAction SilentlyContinue
    if ($CommandInfo) {
        return $CommandInfo.Source
    }
    $Bundled = Join-Path $env:USERPROFILE '.vajramesh\tools\helm\4.2.0\windows-amd64\helm.exe'
    if (Test-Path -LiteralPath $Bundled) {
        return $Bundled
    }
    throw 'Helm 4.2.0 was not found on PATH or in the VajraMesh tools directory.'
}

if (-not (Test-Path -LiteralPath $Kubeconfig)) {
    throw "Gateway kubeconfig not found: $Kubeconfig. Run ./scripts/gateway.ps1 FetchKubeconfig first."
}

switch ($Command) {
    'Status' {
        & kubectl --kubeconfig $Kubeconfig get nodes -o wide
        & kubectl --kubeconfig $Kubeconfig get pods -A -o wide
    }
    'ApplyFoundation' {
        $Base = Join-Path $ProjectRoot 'infrastructure\kubernetes\base'
        & kubectl --kubeconfig $Kubeconfig apply -f $Base
        if ($LASTEXITCODE -eq 0) {
            & kubectl --kubeconfig $Kubeconfig get resourcequota,limitrange,networkpolicy -A
        }
    }
    'DeployControlPlane' {
        $Helm = Get-HelmPath
        $Chart = Join-Path $ProjectRoot 'infrastructure\helm\vajramesh-control-plane'
        & $Helm template vajramesh-control-plane $Chart --namespace vajramesh-system | `
            & kubectl --kubeconfig $Kubeconfig apply -f -
        if ($LASTEXITCODE -eq 0) {
            & kubectl --kubeconfig $Kubeconfig -n vajramesh-system rollout status deployment/vajramesh-opa --timeout=180s
        }
        if ($LASTEXITCODE -eq 0) {
            & kubectl --kubeconfig $Kubeconfig -n vajramesh-system rollout status deployment/control-plane --timeout=180s
        }
    }
    'TestControlPlane' {
        $Kubectl = (Get-Command kubectl -ErrorAction Stop).Source
        $Arguments = @('--kubeconfig', $Kubeconfig, '-n', 'vajramesh-system', 'port-forward', 'service/vajramesh-control-plane', '18080:8080')
        $Forward = Start-Process -FilePath $Kubectl -ArgumentList $Arguments -WindowStyle Hidden -PassThru
        try {
            $Ready = $false
            foreach ($Attempt in 1..30) {
                try {
                    $Health = Invoke-RestMethod -Uri 'http://127.0.0.1:18080/health' -TimeoutSec 1
                    $Ready = $true
                    break
                } catch {
                    Start-Sleep -Milliseconds 300
                }
            }
            if (-not $Ready) {
                throw 'Control-plane port-forward did not become ready.'
            }
            $Demo = Invoke-RestMethod -Method Post -Uri 'http://127.0.0.1:18080/api/v1/demo' -ContentType 'application/json' -Body '{}'
            [ordered]@{
                health = $Health.status
                incident = $Demo.incident.incident_id
                incidentStatus = $Demo.incident.status
                topCause = $Demo.incident.hypotheses[0].candidate
                remediationStatus = $Demo.remediation.status
            } | ConvertTo-Json
        } finally {
            if ($Forward -and -not $Forward.HasExited) {
                Stop-Process -Id $Forward.Id
                Wait-Process -Id $Forward.Id -ErrorAction SilentlyContinue
            }
        }
    }
    'TestDigitalTwin' {
        $Kubectl = (Get-Command kubectl -ErrorAction Stop).Source
        $Arguments = @('--kubeconfig', $Kubeconfig, '-n', 'vajramesh-system', 'port-forward', 'service/vajramesh-control-plane', '18080:8080')
        $Forward = Start-Process -FilePath $Kubectl -ArgumentList $Arguments -WindowStyle Hidden -PassThru
        try {
            $Ready = $false
            foreach ($Attempt in 1..30) {
                try {
                    Invoke-RestMethod -Uri 'http://127.0.0.1:18080/health' -TimeoutSec 1 | Out-Null
                    $Ready = $true
                    break
                } catch {
                    Start-Sleep -Milliseconds 300
                }
            }
            if (-not $Ready) { throw 'Control-plane port-forward did not become ready.' }
            $ObservedAt = [DateTimeOffset]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
            $Node = {
                param($Id, $Kind, $Name, $Namespace)
                $Value = [ordered]@{
                    node_id = $Id
                    kind = $Kind
                    name = $Name
                    observed_at = $ObservedAt
                    cluster = 'gateway-lab'
                }
                if ($Namespace) { $Value.namespace = $Namespace }
                return $Value
            }
            $Edge = {
                param($Source, $Target, $Relationship, $Direction)
                return [ordered]@{
                    source = $Source
                    target = $Target
                    relationship = $Relationship
                    impact_direction = $Direction
                    observed_at = $ObservedAt
                }
            }
            $Topology = [ordered]@{
                nodes = @(
                    (& $Node 'cluster:gateway-lab' 'cluster' 'gateway-lab' $null),
                    (& $Node 'datastore:vajramesh-system:control-plane-sqlite' 'datastore' 'control-plane-sqlite' 'vajramesh-system'),
                    (& $Node 'service:vajramesh-system:control-plane' 'service' 'control-plane' 'vajramesh-system'),
                    (& $Node 'service:vajramesh-system:otel-adapter' 'service' 'otel-adapter' 'vajramesh-system'),
                    (& $Node 'service:vajramesh-system:falco-adapter' 'service' 'falco-adapter' 'vajramesh-system'),
                    (& $Node 'service:vajrarange:payment-service' 'service' 'payment-service' 'vajrarange'),
                    (& $Node 'journey:checkout' 'customer_journey' 'checkout' $null)
                )
                edges = @(
                    (& $Edge 'service:vajramesh-system:control-plane' 'datastore:vajramesh-system:control-plane-sqlite' 'depends_on' 'target_to_source'),
                    (& $Edge 'service:vajramesh-system:otel-adapter' 'service:vajramesh-system:control-plane' 'depends_on' 'target_to_source'),
                    (& $Edge 'service:vajramesh-system:falco-adapter' 'service:vajramesh-system:control-plane' 'depends_on' 'target_to_source'),
                    (& $Edge 'service:vajramesh-system:control-plane' 'cluster:gateway-lab' 'deployed_to' 'target_to_source'),
                    (& $Edge 'service:vajrarange:payment-service' 'cluster:gateway-lab' 'deployed_to' 'target_to_source'),
                    (& $Edge 'service:vajrarange:payment-service' 'service:vajramesh-system:otel-adapter' 'emits_to' 'none'),
                    (& $Edge 'journey:checkout' 'service:vajrarange:payment-service' 'depends_on' 'target_to_source')
                )
            }
            $Ingestion = Invoke-RestMethod -Method Post -Uri 'http://127.0.0.1:18080/api/v1/topology' `
                -ContentType 'application/json' -Body ($Topology | ConvertTo-Json -Depth 8)
            $Root = [uri]::EscapeDataString('cluster:gateway-lab')
            $Radius = Invoke-RestMethod -Uri "http://127.0.0.1:18080/api/v1/topology/blast-radius?node_id=$Root&max_depth=2" -TimeoutSec 3
            $Affected = @($Radius.affected | ForEach-Object { $_.node.node_id })
            foreach ($Expected in @(
                'service:vajramesh-system:control-plane',
                'service:vajramesh-system:otel-adapter',
                'service:vajramesh-system:falco-adapter',
                'service:vajrarange:payment-service',
                'journey:checkout'
            )) {
                if ($Affected -notcontains $Expected) {
                    throw "Blast-radius result omitted $Expected"
                }
            }
            [ordered]@{
                nodesObserved = $Ingestion.nodes.received
                edgesObserved = $Ingestion.edges.received
                root = $Radius.root.node_id
                maxDepth = $Radius.max_depth
                affectedCount = $Radius.affected_count
                affectedByKind = $Radius.affected_by_kind
            } | ConvertTo-Json -Depth 6
        } finally {
            if ($Forward -and -not $Forward.HasExited) {
                Stop-Process -Id $Forward.Id
                Wait-Process -Id $Forward.Id -ErrorAction SilentlyContinue
            }
        }
    }
    'TestBlastRadiusExperiment' {
        $TwinResult = & $PSCommandPath TestDigitalTwin
        if ($LASTEXITCODE -ne 0) { throw 'Digital-twin observation failed before the experiment.' }
        $Kubectl = (Get-Command kubectl -ErrorAction Stop).Source
        $Arguments = @('--kubeconfig', $Kubeconfig, '-n', 'vajramesh-system', 'port-forward', 'service/vajramesh-control-plane', '18080:8080')
        $Forward = Start-Process -FilePath $Kubectl -ArgumentList $Arguments -WindowStyle Hidden -PassThru
        $OriginalReplicas = $null
        $Evaluation = $null
        $OutageReadyEndpoints = $null
        try {
            $Ready = $false
            foreach ($Attempt in 1..30) {
                try {
                    Invoke-RestMethod -Uri 'http://127.0.0.1:18080/health' -TimeoutSec 1 | Out-Null
                    $Ready = $true
                    break
                } catch { Start-Sleep -Milliseconds 300 }
            }
            if (-not $Ready) { throw 'Control-plane port-forward did not become ready.' }

            $RootNode = 'service:vajrarange:payment-service'
            $Root = [uri]::EscapeDataString($RootNode)
            $Prediction = Invoke-RestMethod -Uri "http://127.0.0.1:18080/api/v1/topology/blast-radius?node_id=$Root&max_depth=2" -TimeoutSec 3
            $Predicted = @($Prediction.affected | ForEach-Object { $_.node.node_id })
            if ($Predicted.Count -ne 1 -or $Predicted[0] -ne 'journey:checkout') {
                throw "Payment outage prediction must contain only journey:checkout; received: $($Predicted -join ', ')"
            }

            $Deployment = & kubectl --kubeconfig $Kubeconfig -n vajrarange get deployment payment-service -o json | ConvertFrom-Json
            if ($LASTEXITCODE -ne 0) { throw 'Unable to read the payment deployment.' }
            $OriginalReplicas = [int]$Deployment.spec.replicas
            if ($OriginalReplicas -lt 1) { throw 'Payment deployment was not healthy before the experiment.' }

            & kubectl --kubeconfig $Kubeconfig -n vajrarange scale deployment/payment-service --replicas=0
            if ($LASTEXITCODE -ne 0) { throw 'Unable to start the bounded payment outage.' }
            $Unavailable = $false
            foreach ($Attempt in 1..40) {
                $Deployment = & kubectl --kubeconfig $Kubeconfig -n vajrarange get deployment payment-service -o json | ConvertFrom-Json
                if ($LASTEXITCODE -ne 0) { throw 'Unable to observe the payment deployment.' }
                $ReadyReplicas = if ($null -eq $Deployment.status.readyReplicas) { 0 } else { [int]$Deployment.status.readyReplicas }
                if ($ReadyReplicas -eq 0) {
                    $Unavailable = $true
                    break
                }
                Start-Sleep -Milliseconds 500
            }
            if (-not $Unavailable) { throw 'Payment deployment did not become unavailable within the bounded window.' }

            $Slices = & kubectl --kubeconfig $Kubeconfig -n vajrarange get endpointslice `
                -l kubernetes.io/service-name=payment-service -o json | ConvertFrom-Json
            if ($LASTEXITCODE -ne 0) { throw 'Unable to observe payment EndpointSlices.' }
            $ReadyEndpointCount = 0
            foreach ($Slice in @($Slices.items)) {
                foreach ($Endpoint in @($Slice.endpoints)) {
                    if ($Endpoint.conditions.ready -eq $true) { $ReadyEndpointCount++ }
                }
            }
            $OutageReadyEndpoints = $ReadyEndpointCount
            if ($OutageReadyEndpoints -ne 0) {
                throw "Payment service retained $OutageReadyEndpoints ready endpoint(s) during the outage."
            }

            $EvaluationBody = [ordered]@{
                scenario = 'payment_outage'
                root_node_id = $RootNode
                max_depth = 2
                observed_affected = @('journey:checkout')
                observed_at = [DateTimeOffset]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
            } | ConvertTo-Json -Depth 5
            $Evaluation = Invoke-RestMethod -Method Post -Uri 'http://127.0.0.1:18080/api/v1/topology/evaluations' `
                -ContentType 'application/json' -Body $EvaluationBody
            if (-not $Evaluation.exact_match -or [double]$Evaluation.f1 -lt 0.999999) {
                throw 'The persisted blast-radius evaluation did not exactly match the observation.'
            }
        } finally {
            try {
                if ($null -ne $OriginalReplicas) {
                    & kubectl --kubeconfig $Kubeconfig -n vajrarange scale deployment/payment-service --replicas=$OriginalReplicas
                    if ($LASTEXITCODE -ne 0) { throw 'CRITICAL: payment deployment restoration failed.' }
                    & kubectl --kubeconfig $Kubeconfig -n vajrarange rollout status deployment/payment-service --timeout=180s
                    if ($LASTEXITCODE -ne 0) { throw 'CRITICAL: payment deployment did not recover.' }
                }
            } finally {
                if ($Forward -and -not $Forward.HasExited) {
                    Stop-Process -Id $Forward.Id
                    Wait-Process -Id $Forward.Id -ErrorAction SilentlyContinue
                }
            }
        }
        if (-not $Evaluation) { throw 'Blast-radius experiment did not produce an evaluation.' }
        $Recovered = & kubectl --kubeconfig $Kubeconfig -n vajrarange get deployment payment-service -o json | ConvertFrom-Json
        if ($LASTEXITCODE -ne 0) { throw 'Unable to verify payment recovery.' }
        [ordered]@{
            evaluation = $Evaluation.evaluation_id
            scenario = $Evaluation.scenario
            predicted = $Evaluation.predicted_affected
            observed = $Evaluation.observed_affected
            accuracy = $Evaluation.accuracy
            precision = $Evaluation.precision
            recall = $Evaluation.recall
            f1 = $Evaluation.f1
            exactMatch = $Evaluation.exact_match
            outageReadyEndpoints = $OutageReadyEndpoints
            restoredReplicas = $Recovered.status.readyReplicas
        } | ConvertTo-Json -Depth 5
    }
    'DeployOtelPipeline' {
        $Manifest = Join-Path $ProjectRoot 'infrastructure\kubernetes\apps\otel-pipeline\deployment.yaml'
        & kubectl --kubeconfig $Kubeconfig apply -f $Manifest
        if ($LASTEXITCODE -eq 0) {
            & kubectl --kubeconfig $Kubeconfig -n vajramesh-system rollout status deployment/otel-adapter --timeout=180s
        }
        if ($LASTEXITCODE -eq 0) {
            & kubectl --kubeconfig $Kubeconfig -n observability rollout status deployment/otel-collector --timeout=180s
        }
    }
    'DeployPayment' {
        $Manifest = Join-Path $ProjectRoot 'infrastructure\kubernetes\apps\payment-service\deployment.yaml'
        & kubectl --kubeconfig $Kubeconfig -n vajrarange delete networkpolicy payment-to-control-plane --ignore-not-found
        & kubectl --kubeconfig $Kubeconfig -n vajramesh-system delete networkpolicy control-plane-from-payment --ignore-not-found
        & kubectl --kubeconfig $Kubeconfig apply -f $Manifest
        if ($LASTEXITCODE -eq 0) {
            & kubectl --kubeconfig $Kubeconfig -n vajrarange rollout status deployment/payment-service --timeout=180s
        }
    }
    'TestWorkloadIdentity' {
        $Kubectl = (Get-Command kubectl -ErrorAction Stop).Source
        $Arguments = @('--kubeconfig', $Kubeconfig, '-n', 'vajrarange', 'port-forward', 'service/payment-service', '18081:8081')
        $Forward = Start-Process -FilePath $Kubectl -ArgumentList $Arguments -WindowStyle Hidden -PassThru
        try {
            $Identity = $null
            foreach ($Attempt in 1..30) {
                try {
                    $Identity = Invoke-RestMethod -Uri 'http://127.0.0.1:18081/identity' -TimeoutSec 2
                    break
                } catch {
                    Start-Sleep -Milliseconds 300
                }
            }
            if (-not $Identity) {
                throw 'Payment workload identity endpoint did not become ready.'
            }
            $Expected = 'spiffe://vajramesh.local/ns/vajrarange/sa/payment-service'
            if ($Identity.identity -ne $Expected -or $Identity.verified -ne $true -or $Identity.credential_exposed -ne $false) {
                throw 'Payment workload identity response failed verification.'
            }
            [ordered]@{
                identity = $Identity.identity
                verified = $Identity.verified
                credentialExposed = $Identity.credential_exposed
            } | ConvertTo-Json
        } finally {
            if ($Forward -and -not $Forward.HasExited) {
                Stop-Process -Id $Forward.Id
                Wait-Process -Id $Forward.Id -ErrorAction SilentlyContinue
            }
        }
    }
    'TestRuntimeSecurity' {
        $Kubectl = (Get-Command kubectl -ErrorAction Stop).Source
        $Arguments = @('--kubeconfig', $Kubeconfig, '-n', 'vajramesh-system', 'port-forward', 'service/vajramesh-control-plane', '18080:8080')
        $Forward = Start-Process -FilePath $Kubectl -ArgumentList $Arguments -WindowStyle Hidden -PassThru
        try {
            $Ready = $false
            foreach ($Attempt in 1..30) {
                try {
                    Invoke-RestMethod -Uri 'http://127.0.0.1:18080/health' -TimeoutSec 2 | Out-Null
                    $Ready = $true
                    break
                } catch {
                    Start-Sleep -Milliseconds 300
                }
            }
            if (-not $Ready) {
                throw 'Control-plane port-forward did not become ready.'
            }
            $Before = Invoke-RestMethod -Uri 'http://127.0.0.1:18080/api/v1/incidents' -TimeoutSec 2
            $BeforeEventIds = @()
            foreach ($Item in @($Before.items)) {
                $Existing = Invoke-RestMethod -Uri ("http://127.0.0.1:18080/api/v1/incidents/" + $Item.incident_id) -TimeoutSec 2
                $BeforeEventIds += @($Existing.events | Select-Object -ExpandProperty event_id)
            }
            $Probe = & kubectl --kubeconfig $Kubeconfig get pod -n vajrarange `
                -l app.kubernetes.io/name=runtime-probe `
                -o jsonpath='{.items[0].metadata.name}'
            if ($LASTEXITCODE -ne 0 -or -not $Probe) {
                throw 'Runtime probe pod was not found.'
            }
            $Decoy = & kubectl --kubeconfig $Kubeconfig exec -n vajrarange $Probe -- `
                cat /var/run/vajrarange/decoy/credential
            if ($LASTEXITCODE -ne 0 -or $Decoy -notlike 'VAJRAMESH_DECOY*') {
                throw 'The bounded decoy-file read failed.'
            }
            $Incident = $null
            foreach ($Attempt in 1..40) {
                $Items = Invoke-RestMethod -Uri 'http://127.0.0.1:18080/api/v1/incidents' -TimeoutSec 2
                foreach ($Item in @($Items.items)) {
                    $Candidate = Invoke-RestMethod -Uri ("http://127.0.0.1:18080/api/v1/incidents/" + $Item.incident_id) -TimeoutSec 2
                    $Evidence = @($Candidate.events | Where-Object {
                        $BeforeEventIds -notcontains $_.event_id -and
                        $_.source -eq 'falco' -and
                        $_.event_type -eq 'security.secret_access' -and
                        $_.attributes.identity_verified -eq $true -and
                        $_.attributes.identity_verifier -eq 'kubernetes-api'
                    })
                    if ($Evidence.Count -gt 0) {
                        $Incident = $Candidate
                        $VerifiedEvent = $Evidence[0]
                        break
                    }
                }
                if ($Incident) { break }
                Start-Sleep -Milliseconds 500
            }
            if (-not $Incident) {
                throw 'Timed out waiting for identity-verified Falco evidence.'
            }
            $Event = $VerifiedEvent
            $ExpectedIdentity = 'spiffe://vajramesh.local/ns/vajrarange/sa/runtime-probe'
            if ($Event.workload_identity -ne $ExpectedIdentity) {
                throw "Unexpected runtime workload identity: $($Event.workload_identity)"
            }
            if ($Incident.hypotheses[0].candidate -ne 'runtime-probe' -or $Incident.hypotheses[0].score -ne 0.99) {
                throw 'Identity evidence did not produce the expected root-cause rank.'
            }
            [ordered]@{
                incident = $Incident.incident_id
                event = $Event.event_id
                source = $Event.source
                identity = $Event.workload_identity
                identityVerified = $Event.attributes.identity_verified
                topCause = $Incident.hypotheses[0].candidate
                topScore = $Incident.hypotheses[0].score
            } | ConvertTo-Json
        } finally {
            if ($Forward -and -not $Forward.HasExited) {
                Stop-Process -Id $Forward.Id
                Wait-Process -Id $Forward.Id -ErrorAction SilentlyContinue
            }
        }
    }
    'TestHealthySlo' {
        $Kubectl = (Get-Command kubectl -ErrorAction Stop).Source
        $PaymentArguments = @('--kubeconfig', $Kubeconfig, '-n', 'vajrarange', 'port-forward', 'service/payment-service', '18081:8081')
        $ControlArguments = @('--kubeconfig', $Kubeconfig, '-n', 'vajramesh-system', 'port-forward', 'service/vajramesh-control-plane', '18080:8080')
        $PaymentForward = Start-Process -FilePath $Kubectl -ArgumentList $PaymentArguments -WindowStyle Hidden -PassThru
        $ControlForward = Start-Process -FilePath $Kubectl -ArgumentList $ControlArguments -WindowStyle Hidden -PassThru
        try {
            $Ready = $false
            foreach ($Attempt in 1..30) {
                try {
                    Invoke-RestMethod -Uri 'http://127.0.0.1:18081/health' -TimeoutSec 1 | Out-Null
                    Invoke-RestMethod -Uri 'http://127.0.0.1:18080/health' -TimeoutSec 1 | Out-Null
                    $Ready = $true
                    break
                } catch {
                    Start-Sleep -Milliseconds 300
                }
            }
            if (-not $Ready) {
                throw 'Payment/control-plane port-forwards did not become ready.'
            }
            $Before = Invoke-RestMethod -Uri 'http://127.0.0.1:18080/api/v1/incidents' -TimeoutSec 2
            $BeforeIds = @($Before.items | Select-Object -ExpandProperty incident_id)
            $Checkout = Invoke-RestMethod -Uri 'http://127.0.0.1:18081/checkout?scenario=healthy' -TimeoutSec 5
            Start-Sleep -Seconds 3
            $After = Invoke-RestMethod -Uri 'http://127.0.0.1:18080/api/v1/incidents' -TimeoutSec 2
            $NewIncidents = @($After.items | Where-Object { $BeforeIds -notcontains $_.incident_id })
            if ($NewIncidents.Count -ne 0) {
                throw "Healthy checkout unexpectedly created $($NewIncidents.Count) incident(s)."
            }
            [ordered]@{
                checkoutStatus = $Checkout.status
                trace = $Checkout.trace_id
                newIncidentCount = $NewIncidents.Count
                result = 'within_slo'
            } | ConvertTo-Json
        } finally {
            foreach ($Forward in @($PaymentForward, $ControlForward)) {
                if ($Forward -and -not $Forward.HasExited) {
                    Stop-Process -Id $Forward.Id
                    Wait-Process -Id $Forward.Id -ErrorAction SilentlyContinue
                }
            }
        }
    }
    'TestPaymentIncident' {
        $Kubectl = (Get-Command kubectl -ErrorAction Stop).Source
        $PaymentArguments = @('--kubeconfig', $Kubeconfig, '-n', 'vajrarange', 'port-forward', 'service/payment-service', '18081:8081')
        $ControlArguments = @('--kubeconfig', $Kubeconfig, '-n', 'vajramesh-system', 'port-forward', 'service/vajramesh-control-plane', '18080:8080')
        $PaymentForward = Start-Process -FilePath $Kubectl -ArgumentList $PaymentArguments -WindowStyle Hidden -PassThru
        $ControlForward = Start-Process -FilePath $Kubectl -ArgumentList $ControlArguments -WindowStyle Hidden -PassThru
        try {
            $Ready = $false
            foreach ($Attempt in 1..30) {
                try {
                    $PaymentHealth = Invoke-RestMethod -Uri 'http://127.0.0.1:18081/health' -TimeoutSec 1
                    $ControlHealth = Invoke-RestMethod -Uri 'http://127.0.0.1:18080/health' -TimeoutSec 1
                    $Ready = $true
                    break
                } catch {
                    Start-Sleep -Milliseconds 300
                }
            }
            if (-not $Ready) {
                throw 'Payment/control-plane port-forwards did not become ready.'
            }
            $ExistingIncidents = Invoke-RestMethod -Uri 'http://127.0.0.1:18080/api/v1/incidents' -TimeoutSec 2
            $ExistingIncidentIds = @($ExistingIncidents.items | Select-Object -ExpandProperty incident_id)
            try {
                Invoke-RestMethod -Uri 'http://127.0.0.1:18081/checkout?scenario=bad_release' -TimeoutSec 5 | Out-Null
            } catch {
                if (-not $_.Exception.Response -or [int]$_.Exception.Response.StatusCode -ne 503) {
                    throw
                }
            }
            $Incident = $null
            foreach ($Attempt in 1..30) {
                $Incidents = Invoke-RestMethod -Uri 'http://127.0.0.1:18080/api/v1/incidents' -TimeoutSec 2
                $NewIncidents = @($Incidents.items | Where-Object { $ExistingIncidentIds -notcontains $_.incident_id })
                if ($NewIncidents.Count -gt 0) {
                    $Latest = $NewIncidents[0]
                    $Candidate = Invoke-RestMethod -Uri ("http://127.0.0.1:18080/api/v1/incidents/" + $Latest.incident_id) -TimeoutSec 2
                    $CandidateSources = @($Candidate.events | Select-Object -ExpandProperty source -Unique)
                    if (@($Candidate.events).Count -ge 4 -and $CandidateSources -contains 'opentelemetry-collector') {
                        $Incident = $Candidate
                        break
                    }
                }
                Start-Sleep -Milliseconds 500
            }
            if (-not $Incident) {
                throw 'Timed out waiting for Collector-backed trace and metric evidence.'
            }
            $Sources = @($Incident.events | Select-Object -ExpandProperty source -Unique)
            $MetricEvents = @($Incident.events | Where-Object { $_.attributes.metric_name })
            $MetricEventTypes = @($MetricEvents | Select-Object -ExpandProperty event_type -Unique)
            if ($Incident.hypotheses[0].candidate -ne 'payment-service') {
                throw "Unexpected top cause: $($Incident.hypotheses[0].candidate)"
            }
            if ($Sources -notcontains 'opentelemetry-collector') {
                throw 'Incident does not contain OpenTelemetry Collector evidence.'
            }
            foreach ($ExpectedType in @('slo.breached', 'metric.error_rate_high')) {
                if ($MetricEventTypes -notcontains $ExpectedType) {
                    throw "SLO evaluator did not produce $ExpectedType evidence."
                }
            }
            $RemediationBody = [ordered]@{
                agent = 'remediation-agent'
                requested_action = 'gitops_rollback'
                target = 'vajrarange/payment-service'
                target_revision = 'last-known-good'
                evidence = @($Incident.hypotheses[0].evidence)
                confidence = $Incident.hypotheses[0].score
            } | ConvertTo-Json
            $Remediation = Invoke-RestMethod -Method Post -Uri ("http://127.0.0.1:18080/api/v1/incidents/" + $Incident.incident_id + '/remediations') -ContentType 'application/json' -Body $RemediationBody
            $Approved = Invoke-RestMethod -Method Post -Uri ("http://127.0.0.1:18080/api/v1/remediations/" + $Remediation.remediation_id + '/approve') -ContentType 'application/json' -Body '{"actor":"m1-lab-approver"}'
            $Verified = Invoke-RestMethod -Method Post -Uri ("http://127.0.0.1:18080/api/v1/remediations/" + $Remediation.remediation_id + '/verify') -ContentType 'application/json' -Body '{"actor":"verification-agent","recovered":true}'
            $Incident = Invoke-RestMethod -Uri ("http://127.0.0.1:18080/api/v1/incidents/" + $Incident.incident_id) -TimeoutSec 2
            [ordered]@{
                paymentHealth = $PaymentHealth.status
                controlPlaneHealth = $ControlHealth.status
                incident = $Incident.incident_id
                status = $Incident.status
                eventCount = @($Incident.events).Count
                metricEventCount = $MetricEvents.Count
                metricEventTypes = $MetricEventTypes
                topCause = $Incident.hypotheses[0].candidate
                topScore = $Incident.hypotheses[0].score
                sources = $Sources
                trace = $Incident.events[0].trace_id
                policyVerdict = $Remediation.decision.verdict
                gitopsBranch = $Approved.gitops_branch
                remediationStatus = $Verified.status
            } | ConvertTo-Json
        } finally {
            foreach ($Forward in @($PaymentForward, $ControlForward)) {
                if ($Forward -and -not $Forward.HasExited) {
                    Stop-Process -Id $Forward.Id
                    Wait-Process -Id $Forward.Id -ErrorAction SilentlyContinue
                }
            }
        }
    }
}

if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}
