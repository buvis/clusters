---
default_model: opus
model_tier_rationale: Flux reconciliation order and pruning can delete resources during ownership transfer, on a cluster whose live source is unknown.
eligibility: /usr/bin/false
---

# Split Flux bootstrap and application ownership on the office cluster

Source: split out of PRD 00007 (`docs/dev/project-management/prds/backlog/00007-flux-layout-split-v1.md`) on 2026-12-10, backlog review B4 (`docs/dev/project-management/audit-results/backlog-review-2026-12-10.md`). Parked in `hold/` until the maintainer resolves the two unknowns in the Problem and moves it to `backlog/` with a real eligibility check.

## Problem

The office cluster has the layout that PRD 00007 removes from home: its root Kustomization reads substitution data that extras writes (`postBuild.substituteFrom` in `cluster-office/operations/flux-system/flux-system-kustomization.patch.yaml:12-18`), so a commit that adds a variable and its consumer can stall the writer of that variable. PRD 00007 fixes home only. Two unknowns block all office work. First, the office cluster has no kubeconfig in the repo: `cluster-office/infrastructure/` holds only `manifests/`, `router/` and `talos/`, and `cluster-office/infrastructure/.kube/kubeconfig`, which the `cni` target of `cluster-office/Makefile` writes, does not exist. Second, its tracked source branch `main` (`cluster-office/operations/flux-system/gotk-sync.yaml:8-14`, and `--branch=main` in both bootstrap targets of `cluster-office/Makefile`) does not exist: on 2026-12-10 `git ls-remote --heads origin` listed `master` and no `main`. The tree also looks stale: the office extras Kustomization points to `./cluster-office/operations/flux-system/extras`, which the repo does not hold. Whether the office cluster still runs, and what it syncs from, is not known (backlog review Q1).

## Solution

When the maintainer confirms that the office cluster runs, provides its kubeconfig and names its real source branch, apply the home layout of PRD 00007 to office. Move the office bootstrap files to `cluster-office/flux/flux-system/`, add the apps entry and the transition entry at the old root path, and point the office bootstrap and update targets at the verified branch and the new path. Reuse the checks and the delivery procedure that PRD 00007 builds. Office delivery stays attended and starts only after home delivery is recorded in follow-ups item 19. If the office cluster no longer runs, retire this PRD instead of running it.

## Requirements

### Must have
- Before any change, read the live office source and a healthy baseline. A different or unreachable source stops the work. Never redirect a running cluster on the strength of the checked-in manifest alone.
- The `flux` and `update-flux` targets of `cluster-office/Makefile` use the verified branch and the new bootstrap path, and keep the office transport.
- The identity and strict-substitution checks of PRD 00007 pass against the office layout on kind, with an office owner map derived independently of home.
- A stale or unexpected tracked source stops the check before it writes anything.
- No transition revision is pushed to the branch the office cluster tracks. An unreachable office cluster stays pending.

### Nice to have
- None.

## Implementation

### Module: office reconciliation entries
- **Location**: `cluster-office/operations/flux-system/gotk-components.yaml`, `cluster-office/operations/flux-system/gotk-sync.yaml`, `cluster-office/operations/flux-system/kustomization.yaml`, `cluster-office/operations/flux-system/flux-system-gitrepository.patch.yaml`, `cluster-office/operations/flux-system/flux-system-kustomization.patch.yaml`, `cluster-office/operations/flux-system/extras.yaml`, `cluster-office/operations/flux-system/sources.yaml`, `cluster-office/flux/flux-system/gotk-components.yaml`, `cluster-office/flux/flux-system/gotk-sync.yaml`, `cluster-office/flux/flux-system/kustomization.yaml`, `cluster-office/flux/flux-system/flux-system-gitrepository.patch.yaml`, `cluster-office/flux/flux-system/extras.yaml`, `cluster-office/flux/flux-system/sources.yaml`, `cluster-office/flux/flux-system/apps.yaml`, `cluster-office/operations/kustomization.yaml`
- **Responsibility**: Move each office bootstrap file from `cluster-office/operations/flux-system/` to the same name under `cluster-office/flux/flux-system/`. Remove the root substitution patch after the handover. Add the apps entry and the transition entry at the old root path, as PRD 00007 does for home.
- **Exports**: none
- New symbols: `cluster-office/flux/flux-system/gotk-components.yaml`, `cluster-office/flux/flux-system/gotk-sync.yaml`, `cluster-office/flux/flux-system/kustomization.yaml`, `cluster-office/flux/flux-system/flux-system-gitrepository.patch.yaml`, `cluster-office/flux/flux-system/extras.yaml`, `cluster-office/flux/flux-system/sources.yaml`, `cluster-office/flux/flux-system/apps.yaml`, `cluster-office/operations/kustomization.yaml`

### Module: office bootstrap writers
- **Location**: `cluster-office/Makefile`
- **Responsibility**: Point `--branch` and `--path` of the `flux` and `update-flux` targets at the verified branch and `./cluster-office/flux`.
- **Exports**: none

### Module: office checks
- **Location**: `cluster-home/tests/flux-layout-split.sh`, `docs/dev/project-management/plans/flux-layout-split.md`
- **Responsibility**: Add an `office` scenario to the check script that PRD 00007 creates: verify the live source premise read only, derive the office owner map, and rehearse the office layout on kind. Add the office delivery and recovery steps to the procedure that PRD 00007 writes.
- **Exports**: the `office` scenario of `cluster-home/tests/flux-layout-split.sh`

### Dependencies
- office checks: No dependencies inside this PRD (foundation); PRD 00007 must be done.
- office reconciliation entries: Depends on [office checks]
- office bootstrap writers: Depends on [office reconciliation entries]

## Tasks

### Phase 0: Foundation
- [ ] Re-check the source premise (no deps). Premise: the office cluster runs, `cluster-office/infrastructure/.kube/kubeconfig` reaches it, and its live `flux-system` GitRepository tracks a branch that exists on the remote. Read only. On a failed premise, stop and report; change nothing - Acceptance: `kubectl --kubeconfig cluster-office/infrastructure/.kube/kubeconfig -n flux-system get gitrepository flux-system -o jsonpath='{.spec.ref.branch}'` prints a branch that `git ls-remote --heads origin` lists.
- [ ] Add the `office` scenario to `cluster-home/tests/flux-layout-split.sh`, with an office owner map derived independently of home (depends on: previous task) - Acceptance: `bash cluster-home/tests/flux-layout-split.sh office` exits non-zero against the current office layout for the known cycle, and exits non-zero before any write when the tracked source names a branch that the remote does not list.

### Phase 1: Core
- [ ] Move the office bootstrap files, add `cluster-office/flux/flux-system/apps.yaml` and the transition entry `cluster-office/operations/kustomization.yaml`, and point `cluster-office/Makefile` at the verified branch and `./cluster-office/flux` (depends on: Phase 0) - Acceptance: `bash cluster-home/tests/flux-layout-split.sh office` exits 0, with the identity and strict-substitution checks passing on kind at every checkpoint and from an empty cluster; `rg -c -- "--path=./cluster-office/flux" cluster-office/Makefile` prints `2`.
- [ ] Add the office delivery and recovery steps to `docs/dev/project-management/plans/flux-layout-split.md`, after the home steps (depends on: previous task) - Acceptance: `rg -c "cluster-office" docs/dev/project-management/plans/flux-layout-split.md` prints a number greater than `0`.

## Success Criteria

- `bash cluster-home/tests/flux-layout-split.sh office` passes on kind.
- No transition revision reaches the branch the office cluster tracks. Office delivery is attended and starts after home delivery is recorded in follow-ups item 19.
