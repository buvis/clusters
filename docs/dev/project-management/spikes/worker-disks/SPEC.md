# Spike: grow the worker system disks

## Idea (verbatim, follow-up item 5)

> Grow the worker disks (22.8 GiB now). A large batch of updates evicts pods.

## Facts

- `cluster-home/infrastructure/terraform/config.yaml`: every VM has `disk_sizes.system: 24`. Data disks are 508 (higgs workers 01-03) and 170 (feynman workers 04-07). The 22.8 GiB is the system disk, which holds Talos EPHEMERAL (images, container logs).
- Datastores: `higgs-tank` (higgs), `feynman-tank` (feynman); system disks sit on `local-lvm` (Terraform module `cluster-home/infrastructure/terraform/modules/proxmox_node/main.tf`).
- feynman is 3.5x vCPU oversubscribed (project memory); its storage headroom is unknown.

## Smallest end-to-end outcome

On one worker, chosen by the maintainer at build time:

1. Raise its `disk_sizes.system` from 24 to 48 in a spike copy of the Terraform config, `terraform plan` shows an in-place disk resize (no VM replacement), apply it.
2. After one reboot, `talosctl get volumestatus EPHEMERAL` on that node shows the larger size and `kubectl describe node` shows larger `ephemeral-storage` capacity.

Build-time gate: growing a disk cannot be undone. The maintainer approves the node and the size before apply. The node is drained first; Longhorn must be fully healed before and after (same gate as `buvisctl update talos`).

## Guessed contract

- The bpg Proxmox provider resizes a disk in place when `size` grows (guess).
- `local-lvm` on both hosts has 24 GiB free per worker (guess, check `pvesm status`).
- Talos grows the EPHEMERAL partition to fill the disk on boot without a reinstall (guess).
- 48 GiB is enough for the tdarr image plus a full Renovate batch (guess).

## Graduates to

A PRD that applies the size to all seven workers one node at a time through the Longhorn health gate, or, if Talos does not grow EPHEMERAL in place, a PRD for a per-node reinstall.
