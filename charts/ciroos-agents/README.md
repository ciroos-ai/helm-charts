# Ciroos Agent Helm Chart

This Helm chart deploys the Ciroos agent suite into a managed Kubernetes cluster, enabling comprehensive observability, monitoring, and GitOps tracking.

## Prerequisites

**Before installation**, you must register your cluster with Ciroos to obtain the required credentials and configuration values:

```yaml
# Required values from Ciroos cluster registration
clusterNamespace: "your-cluster-namespace"  # Project/organization namespace
clusterName: "your-cluster-name"            # Unique cluster identifier
ingressFqdn: "api.ciroos.example.com"       # Ciroos platform ingress FQDN
ciroosIngressUrl: "https://api.ciroos.example.com"  # Full platform URL
ciroosDockerconfigjson: "base64-encoded-dockerconfig"  # Registry credentials
ciroosCaCrt: "base64-encoded-ca-cert"       # Platform CA certificate
ciroosTlsCrt: "base64-encoded-tls-cert"     # Client TLS certificate
ciroosTlsKey: "base64-encoded-tls-key"      # Client TLS private key

To register your cluster and obtain these values:
1. Log in to the Ciroos platform
2. Navigate to Cluster Management
3. Click "Register New Cluster"
4. Download the generated values.yaml file

Components

Mandatory Agents (always deployed)
┌────────────────────────┬─────────────────────────────────────────────────────────────────┐
│         Agent          │                             Purpose                             │
├────────────────────────┼─────────────────────────────────────────────────────────────────┤
│ eventrouter-controller │ Routes and filters Kubernetes events based on rules             │
├────────────────────────┼─────────────────────────────────────────────────────────────────┤
│ beacon                 │ Agent heartbeat and cluster identity management                 │
├────────────────────────┼─────────────────────────────────────────────────────────────────┤
│ vector                 │ High-performance data pipeline for telemetry forwarding         │
├────────────────────────┼─────────────────────────────────────────────────────────────────┤
│ insight                │ Detect unused resources                                         │
└────────────────────────┴─────────────────────────────────────────────────────────────────┘

Optional Agents (can be disabled)
┌──────────────────────────────────────┬──────────────────────────────────────────────┬──────────────────────────────────────────────────┐
│                Agent                 │                   Purpose                    │              Disable Flag                        │
├──────────────────────────────────────┼──────────────────────────────────────────────┼──────────────────────────────────────────────────┤
│ otelcollector                        │ OpenTelemetry metrics collection             │ otelcollector.enabled: false                     │
├──────────────────────────────────────┼──────────────────────────────────────────────┼──────────────────────────────────────────────────┤
│ ebpf-topo-coll                       │ eBPF network topology collection (DaemonSet) │ ebpfTopoColl.enabled: false                      │
├──────────────────────────────────────┼──────────────────────────────────────────────┼──────────────────────────────────────────────────┤
│ source-repository-watcher-controller │ GitOps state monitoring (ArgoCD/Flux)        │ sourceRepositoryWatcherController.enabled: false │
└──────────────────────────────────────┴──────────────────────────────────────────────┴──────────────────────────────────────────────────┘

RBAC Hardening

On clusters managed through the `ciroos` chart, beacon's permissions are chosen by Ciroos: they are restricted when your organization has the `restricted_rbac: true` policy (see [Restricted RBAC](../ciroos/README.md#restricted-rbac)). The option below applies when you install this chart directly.

By default, beacon is granted `get/list/watch` on every resource in the cluster (`apiGroups: ['*'], resources: ['*']`), which implicitly includes cluster-wide read access to Secrets. If your security posture does not allow this, set:

# values.yaml
beacon:
  readAllResources: false

Disabling this flag removes the wildcard rule entirely, so beacon can no longer read Secrets (or any resource type) cluster-wide. Beacon retains `get/list/watch` on pods only. Any beacon feature that relies on reading other resource types (e.g. Deployments, Nodes, NetworkPolicies) will lose visibility into those resources when this flag is disabled. **It is then the user's responsibility to grant beacon whichever additional RBAC it needs to run investigations** — the chart will not do this for you once the wildcard is turned off.

> **Also disable `sourceRepositoryWatcherController` when you restrict RBAC.** The source repository watcher needs
> cluster-wide `get/list/watch` on **Secrets** (Argo CD and Flux keep their repository credentials and cluster
> registrations in Secrets), plus access to the Argo CD and Flux source resources. Restricted RBAC can't grant that, so
> leaving the controller enabled either defeats the purpose of the restriction or, when the installer doesn't hold those
> permissions, makes the install fail Kubernetes' RBAC self-escalation check. Set both:
>
> ```yaml
> # values.yaml
> beacon:
>   readAllResources: false
> sourceRepositoryWatcherController:
>   enabled: false
> ```
>
> On clusters managed through the `ciroos` chart, Ciroos skips the source repository watcher for you when the
> organization has the `restricted_rbac: true` policy.

### Example: granting beacon investigation permissions manually

Beacon's investigation tooling (resource description, workload inspection, best-practices auditing) reads a range of resource types beyond pods — Deployments, Services, ConfigMaps, Nodes, NetworkPolicies, RBAC objects, and more. It also has a `secrets` "describe" capability, which is deliberately **excluded** from the example below — if you're disabling `readAllResources` specifically to keep beacon away from Secrets, don't add `secrets` back into this grant.

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: beacon-investigation
rules:
- apiGroups: [""]
  resources: ["services", "endpoints", "configmaps", "persistentvolumeclaims", "persistentvolumes", "nodes", "serviceaccounts"]
  verbs: ["get", "list", "watch"]
- apiGroups: ["apps"]
  resources: ["deployments", "replicasets", "daemonsets", "statefulsets"]
  verbs: ["get", "list", "watch"]
- apiGroups: ["batch"]
  resources: ["jobs", "cronjobs"]
  verbs: ["get", "list", "watch"]
- apiGroups: ["autoscaling"]
  resources: ["horizontalpodautoscalers"]
  verbs: ["get", "list", "watch"]
- apiGroups: ["networking.k8s.io"]
  resources: ["ingresses", "ingressclasses", "networkpolicies"]
  verbs: ["get", "list", "watch"]
- apiGroups: ["policy"]
  resources: ["poddisruptionbudgets"]
  verbs: ["get", "list", "watch"]
- apiGroups: ["rbac.authorization.k8s.io"]
  resources: ["roles", "rolebindings", "clusterroles", "clusterrolebindings"]
  verbs: ["get", "list", "watch"]
- apiGroups: ["storage.k8s.io"]
  resources: ["storageclasses"]
  verbs: ["get", "list", "watch"]
- apiGroups: ["admissionregistration.k8s.io"]
  resources: ["validatingwebhookconfigurations", "mutatingwebhookconfigurations"]
  verbs: ["get", "list", "watch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: beacon-investigation
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: beacon-investigation
subjects:
- kind: ServiceAccount
  name: beacon-sa
  namespace: ciroos-agent  # the namespace you installed this chart into
```

Trim the resource list above to whatever your investigations actually need — none of it is required by beacon to start up or send heartbeats; it only affects what beacon can describe/inspect during an investigation.

### Example: granting extra RBAC through the chart

Instead of creating the `ClusterRole`/`ClusterRoleBinding` above by hand, you can supply the same rules through the chart itself:

```yaml
# values.yaml
extraClusterRoleRules:
- apiGroups: [""]
  resources: ["services", "endpoints", "configmaps", "persistentvolumeclaims", "persistentvolumes", "nodes", "serviceaccounts"]
  verbs: ["get", "list", "watch"]
```

`extraClusterRoleRules` is empty by default (no-op) and independent of `namespaceScoped` — it's always cluster-wide. When set, the chart creates a `beacon-extra-permission` ClusterRole with these rules and a `beacon-extra-binding` ClusterRoleBinding granting it to `beacon-sa` in the release namespace. This is the preferred way to extend beacon's permissions when `beacon.readAllResources: false` doesn't cover everything you need, without maintaining a separate manifest outside the chart.

### Example: granting namespace-scoped RBAC through the chart

`extraClusterRoleRules` is always cluster-wide. To grant beacon access to a resource in the release namespace only (for example Secrets in `ciroos-agent`), use `beacon.namespacedReadRules`:

```yaml
# values.yaml
beacon:
  readAllResources: false
  namespacedReadRules:
  - apiGroups: [""]
    resources: ["secrets"]
    verbs: ["get", "list", "watch"]
```

`beacon.namespacedReadRules` is empty by default (no-op) and is only honored when `beacon.readAllResources` is `false` — with `readAllResources: true`, beacon already has the read access. When set, the chart creates a `beacon-namespaced-role` Role and a `beacon-namespaced-rolebinding` RoleBinding granting these rules to `beacon-sa` in the release namespace. Please NOTE that it is independent of `namespaceScoped`.

beacon also creates and deletes Pods by default (for diagnostics). To remove that permission as well:

beacon:
  managePods: false

Beacon can hide secret-bearing fields in the output of its Kubernetes tools. Redaction is off by default. To enable it, set the two lists; the chart passes them to beacon as `BEACON_REDACTION__JSON_PATHS` and `BEACON_REDACTION__DESCRIBE_VALUE_BLOCKS`:

beacon:
  redaction:
    jsonPaths:
      - "$..env[*].value"
      - "$..annotations['kubectl.kubernetes.io/last-applied-configuration']"
    describeValueBlocks:
      - "Environment"
      - "kubectl.kubernetes.io/last-applied-configuration"

`jsonPaths` are JSONPath expressions (RFC 9535) for JSON and YAML output. `describeValueBlocks` are the `describe` blocks whose values are hidden. Once redaction is on, `execute_k8s_command` refuses the commands it cannot redact.

Disabling `sourceRepositoryWatcherController` (see table above) also removes its own direct, cluster-wide `get/list/watch` on Secrets.

Installation

# Install with values obtained from cluster registration
helm install ciroos-agent ciroos/ciroos-agents \
  --namespace ciroos-agent \
  --create-namespace \
  -f values.yaml

# Or install with inline values
helm install ciroos-agent ciroos/ciroos-agents \
  --namespace ciroos-agent \
  --create-namespace \
  --set global.clusterName=my-cluster \
  --set global.clusterNamespace=production \
  --set ingressFqdn=api.ciroos.example.com

Disable Optional Components

# values.yaml
otelcollector:
  enabled: false

ebpfTopoColl:
  enabled: false

sourceRepositoryWatcherController:
  enabled: false


## sveltos-agent and HealthChecks

By default the chart deploys `sveltos-agent` (Deployment `sveltos-agent-manager`) together with the Sveltos CRDs it
needs (`healthchecks`, `healthcheckreports`, `debuggingconfigurations`) and a set of HealthChecks (image pull errors,
CrashLoopBackOff, failed scheduling, sandbox/container creation errors, OOM kills, pending PVCs, CoreDNS without ready
endpoints and ArgoCD applications in Unknown state). The agent runs standalone with `--run-mode=do-not-send-reports`:
when a HealthCheck finds a degraded resource it raises a Kubernetes Event (reason `sveltos`) on it, and
`pod-sveltos-healthcheck-alert` turns that Event into a Ciroos alert. This is the same signal clusters registered
through the `ciroos` chart get.

| Value | Default | Effect |
|---|---|---|
| `sveltosAgent.enabled` | `true` | Deploys the agent, its RBAC, CRDs and HealthChecks. `false` removes all of them. |
| `sveltosAgent.healthChecks.enabled` | `true` | Deploys the bundled HealthChecks. |
| `sveltosAgent.image.*`, `resources`, `evaluationInterval` | see `values.yaml` | Agent image and sizing. |

Notes:

- The agent ClusterRole grants read access to workloads and cluster config, **not Secrets**. The `argoproj.io`
  `applications` rule and the ArgoCD HealthCheck are only rendered when `beacon.readAllResources` is `true`.
- The three Sveltos CRDs are regular release resources, so `helm upgrade` updates them and `sveltosAgent.enabled=false`
  removes them (which also removes the HealthChecks). The HealthChecks are `post-install`/`post-upgrade` hooks, because
  Helm cannot create a custom resource in the same step as its CRD. Hook resources are not tracked by the release, so
  `sveltosAgent.healthChecks.enabled=false` on its own leaves already-created HealthChecks in place
  (`kubectl delete healthchecks --all`).
- If Sveltos is already installed on the cluster, the install fails with a message naming the conflicting CRD. Set
  `sveltosAgent.enabled=false` in that case. The uninstaller never touches Sveltos objects in that case either.
- Do not combine this with the `ciroos` chart on the same cluster: it deploys its own agent. Set
  `sveltosAgent.enabled=false` before moving a cluster to the managed flow.
- With `namespaceScoped: true` the agent is not deployed (it needs cluster-wide CRDs and RBAC).
- When the bundled HealthChecks are deployed (`sveltosAgent.enabled` and `sveltosAgent.healthChecks.enabled`, not
  `namespaceScoped`), the native-event alerts for the same causes are **not** deployed, so a failure triggers one
  investigation instead of two. This matches clusters registered through the `ciroos` chart. The skipped alerts are
  `crash-loop-backoff-alert`, `image-pull-backoff-alert`, `image-pull-error-alert`, `oom-killed-alert`,
  `pod-sandbox-creation-error-alert`, `pod-scheduling-failure-alert`, `critical-event-alert` and
  `pod-eviction-alert`. `pod-eviction-alert` has no HealthCheck equivalent, so evictions are no longer alerted on
  unless you set `sveltosAgent.healthChecks.enabled=false`.

## Uninstalling

`helm uninstall` runs the `ciroos-uninstall` Job (a `post-delete` hook, in the `default` namespace, enabled by
`uninstaller.enabled`). Helm removes the release's own resources; the Job removes what Helm leaves behind: the Ciroos
CRDs shipped in `crds/` together with their resources, the Sveltos CRDs and HealthChecks, the Sveltos RBAC, and the
`ciroos-agent` namespace. It runs with a narrow ClusterRole (delete on namespaces, ClusterRoles/Bindings and CRDs, and on
the resources of the Ciroos and Sveltos groups), created as part of the same hook and removed when it finishes.

- The `default` namespace is used because the Job removes the `ciroos-agent` namespace and cannot run inside it. The
  release pull secret does not exist there: if the uninstaller image needs credentials, set
  `uninstaller.imagePullSecrets` to a Secret in `default`.
- With `sveltosAgent.enabled=false` the Job is started with `--skip-projectsveltos=true`, so Sveltos objects of your own
  installation are left alone.
- It is not deployed with `namespaceScoped: true`, which cannot grant it cluster-wide permissions.
- Known gap: the uninstaller image tagged in `values.yaml` only removes the `lib.ciroos.ai` group, so the
  `workloadsources.source.ciroos.ai` CRD stays after `helm uninstall` (`kubectl delete crd workloadsources.source.ciroos.ai`).
  The chart already grants the Job permissions on `source.ciroos.ai`, so this goes away once the image is rebuilt to
  match every `*.ciroos.ai` group.
