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

Generate and validate a disposable worker machine config from the repository patches and a candidate overlay. Feed its resolved GC thresholds into a local model. Compare upstream defaults and the candidate for a synthetic update batch with and without time and eligible cache for GC.

The second pass uses a disposable Talos Docker cluster. Apply and roll back the overlay on its worker in no-reboot mode. Check the effective settings, kubelet start time and worker container identity. Cold-pull the two pinned Tdarr images and sample disk use. Use the measured change as a second model input (guess). Docker limits the comparison to a shared `arm64` filesystem.

## Guessed contract

- Input (guess): `machine.kubelet.extraConfig` with GC thresholds 65%/50%, `imageMaximumGCAge: 72h`, 10 MiB log rotation with three files per container, and serial pulls.
- Input (guess): one shared worker filesystem, a 17 GiB starting footprint, up to 6 GiB of immediately reclaimable image bytes, and 4 GiB of additional peak usage.
- Interface (guess): `bash demo.sh` generates and validates locally using Talos v1.13.4 and its default Kubernetes v1.36.1. The running cluster version requires separate evidence.
- Output (guess): an earlier sweep provides useful headroom when enough cache can be reclaimed before the batch. The table shows when the image filesystem crosses the pressure threshold and whether that pressure remains after modeled reclaim.

## Offline result

Run `bash docs/dev/project-management/spikes/worker-disks/demo.sh` from the spike worktree root. The demo uses `talosctl` v1.13.4, Mike Farah's `yq` v4 and Python 3.10 or later. It generates a machine config in memory, validates it in strict metal mode and runs the model with the GC thresholds from that config.

| Synthetic 4 GiB batch | Peak with 85/80 | Peak with 65/50 | Pressure after modeled reclaim |
| --- | ---: | ---: | --- |
| Sweep runs first and has 6 GiB of eligible cache | 21.00 GiB | 15.38 GiB | Clears at 85/80. Stays clear at 65/50. |
| Batch arrives before a sweep, with 6 GiB of eligible cache | 21.00 GiB | 21.00 GiB | Clears with either policy |
| Sweep runs first with zero eligible cache | 21.00 GiB | 21.00 GiB | Remains with either policy |

- In the model, pressure starts above 19.35 GiB used. The first case needs about 1.65 GiB of actual reclaim before the batch to stay below that threshold. The model assumes eligible bytes can be freed in whole MiB immediately. Containerd can take time to reclaim disk blocks, and layers can be shared.
- Each run uses the same burst size for both policies and varies the periodic GC thresholds, sweep timing and eligible bytes. It models threshold crossings and idealized reclaim. It does not simulate kubelet, containerd or pod events.
- Kubernetes v1.36.1 supports `imageMaximumGCAge`. The kubelet performs periodic image GC every five minutes and resets age tracking on restart. A 72-hour age limit gives no immediate age-based reclaim after a restart. [Feature gate history](https://v1-36.docs.kubernetes.io/docs/reference/command-line-tools-reference/feature-gates/#feature-gates-for-graduated-or-deprecated-features) · [Kubelet garbage collection](https://kubernetes.io/docs/concepts/architecture/garbage-collection/#container-image-lifecycle)
- Strict validation of the base repository config reproduced an install conflict between `patch-all.yaml`'s `extraKernelArgs` and the generated `grubUseUKICmdline: true`. The demo sets `grubUseUKICmdline: false` only in its generated config. The conflict applies to offline generation and validation of a fresh config. Existing node configs and boot behavior require separate evidence.

## Disposable cluster result

On 2026-12-06, a Talos v1.13.4 Docker cluster ran one control plane and one `arm64` worker with Kubernetes v1.36.1 and containerd 2.2.4. The cluster exposed its API on loopback and used its own configuration files. The worker's `imagefs` and `nodefs` reported the same shared Docker filesystem, about 1.79 TiB of capacity.

The worker accepted `worker-gc.yaml` with `talosctl patch machineconfig --mode=no-reboot`. Kubelet's process start time changed. The worker kept the same boot ID and Docker start time, with restart count zero. The effective options came from `/api/v1/nodes/<worker>/proxy/configz`.

| Kubelet option | Baseline | Patched |
| --- | ---: | ---: |
| Image GC high / low | 85% / 80% | 65% / 50% |
| Maximum unused image age | Disabled | 72 hours |
| Container log rotation | 10 MiB, 5 files | 10 MiB, 3 files |
| Serial image pulls | Off | On |
| Hard free-byte thresholds | 15% imagefs, 10% nodefs | 15% imagefs, 10% nodefs |

Two Pods on the worker cold-pulled the pinned Tdarr 2.96.01 server and node images from the [HelmRelease](../../../../../cluster-home/operations/media/tdarr/helmrelease.yaml). The Pods ran a sleep command without Tdarr data, volumes or credentials. The local admission policy warned that the probe Pods omitted two restricted-profile settings (`runAsNonRoot` and `seccompProfile`).

- Across 49 samples at about two-second intervals, imagefs free space fell from 1,854,816,088,064 to 1,850,269,212,672 bytes. That is a 4.23 GiB sampled peak increase. The imagefs usage counter increased by 4.23 GiB. Free space stayed above 94%, and every sample reported `DiskPressure=False`.
- Both Pods were ready in 82.64 seconds. Events reported 54.555 seconds for the node pull and 27.259 seconds for the server pull, with about 54.55 seconds of queue time for the server. This measures one serialized run.
- The pinned registry manifests list 1,748,741,436 bytes of unique compressed layers for the `amd64` pair and 1,533,263,944 for `arm64`, counted once per layer digest. These figures measure registry layer sizes. The production workers use `amd64` and need their own unpack and peak measurements. [Proxmox image definition](../../../../../cluster-home/infrastructure/terraform/modules/proxmox_node/main.tf)
- A second sweep test used 6%/5% on the sandbox worker so GC would run on the large filesystem without a disk fill. The first sweep at kubelet startup freed zero bytes. Five minutes later, the space GC metric counted two images, both Tdarr references disappeared, and imagefs usage returned from 4,735,213,568 to 190,308,352 bytes after containerd reclaimed the blocks. The low target required about 14.29 GB, so the kubelet reported a shortfall despite reclaiming about 4.23 GiB of actual disk use. The Pod deletion wait timed out during the kubelet restart. Both Pods and their containers were gone before the second sweep.
- Rollback removed the added `machine.kubelet.extraConfig` map from the sandbox worker. Talos rejected a JSON6902 patch for its multi-document config, so rollback used the current config with that map deleted and `apply-config --mode=no-reboot`. Kubelet restarted and `/configz` returned to the baseline. The worker kept the same boot ID, Docker start time and containerd process. `Ready=True` and `DiskPressure=False` kept their original transition times. The disposable cluster was then destroyed.

Run `bash docs/dev/project-management/spikes/worker-disks/demo.sh --peak-added-mib 4337` from the spike worktree to replay the rounded-up measured demand. On the modeled 22.76 GiB disk, starting at 17 GiB used, the batch needs 1.89 GiB reclaimed in advance to stay below the pressure threshold. The 65/50 sweep with 6 GiB eligible lowers modeled peak demand to 15.62 GiB. With no sweep or no eligible cache, demand reaches 21.24 GiB.

## Open questions

- How much real space can image GC reclaim before an update? Use `stats/summary` for `node.fs` and `node.runtime.imageFs` capacity, free bytes and inodes. Use local image inventory and container references to estimate reclaimable layers. Check logs, writable layers and `emptyDir` use.
- What are the cold-pull peak and duration on a 22.8 GiB `amd64` worker with its usual workload? Measure both pull modes before setting a canary threshold and batch size.
- Can a worker reclaim enough with 65/50 before a typical batch? Rehearse on an isolated Proxmox worker with a representative mix of active images, unused images, logs and local volumes.

## Graduates to

A PRD could specify one worker canary with a baseline for image and node filesystem use, image eligibility, logs and local volumes. It could then specify the evidence needed to roll out the settings or stage updates based on measured free space.
