param(
    [Parameter(Position = 0)]
    [ValidateSet('Status', 'ApplyFoundation', 'DeployControlPlane', 'TestControlPlane', 'DeployOtelPipeline', 'DeployPayment', 'TestHealthySlo', 'TestPaymentIncident')]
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
