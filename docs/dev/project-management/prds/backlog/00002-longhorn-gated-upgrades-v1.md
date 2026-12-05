---
design: run
default_model: opus
model_tier_rationale: destructive blast radius - drives live storage upgrades that cannot be rolled back
---

# Gated Longhorn upgrades

Source: maintainer decision of 2026-12-05 (gated upgrades over auto-merge), follow-ups item 6 in `docs/dev/project-management/notes/follow-ups-2026-11-29.md`.

## Overview

### Problem Statement

Longhorn holds every PVC in cluster-home. The cluster runs chart 1.9.1 while 1.13.0 is current: four minors behind. Renovate does not see the chart (its `# renovate:` comment sits below `chart:`), so no update signal arrives. If Renovate did see it, the shared preset `tbouska/renovate-config` would auto-merge the minor bump inside the grouped "all non-major dependencies" PR.

Longhorn rules (docs 1.10 and 1.13, read 2026-12-05):

- Upgrades go one minor at a time, from any patch (`x.y.*` to `x.(y+1).*`). The `pre-upgrade` job blocks a skipped minor and leaves the system intact.
- Downgrade is not supported. Once an upgrade succeeds, there is no way back.
- Engine live upgrade works only from the previous minor, so volume engines must follow each step. The setting `concurrent-automatic-engine-upgrade-per-node-limit` is `0` on this cluster, so engines never move on their own.
- Never upgrade while a volume is Faulted. Back up volumes first.

The HelmRelease has `upgrade.remediation.retries: 5` and `remediateLastFailure: true`, so a failed upgrade makes Flux run a Helm rollback, which is a downgrade.

### Target Users

The maintainer, who runs storage upgrades from a workstation with `buvisctl`.

### Success Metrics

- `buvisctl update longhorn <version>` refuses a skipped minor, a downgrade, and every failed precondition, and names the reason.
- Renovate opens Longhorn updates as their own PR, never auto-merged.
- A failed Longhorn upgrade is never rolled back by Flux.
- The live cluster reaches `current-longhorn-version` `v1.13.0` with every volume engine on `v1.13.0`.

## Functional Decomposition

### Capability: Upgrade path guard

#### Feature: Path check
- **Description**: Decide whether a target chart version is a legal next step from the live version.
- **Inputs**: current version (from Longhorn setting `current-longhorn-version`, e.g. `v1.9.1`), target version (CLI argument, `1.10.5` or `v1.10.5`).
- **Outputs**: `None` when legal, else one error string.
- **Behavior**: Strip a leading `v`; parse MAJOR.MINOR.PATCH integers; a non-matching string is an error. Legal when majors are equal and either (minor equal and target patch greater) or (target minor = current minor + 1). Every other case is an error. A skipped minor names the next allowed minor in the message: `cannot skip minors: upgrade to 1.10.x first`. An equal or lower target says `downgrade or no-op is not allowed`.

### Capability: Preflight gate

#### Feature: Preflight checks
- **Description**: Refuse to start when the cluster is not in a state the Longhorn docs call safe.
- **Inputs**: Kubernetes API through `KubernetesAdapter`.
- **Outputs**: list of failure strings; empty means go.
- **Behavior**: One string per failed check, each naming the objects:
  1. HelmRelease `storage/longhorn` has condition `Ready=True`.
  2. No `volumes.longhorn.io` with `status.robustness` faulted or `degraded`.
  3. Every volume's status.currentImage equals the setting `default-engine-image` (engines caught up with the last step).
  4. No node has condition `DiskPressure=True`.
  5. Every CronJob in any namespace whose name ends in `-snapshot` has status.lastSuccessfulTime within the last 36 hours (Kopia backups are fresh).

### Capability: Gated rollout

#### Feature: Version bump and wait
- **Description**: Commit the new chart version, let Flux apply it, and wait until Longhorn and every engine reach it.
- **Inputs**: target version; repo root from `git rev-parse --show-toplevel`; manifest `cluster-home/operations/storage/longhorn/helmrelease.yaml`.
- **Outputs**: console success, or `console.panic` naming the failed step.
- **Behavior**:
  1. Replace the single line `      version: <current>` in the manifest with the target. Exactly one match is required, else panic.
  2. `git commit -m "chore(storage): upgrade longhorn to <target>" -- <manifest>`, then `git push`. A non-zero exit panics.
  3. `flux reconcile source git flux-system`, then `flux reconcile helmrelease longhorn -n storage --timeout 30m`.
  4. Wait up to 30 min for `current-longhorn-version` to equal `v<target>`.
  5. Wait up to 60 min until every volume's status.currentImage equals the new `default-engine-image`.
  6. Wait for no degraded volume with the existing `wait_longhorn_healthy()`, and check no volume is faulted.
  7. Any failure panics. The command never rolls back and never retries a step.

### Capability: Upgrade policy in config

#### Feature: Renovate rule
- **Description**: Renovate sees Longhorn and opens its updates as a separate, manual PR.
- **Inputs**: `renovate.json`, longhorn HelmRelease.
- **Outputs**: one packageRules entry.
- **Behavior**: Move `# renovate: registryUrl=https://charts.longhorn.io` to the line directly above `chart: longhorn`, so the existing regex manager matches. Add the rule `{"matchDatasources": ["helm"], "matchPackageNames": ["longhorn"], "groupName": "longhorn", "automerge": false, "separateMultipleMinor": true, "prBodyNotes": ["Do not merge. Run `buvisctl update longhorn <version>` from cluster-home. It checks Longhorn health, commits the bump and waits for every engine."]}`.

#### Feature: Flux without rollback
- **Description**: A failed Longhorn upgrade stays failed for a human instead of rolling back.
- **Inputs**: longhorn HelmRelease.
- **Outputs**: `upgrade.timeout: 30m`, `upgrade.remediation.retries: 0`, `upgrade.remediation.remediateLastFailure: false`, and `defaultSettings.concurrentAutomaticEngineUpgradePerNodeLimit: 3` (the value the Longhorn docs recommend).
- **Behavior**: Applying these changes no chart version. Engines then upgrade on their own after each step.

## Structural Decomposition

### Repository Structure

```
buvisctl/
├── buvisctl.py                          # Maps to: CLI help text
├── adapters/
│   ├── git/__init__.py                  # Maps to: Version bump and wait
│   ├── git/git.py                       # Maps to: Version bump and wait
│   ├── __init__.py                      # exports GitAdapter
│   ├── flux/flux.py                     # Maps to: Version bump and wait
│   └── kubernetes/kubernetes.py         # Maps to: Preflight checks
├── commands/update/
│   ├── longhorn.py                      # Maps to: Path check, Preflight checks
│   └── update.py                        # Maps to: Gated rollout
└── tests/
    ├── test_longhorn_path.py            # Maps to: Path check
    └── test_longhorn_preflight.py       # Maps to: Preflight checks, version bump text
pyproject.toml                           # pytest pythonpath
renovate.json                            # Maps to: Renovate rule
cluster-home/operations/storage/longhorn/helmrelease.yaml   # Maps to: Renovate rule, Flux without rollback
cluster-home/tests/longhorn-upgrade-policy.sh              # Maps to: Upgrade policy in config
```

### Module: longhorn
- **Maps to capability**: Upgrade path guard, Preflight gate
- **Responsibility**: Pure decisions, no I/O.
- **Location**: `buvisctl/commands/update/longhorn.py`
- **Exports**:
  - `check_upgrade_path(current, target)` - error string or `None`
  - `preflight_failures(k8s, now)` - list of failure strings from a `KubernetesAdapter`-shaped object
  - `bump_chart_version(text, current, target)` - new manifest text; raises `ValueError` unless exactly one `      version: <current>` line exists
- New symbols: `check_upgrade_path`, `preflight_failures`, `bump_chart_version`, `rejects_skipped_minor`, `rejects_downgrade`, `rejects_same_version`, `allows_next_minor_any_patch`, `allows_patch_bump`, `rejects_major_change`, `accepts_v_prefix`, `bump_requires_exactly_one_line`, `fails_when_helmrelease_not_ready`, `fails_on_faulted_volume`, `fails_on_degraded_volume`, `fails_when_engine_behind`, `fails_on_disk_pressure`, `fails_on_stale_snapshot_cronjob`, `fails_on_never_run_snapshot_cronjob`, `passes_when_all_clear`

### Module: kubernetes adapter
- **Maps to capability**: Preflight gate
- **Responsibility**: Read Longhorn, node, CronJob and HelmRelease state.
- **Location**: `buvisctl/adapters/kubernetes/kubernetes.py`
- **Exports**: existing `get_degraded_longhorn_volumes()`, `wait_longhorn_healthy()`; new `get_longhorn_setting(name)`, `get_faulted_longhorn_volumes()`, `get_volumes_not_on_engine(image)`, `get_nodes_with_disk_pressure()`, `get_snapshot_cronjob_last_success()` (dict name to datetime or `None`), `is_helmrelease_ready(name, namespace)`
- New symbols: `get_longhorn_setting`, `get_faulted_longhorn_volumes`, `get_volumes_not_on_engine`, `get_nodes_with_disk_pressure`, `get_snapshot_cronjob_last_success`, `is_helmrelease_ready`

### Module: git adapter
- **Maps to capability**: Gated rollout
- **Responsibility**: Commit one file and push.
- **Location**: `buvisctl/adapters/git/git.py`
- **Exports**: `GitAdapter.repo_root()`, `GitAdapter.commit_file(path, message)`, `GitAdapter.push()`, each returning `AdapterResponse`
- New symbols: `GitAdapter`

### Module: flux adapter
- **Maps to capability**: Gated rollout
- **Responsibility**: Trigger reconciliation.
- **Location**: `buvisctl/adapters/flux/flux.py`
- **Exports**: new `reconcile_source()`, `reconcile_hr(name, namespace, timeout)`
- New symbols: `reconcile_source`, `reconcile_hr`

### Module: update command
- **Maps to capability**: Gated rollout
- **Responsibility**: Orchestrate path check, preflight, bump, waits.
- **Location**: `buvisctl/commands/update/update.py`, help text in `buvisctl/buvisctl.py`
- **Exports**: `CommandUpdate.update_longhorn(version)`; `execute("longhorn", version)` panics without a version
- New symbols: `update_longhorn`

## Dependency Graph

### Foundation Layer (Phase 0)
No dependencies - built first.

- **longhorn**: pure decisions and their tests.
- **config policy**: Renovate rule, Flux remediation, engine auto-upgrade, policy test.

### Core Layer (Phase 1)
- **kubernetes adapter**, **git adapter**, **flux adapter**: Depends on [longhorn] for the shapes `preflight_failures` reads.

### Integration Layer (Phase 2)
- **update command**: Depends on [longhorn, kubernetes adapter, git adapter, flux adapter, config policy].
- **catch-up**: Depends on [update command].

## Implementation Phases

### Phase 0: Foundation
**Goal**: The rules exist as tested code and committed config.

**Tasks**:
- [ ] Add `pythonpath = ["buvisctl"]` and `testpaths = ["buvisctl/tests"]` under `[tool.pytest.ini_options]` in `pyproject.toml`; add `buvisctl/commands/update/longhorn.py` with `check_upgrade_path` and `bump_chart_version`, and `buvisctl/tests/test_longhorn_path.py` (no deps) - Acceptance: `uv run --with pytest python -m pytest buvisctl/tests/test_longhorn_path.py` passes, covering `rejects_skipped_minor` (1.9.1 to 1.11.0), `rejects_downgrade` (1.10.0 to 1.9.2), `rejects_same_version`, `allows_next_minor_any_patch` (1.9.1 to 1.10.5), `allows_patch_bump` (1.9.1 to 1.9.2), `rejects_major_change`, `accepts_v_prefix`, `bump_requires_exactly_one_line`.
- [ ] Longhorn HelmRelease: move the `# renovate:` comment above `chart: longhorn`; set `upgrade.timeout: 30m`, `upgrade.remediation.retries: 0`, `upgrade.remediation.remediateLastFailure: false`, `defaultSettings.concurrentAutomaticEngineUpgradePerNodeLimit: 3`. Add the Renovate rule to `renovate.json`. Add `cluster-home/tests/longhorn-upgrade-policy.sh` (yq on the manifest, jq on `renovate.json`) (no deps) - Acceptance: `bash cluster-home/tests/longhorn-upgrade-policy.sh` exits 0, and exits non-zero against `git show HEAD~1` copies of both files; `npx --yes --package renovate -- renovate-config-validator renovate.json` exits 0; `pre-commit run --files` on the changed files passes.

**Exit Criteria**: Policy test and path tests pass; config committed and pushed; `flux get helmrelease longhorn -n storage` shows Ready with chart 1.9.1 and the live setting `concurrent-automatic-engine-upgrade-per-node-limit` reads `3`. If it still reads `0` ten minutes after the reconcile, set it with `kubectl -n storage patch settings.longhorn.io concurrent-automatic-engine-upgrade-per-node-limit --type merge -p '{"value":"3"}'` and record that in the PRD.

### Phase 1: Core
**Goal**: Adapters read every precondition.

**Tasks**:
- [ ] Add the kubernetes adapter methods, `preflight_failures` in `longhorn.py`, and `buvisctl/tests/test_longhorn_preflight.py` with a fake adapter (depends on: Phase 0) - Acceptance: `uv run --with pytest python -m pytest buvisctl/tests/test_longhorn_preflight.py` passes, with one test per check (`fails_when_helmrelease_not_ready`, `fails_on_faulted_volume`, `fails_on_degraded_volume`, `fails_when_engine_behind`, `fails_on_disk_pressure`, `fails_on_stale_snapshot_cronjob`, `fails_on_never_run_snapshot_cronjob`) plus `passes_when_all_clear`.
- [ ] Add `GitAdapter` (`buvisctl/adapters/git/__init__.py`, `buvisctl/adapters/git/git.py`, export in `buvisctl/adapters/__init__.py`) and the `FluxAdapter` methods `reconcile_source`, `reconcile_hr` (depends on: Phase 0) - Acceptance: `uv run --with ruff ruff check buvisctl` passes; `python3 -c "import sys; sys.path.insert(0, 'buvisctl'); from adapters import GitAdapter"` exits 0.

**Exit Criteria**: Read-only preflight against the live cluster: `uv run python -c` calling `preflight_failures(KubernetesAdapter(), now)` from `cluster-home` prints an empty list (Phase 0 left engines on 1.9.1 and all checks green).

### Phase 2: Integration
**Goal**: The command works and the cluster catches up to 1.13.0.

**Tasks**:
- [ ] Add `update_longhorn` to `buvisctl/commands/update/update.py` and `longhorn` to the help text in `buvisctl/buvisctl.py` (depends on: Phase 1) - Acceptance: `bin/buvisctl update longhorn 1.11.0` run from `cluster-home` exits non-zero with `cannot skip minors` before any git or flux call (`git log -1` unchanged); `bin/buvisctl update longhorn` without a version exits non-zero.
- [ ] Catch-up: from `cluster-home`, with KUBECONFIG set to `cluster-home/infrastructure/.kube/kubeconfig`, run `bin/buvisctl update longhorn` once per step: 1.9.2, 1.10.x, 1.11.x, 1.12.x, 1.13.0, using the latest patch of each minor listed in `https://charts.longhorn.io/index.yaml` at run time (depends on: previous task). Premise: before each step, `current-longhorn-version` equals the previous step's version. Stop rule: if a step panics, stop the whole catch-up, do not retry, do not roll back, and report the panic text and `kubectl -n storage get volumes.longhorn.io` state - Acceptance: setting `current-longhorn-version` reads `v1.13.0`; `kubectl -n storage get volumes.longhorn.io -o jsonpath='{range .items[*]}{.status.currentImage}{"\n"}{end}'` prints only `longhornio/longhorn-engine:v1.13.0`; no volume is faulted or `degraded`; HelmRelease `storage/longhorn` Ready.

**Exit Criteria**: `uv run --with pytest python -m pytest buvisctl/tests` passes; `bash cluster-home/tests/longhorn-upgrade-policy.sh` passes; Longhorn on 1.13.0 with all engines upgraded; every media app HelmRelease Ready.

## Test Strategy

### Critical Scenarios
- **Happy path**: 1.9.1 to 1.9.2 with all checks green → commit pushed, version and engines reach 1.9.2, volumes healthy.
- **Edge case**: target 1.11.0 from 1.9.1 → refused before any commit, message names 1.10.x.
- **Edge case**: engines still on the previous version → preflight refuses the next step.
- **Error case**: a degraded volume or a snapshot CronJob without success in 36 h → preflight lists it and nothing changes.
- **Error case**: Helm upgrade fails → command panics; Flux does not roll back (retries 0).

## Risks

- **A newer chart rejects a values key** (the release keeps obsolete `guaranteedEngineManagerCPU` and `guaranteedReplicaManagerCPU`): the pre-upgrade stage fails, Longhorn stays intact, and the stop rule halts the catch-up for a human.
- **1.13.0 adds the Longhorn Global Manager Deployment**, which must schedule: HelmRelease Ready in the wait covers it; a Pending pod fails the step.
- **Worker disks are 22.8 GiB**: each step pulls new images. Preflight check 4 refuses to start under DiskPressure.
- **The 1.10 settings changes** (v1/v2 data engine split) may rename settings: preflight reads only `current-longhorn-version` and `default-engine-image`. If either is missing after a step, `get_longhorn_setting` returns `None`, preflight reports it, and the stop rule halts the catch-up.
- **Helm `defaultSettings` reaching a live cluster**: Longhorn may not apply a changed `defaultSettings` value on a values-only upgrade (guess). The Phase 0 exit criterion patches the setting directly in that case.
