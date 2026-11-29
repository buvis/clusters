# Kyverno: legacy policies block chart 3.10 (2026-11-29)

## State

- Chart pinned at 3.9.2 (Kyverno 1.19.2) in
  `cluster-home/operations/kube-tools/kyverno/helmrelease.yaml`.
- Renovate held below 3.10.0 in `.github/renovate/allowedVersions.json`.
- Chart 3.10 (Kyverno 1.20) refuses to install while any `kyverno.io`
  ClusterPolicy, Policy, CleanupPolicy or PolicyException exists, and 1.20 no
  longer executes them. The override
  `upgrade.acknowledgeLegacyPoliciesNotEnforced=true` would silently stop
  every policy below.
- The failed 3.10.0 upgrade (Renovate, 2026-11-11) left the `kyverno`
  HelmRelease not ready. `authentik` depends on it and about 20 releases
  depend on `authentik`, so nothing reconciled for 17 days.

## What must move to `policies.kyverno.io`

The target CRDs (`mutatingpolicies`, `generatingpolicies`,
`validatingpolicies`, `policyexceptions`, served as v1) already exist on the
cluster under 1.19.2, so each policy can be migrated and proven before the
chart moves.

| Policy | Type | Hard part |
|---|---|---|
| `add-vpn-sidecar` | mutate Deployment/StatefulSet | Conditional strategic-merge on a pod-template annotation. A miss means an app egresses without the VPN kill switch. |
| `inject-timezone` | mutate Pod | `(name): "*"` anchor patches every container. |
| `remove-cpu-limits` | mutate Pod | `foreach` with JSON patch, plus the `gluetun` exception. |
| `add-authentik-ingress-annotations` | mutate Ingress | `+()` add-if-absent anchors, host taken from the request. |
| `snapshot-cronjob-controller` | generate CronJob per PVC | `synchronize`, owner references, JMESPath-built affinity. Guards every Kopia backup. |
| `validate-one-ingress-host` | validate Ingress | Simple. |
| `authentik-outpost-multi-host` | PolicyException | Depends on the validate policy's new name. |

## Why this is not a PRD yet

The CEL forms of the two risky policies (VPN sidecar, snapshot generator) are
not known well enough to write acceptance criteria that a headless run can
check. Next step: `/spike` one mutate and the generate policy in a scratch
namespace against the live 1.19.2, then `/elicit-requirements` and
`/create-prd`.

Guard rails for that work:

- Run old and new side by side on a test namespace first; never delete a
  legacy policy before its replacement is proven on a real workload.
- Deleting `snapshot-cronjob-controller` with `synchronize: true` may delete
  the 19 generated CronJobs. Check before removing it.
- A generate rule's `context` is immutable in 1.19 (admission denies the
  edit); only `generate.data` can change, and existing targets are not
  re-synced on a policy edit.

## Known defect left in place

`snapshot.home.arpa/ignoreAffinity` does nothing: the expression
`nodeAffinity.ignored && [] || nodeAffinity.labels` returns the labels on
both branches (an empty list is falsy in JMESPath). No PVC uses the label
today. Fix it during the migration.
