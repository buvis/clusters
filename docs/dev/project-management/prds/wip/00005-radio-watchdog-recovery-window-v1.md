---
design: skip
default_model: opus
model_tier_rationale: correctness depends on probe deadlines and distinguishing rollout request failures from wait failures
---

# Radio watchdog recovery window

Source: [Radio watchdog investigation, item 17](../../notes/follow-ups-2026-11-29.md).

## Overview

### Problem Statement

On November 17 and 19 the watchdog exited 1 after its only post-restart Mopidy probe. Neither pod retained the probe result or the rollout outcomes. A local replay reproduced a false alarm when Mopidy reported `stopped` once and would have reported `playing` on the next probe. The evidence cannot establish whether either incident followed that sequence.

### Target Users

The cluster-home operator receives radio-watchdog alerts and uses retained pod status to diagnose failures.

### Success Metrics

Delayed playback recovery exits 0 without a high alert. Persistent failure exits 1 with one high alert attempt and enough evidence in pod status to distinguish failed rollout commands, stopped playback and an unreachable API.

## Functional Decomposition

### Capability: Confirm recovery

#### Feature: Poll Mopidy after one ordered restart

- **Description**: Allow playback time to resume before raising a manual-intervention alert.
- **Inputs**: The existing two-probe unhealthy decision and Mopidy playback RPC.
- **Outputs**: The existing warning followed by either one recovery notification or one high-priority notification.
- **Behavior**: Attempt snapserver restart and rollout wait first, then Mopidy restart and rollout wait, once each. Continue to Mopidy even if a snapserver command fails. Start the first recovery probe immediately after the rollout attempts. Start up to 12 probes at ten-second intervals within a 120-second window. Count request time toward the interval. Keep the existing five-second RPC timeout and stop when the window expires. Accept the first `playing`, including on the last attempt. Sample snapserver once after polling for diagnostic context. Only Mopidy decides recovery.

### Capability: Explain failed recovery

#### Feature: Preserve the last observation

- **Description**: Make failure evidence readable after kubelet logs and ntfy messages expire.
- **Inputs**: Result of each deployment's restart request and rollout wait, number of recovery probes, final Mopidy and snapserver states.
- **Outputs**: One compact, human-readable termination message and log line on either recovery outcome. Keep the outcome, mopidy, snapserver, probes, snapserver_rollout and mopidy_rollout fields as space-separated key=value pairs. Add snapserver_restart and mopidy_restart for the restart request exit codes. The two rollout fields hold the wait exit codes.
- **Behavior**: Record each command outcome separately. A successful wait cannot erase a failed restart request. Write the summary before attempting the final notification. An ntfy delivery failure still exits 1 with evidence intact. Include state and outcomes only. Kubernetes exposes the text written to `/dev/termination-log` in the terminated container status. [Kubernetes termination messages](https://kubernetes.io/docs/tasks/debug/debug-application/determine-reason-pod-failure/)

## Structural Decomposition

### Repository Structure

```text
cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml
cluster-home/tests/snapcast-watchdog.sh
CHANGELOG.md
```

### Module: Watchdog

- **Maps to capability**: Confirm recovery and explain failed recovery.
- **Location**: `cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml`
- **Responsibility**: Run the embedded shell command with the existing service account, schedule, resource limits and 600-second Job deadline.
- **Exports**: Process exit status, notifications and termination message.

### Module: Watchdog regression test

- **Maps to capability**: Verify playback decisions and failure evidence.
- **Location**: `cluster-home/tests/snapcast-watchdog.sh`
- New symbols: `cluster-home/tests/snapcast-watchdog.sh`
- **Responsibility**: Execute the actual manifest command offline after resolving Flux's escaped shell substitutions. Stub curl, kubectl and sleep, and capture the termination message in a temporary file.
- **Exports**: A shell test runnable from the repository root.

### Module: Release notes

- **Maps to capability**: Explain the change to the operator.
- **Location**: `CHANGELOG.md`
- **Responsibility**: Describe the alert change and where to find the failure evidence.
- **Exports**: One radio entry under Unreleased / Fixed.

## Dependency Graph

### Foundation Layer (Phase 0)

- Regression test depends only on the existing manifest and local shell tools.

### Core Layer (Phase 1)

- Watchdog changes depend on the failing regression test.

### Integration Layer (Phase 2)

- Release notes depend on the verified watchdog behavior.

## Implementation Phases

### Phase 0: Foundation

- [ ] Recheck the premise that the manifest reads Mopidy once after the existing 30-second recovery wait and omits the termination summary. If either has changed, report the difference and skip the obsolete edit. Add the offline test. Acceptance: run `bash cluster-home/tests/snapcast-watchdog.sh` against the original manifest and observe a delayed-recovery assertion fail.

**Exit Criteria**: The failure follows from the actual embedded script's exit or alert decision.

### Phase 1: Core

- [ ] Implement polling and capture the four rollout command outcomes in the existing inline script (depends on Phase 0). Acceptance: the shell test verifies the cases below, including command order, exact attempt limit and persisted evidence.

**Exit Criteria**: The offline test passes without cluster access, external notifications or real sleeps.

### Phase 2: Integration

- [ ] Add the Unreleased / Fixed entry (depends on Phase 1). Acceptance: the entry names the radio watchdog and its retained failure message.

**Exit Criteria**: The watchdog shell test, repository YAML lint, and `git diff --check` pass. After normal GitOps delivery, verify the live CronJob contains the termination-message write and inspect the next scheduled Job. Use kubectl or Flux with `--kubeconfig cluster-home/infrastructure/.kube/kubeconfig`. Verify failure paths offline.

## Test Strategy

### Critical Scenarios

- A healthy initial check, or a healthy second check, exits 0 without restarts or alerts.
- Immediate recovery stops polling after one attempt. Recovery on the last attempt also exits 0. Both issue one warning and one low alert, including when snapserver's API is unreachable.
- Persistent `stopped` and persistent `unreachable` each exhaust the polling window, exit 1, attempt exactly one high alert and retain the correct final observations. Use a simulated clock and five-second probe latency to verify attempt spacing, the 120-second cap and no sleep after the final attempt.
- Exercise failed restart requests and failed rollout waits separately. Assert both deployments are attempted in order exactly once. A failed high-alert delivery leaves the original termination summary intact.

## Risks

- Slow RPC calls consume the Job budget. Limit polling to 120 seconds including probe time. Keep the existing 120-second rollout waits. Keep snapserver's retries outside the poll.
- Kubernetes retains the message only while the pod record exists. Write a short summary of outcomes with no credentials, headers or raw response bodies.
