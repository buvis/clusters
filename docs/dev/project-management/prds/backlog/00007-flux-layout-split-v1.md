---
default_model: opus
model_tier_rationale: Flux reconciliation order and pruning can delete resources during ownership transfer.
---

# Split Flux bootstrap and application ownership

Source: `docs/dev/project-management/spikes/flux-layout-split/SPEC.md` on local branch `spike/flux-layout-split`, commit `4a5c037b`. Keep that branch as a reference until implementation lands. Rebuild the implementation independently.

## Overview

### Problem Statement

The home root reads the Secret and ConfigMap that extras creates, while extras depends on the root. A commit adding a missing variable and its consumer can block the writer of that variable. Some apps also have two Flux owners. The current root reads substitution data in `cluster-home/operations/flux-system/flux-system-kustomization.patch.yaml:12-18`.

On 2026-12-06, Flux 2.10.1 reproduced the stall on kind. After the split, all four owners applied the paired change at one revision. Eight original objects kept their UIDs and no final inventories overlapped. The fixture used three ConfigMaps, a pre-existing Secret and separately installed controllers. Real controller ownership, encrypted payloads and an empty-cluster bootstrap require separate checks.

### Target Users

The maintainer who bootstraps home and office, updates Flux and introduces app configuration through Git.

### Success Metrics

- A new key and its consumer reconcile from one commit with strict substitution, at the same source revision, without a temporary default or manual retry.
- At each handover checkpoint, every previously managed object still exists with its original UID. At completion each desired object has exactly one owner. Only declared new control objects extend the inventory.
- Fresh bootstrap and component regeneration use the same paths and source settings as reconciliation. Home completes every rollout checkpoint before office starts.

## Functional Decomposition

### Capability: Reconcile bootstrap and apps independently

#### Feature: Give every object one owner

- **Description**: The root manages controllers, the source and reconciliation definitions. Extras owns substitution inputs. Apps owns unclaimed payloads. Existing child owners keep their payloads and dependencies.
- **Inputs**: Current root and child renders, their Flux inventories, source ignore rules, and the desired object IDs.
- **Outputs**: A per-cluster mapping from Kubernetes group, kind, namespace and name to its sole final owner.
- **Behavior**: Resolve names and namespaces after Kustomize transforms. Keep manually applied or excluded resources outside reconciliation. Detect a child that applies its own definition. The mkdocs list includes its definition and HelmRelease at `cluster-home/operations/gtd/mkdocs-zettelkasten/kustomization.yaml:7-9`. LinkAce's entry list includes only its definition at `cluster-home/operations/gtd/linkace/kustomization.yaml:7-8`. Preserve namespaces, values, health checks, source references and dependency ordering.

#### Feature: Separate variable writers from readers

- **Description**: The root reconciles a dedicated bootstrap directory without substitution. Apps waits for extras before reading the Secret and ConfigMap. Each other consumer has a direct or transitive dependency on extras.
- **Inputs**: Bootstrap manifests, existing SOPS key reference, encrypted payloads and substitution sources.
- **Outputs**: Root readiness independent of application variables, decrypted payloads, and configured consumers.
- **Behavior**: Keep strict missing-key handling. Give each owner of encrypted content the required SOPS configuration. Cover both extras Secrets and the home Radicale and Windmill Secrets. Preserve existing source credentials and the home SSH port. A missing application variable can fail its consumer without blocking extras from applying a fix.

### Capability: Transfer ownership across Git revisions

#### Feature: Preserve identity while ownership moves

- **Description**: Migrate each cluster in separately observed revisions. Flux can skip intermediate Git commits when several are published together.
- **Inputs**: Exact target context and source, healthy baseline, original prune settings, inventory and API UID snapshots.
- **Outputs**: Per-revision evidence of source SHA, Ready conditions, observed generations, ownership and UID equality. Store IDs and status only.
- **Behavior**: Disable pruning on every owner losing inventory, including a self-owning child. Verify that revision before publishing the next. Keep an entry at the old root path that points to the new bootstrap so the root can apply its own path change. Verify the root now reconciles only the new bootstrap. Reuse the old operations path as the final apps entry to avoid moving unrelated payloads (guess). In a separate revision, replace the bridge with the explicit app list and enable apps. Keep pruning disabled on losing owners until every preserved object has a verified owner. Prove this extra interval on kind. Restore each owner's original prune setting in a later revision. Re-check source and UIDs before every advance. A timeout, mismatch or missing object stops advancement and records the last verified revision.

#### Feature: Bootstrap and update the same layout

- **Description**: Make fresh bootstrap, steady-state sync and generated controller updates converge on the same bootstrap tree.
- **Inputs**: Home bootstrap configuration, the scheduled update workflow, office Makefile commands and per-cluster Git source settings.
- **Outputs**: A clean bootstrap with fixture credentials and an update that writes the tracked controller manifest under the new root.
- **Behavior**: Preserve home SSH over port 443 and the office transport. The office checkout names a stale branch in `cluster-office/operations/flux-system/gotk-sync.yaml:8-14`; its Makefile agrees. On 2026-12-06 only master existed of the two branches checked. Use the verified repository branch for fresh bootstrap. For an existing office installation, verify its actual source and baseline before the first change. A different or unreachable source stops that rollout. Never redirect a running cluster on the strength of the checked-in manifest alone.

## Structural Decomposition

### Repository Structure

```text
cluster-home/flux/                                   # New bootstrap entry tree
cluster-office/flux/                                 # New bootstrap entry tree
cluster-home/operations/flux-system/                  # Existing home control and input manifests
cluster-office/operations/flux-system/                # Existing office control and input manifests
cluster-home/operations/kustomization.yaml            # Transition entry, then explicit payload selection
cluster-office/operations/kustomization.yaml          # Transition entry, then explicit payload selection
cluster-home/operations/gtd/mkdocs-zettelkasten/kustomization.yaml
cluster-home/operations/kube-tools/cert-manager/kustomization.yaml
cluster-home/operations/kube-tools/kyverno/kustomization.yaml
cluster-home/operations/security/authentik/kustomization.yaml
buvisctl/adapters/flux/flux.py
buvisctl/adapters/config/flux.py
cluster-office/Makefile
.github/workflows/update-flux-home.yaml
cluster-home/tests/flux-ssh-port.sh
cluster-home/tests/flux-layout-split.sh               # Headless regression and checkpoint checks for both clusters
docs/dev/project-management/plans/flux-layout-split.md # Ordered delivery and recovery procedure
CHANGELOG.md
```

### Module: Ownership and checkpoint checks

- **Maps to capability**: Transfer ownership across Git revisions.
- **Responsibility**: Compare rendered and observed IDs and API UIDs against the baseline. Check the expected revision and current generation before allowing the next stage.
- **Exports**: Repeatable checks for both target layouts and evidence from a kind rehearsal.
- New symbols: `cluster-home/tests/flux-layout-split.sh`, `docs/dev/project-management/plans/flux-layout-split.md`

### Module: Cluster reconciliation entries

- **Maps to capability**: Reconcile bootstrap and apps independently.
- **Responsibility**: Define each cluster's root and apps entry lists, relocate overlapping child definitions and preserve workload identity.
- **Exports**: Per-cluster bootstrap entry, apps reconciliation definition, payload lists and the temporary old-path bridge. Use the Flux bootstrap convention of a flux-system subdirectory under each bootstrap path.
- New symbols: `cluster-home/flux/flux-system/apps.yaml`, `cluster-office/flux/flux-system/apps.yaml`, `cluster-home/flux/flux-system/children.yaml`, `cluster-home/operations/kustomization.yaml`, `cluster-office/operations/kustomization.yaml`
- **Location**: The following bootstrap files move. Keep payload files where their existing owners can reach them.

| Existing file | Split layout |
| --- | --- |
| `cluster-home/operations/flux-system/gotk-components.yaml` | `cluster-home/flux/flux-system/gotk-components.yaml` |
| `cluster-home/operations/flux-system/gotk-sync.yaml` | `cluster-home/flux/flux-system/gotk-sync.yaml` |
| `cluster-home/operations/flux-system/kustomization.yaml` | `cluster-home/flux/flux-system/kustomization.yaml` |
| `cluster-home/operations/flux-system/flux-system-gitrepository.patch.yaml` | `cluster-home/flux/flux-system/flux-system-gitrepository.patch.yaml` |
| `cluster-home/operations/flux-system/flux-system-kustomization.patch.yaml` | Remove root substitution after the handover. |
| `cluster-home/operations/flux-system/extras.yaml` | `cluster-home/flux/flux-system/extras.yaml` |
| `cluster-home/operations/flux-system/sources.yaml` | `cluster-home/flux/flux-system/sources.yaml` |
| `cluster-home/operations/flux-system/dependencies.yaml` | `cluster-home/flux/flux-system/dependencies.yaml` |
| `cluster-office/operations/flux-system/gotk-components.yaml` | `cluster-office/flux/flux-system/gotk-components.yaml` |
| `cluster-office/operations/flux-system/gotk-sync.yaml` | `cluster-office/flux/flux-system/gotk-sync.yaml` |
| `cluster-office/operations/flux-system/kustomization.yaml` | `cluster-office/flux/flux-system/kustomization.yaml` |
| `cluster-office/operations/flux-system/flux-system-gitrepository.patch.yaml` | `cluster-office/flux/flux-system/flux-system-gitrepository.patch.yaml` |
| `cluster-office/operations/flux-system/flux-system-kustomization.patch.yaml` | Remove root substitution after the handover. |
| `cluster-office/operations/flux-system/extras.yaml` | `cluster-office/flux/flux-system/extras.yaml` |
| `cluster-office/operations/flux-system/sources.yaml` | `cluster-office/flux/flux-system/sources.yaml` |

### Module: Bootstrap and delivery

- **Maps to capability**: Transfer ownership across Git revisions.
- **Responsibility**: Align the CLI, office targets, workflow output and cluster-specific source settings. Keep the staged rollout reproducible.
- **Exports**: Bootstrap and update commands, the existing SSH regression check and a revision-by-revision rollout procedure.

## Dependency Graph

### Foundation Layer (Phase 0)

- **Ownership and checkpoint checks** has no dependencies. It establishes the baseline and the stop conditions.

### Core Layer (Phase 1)

- **Cluster reconciliation entries** depends on the ownership checks. Rehearse home and office separately before delivery.

### Integration Layer (Phase 2)

- **Bootstrap and delivery** depends on both earlier modules. Office delivery depends on verified home completion.

## Implementation Phases

### Phase 0: Foundation

**Goal**: Establish what must survive and what each owner currently applies.

**Tasks**:

- [ ] Build the per-cluster inventory comparison (no dependencies). Premise: the current root covers the operations tree and overlaps at least one home child. Re-render at execution and read current inventories before delivery. On drift, skip the affected migration and report the difference. Acceptance: the inventory check detects a duplicate, a missing object, an unexpected new object and a changed UID, and accepts a unique complete mapping.
- [ ] Build the representative kind regression (depends on inventory comparison). Acceptance: reproduce the old root's missing-variable error and extras' dependency failure at the paired revision. Confirm the pre-existing consumer value and UID remain intact.

**Exit Criteria**: The regression fails for the known cycle and identifies the losing owners from object IDs.

### Phase 1: Core

**Goal**: Prove each proposed layout and its intermediate states.

**Tasks**:

- [ ] Build and rehearse home (depends on Phase 0). Premise: home still has root substitution and the identified self-owning children. Re-check at execution and skip/report on mismatch. Acceptance: the handover check observes every stage, including disabled pruning on all losing owners, adoption, disjoint final inventories, original UIDs and restored prune settings. Strict paired substitution succeeds from one commit.
- [ ] Build and rehearse office (depends on the home rehearsal). Independently derive its owner map and re-check its source premise. Acceptance: the same identity and strict-substitution checks pass against the office layout. A stale or unexpected tracked source stops the delivery check before it writes anything.
- [ ] Verify encrypted inputs and clean bootstrap (depends on both layouts). Acceptance: each real encrypted manifest maps to a decrypting owner. Using a disposable SOPS key and synthetic values, bootstrap each layout without pre-seeding substitution variables. Confirm the decrypted sentinel reaches its consumer. Confirm a deliberately missing key fails only the dependent path and a subsequent Git revision recovers it.

**Exit Criteria**: Both fixtures converge from empty and established clusters. Checkpoints reject a skipped protective revision.

### Phase 2: Integration

**Goal**: Deliver the rehearsed sequence through the repository's normal GitOps entry points.

**Tasks**:

- [ ] Align bootstrap and update writers (depends on Phase 1). Re-check existing path and source references before editing. Skip and report a changed premise. Acceptance: the home SSH test passes, office bootstrap and update target the verified branch and path, and a scratch component regeneration updates exactly the intended controller file. Exercise legacy local home path configuration so an older config cannot recreate the retired tree.
- [ ] Prepare separately releasable revisions and rehearse delivery and recovery (depends on aligned entry points). On a failed check, retain prune protection and the last known owner. Rehearse reversing a partial transfer with pruning disabled on every owner that would lose objects during reversal. Acceptance: the checkpoint check rejects missing credentials, a wrong context, a stale revision, a changed UID, overlapping final owners and premature pruning. The full sequence and its reversal pass on kind.

**Exit Criteria**: Normal repository checks pass. After implementation review, deliver the reviewed revisions individually and record actual home completion before publishing the first office change. Each cluster must report its final rollout revision, matching baseline UIDs and complete, disjoint inventories. An unavailable target stays explicitly pending. A single push of all transition commits cannot satisfy release acceptance.

## Test Strategy

### Critical Scenarios

Run `bash cluster-home/tests/flux-layout-split.sh` for the inventory, migration, bootstrap and recovery scenarios on disposable clusters. Each case must fail the command on an unmet assertion. Run `uv run --locked bash cluster-home/tests/flux-ssh-port.sh` for transport and path compatibility.

- **Happy path**: A paired key and consumer reach the expected value at one revision under strict substitution after handover.
- **Edge case**: Move a child's own Flux definition and its shared app payload. Compare UID and owner after every revision, including pruning restoration.
- **Error case**: Interrupt after adoption. A retry or rehearsed reversal preserves UIDs. An unready dependency, unverified revision or failed identity check prevents the next write.

## Risks

- Pruning a controller definition, namespace, PVC or release can cascade deletes. Include them whenever present in the baseline, and keep the original snapshot throughout delivery.
- A kind fixture cannot verify production credentials, SOPS keys or Helm-managed descendants. Use disposable keys in tests, read-only identity checks during rollout and existing health checks for workloads.
- The scheduled workflow or an old bootstrap config could recreate a retired path during migration. Coordinate their change with the bootstrap move and check their rendered outputs.
