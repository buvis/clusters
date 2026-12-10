---
default_model: opus
model_tier_rationale: Cutover ordering and credential rotation must keep one working reannouncer across restarts.
eligibility: test "$(grep -c -E '^ +SECRET_QUI_(USERNAME|PASSWORD|SESSION_SECRET):' cluster-home/operations/flux-system/extras/cluster-secrets.yaml)" = 3
---
# Replace qbrr with qui for newly added torrents

Source: `docs/dev/project-management/spikes/qbrr-to-qui/SPEC.md` on `master`. The prototype is disposable. Build the production release and its tests independently.

## Overview

### Problem Statement

When a tracker has not yet registered a new torrent, its first announce can fail. The media cluster uses qbrr to retry that announce. Its image is pinned in `cluster-home/operations/media/qbittorrent/qbrr.yaml:33-44`, outside the repository's Helm values filename pattern. The deployed tqm jobs tag torrents, clean them and find orphan files. None requests a tracker retry.

### Target Users

The home cluster operator needs newly added torrents to recover automatically and needs the configuration to survive pod replacement and credential changes.

### Success Metrics

In the spike, qbrr 0.1.6 and qui 1.37.0 each sent one force-reannounce for the rejected torrent and zero for the healthy control. qBittorrent 5.3.1 then reached the tracker successfully. The production release must reproduce those counts in the same recover-on-first-retry scenario. The operator accepted a five-minute window from addition. Resuming an older torrent does not reopen it.

## Functional Decomposition

### Capability: Recover a new torrent

#### Feature: Retry an unsuccessful first announce

- **Description**: Enable qui's built-in Reannounce function on the media qBittorrent instance.
- **Inputs**: A stalled upload or download, the time it was added, and its tracker status.
- **Outputs**: A retry through the qBittorrent API for an eligible failed torrent. A success event for its hash when the tracker recovers.
- **Behavior**: Use the tested settings below. Keep the default cooldown between scan cycles. A healthy tracker, a torrent still within its initial wait, or a torrent older than 300 seconds receives no forced announce from the scan. Limit retries to three per cycle. Exhaustion leaves the torrent in place.

```json
{"enabled":true,"monitorAll":true,"initialWaitSeconds":15,"reannounceIntervalSeconds":7,"maxAgeSeconds":300,"maxRetries":3,"aggressive":false}
```

### Capability: Operate one persistent reannouncer

#### Feature: Preserve the instance and reconcile its login

- **Description**: Run one qui replica with private administration, writable persistent storage at `/config`, and the tested qui version pinned by digest.
- **Inputs**: A dedicated Longhorn claim, a stable qui administrative login from the Flux secret substitution keys `SECRET_QUI_USERNAME` and `SECRET_QUI_PASSWORD`, the qui session secret from `SECRET_QUI_SESSION_SECRET`, and the media qBittorrent username and password from the existing Flux secret substitution. The maintainer adds the three `SECRET_QUI_*` keys to `cluster-home/operations/flux-system/extras/cluster-secrets.yaml` before this PRD runs; the eligibility check holds the PRD until all three are in that file (decided 2026-12-10, backlog review B2). `SECRET_QUI_SESSION_SECRET` has at least 32 characters and never changes after the first start: qui v1.37.0 documents that a changed `sessionSecret` "breaks decryption of stored instance passwords".
- **Outputs**: One authenticated qui instance pointing to the existing qBittorrent Service on port 8080. No media filesystem access is needed.
- **Behavior**: Persist the SQLite database and its decryption material. Repeat setup against the existing instance after a restart. Apply a changed Kubernetes Secret to that same instance without manual UI work. If credentials are rejected, report failure without printing them or marking the instance ready for cutover.

#### Feature: Hand off tracker retries

- **Description**: Move ownership from qbrr to qui after validating the release in a disposable cluster.
- **Inputs**: The current qbrr release and a verified qui release. Flux prunes removed declarations under `cluster-home/operations/flux-system/gotk-sync.yaml:17-25`.
- **Outputs**: One active reannouncer in `media`. Existing qBittorrent, tqm, VPN and torrent data keep their current configuration.
- **Behavior**: Stage qui with monitoring disabled. Verify its stored instance connects. Stop qbrr and verify its pod has stopped before enabling qui. For rollback, disable qui monitoring before restoring qbrr. A short gap in retries is acceptable during the handoff (guess).

## Structural Decomposition

### Repository Structure

```text
cluster-home/operations/media/qui/helmrelease.yaml          qui workload and health checks
cluster-home/operations/media/qui/pvc.yaml                  dedicated configuration volume
cluster-home/operations/media/qui/secret.yaml               credential references and substitution
cluster-home/operations/media/qui/configure-instance.yaml   repeatable instance configuration
cluster-home/operations/media/qbittorrent/qbrr.yaml         retire after handoff
cluster-home/tests/qui-reannounce.sh                        run release acceptance checks
cluster-home/tests/qui-tracker-fixture.py                   local tracker and request recorder
CHANGELOG.md                                               record the operator-visible change
```

### Module: qui release

- **Maps to capability**: Operate one persistent reannouncer.
- **Responsibility**: Supply the workload, private administration, storage and credentials. Use the existing qBittorrent Service and Secret variable names. Take the qui login from `SECRET_QUI_USERNAME` and `SECRET_QUI_PASSWORD` and the session secret from `SECRET_QUI_SESSION_SECRET`, substituted into `cluster-home/operations/media/qui/secret.yaml`. Expose no public ingress or media mount.
- **Exports**: A media HelmRelease and its dedicated claim and Secret.
- New symbols: `cluster-home/operations/media/qui/helmrelease.yaml`, `cluster-home/operations/media/qui/pvc.yaml`, `cluster-home/operations/media/qui/secret.yaml`, `SECRET_QUI_USERNAME`, `SECRET_QUI_PASSWORD`, `SECRET_QUI_SESSION_SECRET`

### Module: Instance configuration

- **Maps to capability**: Recover a new torrent.
- **Responsibility**: Configure the stored instance through qui's authenticated API. Reconcile monitoring and credentials on first boot and subsequent updates.
- **Exports**: One configured, connected instance with the requested monitoring state.
- New symbols: `cluster-home/operations/media/qui/configure-instance.yaml`

### Module: Release checks and handoff

- **Maps to capability**: Recover a new torrent and operate one persistent reannouncer.
- **Responsibility**: Exercise the rendered production manifests with synthetic credentials and private torrents. Check owner transitions and retire qbrr.
- **Exports**: A headless test runner with storage, recovery, rotation and handoff scenarios.
- New symbols: `cluster-home/tests/qui-reannounce.sh`, `cluster-home/tests/qui-tracker-fixture.py`

## Dependency Graph

### Foundation Layer (Phase 0)

- **qui release**: Depends on the existing media qBittorrent Service, Flux substitutions and Longhorn storage class.

### Core Layer (Phase 1)

- **Instance configuration**: Depends on the qui release and writable configuration volume.

### Integration Layer (Phase 2)

- **Release checks and handoff**: Depends on the release and instance configuration. Use a disposable cluster for destructive test cases.

## Implementation Phases

Every live check uses `kubectl --kubeconfig cluster-home/infrastructure/.kube/kubeconfig` and `flux --kubeconfig cluster-home/infrastructure/.kube/kubeconfig`.

### Phase 0: Foundation

**Goal**: Start qui with persistent configuration and monitoring disabled.

**Tasks**:

- [ ] Add the qui workload, claim and Secret, plus the storage check (depends on: Foundation Layer inputs). Acceptance: `bash cluster-home/tests/qui-reannounce.sh storage` renders the release with dummy credentials, starts it, verifies private administration and a dedicated writable claim, and confirms the same configuration survives pod replacement.

**Exit Criteria**: qui starts without taking ownership of tracker retries.

### Phase 1: Core

**Goal**: Reproduce recovery and manage credentials without operator input.

**Tasks**:

- [ ] Configure the instance and its retry settings. Build the tracker fixture (depends on: Phase 0). Acceptance: `bash cluster-home/tests/qui-reannounce.sh recovery` verifies the settings read back from qui. It records the initial rejection, one forced retry for that hash, subsequent tracker acceptance, and a success event. It also checks zero forced retries for a healthy control and an otherwise eligible torrent resumed more than 300 seconds after addition.
- [ ] Reconcile credentials and instance state across replacement and rotation (depends on: instance configuration). Acceptance: `bash cluster-home/tests/qui-reannounce.sh rotation` replaces the pod, checks the instance ID and settings, rejects an invalid login, then changes both the test client's password and the Secret. Require a fresh authenticated connection and a successful retry on the same instance. Fail if logs contain either dummy password.

**Exit Criteria**: All three scenarios pass against the production manifests in isolation.

### Phase 2: Integration

**Goal**: Transfer ownership with an observable rollback path.

**Tasks**:

- [ ] Rehearse the staged cutover and rollback (depends on: Phase 1). Acceptance: `bash cluster-home/tests/qui-reannounce.sh handoff` exercises both directions in the disposable cluster, checks the outgoing owner has stopped before activating its replacement, and verifies a new rejected torrent recovers after each handoff.
- [ ] Add the qui release to the live cluster with monitoring disabled: commit, push and reconcile (depends on: successful rehearsal). Acceptance: `kubectl -n media get helmrelease qui -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}'` prints `True` and the configure job reports the instance connected with monitoring off.
- [ ] Retire the qbrr release (depends on: previous task). Premise: the media HelmRelease still runs the pinned qbrr daemon with no other workload or custom arguments. Re-check the current manifest and running release immediately before removal. If the premise fails, skip removal and report the drift. `git rm cluster-home/operations/media/qbittorrent/qbrr.yaml`, commit, push and reconcile. Acceptance: `kubectl -n media get helmrelease qbrr` returns NotFound and no qbrr pod is listed.
- [ ] Enable qui monitoring and update the changelog: commit, push and reconcile (depends on: previous task). Acceptance: the configure job reports monitoring on, one qui replica is Ready, and HelmReleases `qbittorrent` and `tqm` are Ready.

**Exit Criteria**: The handoff passes, the final release state matches Git, and the existing repository checks pass.

## Test Strategy

### Critical Scenarios

- **Happy path**: A private tracker rejects a new torrent until the daemon explicitly asks qBittorrent to reannounce. Record the request, the tracker's acceptance and the matching qui activity.
- **Edge case**: Seed test state for an old, briefly active torrent. Confirm it remains stalled with a failing tracker while a new control recovers in the same scan window.
- **Error case**: A wrong password must fail a fresh connection. Supply the corrected Secret, repeat setup and verify one working instance. Keep real credentials, torrents and trackers out of every test.

## Risks

- **Duplicate announces**: Flux can apply adds and removals in a different order than their filenames. Verify the outgoing owner's state between transitions.
- **Credential loss**: Retain the database and decryption material together across upgrades. Test rotation against an expired session or a new connection so that a cached login cannot mask failure.
- **Recovery window**: qui measures wall time since addition. This accepted difference makes qbrr's active-time behavior for older resumed torrents outside the contract.
