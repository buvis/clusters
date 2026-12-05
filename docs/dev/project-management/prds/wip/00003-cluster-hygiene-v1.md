---
design: skip
default_model: opus
model_tier_rationale: deletes live cluster objects, including two PVCs; premise re-checks must stop rather than force
---

# Cluster hygiene after the VPN rollout

Source: `docs/dev/project-management/notes/follow-ups-2026-11-29.md` items 6 (MinIO part), 8 (cluster parts) and 12. Longhorn visibility is PRD 00002.

## Problem

Four small leftovers make the cluster harder to read or keep stale config alive:

- Renovate cannot see the MinIO chart (5.0.14): the `# renovate: registryUrl=https://charts.min.io/` comment sits between `chart: minio` and `version:`, so the regex manager in `renovate.json` (comment, then `chart:`, then `version:`) never matches.
- 26 pods evicted on 2026-06-20 still exist as `Failed` records: 10 `kube-tools/kyverno-reports-controller-*`, 8 `openfaas/prometheus-*`, 8 `storage/csi-attacher-*`.
- The Koolna workspace `koolna/test-private` (created 2026-04-16) has had an evicted pod since 2026-06-20 and still holds two Longhorn PVCs (`test-private-cache` 5Gi, `test-private-workspace` 10Gi). No manifest in this repo creates it. The maintainer's follow-up plan lists it for deletion.
- qBittorrent's LoadBalancer Service still exposes the NordVPN-era `bittorrent` port (`${SECRET_VPN_BT_FORWARD_PORT}`). Nothing can answer on it: gluetun admits only inbound 8080 (`FIREWALL_INPUT_PORTS: "8080"`), and qBittorrent binds the ProtonVPN forwarded port on `wg0` (verified 2026-12-04).

## Solution

Move the MinIO comment, delete the dead pod records and the test workspace, and drop the dead Service port, each behind a premise re-check. MinIO follows the preset defaults; it serves only backups.

## Requirements

### Must have
- Renovate's regex manager matches the MinIO chart.
- No Evicted pod from June 2026 remains.
- No `test-private` Koolna, pod or PVC remains in koolna.
- The qBittorrent Service exposes only `http` 8080; a test keeps it that way.
- Every deletion re-checks its premise first; a failed premise skips that item and reports it.

### Nice to have
- None.

## Implementation

### Module: renovate visibility
- **Location**: `cluster-home/operations/storage/minio/helmrelease.yaml`
- **Responsibility**: Put `# renovate: registryUrl=https://charts.min.io/` on the line directly above `chart: minio`, at the same indent.
- **Exports**: none

### Module: qbittorrent service
- **Location**: `cluster-home/operations/media/qbittorrent/helmrelease.yaml`, `cluster-home/tests/qbittorrent-port.sh`, `CHANGELOG.md`
- **Responsibility**: Delete the comment `# Legacy LAN port...` and the whole `bittorrent:` block under `service.app.ports`. Extend the test with `yq --exit-status '.spec.values.service.app.ports | has("bittorrent") | not'`. Add `- **media**: drop qBittorrent's unused LAN peer port` under `### Removed` in `[Unreleased]`.
- **Exports**: none

### Module: cluster cleanup
- **Location**: live cluster only (`kubectl --kubeconfig cluster-home/infrastructure/.kube/kubeconfig`); record results in `docs/dev/project-management/notes/follow-ups-2026-11-29.md`
- **Responsibility**: Delete the June evicted pods and the `test-private` Koolna.
- **Exports**: none

### Dependencies
- renovate visibility: No dependencies (foundation)
- qbittorrent service: No dependencies (foundation)
- cluster cleanup: No dependencies (foundation)

## Tasks

### Phase 0: Foundation
- [ ] Move the MinIO renovate comment - Acceptance: `rg -U -c "# renovate: registryUrl=https://charts.min.io/\n *chart: minio\n *version: " cluster-home/operations/storage/minio/helmrelease.yaml` prints `1`; `pre-commit run --files cluster-home/operations/storage/minio/helmrelease.yaml` passes.
- [ ] Drop the qBittorrent `bittorrent` Service port, extend `cluster-home/tests/qbittorrent-port.sh`, add the CHANGELOG line. Premise: `.spec.values.controllers.qbittorrent.containers.gluetun.env.FIREWALL_INPUT_PORTS` is still `"8080"`; if not, skip and report - Acceptance: `bash cluster-home/tests/qbittorrent-port.sh` exits 0, and exits non-zero against `git show HEAD:cluster-home/operations/media/qbittorrent/helmrelease.yaml` copied to a scratch tree; after push and `flux reconcile kustomization flux-system --with-source`, `kubectl -n media get svc qbittorrent -o jsonpath='{.spec.ports[*].name}'` prints `http`.

### Phase 1: Core
- [ ] Delete the June evicted pods. Premise, per pod: `status.phase` is `Failed`, `status.reason` is Evicted, and status.startTime is before `2026-07-01T00:00:00Z`; skip any pod that fails it, and skip `koolna/test-private` (next task) (depends on: Phase 0) - Acceptance: `kubectl get pods -A --field-selector=status.phase=Failed -o json | jq '[.items[] | select(.status.reason=="Evicted" and .status.startTime < "2026-07-01")] | length'` prints `0` once the Koolna task is also done.
- [ ] Delete the Koolna `koolna/test-private`. Premise: `rg -l test-private cluster-home` finds no manifest, the Koolna still exists, and its pod is still `Failed`/Evicted; if any premise fails, skip and report. Use `kubectl -n koolna delete koolna test-private` and let owner references remove the pod, Service and PVCs (depends on: Phase 0) - Acceptance: `kubectl -n koolna get koolna,pod,svc,pvc -o name` lists nothing containing `test-private`; `kubectl -n koolna get deploy koolna-operator koolna-webui` shows both available.
- [ ] Tick follow-up items 8 (evicted pods and `koolna/test-private` parts) and 12 in `docs/dev/project-management/notes/follow-ups-2026-11-29.md`, and note the MinIO part of item 6 as done (depends on: previous tasks) - Acceptance: `rg -n "^- \[x\] 12\." docs/dev/project-management/notes/follow-ups-2026-11-29.md` matches.

## Success Criteria

- `bash cluster-home/tests/qbittorrent-port.sh` passes.
- The MinIO regex check above prints `1`.
- No June Evicted pod and no `test-private` object remain.
- Flux Kustomizations and media HelmReleases Ready after the push.
