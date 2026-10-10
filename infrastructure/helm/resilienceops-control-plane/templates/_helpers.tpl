{{- define "resilienceops.labels" -}}
app.kubernetes.io/part-of: resilienceops
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" }}
{{- end }}

{{- define "resilienceops.controlPlaneLabels" -}}
{{ include "resilienceops.labels" . }}
app.kubernetes.io/name: resilienceops-control-plane
{{- end }}

{{- define "resilienceops.opaLabels" -}}
{{ include "resilienceops.labels" . }}
app.kubernetes.io/name: resilienceops-opa
{{- end }}
