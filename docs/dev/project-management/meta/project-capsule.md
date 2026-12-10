# Project Capsule: buvis/clusters (cluster-home)

Generated: 2026-12-05

## Key Invariants

- Flux applies `master` of this repo. A change is live only after commit, push, `flux reconcile kustomization flux-system --with-source`. No `kustomization.yaml` per app dir: the flux-system Kustomization picks up every manifest under `cluster-home/operations/`, so a new dir needs no registration.
- Flux `postBuild.substituteFrom` replaces every `${VAR}` in every manifest (cluster-secrets, cluster-config). Inline shell needs `$${VAR}`. `${NETWORK_CIDR_*}`, `${TIMEZONE}`, `${SECRET_*}` are the substitution inputs.
- Every `kubectl`/`flux` call from an agent shell needs `--kubeconfig cluster-home/infrastructure/.kube/kubeconfig`.
- `cluster-secrets.yaml` is SOPS/PGP. The agent sandbox cannot read `~/.gnupg` and warrant does not trust the `sops` binary, so SOPS edits are a hand-off to the maintainer.
- This repo is public. Never commit a secret value, a key or certificate bundle, a live object dump (`kubectl get -o yaml` or `-o json`), the public IP of the home network (write `<home WAN IP>`), or a VPN detail: provider, server, country, exit IP or network. VPN settings live in `cluster-secret-vars`; docs call the gateway provider VPN-A and the qBittorrent provider VPN-B.
- VPN-A account throttles on repeated failed logins from many clients. Never restart VPN workloads together. `AUTH_FAILED` = stop, scale to zero, do not retry.
- Kyverno is held at chart 3.9.2; `remove-cpu-limits` strips `limits.cpu` from every pod except containers named `gluetun`.
- Namespace `media` carries label `routed-gateway: "true"` (2024 leftover). The gateway webhook runs with `gatewayDefault: false`, so only pods labelled `setGateway: "true"` are routed.

## Architecture Decisions

- Eight media apps (bazarr, lidarr, prowlarr, radarr, radarr-cz, sabnzbd, sonarr, sonarr-cz) use angelnu `pod-gateway` 7.1.1 in namespace `vpn`, one VPN-A tunnel. Their HelmReleases opt in with `setGateway: "true"`. Cilium needs `VXLAN_PORT: 4789`; the gateway's dnsmasq uses cluster DNS with DNSSEC disabled.
- PRD 00001 retired the Kyverno sidecar injection policy, its watchdog, and the pod-gateway spike. A revert of an app route cannot bring the sidecar back.
- Gateway tunnel is WireGuard, servers in one country, gluetun DNS server off; `127.0.0.0/8` must stay in `VPN_LOCAL_CIDRS` or the kill switch blocks gluetun's health server and the probe restart-loops it (2026-11-29). OpenVPN logins locked the account.
- qBittorrent uses its own VPN-B WireGuard gluetun container with port forwarding. The up hook sets `listen_port` to the forwarded port on `wg0`; the port changes on every tunnel reconnect.
- WireGuard keys reach gluetun through `secretKeyRef` (`vpn/vpn-gateway-wireguard`, `media/qbittorrent-wireguard`), never as literal env. Test: `bash cluster-home/tests/vpn-private-keys.sh`.
- Never print secret values. Check Secrets by key name and length only.

## Component Boundaries

- `cluster-home/infrastructure/` Talos + Terraform, not Flux.
- `cluster-home/operations/<namespace>/<app>/` Flux-managed; `flux-system/sources/*.yaml` hold HelmRepositories.
- `kube-tools/kyverno/policies/` cluster policies that mutate pods.
- `cluster-home/tests/` manual manifest checks (`qbittorrent-port.sh`, `vpn-private-keys.sh`).

## Active Work

### Batch 202612051542
- [x] 00003-cluster-hygiene-v1 (1 cycle)
- [x] 00005-radio-watchdog-recovery-window-v1 (2 cycles)
- [ ] 00002-longhorn-gated-upgrades-v1 (backlog, outside this run)
- [ ] 00004-acme-dns01-cloudflare-v1 (backlog, outside this run)
- [ ] 00006-qbrr-to-qui-v1 (backlog, outside this run)

Observations: PRD 00005 delivered and verified. This run closes only PRD 00005. Other PRDs remain in the backlog. Closure records are published by the parent from its delivery checkout.

## Related context

- engram repo and portfolio topic `Radio watchdog recovery window` refreshed 2026-12-05: current PRD is the relevant result; other portfolio hits unrelated.
- Portfolio status exits 1: stale and dead rows exist (transcripts dead=18652); do not treat absent hits as evidence.
- Review harvest skipped: no relevant PRD 00005 reviews yet. Native task restore reports no_tasks_dir; canonical workflow tasks use statectl.

## GitHub State

- 0 open issues.
- Open PRs: #5095 pin flux controller digests (automerge), #4940 radarr v7, #4876/#4875 tdarr v3 (manual), #4511 lock file maintenance (stale, blocked).
- PR checks on master green 2026-12-05; last failed master workflow is 2026-05-07 (GitHub 504, transient).

## Project Health

- Master pushes bypass the required `lint` check by design (admin exemption); lint also runs on push to `master` since 2026-12-05.
- VPN verified 2026-12-04: routed apps egress via the VPN-A network, unrouted apps via the home IP, qBittorrent via the VPN-B network with `listen_port` equal to the forwarded port.
- All HelmReleases Ready on 2026-12-05 except gtd/zettelkasten (expired GitLab token, follow-ups item 13). charts.buvis.net serves a valid GitHub Pages certificate with HTTPS enforced.

## Project Memories

- Worker disks are 22.8 GiB; stage large releases.
- feynman (workers 04-07) is 3.5x vCPU oversubscribed; a stuck gluetun starves VMs.
