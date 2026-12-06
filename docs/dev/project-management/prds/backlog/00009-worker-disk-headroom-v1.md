---
default_model: opus
model_tier_rationale: new preflight command contract and timed failure checks across live Kubernetes observations
---

# Worker disk headroom for cluster updates

Source is the worker-disks spike at `spike/worker-disks`, commit `126c1376`, under docs/dev/project-management/spikes/worker-disks/SPEC.md. [Cluster follow-up item 5](../../notes/follow-ups-2026-11-29.md#plan)

## Overview

### Problem Statement

A large update batch put all seven Talos workers under disk pressure. Their system filesystems have about 22.8 GiB of capacity. The hosts have no room to grow the disks. Earlier image garbage collection (GC) can make space, but a rollout needs to verify that space is free before it pulls images.

The spike used Talos v1.13.4 and Kubernetes v1.36.1 on an emulated AMD64 node with a 22.79 GiB XFS image filesystem. A cold Tdarr pair added 6.33 GiB in parallel and 5.77 GiB in serial, using pinned 2.96.01 images. Serial took 39 seconds longer in one trial per policy. At 17.01 GiB used, the first 65/50 sweep freed zero bytes and the next freed 4.89 GiB. A serial cold repeat after reclaim left at least 4.90 GiB free with `DiskPressure=False`. Apply and rollback both worked in Talos no-reboot mode. Native timing and actual worker cache remain to be measured during the operator's rollout.

### Target Users

The cluster-home maintainer, when preparing worker changes and deciding which HelmRelease updates can run in one batch.

### Success Metrics

- The rendered worker config contains every setting exercised by the spike and retains both existing kubelet mounts. The control plane uses its dedicated patch.
- The read-only gate permits a measured batch when the worker is healthy and its post-batch image filesystem stays at or above the configured eviction floor. Named tests cover the exact byte boundary and refusals.
- The canary procedure defines a one-worker scope, direct before/after checks, and targeted rollback. The build verifies the artifacts offline. The operator runs the live rollout in its own maintenance window.

## Functional Decomposition

### Capability: Worker kubelet policy

#### Feature: Earlier space-based collection and serial pulls
- **Description**: Apply the policy exercised in the sandbox to cluster-home's worker patch.
- **Inputs**: The worker config source and the pinned Talos version. The worker's current kubelet block contains disk mounts at cluster-home/infrastructure/talos/patch-worker.yaml:11-26.
- **Outputs**: A worker-only kubelet override map.
- **Behavior**: Merge the keys below under machine.kubelet.extraConfig. Retain all other machine settings. Periodic collection uses the high and low thresholds. The 72-hour age policy starts its history after kubelet restarts. Apply via the no-reboot path for existing machines.

```yaml
imageGCHighThresholdPercent: 65
imageGCLowThresholdPercent: 50
imageMaximumGCAge: 72h
containerLogMaxSize: 10Mi
containerLogMaxFiles: 3
serializeImagePulls: true
```

### Capability: Update headroom

#### Feature: Read-only per-worker gate
- **Description**: Check that the selected worker has free space for the next update batch and a reserve for eviction.
- **Inputs**: `check-worker-disk.sh NODE PEAK_MIB`, the selected Kubernetes context, and a positive whole MiB estimate of peak added image filesystem use for the given batch. Query the node object and the kubelet proxy's stats/summary and configz endpoints through kubectl. Treat filesystem samples older than 60 seconds, or dated in the future, as invalid. The command shape and freshness limit are design choices (guess).
- **Outputs**: Exit 0 on a pass. Exit nonzero with the node and reason on a refusal. Print observed and required free bytes for the image and node filesystems. Keep diagnostics free of credentials.
- **Behavior**: Require a worker with `Ready=True`, `DiskPressure=False`, and no control-plane or legacy master role label. Require the validated Talos/containerd eviction policy of 15% image filesystem free, 10% node filesystem free, and 5% free inodes on both. Use image and node filesystem counters from the same summary. Refuse missing, invalid, stale or unsupported inputs. Compute the image requirement as `ceil(capacityBytes * 15 / 100) + PEAK_MIB * 1048576` and the node requirement as `ceil(capacityBytes * 10 / 100)`. Check each filesystem's available bytes against its requirement and its free inodes against 5% of its inode capacity. Use available bytes for the decision after a sweep. A shared filesystem satisfies both checks from its own counters. The command reads state without changing the cluster.

### Capability: Canary and staged rollout

#### Feature: One-worker apply, observation and rollback
- **Description**: Document how to use the policy and gate in a separate, controlled operator rollout.
- **Inputs**: Explicit Kubernetes and Talos contexts, one worker name and matching internal IP, the effective kubelet settings on that worker, and the measured peak for the next batch.
- **Outputs**: A runbook for baseline, apply, batch validation and rollback. Record node identity, timestamp, boot ID, values from configz, filesystem counters, pull timings and new eviction events.
- **Behavior**: Use one worker at a time during a quiet maintenance window. Check node identity, effective version, Ready, disk pressure and Longhorn health, following the existing infrastructure update order. Record the six prior kubelet values and their presence before patching. Use the checked-in block as a kubelet-only overlay. Apply in no-reboot mode, confirm effective settings and the same boot ID, and check Ready and disk pressure. Abort on a failed premise, unexpected change, pressure or eviction. If a changed node needs rollback, re-read its config and confirm that the six candidate values are still present. Restore their prior state in that multi-document config, including removal of any previously absent keys, then apply in no-reboot mode. On an unexpected config change or loss of access, stop and report the exact failure. Verify the restored values, boot ID, Ready and pressure. Wait for healthy Longhorn before any further node.
- **Batch rules**: Run the gate immediately before each batch for all workers that can receive new Pods. Measure free space after GC before retrying a refusal. Split or defer a batch when the measured budget cannot fit. For only the tested Tdarr pair, replay inputs are 6479 MiB for parallel or unknown pull mode and 5905 MiB after confirming serial mode. Together with the 15% reserve these require about 9.74 and 9.18 GiB free, respectively, on the 22.79 GiB lab disk. Obtain a fresh peak measurement for changed images or a different batch. Use a single canary batch and verify Ready, pressure, no new evictions and successful workload readiness before continuing.

## Structural Decomposition

### Repository Structure

```
cluster-home/
├── infrastructure/talos/
│   ├── patch-worker.yaml         # Worker kubelet policy
│   ├── check-worker-disk.sh      # Update headroom
│   └── worker-disk-rollout.md    # Canary and staged rollout
└── tests/
    └── worker-disk-policy.sh     # Policy and gate checks
CHANGELOG.md                       # Operator-visible release note
```

### Module: Worker policy
- **Maps to capability**: Worker kubelet policy.
- **Responsibility**: Supply worker defaults to the existing Talos generation path. The current generator passes the worker and control-plane patches separately at buvisctl/adapters/talos/talos.py:22-45.
- **Exports**: The worker-specific YAML overlay in cluster-home/infrastructure/talos/patch-worker.yaml.

### Module: Disk preflight
- **Maps to capability**: Update headroom.
- **Responsibility**: Apply the byte and inode checks to current read-only Kubernetes observations.
- **Exports**: `bash cluster-home/infrastructure/talos/check-worker-disk.sh NODE PEAK_MIB`.
- **New symbols**: `cluster-home/infrastructure/talos/check-worker-disk.sh`.

### Module: Rollout guidance and checks
- **Maps to capability**: Canary and staged rollout, Worker kubelet policy, Update headroom.
- **Responsibility**: Specify safe operator use and cover the worker policy and disk gate with named headless checks.
- **Exports**: cluster-home/infrastructure/talos/worker-disk-rollout.md and `bash cluster-home/tests/worker-disk-policy.sh`.
- **New symbols**: `cluster-home/infrastructure/talos/worker-disk-rollout.md`, `cluster-home/tests/worker-disk-policy.sh`.

## Dependency Graph

### Foundation Layer (Phase 0)
No dependencies.

- **Worker policy** supplies the worker-only kubelet configuration and the expected pull mode.

### Core Layer (Phase 1)

- **Disk preflight** depends on Worker policy for the staged rollout's expected kubelet settings. Its read-only checks can run before or after a node receives the worker policy.

### Integration Layer (Phase 2)

- **Rollout guidance and checks** depends on Worker policy and Disk preflight.

## Implementation Phases

### Phase 0: Foundation
**Goal** Add and verify the worker-only policy.

**Tasks**

- [ ] Add the specified keys to cluster-home/infrastructure/talos/patch-worker.yaml and add the policy checks to cluster-home/tests/worker-disk-policy.sh. Premise: the worker patch still declares both mounts and has no conflicting values for these six keys. Recheck before writing. If the premise fails, skip the write and report the current fields. (no deps) - Acceptance: `bash cluster-home/tests/worker-disk-policy.sh policy` passes the named worker values, mount retention and control-plane isolation checks using local Talos config generation.

**Exit Criteria** The worker and control-plane config fixtures exercise the separate patch paths.

### Phase 1: Core
**Goal** Deliver a read-only batch preflight.

**Tasks**

- [ ] Implement cluster-home/infrastructure/talos/check-worker-disk.sh and add gate cases to cluster-home/tests/worker-disk-policy.sh. (depends on: Phase 0) - Acceptance: `bash cluster-home/tests/worker-disk-policy.sh gate` passes the exact-byte-boundary, inode shortage, bad node, stale or malformed stats, unsupported policy and failed API cases. A kubectl stub fails the test if any case attempts a write.

**Exit Criteria** Passing and refusal paths report their result and complete headlessly from recorded fixture inputs.

### Phase 2: Integration
**Goal** Make the live operator rollout reproducible from the verified artifacts.

**Tasks**

- [ ] Write cluster-home/infrastructure/talos/worker-disk-rollout.md with the canary, batch and rollback rules above. Use the Kubernetes and Talos CLI versions appropriate to the target, keep temporary machine configs private, and use the exact worker identity throughout. (depends on: Phase 1) - Acceptance: `bash cluster-home/tests/worker-disk-policy.sh rollout` checks the documented gate invocation with stubbed passing and failing observations. Test the documented rollback transform on a multi-document fixture with absent and pre-existing overrides. Assert that it restores each prior value and retains unrelated fields and documents.
- [ ] Add `- **talos**: Reclaim worker image cache earlier and check disk headroom before updates.` under Unreleased Fixed in CHANGELOG.md. (depends on: Phase 2 runbook) - Acceptance: `rg -Fx -- '- **talos**: Reclaim worker image cache earlier and check disk headroom before updates.' CHANGELOG.md` finds the entry and the staged diff locates it under Unreleased Fixed.

**Exit Criteria** `bash cluster-home/tests/worker-disk-policy.sh` and pre-commit on the changed files pass.

## Test Strategy

### Critical Scenarios

- **Happy path**: The worker is Ready, pressure is clear, and both filesystems meet their requirements. The gate passes at equality for the image budget and refuses one byte below it.
- **Edge case**: Kubelet has run a sweep with zero reclaim. The worker still has less free space than the batch needs. The gate refuses until a later read observes enough space.
- **Error case**: A node is a control plane, the API fails, a sample is stale, a property is missing, or an effective threshold differs from the supported policy. The gate reports the reason with a nonzero exit.

## Risks

- **Cache timing and image sizes**: Kubelet can miss the first sweep, and compressed image sizes understate unpacked peaks. Use sampled filesystem free bytes and a batch-specific peak measurement.
- **Native rollout cost**: Serial pulls can delay readiness, and retaining three log files reduces local history. Confirm useful retention and record native canary timing before expanding use.
- **Talos install configuration**: Fresh config from the existing cluster-wide patch can hit a UKI/kernel-argument validation conflict at cluster-home/infrastructure/talos/patch-all.yaml:13-19. Use the running config as the base for a no-reboot patch. Test generation with a disposable base and the real worker patch.
- **Simultaneous maintenance**: A second node operation can interfere with the canary or Longhorn recovery. Use the cluster's maintenance window, one worker at a time.
