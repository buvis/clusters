# Project Capsule: buvis/clusters (cluster-home)

Generated: 2026-11-29

## Key Invariants

- Flux applies `master` of this repo. A change is live only after commit, push, `flux reconcile kustomization flux-system --with-source`. No `kustomization.yaml` per app dir: the flux-system Kustomization picks up every manifest under `cluster-home/operations/`, so a new dir needs no registration.
- Flux `postBuild.substituteFrom` replaces every `${VAR}` in every manifest (cluster-secrets, cluster-config). Inline shell needs `$${VAR}`. `${NETWORK_CIDR_*}`, `${TIMEZONE}`, `${SECRET_*}` are the substitution inputs.
- Every `kubectl`/`flux` call from an agent shell needs `--kubeconfig cluster-home/infrastructure/.kube/kubeconfig`.
- NordVPN account throttles on repeated failed logins from many clients. Never restart VPN workloads together. `AUTH_FAILED` = stop, scale to zero, do not retry.
- Kyverno is held at chart 3.9.2; `remove-cpu-limits` strips `limits.cpu` from every pod except named containers (`gluetun`).
- Namespace `media` carries label `routed-gateway: "true"` (2024 leftover). Any pod-gateway webhook with default selector selects it.

## Architecture Decisions

- Media apps use bjw-s `app-template` 3.7.3; VPN egress today comes from the Kyverno policy `add-vpn-sidecar`, triggered by pod annotation `vpn/gluetun-inject: "true"` under `defaultPodOptions`.
- PRD 00001 replaces the nine sidecars with one angelnu `pod-gateway` 7.1.1 gateway in namespace `vpn` (Cilium needs `VXLAN_PORT: 4789`, DNSSEC off). Spike results: `docs/dev/project-management/spikes/pod-gateway-cilium/SPEC.md`.

## Component Boundaries

- `cluster-home/infrastructure/` Talos + Terraform, not Flux.
- `cluster-home/operations/<namespace>/<app>/` Flux-managed; `flux-system/sources/*.yaml` hold HelmRepositories.
- `kube-tools/kyverno/policies/` cluster policies that mutate media pods.

## Active Work

- Autopilot batch 202611291615, PRD 00001 `vpn-pod-gateway-v1` (wip): Phase 0 gateway, Phase 1 route nine apps, Phase 2 delete sidecar machinery and spike. Batch 202611291531 was drained by a colliding headless loop that parked the PRD (warden denies `helm uninstall` unattended); resumed interactively.
- Spike release `spike` and namespaces `spike-vpn`, `spike-vpn-client` removed 2026-11-29 16:1x (PRD task 1).

## Related context

- engram repo query "One VPN gateway for the media apps": no relevant hits (top hits were buvisctl functions, score ~0.016). Portfolio query not run. Relevant prior context is in project memories (nordvpn-login-throttle, feynman-gluetun-steal) and `docs/dev/project-management/notes/vpn-gateway-vs-sidecars.md`.

## GitHub State

- 0 open issues.
- Open PRs: #5074 gluetun digest 6d21823 -> e524bca (automerge on; would also move the PRD's gateway pin later via Renovate), #4975 prowlarr v3 (master commit c4a11c02 already moved prowlarr to v3), #4940 radarr v7, #4876/#4875 tdarr v3 (manual), #4511 lock file maintenance (stale, blocked).
- Last master workflow failure 2026-05-07 (GitHub 504 on auto-merge), not recurring. PR checks green.

## Project Health

- CI green on PR checks. Master pushes bypass the `lint` check (follow-ups item 8).
- Media stack recovering from a 10 h NordVPN lockout on 2026-11-28/29.

## Project Memories

- Worker disks are 22.8 GiB; stage large releases.
- feynman (workers 04-07) is 3.5x vCPU oversubscribed; a stuck gluetun starves VMs.
