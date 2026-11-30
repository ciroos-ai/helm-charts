{{/*
Expand the name of the chart.
*/}}
{{- define "ciroos-agents.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "ciroos-agents.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "ciroos-agents.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "ciroos-agents.labels" -}}
helm.sh/chart: {{ include "ciroos-agents.chart" . }}
{{ include "ciroos-agents.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "ciroos-agents.selectorLabels" -}}
app.kubernetes.io/name: {{ include "ciroos-agents.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "ciroos-agents.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "ciroos-agents.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
Read-only RBAC rules granting beacon visibility into workloads and cluster
config, for use when beacon.readAllResources is disabled. Excludes Secrets.
*/}}
{{- define "ciroos-agents.beaconReadRules" -}}
- apiGroups:
  - ""
  resources:
  - bindings
  - componentstatuses
  - configmaps
  - endpoints
  - events
  - limitranges
  - namespaces
  - nodes
  - persistentvolumeclaims
  - persistentvolumeclaims/status
  - persistentvolumes
  - persistentvolumes/status
  - pods
  - pods/log
  - pods/status
  - podtemplates
  - replicationcontrollers
  - replicationcontrollers/scale
  - replicationcontrollers/status
  - resourcequotas
  - resourcequotas/status
  - serviceaccounts
  - services
  - services/status
  verbs:
  - get
  - list
  - watch
- apiGroups:
  - apps
  - batch
  - extensions
  - networking.k8s.io
  - storage.k8s.io
  - rbac.authorization.k8s.io
  - apiextensions.k8s.io
  resources:
  - "*"
  verbs:
  - get
  - list
  - watch
- apiGroups:
  - source.ciroos.ai
  resources:
  - workloadsources
  verbs:
  - get
  - list
  - watch
{{- end }}

{{/*
Renders "true" when sveltos-agent and its bundled HealthChecks are deployed, empty otherwise. In that case the
HealthChecks raise the events for pod failures (image pull, CrashLoopBackOff, scheduling, sandbox/container
creation, OOM) and the native-event alerts for the same causes are not deployed, like on clusters registered
through the ciroos chart.
*/}}
{{- define "ciroos-agents.sveltosHealthChecksActive" -}}
{{- if and .Values.sveltosAgent.enabled (not .Values.namespaceScoped) .Values.sveltosAgent.healthChecks.enabled -}}
true
{{- end -}}
{{- end }}

{{/*
Fails the render when a Sveltos CRD that the sveltos-agent block creates already exists and is not owned by this
release (for example, Sveltos is already installed on the cluster). Arguments: dict "ctx" <root context> "name" <crd name>.
lookup returns nothing under `helm template` / `--dry-run=client`, so the check is skipped there.
*/}}
{{- define "ciroos-agents.sveltosCRDCheck" -}}
{{- $crd := lookup "apiextensions.k8s.io/v1" "CustomResourceDefinition" "" .name -}}
{{- if $crd -}}
{{- $owner := index (default dict $crd.metadata.annotations) "meta.helm.sh/release-name" | default "" -}}
{{- if ne $owner .ctx.Release.Name -}}
{{- fail (printf "CRD %s already exists and is not managed by release %q. Sveltos (or another release) is already installed on this cluster. Set sveltosAgent.enabled=false to skip deploying sveltos-agent and its CRDs." .name .ctx.Release.Name) -}}
{{- end -}}
{{- end -}}
{{- end }}
