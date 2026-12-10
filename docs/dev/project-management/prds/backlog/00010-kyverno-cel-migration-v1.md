---
design: skip
default_model: opus
model_tier_rationale: destructive blast radius - the cut-over deletes and regenerates the 19 Kopia snapshot CronJobs on the live cluster, and the chart upgrade can stall every dependent HelmRelease
---

# Kyverno legacy policies to CEL, then chart 3.10

Source: `docs/dev/project-management/spikes/kyverno-cel/SPEC.md` (runs 1 and 2, observed on live Kyverno 1.19.2) and `docs/dev/project-management/notes/kyverno-cel-migration.md`. Spike reference: `docs/dev/project-management/spikes/kyverno-cel/`. Its `final/` files are offline-tested prototypes for each policy. Delete the spike in the last task.

## Overview

### Problem Statement

Kyverno chart 3.10 (Kyverno 1.20) refuses to install while any `kyverno.io` ClusterPolicy, Policy, CleanupPolicy or PolicyException exists, and 1.20 no longer runs them. The cluster has five legacy ClusterPolicies and one legacy PolicyException. So the chart is pinned at 3.9.2 in `cluster-home/operations/kube-tools/kyverno/helmrelease.yaml` and Renovate is held below 3.10.0 in `.github/renovate/allowedVersions.json`. The failed 3.10.0 upgrade on 2026-11-11 blocked all Flux reconciliation for 17 days.

### Target Users

The cluster operator. Every Pod (timezone, CPU limits), every Authentik-protected Ingress, and the 19 Kopia snapshot CronJobs depend on these policies.

### Success Metrics

- `kubectl get clusterpolicies.kyverno.io,policies.kyverno.io,cleanuppolicies.kyverno.io,clustercleanuppolicies.kyverno.io,policyexceptions.kyverno.io -A` returns no objects.
- HelmRelease `kube-tools/kyverno` is Ready on chart `3.10.0`.
- The set of CronJob names labeled `generate.kyverno.io/policy-name=snapshot-cronjob-controller` equals the set recorded before the cut-over (19 names on 2026-12-08).
- `bash cluster-home/tests/kyverno-cel.sh` exits 0.

## Functional Decomposition

### Capability: Pod and Ingress admission policies

#### Feature: inject-timezone MutatingPolicy
- **Description**: Adds the k8tz init container, the `timezone` emptyDir, `TZ` env and the two zoneinfo mounts to every new Pod.
- **Inputs**: Pod CREATE outside `kube-system` and `kube-tools`.
- **Outputs**: JSONPatch, text in `spikes/kyverno-cel/final/inject-timezone.yaml`.
- **Behavior**: Skips a Pod that already has init container `provide-timezone` (match condition, makes it safe beside the legacy policy). It keeps a container's existing `TZ` env and any existing mount at the same mountPath. The legacy strategic merge overwrote them. This deviation is intended: a duplicate mountPath would make the API server reject the Pod. `${TIMEZONE}` stays literal in the file for Flux postBuild substitution.

#### Feature: remove-cpu-limits MutatingPolicy
- **Description**: Removes `resources.limits.cpu` from every container except one named `gluetun`, and from every init container.
- **Inputs**: Pod CREATE outside `kube-system` and `kube-tools`.
- **Outputs**: JSONPatch `remove` ops, text in `spikes/kyverno-cel/final/remove-cpu-limits.yaml`.
- **Behavior**: Filters on `c.?resources.?limits.?cpu.hasValue()`, so it is idempotent beside the legacy policy (observed in spike run 1).

#### Feature: add-authentik-ingress-annotations MutatingPolicy
- **Description**: Adds the four nginx auth annotations to an Ingress annotated `authentik.home.arpa/enabled: "true"`.
- **Inputs**: Ingress CREATE or UPDATE.
- **Outputs**: JSONPatch `add` ops, text in `spikes/kyverno-cel/final/add-authentik-ingress-annotations.yaml`.
- **Behavior**: Adds only the annotations that are absent, like the legacy `+()` anchors. The `auth-signin` host is `object.spec.rules[0].host`.

#### Feature: validate-one-ingress-host ValidatingPolicy
- **Description**: Audits an Ingress CREATE with more than one `rules[].host`.
- **Inputs**: Ingress CREATE.
- **Outputs**: Audit result with message `An Ingress resource may only contain a single host entry.`
- **Behavior**: `validationActions: [Audit]`. A match condition skips `security/ak-outpost-*`. This replaces PolicyException `authentik-outpost-multi-host`, which never took effect: the admission controller runs with `--enablePolicyException=false`. No `policies.kyverno.io` PolicyException is created.

### Capability: Snapshot CronJob generation

#### Feature: snapshot-cronjob-controller GeneratingPolicy
- **Description**: Generates CronJob `<ns>-<pvc>-snapshot` for each PVC labeled `snapshot.home.arpa/enabled: "true"` with `app.kubernetes.io/name` and `app.kubernetes.io/instance`.
- **Inputs**: PVC CREATE or UPDATE.
- **Outputs**: CronJob, text in `spikes/kyverno-cel/final/snapshot-cronjob-controller.yaml`, same spec as the legacy policy.
- **Behavior**: `template` with `interpolate: cel` and `(( ))` placeholders; `$((` in the shell is written `$\((`. Synchronize on: a PVC label change updates the CronJob in place, a manual CronJob edit is reverted. `generateExisting` on: creating the policy builds the CronJobs for existing PVCs within seconds. `orphanDownstreamOnPolicyDelete` on. `snapshot.home.arpa/ignoreAffinity: "true"` now drops the affinity (fixes the legacy defect). Accepted gap: removing `snapshot.home.arpa/enabled` leaves the CronJob in place; delete it by hand (recorded in the policy description and the migration note).

#### Feature: Snapshot cut-over
- **Description**: Replaces the legacy generator without losing a CronJob.
- **Inputs**: Live cluster, Flux.
- **Outputs**: The same 19 CronJob names, now generated by the CEL policy.
- **Behavior**: The CEL policy does not adopt a CronJob that already exists, even with server-side apply (spike run 1). So the legacy policy and its CronJobs go first, in their own pushed commit, and the CEL policy follows in a second pushed commit. Run outside 02:00-04:00 Europe/Berlin (the 03:00 schedule).

### Capability: Chart upgrade

#### Feature: Lift the pin and the Renovate hold
- **Description**: Moves the chart to `3.10.0` and removes the Renovate rule that holds it.
- **Inputs**: No legacy Kyverno objects remain.
- **Outputs**: HelmRelease on 3.10.0; Renovate free to propose later versions.
- **Behavior**: Only after the Success Metrics' legacy-object check returns nothing.

## Structural Decomposition

### Repository Structure

```
cluster-home/
├── operations/kube-tools/kyverno/
│   ├── helmrelease.yaml                              # Maps to: Lift the pin
│   └── policies/
│       ├── inject-timezone.yaml                      # Maps to: inject-timezone MutatingPolicy
│       ├── remove-cpu-limits.yaml                    # Maps to: remove-cpu-limits MutatingPolicy
│       ├── add-authentik-ingress-annotations.yaml    # Maps to: add-authentik-ingress-annotations MutatingPolicy
│       ├── validate-one-ingress-host.yaml            # Maps to: validate-one-ingress-host ValidatingPolicy
│       ├── exception-authentik-outpost.yaml          # deleted
│       └── create-backup-jobs.yaml                   # Maps to: snapshot-cronjob-controller GeneratingPolicy
└── tests/
    ├── kyverno-cel.sh                                # offline policy test
    └── kyverno-cel/
        ├── pod.yaml
        ├── ingress.yaml
        └── pvc.yaml
.github/renovate/allowedVersions.json                 # Maps to: Lift the Renovate hold
CHANGELOG.md
docs/dev/project-management/notes/kyverno-cel-migration.md
docs/dev/project-management/notes/follow-ups-2026-11-29.md
docs/dev/project-management/spikes/kyverno-cel/       # deleted in the last task
```

### Module: Policies
- **Maps to capability**: Pod and Ingress admission policies; Snapshot CronJob generation
- **Responsibility**: The `policies.kyverno.io/v1` objects applied by Flux Kustomization `kyverno-policies` (path `./cluster-home/operations/kube-tools/kyverno/policies`, postBuild substitution from `cluster-secret-vars` and `cluster-config`).
- **Location**: `cluster-home/operations/kube-tools/kyverno/policies/inject-timezone.yaml`, `cluster-home/operations/kube-tools/kyverno/policies/remove-cpu-limits.yaml`, `cluster-home/operations/kube-tools/kyverno/policies/add-authentik-ingress-annotations.yaml`, `cluster-home/operations/kube-tools/kyverno/policies/validate-one-ingress-host.yaml`, `cluster-home/operations/kube-tools/kyverno/policies/create-backup-jobs.yaml`, `cluster-home/operations/kube-tools/kyverno/policies/exception-authentik-outpost.yaml`
- **Exports**:
  - MutatingPolicy `inject-timezone`, `remove-cpu-limits`, `add-authentik-ingress-annotations`
  - ValidatingPolicy `validate-one-ingress-host`
  - GeneratingPolicy `snapshot-cronjob-controller`
- New symbols: `orphanDownstreamOnPolicyDelete`, `matchConstraints.namespaceSelector`

### Module: Offline test
- **Maps to capability**: Pod and Ingress admission policies; Snapshot CronJob generation
- **Responsibility**: Runs `kyverno apply` (CLI v1.20, installed through mise) on the `policies.kyverno.io/v1` documents of each policy file against fixtures and asserts the output.
- **Location**: `cluster-home/tests/kyverno-cel.sh`, `cluster-home/tests/kyverno-cel/pod.yaml`, `cluster-home/tests/kyverno-cel/ingress.yaml`, `cluster-home/tests/kyverno-cel/pvc.yaml`
- **Exports**:
  - `kyverno-cel.sh` - exit 0 when every assertion holds
- New symbols: `kyverno-cel.sh`, `pod.yaml`, `ingress.yaml`, `pvc.yaml`

### Module: Chart
- **Maps to capability**: Chart upgrade
- **Responsibility**: Kyverno HelmRelease version and the Renovate hold.
- **Location**: `cluster-home/operations/kube-tools/kyverno/helmrelease.yaml`, `.github/renovate/allowedVersions.json`
- **Exports**: none
- New symbols: `matchPackageNames`

## Dependency Graph

### Foundation Layer (Phase 0)
No dependencies - built first.

- **Offline test** and the four admission policies, added beside their legacy documents.

### Core Layer (Phase 1)
- **Policies (legacy removal, snapshot cut-over)**: Depends on [Offline test, admission policies live and Ready]

### Integration Layer (Phase 2)
- **Chart**: Depends on [Policies: no legacy object left]

## Implementation Phases

Every live check uses `kubectl --kubeconfig cluster-home/infrastructure/.kube/kubeconfig` and `flux --kubeconfig cluster-home/infrastructure/.kube/kubeconfig`. "Push and reconcile" means `git push origin master`, then `flux reconcile kustomization flux-system --with-source` and `flux reconcile kustomization kyverno-policies`.

### Phase 0: CEL beside legacy
**Goal**: The four admission policies run as CEL next to their legacy versions, proven offline and live.

**Tasks**:
- [ ] Append the CEL document from `docs/dev/project-management/spikes/kyverno-cel/final/<name>.yaml` as a second YAML document to `cluster-home/operations/kube-tools/kyverno/policies/<name>.yaml` for `inject-timezone`, `remove-cpu-limits`, `add-authentik-ingress-annotations` and `validate-one-ingress-host`, text unchanged (no deps) - Acceptance: `rg -c "^apiVersion: policies.kyverno.io/v1" cluster-home/operations/kube-tools/kyverno/policies/inject-timezone.yaml` prints `1`, and the same for the other three files; `pre-commit run --files` on the four files passes.
- [ ] Write `cluster-home/tests/kyverno-cel.sh` and its fixtures. The script selects the `policies.kyverno.io/v1` documents of each policy file with `yq 'select(.apiVersion == "policies.kyverno.io/v1")'` into a temp dir, runs `kyverno apply` against `cluster-home/tests/kyverno-cel/pod.yaml` (containers `app` and `gluetun` with `limits.cpu`, one init container with `limits.cpu`, one container with `env TZ=UTC`), `cluster-home/tests/kyverno-cel/ingress.yaml` (two-host Ingress in `default`, two-host `security/ak-outpost-proxy-outpost`, one Authentik-enabled Ingress with an existing `auth-snippet`) and `cluster-home/tests/kyverno-cel/pvc.yaml` (PVC `media/config` with `snapshot.home.arpa/component: server`, and one with `snapshot.home.arpa/ignoreAffinity: "true"`). It asserts with `rg`: `app` has no `cpu:` limit, `gluetun` keeps `cpu: 100m`, the init container lost `cpu`, `provide-timezone` is present, the existing `TZ=UTC` is kept and no second `TZ` is added, the existing `auth-snippet` value is kept and `auth-url` is added, the default two-host Ingress fails and the outpost one is skipped, CronJob `media-config-snapshot` carries `app.kubernetes.io/component` and `$((RANDOM`, and the ignoreAffinity CronJob has no `podAffinity` (depends on: previous task) - Acceptance: `bash cluster-home/tests/kyverno-cel.sh` exits 0; with `"gluetun"` changed to `"gluetunx"` in a temp copy of `remove-cpu-limits.yaml` (the script takes an optional policy dir argument), it exits non-zero.
- [ ] Commit, push and reconcile (depends on: previous task) - Acceptance: `kubectl get mutatingpolicies,validatingpolicies -o jsonpath='{range .items[*]}{.metadata.name}={.status.conditionStatus.ready}{"\n"}{end}'` lists the four names, each `=true`; `kubectl run tz-probe -n default --image=busybox:1.38 --dry-run=server -o yaml --overrides='{"spec":{"containers":[{"name":"tz-probe","image":"busybox:1.38","resources":{"limits":{"cpu":"100m"}}}]}}'` output contains `provide-timezone` and no `cpu:` under `limits`.

**Exit Criteria**: Four CEL policies Ready beside the legacy ones; offline test green.

### Phase 1: Remove legacy, cut over snapshots
**Goal**: No `kyverno.io` object remains and the 19 snapshot CronJobs come from the CEL generator.

**Tasks**:
- [ ] Remove the legacy ClusterPolicy document from `inject-timezone.yaml`, `remove-cpu-limits.yaml`, `add-authentik-ingress-annotations.yaml` and `validate-one-ingress-host.yaml`; delete `cluster-home/operations/kube-tools/kyverno/policies/exception-authentik-outpost.yaml`; commit, push and reconcile (depends on: Phase 0) - Acceptance: `rg -l "^apiVersion: kyverno\.io/" cluster-home/operations/kube-tools/kyverno/policies` lists only `create-backup-jobs.yaml`; `bash cluster-home/tests/kyverno-cel.sh` exits 0; the `tz-probe` dry-run from Phase 0 still shows `provide-timezone` and no CPU limit; `kubectl get clusterpolicies.kyverno.io -o name` lists only `clusterpolicy.kyverno.io/snapshot-cronjob-controller`.
- [ ] Record the snapshot CronJob set, then remove the legacy generator. Premise: the current time is outside 02:00-04:00 Europe/Berlin and no snapshot Job is active (`kubectl get cronjob -A -l generate.kyverno.io/policy-name=snapshot-cronjob-controller -o jsonpath='{.items[*].status.active}'` prints nothing); if not, wait and re-check, never force. Append to `docs/dev/project-management/notes/kyverno-cel-migration.md`, under a heading `## Snapshot CronJobs before cut-over (<date>)`, the sorted `namespace/name` list and the output of `kubectl get cronjob -n media media-tdarr-config-snapshot -o jsonpath='{.spec.jobTemplate.spec.template.spec.affinity.podAffinity.requiredDuringSchedulingIgnoredDuringExecution[0].labelSelector.matchExpressions[*].key}'`. `git rm cluster-home/operations/kube-tools/kyverno/policies/create-backup-jobs.yaml`, commit, push and reconcile. Then run `kubectl delete cronjob -A -l generate.kyverno.io/policy-name=snapshot-cronjob-controller` (a no-op when Kyverno already deleted them; the CEL policy does not adopt survivors) (depends on: previous task) - Acceptance: `kubectl get clusterpolicies.kyverno.io -o name` prints nothing; `kubectl get cronjob -A -l generate.kyverno.io/policy-name=snapshot-cronjob-controller -o name` prints nothing; the note lists 19 names, or the count found and the difference is stated in the note.
- [ ] Add `cluster-home/operations/kube-tools/kyverno/policies/create-backup-jobs.yaml` with the text of `docs/dev/project-management/spikes/kyverno-cel/final/snapshot-cronjob-controller.yaml`, commit, push and reconcile immediately after the previous task (depends on: previous task) - Acceptance: within 5 minutes, the sorted `namespace/name` list from `kubectl get cronjob -A -l generate.kyverno.io/policy-name=snapshot-cronjob-controller` equals the list recorded in the note; for one of them, `kubectl get cronjob -n media media-tdarr-config-snapshot -o jsonpath='{.spec.jobTemplate.spec.template.spec.affinity.podAffinity.requiredDuringSchedulingIgnoredDuringExecution[0].labelSelector.matchExpressions[*].key}'` prints the same keys as recorded in the note; `kubectl get cronjob -A -l generate.kyverno.io/policy-name=snapshot-cronjob-controller -o jsonpath='{.items[*].spec.jobTemplate.spec.template.spec.initContainers[0].command[2]}'` contains `$((RANDOM` and no `\((`.

**Exit Criteria**: The legacy-object check in Success Metrics returns nothing; the CronJob set is unchanged.

### Phase 2: Chart 3.10
**Goal**: Kyverno runs chart 3.10.0 and Renovate manages it again.

**Tasks**:
- [ ] Set `version: 3.10.0` in `cluster-home/operations/kube-tools/kyverno/helmrelease.yaml`; remove the Kyverno rule (the one whose `matchPackageNames` is `["kyverno"]`) from `.github/renovate/allowedVersions.json`, keeping the kopia rule; add CHANGELOG lines under `[Unreleased]`: Changed `**kyverno**: policies run as CEL policies (policies.kyverno.io) on Kyverno 1.20 (chart 3.10.0)` and Fixed `**kyverno**: snapshot.home.arpa/ignoreAffinity now drops the snapshot job's pod affinity`. Premise: the Success Metrics legacy-object check returns nothing; if not, skip and report. Commit, push and reconcile, then `flux reconcile helmrelease -n kube-tools kyverno` (depends on: Phase 1) - Acceptance: `kubectl -n kube-tools get helmrelease kyverno -o jsonpath='{.status.conditions[?(@.type=="Ready")].status} {.spec.chart.spec.version}'` prints `True 3.10.0` within 15 minutes; `jq '.packageRules | length' .github/renovate/allowedVersions.json` prints `1`; the four policies and `snapshot-cronjob-controller` report `ready` true; the `tz-probe` dry-run still shows `provide-timezone`.
- [ ] Close the records: in `docs/dev/project-management/notes/kyverno-cel-migration.md` add a `## Done (<date>)` section stating the migration landed, the accepted opt-out gap (delete the CronJob by hand after removing `snapshot.home.arpa/enabled`) and that the exception was dropped; tick item 4 in `docs/dev/project-management/notes/follow-ups-2026-11-29.md`; `git rm -r docs/dev/project-management/spikes/kyverno-cel` (depends on: previous task) - Acceptance: `rg -n "^- \[x\] 4\." docs/dev/project-management/notes/follow-ups-2026-11-29.md` matches; `test ! -e docs/dev/project-management/spikes/kyverno-cel` succeeds.

**Exit Criteria**: Success Metrics all hold; `pre-commit run --all-files` passes.

## Test Strategy

### Critical Scenarios
- **Happy path**: A new Pod in `media` → Expected: `provide-timezone` init container, `TZ` env, no CPU limit except on `gluetun`.
- **Edge case**: A container that already sets `TZ` or mounts `/usr/share/zoneinfo` → Expected: its value is kept, no duplicate, Pod admitted.
- **Edge case**: PVC with `snapshot.home.arpa/ignoreAffinity: "true"` → Expected: CronJob without `podAffinity`.
- **Error case**: Legacy CronJob still present when the CEL policy is created → Expected: it is never adopted; the Phase 1 delete step prevents this.

## Risks

- **Mutate policy blocks Kyverno's own Pods**: every CEL policy excludes `kube-system` and `kube-tools` in `matchConstraints.namespaceSelector`, as the chart's `config.webhooks.namespaceSelector` does for legacy policies.
- **Backup gap at cut-over**: the two pushes run seconds apart, outside 02:00-04:00; the CronJob set is compared against the recorded list.
- **Chart 3.10.0 changes values or CRDs**: the HelmRelease has `remediation.retries: 5` and `remediateLastFailure`; if it is not Ready in 15 minutes, report the HelmRelease status and stop, leaving the CEL policies in place (they already run on 1.19.2).
- **Opt-out leaves a managed CronJob**: accepted; documented in the policy description and the migration note.
