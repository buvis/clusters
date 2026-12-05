# Spike: stop disk-pressure evictions on the 23 GiB worker disks

## Idea (verbatim, follow-up item 5)

> Grow the worker disks (22.8 GiB now). A large batch of updates evicts pods.

Growing is ruled out (maintainer, 2026-12-05): the Proxmox hosts' disks are fully allocated, so a bigger system disk needs new hardware and a cluster rebuild. This spike works on the demand side instead.

## Facts

- Every node reports 23308Mi `ephemeral-storage` capacity (checked 2026-12-05).
- `cluster-home/infrastructure/talos/patch-worker.yaml` sets no kubelet disk options, so kubelet runs its defaults: image GC starts at 85% use (`imageGCHighThresholdPercent`), and eviction fires below 15% free `imagefs`/`nodefs` (about 3.4 GiB). GC and eviction trigger at the same point, so GC never frees space ahead of an eviction.
- The 2026-11-28 incident: about 20 HelmReleases pulled at once, all seven workers hit DiskPressure.

## Smallest end-to-end outcome

On one worker, chosen by the maintainer at build time, through a Talos machine-config patch (no reboot, no reinstall):

1. Measure today's use per node: images, container logs, emptyDirs (`kubectl get --raw /api/v1/nodes/<node>/proxy/stats/summary`).
2. Set `imageGCHighThresholdPercent: 65`, `imageGCLowThresholdPercent: 50`, `imageMaximumGCAge` (for example `72h`), `containerLogMaxSize`/`containerLogMaxFiles`, and keep `serializeImagePulls: true`, under `machine.kubelet.extraConfig`.
3. Show kubelet accepted the settings (`/configz`), image use drops to under 50% after GC, and a forced pull of the tdarr images on that node completes with no DiskPressure.

## Guessed contract

- Talos passes these keys through `machine.kubelet.extraConfig` and restarts only kubelet (guess).
- `imageMaximumGCAge` is available on the cluster's Kubernetes version (guess, check the version gate).
- Unused images, not logs or emptyDirs, take most of the disk (guess, step 1 confirms).
- With GC at 65%, a staged Renovate batch fits without eviction (guess).

## Graduates to

A PRD that adds the kubelet settings to `patch-worker.yaml` for all workers, applied one node at a time, plus Renovate batching (`prConcurrentLimit` or a schedule) if step 1 shows pulls still spike. If step 1 shows the disk is full of in-use images, the honest result is a note in follow-up item 5 that the disk size limits what can run per node.
