# Spike: stop disk-pressure evictions on the 23 GiB worker disks

## Idea (verbatim, follow-up item 5)

> Grow the worker disks (22.8 GiB now). A large batch of updates evicts pods.

The Proxmox hosts' disks are fully allocated (maintainer, 2026-12-05). A bigger system disk needs new hardware and a cluster rebuild. This spike explores earlier image garbage collection (GC).

## Facts

- Every node reported 23308Mi `ephemeral-storage` capacity on 2026-12-05. The model uses that figure as an estimate for `imagefs` capacity (guess).
- The repository worker patch sets no kubelet disk options. Upstream kubelet defaults are 85%/80% for periodic image GC and 15%/10% free for `imagefs`/`nodefs` disk pressure. The eviction manager can reclaim resources after pressure and before evicting any pods. [Kubelet configuration](https://v1-36.docs.kubernetes.io/docs/reference/config-api/kubelet-config.v1beta1/) · [Node-pressure eviction](https://kubernetes.io/docs/concepts/scheduling-eviction/node-pressure-eviction/)
- Talos v1.13.4 sets `serializeImagePulls` to false when the worker config omits it. The candidate's `true` is a behavior change that can make rollouts slower. [Talos v1.13.4 kubelet configuration source](https://github.com/siderolabs/talos/blob/v1.13.4/internal/app/machined/pkg/controllers/k8s/kubelet_spec.go#L317-L336)
- The 2026-11-28 incident: about 20 HelmReleases pulled at once, all seven workers hit DiskPressure.

## Smallest end-to-end outcome

Generate and validate a disposable worker machine config from the repository patches and a candidate overlay. Feed its resolved GC thresholds into a local model. Compare upstream defaults and the candidate for a synthetic update batch with and without time and eligible cache for GC. Keep production worker measurement, `/configz`, and a Tdarr canary out of this sandbox.

## Guessed contract

- Input (guess): `machine.kubelet.extraConfig` with GC thresholds 65%/50%, `imageMaximumGCAge: 72h`, 10 MiB log rotation with three files per container, and serial pulls.
- Input (guess): one shared worker filesystem, a 17 GiB starting footprint, up to 6 GiB of immediately reclaimable image bytes, and 4 GiB of additional peak usage.
- Interface (guess): `bash demo.sh` generates and validates locally using Talos v1.13.4 and its default Kubernetes v1.36.1. The running cluster version requires separate evidence.
- Output (guess): an earlier sweep provides useful headroom when enough cache can be reclaimed before the batch. The table shows when the image filesystem crosses the pressure threshold and whether that pressure remains after modeled reclaim.

## Sandbox result

Run `bash docs/dev/project-management/spikes/worker-disks/demo.sh` from the spike worktree root. The demo uses `talosctl` v1.13.4, Mike Farah's `yq` v4 and Python 3.10 or later. It generates a machine config in memory, validates it in strict metal mode and runs the model with the GC thresholds from that config.

| Synthetic 4 GiB batch | Peak with 85/80 | Peak with 65/50 | Pressure after modeled reclaim |
| --- | ---: | ---: | --- |
| Sweep runs first and has 6 GiB of eligible cache | 21.00 GiB | 15.38 GiB | Clears at 85/80. Stays clear at 65/50. |
| Batch arrives before a sweep, with 6 GiB of eligible cache | 21.00 GiB | 21.00 GiB | Clears with either policy |
| Sweep runs first with zero eligible cache | 21.00 GiB | 21.00 GiB | Remains with either policy |

- In the model, pressure starts above 19.35 GiB used. The first case needs about 1.65 GiB of actual reclaim before the batch to stay below that threshold. The model assumes eligible bytes can be freed in whole MiB immediately. Containerd can take time to reclaim disk blocks, and layers can be shared.
- The model holds burst size fixed and varies only periodic GC thresholds, timing and eligible bytes. It represents threshold crossings and idealized reclaim. Live kubelet behavior, node conditions, pod evictions, log rotation, image ages and pull throughput require runtime measurement.
- Kubernetes v1.36.1 supports `imageMaximumGCAge`. The kubelet performs periodic image GC every five minutes and resets age tracking on restart. A 72-hour age limit gives no immediate age-based reclaim after a restart. [Feature gate history](https://v1-36.docs.kubernetes.io/docs/reference/command-line-tools-reference/feature-gates/#feature-gates-for-graduated-or-deprecated-features) · [Kubelet garbage collection](https://kubernetes.io/docs/concepts/architecture/garbage-collection/#container-image-lifecycle)
- Strict validation of the base repository config reproduced an install conflict between `patch-all.yaml`'s `extraKernelArgs` and the generated `grubUseUKICmdline: true`. The demo sets `grubUseUKICmdline: false` only in its generated config. The conflict applies to offline generation and validation of a fresh config. Existing node configs and boot behavior require separate evidence.

## Open questions

- How much real space can image GC reclaim before an update? Use `stats/summary` for `node.fs` and `node.runtime.imageFs` capacity, free bytes and inodes. Use local image inventory and container references to estimate reclaimable layers. Check logs, writable layers and `emptyDir` use.
- How much disk does a cold Tdarr pull need at peak, and how long do serial pulls add to the rollout? Measure both before choosing a canary pass threshold and batch size.
- Can a no-reboot Talos change deliver the candidate settings and recover cleanly? Confirm the worker version and check `/configz`, kubelet restart scope, boot ID, sustained free space and pod events in a sandbox canary.

## Graduates to

A PRD could specify one worker canary with a baseline for image and node filesystem use, image eligibility, logs and local volumes. It could then specify the evidence needed to roll out the settings or stage updates based on measured free space.
