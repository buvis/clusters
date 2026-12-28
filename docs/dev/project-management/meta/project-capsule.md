# Project Capsule: buvis/clusters (cluster-home)

Generated: 2026-12-27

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

### Batch 202612271743
- [x] 00004-acme-dns01-cloudflare-v1 (1 cycle; first unattended renewals from 2026-12-29)
- [ ] 00002-longhorn-gated-upgrades-v1
- [ ] 00006-qbrr-to-qui-v1
- [ ] 00007-flux-layout-split-v1
- [ ] 00009-worker-disk-headroom-v1
- [ ] 00010-kyverno-cel-migration-v1
- 00011-flux-layout-split-office-v1 is on hold.

Observations: the worktree plan `plans/next-master.md` puts PRD 00009 next. The agent sandbox cannot run codex, and the Gemini reviewer model of the installed plugin is gone from Copilot.

## Related context

- Topic `ACME DNS-01 through Cloudflare`, 2026-12-27: repo and portfolio scopes return only PRD 00004 itself (`prds/wip/00004-acme-dns01-cloudflare-v1.md:8-57`, 0.0328 to 0.0154). No prior DNS-01 work exists.
- `notes/follow-ups-2026-11-29.md` items 14 (windmill certificate) and 18 (HTTP-01 fails) are the records that PRD 00004 closes.
- Portfolio status exits 1: stale and dead rows exist (transcripts dead=28110); do not treat absent hits as evidence.

## GitHub State

- 1 open issue: #5118 (lock file maintenance PR stuck; the old PR #4511 is closed since).
- Open PRs: #5186 non-major patches (automerge), #5114 lidarr v4, #4876/#4875 tdarr v3 (majors, manual, parked in the worktree plan).
- PR check on master green 2026-12-27; last failed master workflow is 2026-05-07 (GitHub 504, transient).

## Project Health

- Master pushes bypass the required `lint` check by design (admin exemption); lint also runs on push to `master` since 2026-12-05.
- VPN verified 2026-12-04: routed apps egress via the VPN-A network, unrouted apps via the home IP, qBittorrent via the VPN-B network with `listen_port` equal to the forwarded port.
- 2026-12-27: all HelmReleases Ready except gtd/bim (follow-ups item 20). `gtd/bim-crt` and `security/proxy-outpost-tls` are not Ready: HTTP-01 fails (PRD 00004). charts.buvis.net serves a valid GitHub Pages certificate with HTTPS enforced.

## Project Memories

- Worker disks are 22.8 GiB; stage large releases.
- feynman (workers 04-07) is 3.5x vCPU oversubscribed; a stuck gluetun starves VMs.
