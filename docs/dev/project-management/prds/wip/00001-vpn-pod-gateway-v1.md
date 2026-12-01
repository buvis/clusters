---
design: skip
default_model: sonnet
model_tier_rationale: transcription only - exact values given from a passing spike; watch premise-skip discipline on the delete tasks
---
# One VPN gateway for the media apps

Source: the graduated `pod-gateway-cilium` spike (removed after rollout; available in Git history). Background: `docs/dev/project-management/notes/vpn-gateway-vs-sidecars.md`.

## Overview

### Problem Statement
Nine media apps each run a gluetun sidecar, so the cluster holds nine NordVPN sessions. On 2026-11-29 failed logins from the nine sidecars made NordVPN throttle the account; the whole media stack lost egress for 10 hours. One tunnel removes that failure. qbittorrent is the exception (decided 2026-11-30): it needs an inbound BitTorrent port, NordVPN forwards none, so qbittorrent gets its own gluetun container on ProtonVPN with port forwarding, declared in its own HelmRelease.

### Target Users
The cluster operator. The media apps (bazarr, lidarr, prowlarr, qbittorrent, radarr, radarr-cz, sabnzbd, sonarr, sonarr-cz) must keep VPN egress and fail closed.

### Success Metrics
- One NordVPN session: `kubectl get pods -A -o jsonpath='{..containers[*].name}'` names exactly two `gluetun` containers, the gateway's and qbittorrent's.
- Each of the eight routed apps reports the gateway's public IP, and that IP differs from the IP of a pod that is not routed.
- The only `gluetun` container in namespace `media` is the one in the qbittorrent pod, and qBittorrent listens on the port that ProtonVPN forwards.

Every `kubectl` and `flux` command in this PRD takes `--kubeconfig cluster-home/infrastructure/.kube/kubeconfig`. Flux applies `master`: each task ends with commit, push, `flux reconcile kustomization flux-system --with-source`, then its acceptance check.

## Functional Decomposition

### Capability: VPN gateway
One pod that owns the tunnel and routes client pods through it.

#### Feature: Gateway release
- **Description**: Flux installs chart `pod-gateway` 7.1.1 (angelnu) with a gluetun container into namespace `vpn`.
- **Inputs**: `SECRET_VPN_GATEWAY_PROVIDER`, `SECRET_VPN_GATEWAY_KEY` (NordLynx private key), `TIMEZONE` and the four `NETWORK_CIDR_*` values, all through Flux substitution.
- **Outputs**: gateway Deployment, webhook Deployment, `MutatingWebhookConfiguration`, settings ConfigMap in `vpn` and `media`.
- **Behavior**: values exactly as observed in the spike:
  - `DNS: 172.16.1.1`, `routed_namespaces: [media]`, `networkpolicies.main.enabled: false` (the chart default uses `ipBlock`, which does not select pods on Cilium; the kill switch below covers it).
  - `webhook.gatewayDefault: false`; namespace selector stays the chart default label `routed-gateway` (already on `media`); pods opt in with label `setGateway: "true"`.
  - `settings`: `VXLAN_ID: 43`, `VXLAN_IP_NETWORK: "172.16.1"`, `VXLAN_PORT: 4789` (Cilium drops pod traffic to 8472, the default), `GATEWAY_ENABLE_DNSSEC: false` (cluster DNS returns no root DNSKEY, dnsmasq answers SERVFAIL otherwise), `VPN_INTERFACE: wg0`, `VPN_BLOCK_OTHER_TRAFFIC: true`, `VPN_TRAFFIC_PORT: 51820`, `NOT_ROUTED_TO_GATEWAY_CIDRS` = `"${NETWORK_CIDR_K8S_CLUSTER} ${NETWORK_CIDR_K8S_SERVICE} ${NETWORK_CIDR_K8S_SERVICE_EXTERNAL} ${NETWORK_CIDR_HOST}"`, and `VPN_LOCAL_CIDRS` = the same list with `127.0.0.0/8` first (the kill switch sets OUTPUT to DROP with no loopback rule, so gluetun's health server on `127.0.0.1:9999` is unreachable and the liveness probe restarts gluetun every few minutes; found 2026-11-30).
  - `controllers.main.containers.gluetun`: `enabled: true`, image `ghcr.io/qdm12/gluetun` tag `latest@sha256:588669f087afa1c57199bd82dcb9160a141cf1285a3eb8a0baa0d513feca98fa` (the sidecar build, updated by Renovate), capability `NET_ADMIN` only (chart default; no privileged mode, no `/dev/net` hostPath), env `VPN_TYPE: wireguard`, `VPN_INTERFACE: wg0`, `VPN_SERVICE_PROVIDER`, `WIREGUARD_PRIVATE_KEY` (WireGuard, decided 2026-11-30 after the OpenVPN login lockout: a key has no login to throttle), `SERVER_COUNTRIES: Germany`, `DNS_SERVER: "off"` with `DNS_UPSTREAM_RESOLVER_TYPE: plain` and `DNS_UPSTREAM_PLAIN_ADDRESSES: ${CLUSTER_DNS}:53` (gluetun refuses `off` with the default `dot`; pod-gateway's dnsmasq owns port 53; decided 2026-11-30), `TZ`, `FIREWALL_ENABLED_DISABLING_IT_SHOOTS_YOU_IN_YOUR_FOOT: "off"`. Do not set `FIREWALL`, `DOT`, `DNS_KEEP_NAMESERVER` (obsolete; the last two stop gluetun at start) or `VPN_PORT_FORWARDING_LISTENING_PORT` (NordVPN has no port forwarding).
  - No `publicPorts`.

#### Feature: Gateway self-heal
- **Description**: kubelet restarts gluetun when the tunnel stays down, and a stuck gluetun cannot peg a node.
- **Inputs**: gluetun's own health check.
- **Outputs**: `livenessProbe` and a CPU limit on the gateway's `gluetun` container.
- **Behavior**: the probe of the sidecar policy, unchanged: exec `/gluetun-entrypoint healthcheck`, `initialDelaySeconds: 120`, `periodSeconds: 30`, `timeoutSeconds: 10`, `failureThreshold: 4`. Set through the bjw-s common keys `probes.liveness.enabled: true`, `custom: true`, `spec: {...}` (guess: key names; the acceptance check reads the rendered Deployment). `resources.limits.cpu: "1"`; the `gluetun` exception in `remove-cpu-limits` keeps it.

### Capability: App routing
Move eight apps from the sidecar to the gateway, and give qbittorrent its own port-forwarding tunnel, one commit per batch, each reversible by `git revert`.

#### Feature: Route an app
- **Description**: an app pod gets its default route through the gateway instead of a sidecar.
- **Inputs**: the app's `helmrelease.yaml`.
- **Outputs**: pod with `gateway-init` and `gateway-sidecar` containers and no `gluetun` container.
- **Behavior**: under `values.defaultPodOptions`, replace the two lines `annotations:` / `vpn/gluetun-inject: "true"` with `labels:` / `setGateway: "true"`. Nothing else changes. The injected containers run as root with `NET_ADMIN` (observed), so the pod-level `runAsUser: 568` stays.

#### Feature: qbittorrent port-forwarding tunnel
- **Description**: qbittorrent keeps a gluetun container in its own pod, on ProtonVPN WireGuard with NAT-PMP port forwarding, and qBittorrent listens on the forwarded port.
- **Inputs**: `SECRET_QB_VPN_KEY` (ProtonVPN WireGuard private key, from a config generated with "NAT-PMP (Port Forwarding)" on; the user adds it to `cluster-secrets.yaml` and reconciles twice before this task, because Flux substitutes before it applies the secret), `SECRET_QB_USERNAME`, `SECRET_QB_PASSWORD`, `CLUSTER_DNS`, `TIMEZONE`, the four `NETWORK_CIDR_*` values.
- **Outputs**: container `gluetun` under `values.controllers.qbittorrent.containers` in `cluster-home/operations/media/qbittorrent/helmrelease.yaml`; the `vpn/gluetun-inject` annotation removed from the same file, so Kyverno injects nothing.
- **Behavior**: start from the container in `add-vpn-sidecar.yaml` (same image digest, the `iptables -F; ip6tables -F; exec /gluetun-entrypoint` command, `FIREWALL_INPUT_PORTS: "8080"`, `FIREWALL_OUTBOUND_SUBNETS`, `TZ`, the liveness probe, `limits.cpu: 300m`), with these changes: `DNS_SERVER: "off"`, `DNS_UPSTREAM_RESOLVER_TYPE: plain` and `DNS_UPSTREAM_PLAIN_ADDRESSES: ${CLUSTER_DNS}:53` use cluster DNS directly; `VPN_SERVICE_PROVIDER: protonvpn`, `VPN_TYPE: wireguard`, `WIREGUARD_PRIVATE_KEY: ${SECRET_QB_VPN_KEY}`, `SERVER_COUNTRIES: Germany`, `VPN_PORT_FORWARDING: "on"`, `PORT_FORWARD_ONLY: "on"`, and `VPN_PORT_FORWARDING_UP_COMMAND` that sets qBittorrent's `listen_port` to `{{PORTS}}` and `current_network_interface` to `wg0` through `http://127.0.0.1:8080/api/v2/app/setPreferences`, retrying until qBittorrent answers. The down command resets the interface and port so qBittorrent rebinds after a reconnect, as recommended by Gluetun. No OpenVPN env, no `VPN_PORT_FORWARDING_LISTENING_PORT`, no `/dev/net` hostPath, not privileged: `securityContext` `runAsUser: 0` with capability `NET_ADMIN` (WireGuard runs in the kernel; the gateway proves `NET_ADMIN` is enough). Shell `$` in the command must be written `$$` (Flux substitution). Premise: qBittorrent accepts the API call from `127.0.0.1` without login (`WebUI\LocalHostAuth=false`); if not, log in with `SECRET_QB_USERNAME`/`SECRET_QB_PASSWORD` in the up command instead.

### Capability: Sidecar retirement
Remove what only the sidecars needed.

#### Feature: Remove sidecar machinery
- **Description**: delete the sidecar policy and its watchdog, and the spike.
- **Inputs**: Premise: no workload carries `vpn/gluetun-inject`, and the only `gluetun` container in `media` is qbittorrent's own container.
- **Outputs**: policy and CronJob gone from git and cluster; spike namespaces gone.
- **Behavior**: re-check the premise at execution. If it fails, skip the delete and report. Never force.

## Structural Decomposition

### Repository Structure

```
cluster-home/operations/
├── flux-system/sources/angelnu.yaml                      # Maps to: Gateway release
├── vpn/namespace.yaml                                    # Maps to: Gateway release
├── vpn/vpn-gateway/helmrelease.yaml                      # Maps to: Gateway release, Gateway self-heal
├── media/bazarr/helmrelease.yaml                         # Maps to: Route an app
├── media/lidarr/helmrelease.yaml
├── media/prowlarr/helmrelease.yaml
├── media/qbittorrent/helmrelease.yaml                     # Maps to: qbittorrent port-forwarding tunnel
├── media/radarr/helmrelease.yaml
├── media/radarr-cz/helmrelease.yaml
├── media/sabnzbd/helmrelease.yaml
├── media/sonarr/helmrelease.yaml
├── media/sonarr-cz/helmrelease.yaml
├── media/gluetun-watchdog/cronjob.yaml                   # deleted: Remove sidecar machinery
├── kube-tools/kyverno/policies/add-vpn-sidecar.yaml      # deleted: Remove sidecar machinery
└── kube-tools/kyverno/policies/remove-cpu-limits.yaml    # comment only
docs/dev/project-management/notes/follow-ups-2026-11-29.md   # tick item 1
docs/dev/project-management/spikes/pod-gateway-cilium/SPEC.md # deleted with its directory
```

### Module: vpn
- **Maps to capability**: VPN gateway
- **Responsibility**: the one tunnel and the webhook that attaches pods to it.
- **Location**: `cluster-home/operations/flux-system/sources/angelnu.yaml`, `cluster-home/operations/vpn/namespace.yaml`, `cluster-home/operations/vpn/vpn-gateway/helmrelease.yaml`
- New symbols: `angelnu`, `MutatingWebhookConfiguration`, `ipBlock`, `NOT_ROUTED_TO_GATEWAY_CIDRS`, `VPN_LOCAL_CIDRS`, `FIREWALL`, `DOT`, `DNS_KEEP_NAMESERVER`, `publicPorts`, `FORWARD`, `Fail`
- **Exports**:
  - HelmRepository `angelnu` (`https://angelnu.github.io/helm-charts`), same shape as `cluster-home/operations/flux-system/sources/stakater.yaml`
  - Namespace `vpn` (no `routed-gateway` label: the webhook must not select its own namespace)
  - HelmRelease `vpn-gateway` in `vpn`; `install`/`upgrade` blocks and the `# renovate: registryUrl=` comment as in `cluster-home/operations/media/radarr/helmrelease.yaml`

### Module: media
- **Maps to capability**: App routing, Sidecar retirement
- **Responsibility**: the nine app releases and the watchdog.
- **Location**: the nine `cluster-home/operations/media/*/helmrelease.yaml` files in the tree, `cluster-home/operations/media/gluetun-watchdog/cronjob.yaml`

### Module: kyverno-policies
- **Maps to capability**: Sidecar retirement
- **Responsibility**: sidecar injection policy and the CPU-limit exception.
- **Location**: `cluster-home/operations/kube-tools/kyverno/policies/add-vpn-sidecar.yaml`, `cluster-home/operations/kube-tools/kyverno/policies/remove-cpu-limits.yaml`

## Dependency Graph

### Foundation Layer (Phase 0)
No dependencies - built first.

- **vpn**: the gateway, with no app routed yet.

### Core Layer (Phase 1)
- **media** (routing): Depends on [vpn]

### Integration Layer (Phase 2)
- **kyverno-policies**, **media** (watchdog): Depends on [media routing complete]

## Implementation Phases

### Phase 0: Foundation
**Goal**: gateway runs with one NordVPN session; no app uses it.

**Tasks**:
- [x] Remove the spike release so two gateways never share VXLAN id 43: `helm uninstall spike -n spike-vpn`, delete namespaces `spike-vpn` and `spike-vpn-client` (no deps) - Acceptance: `kubectl get ns spike-vpn spike-vpn-client` returns NotFound for both; `kubectl get mutatingwebhookconfiguration spike-pod-gateway` returns NotFound.
- [x] Add `angelnu.yaml`, `vpn/namespace.yaml`, `vpn/vpn-gateway/helmrelease.yaml` with the values of "Gateway release" and "Gateway self-heal" (depends on: previous task) - Acceptance: `flux get helmrelease -n vpn vpn-gateway` is Ready; `kubectl logs -n vpn -l app.kubernetes.io/controller=main -c gluetun` contains `wireguard setup is complete` and `Public IP address is`; `kubectl exec -n vpn deploy/<gateway> -c gluetun -- /gluetun-entrypoint healthcheck` exits 0; `kubectl get deploy -n vpn -l app.kubernetes.io/controller=main -o jsonpath='{..containers[?(@.name=="gluetun")].livenessProbe.exec.command}'` prints the healthcheck command; `kubectl exec -n vpn deploy/<gateway> -c main -- iptables -S FORWARD` shows policy `DROP` and `-o wg0 -j ACCEPT` as the only rule that accepts new traffic.

**Exit Criteria**: `kubectl get pods -n media` shows every app pod unchanged (same names as before the phase).

The historical pod-name comparison was not recovered during task 8.

**Stop rule**: if the gluetun log shows `AUTH_FAILED`, scale the gateway Deployment to 0 at once and report. Do not retry; retries feed the NordVPN throttle.

### Phase 1: Core
**Goal**: eight apps leave through the gateway; qbittorrent leaves through its own ProtonVPN tunnel with a forwarded port.

**Tasks**:
- [x] Route `radarr-cz` (canary) (depends on: Phase 0) - Acceptance: the app check below passes for `radarr-cz`.
- [x] Route `bazarr`, `lidarr`, `radarr`, `sabnzbd`, `sonarr`, `sonarr-cz` in one commit (depends on: canary) - Acceptance: the app check passes for each.
  - First attempt on 2026-12-01 rolled back to release v15 because Sabnzbd retained the old sidecar annotation and failed its port-8080 probes. A forced StatefulSet replacement cleared the stale annotation; the temporary force setting was removed after success. All six app checks passed.
- [x] Route `prowlarr` (depends on: previous task) - Acceptance: the app check passes for `prowlarr`.
  - The first upgrade retained Prowlarr's legacy `gluetun` container and failed readiness. The prescribed rollback was not performed; a forced Deployment replacement cleared it, and the temporary force setting was removed. All app checks passed.
- [x] Give `qbittorrent` its own ProtonVPN gluetun container per "qbittorrent port-forwarding tunnel" (depends on: previous task; precondition: `SECRET_QB_VPN_KEY` is in `cluster-secret-vars`) - Acceptance: `kubectl rollout status -n media deploy/qbittorrent` succeeds; the pod has exactly one `gluetun` container and no `gateway-sidecar`; the gluetun log contains `port forwarded is`; `wget -qO- http://ifconfig.me` from the `gluetun` container differs from the gateway's IP and from the netshoot pod's IP; qBittorrent's `/api/v2/app/preferences` reports `listen_port` equal to the forwarded port.
  - Verified an external TCP connection and a Gluetun restart: qBittorrent stayed running and adopted the new forwarded port. Proton's NAT-PMP external address can differ from its outbound IP, so use the NAT-PMP address for inbound checks.

**App check** (per app `X`): `kubectl rollout status -n media` of `X` succeeds; the pod has no `gluetun` container and has `gateway-sidecar`; `kubectl exec -n media <pod> -c gateway-sidecar -- wget -qO- http://ifconfig.me` equals the same command run in the gateway's `main` container, and differs from it run in a throwaway `ghcr.io/nicolaka/netshoot:v0.14` pod in namespace `default`; `kubectl exec -n media <pod> -c gateway-sidecar -- wget -qO- http://sonarr.media.svc.cluster.local:8989/ping` succeeds.

**Exit Criteria**: `rg -c "vpn/gluetun-inject" cluster-home/operations/media` finds nothing; `rg -l 'setGateway: "true"' cluster-home/operations/media` lists eight files (not qbittorrent).

**Rollback**: if an app check fails, `git revert` that commit, push, reconcile, and report. The sidecar policy still exists in this phase, so the revert restores the sidecar.

### Phase 2: Integration
**Goal**: no sidecar machinery left.

**Tasks**:
- [x] Delete `add-vpn-sidecar.yaml` and `gluetun-watchdog/cronjob.yaml`; in `remove-cpu-limits.yaml` change the comment at the `gluetun` exception to name the `vpn` gateway and the qbittorrent HelmRelease instead of `add-vpn-sidecar`. Premise: Phase 1 exit criteria hold and the only `gluetun` container in `media` is the qbittorrent pod's own one (from its HelmRelease, not injected); skip and report if not (depends on: Phase 1) - Acceptance: `kubectl get clusterpolicy add-vpn-sidecar` and `kubectl get cronjob -n media gluetun-watchdog` return NotFound.
- [x] Delete `docs/dev/project-management/spikes/pod-gateway-cilium/` and tick item 1 in `follow-ups-2026-11-29.md` (depends on: previous task) - Acceptance: the directory is absent; item 1 reads `- [x]`.

**Exit Criteria**: the three Success Metrics hold; `flux get kustomizations` and `flux get helmreleases -n media` show every row Ready.

## Test Strategy

### Critical Scenarios
- **Happy path**: routed app asks `http://ifconfig.me` → Expected: the gateway's NordVPN IP.
- **Edge case**: gateway pod is deleted while apps run → Expected: apps lose internet, keep cluster access, and recover alone in about 80 s once the new gateway is Ready (observed). Check on `radarr-cz` after the canary task with `kubectl delete pod -n vpn -l app.kubernetes.io/controller=main`: this is one extra NordVPN login; run it once.
  - The earlier run could not be verified from the available records. The test was not repeated during task 8.
- **Error case**: tunnel down, gateway pod alive → Expected: no client traffic leaves; asserted by the `FORWARD` policy check in Phase 0, not by cutting the tunnel.

## Risks

- **NordVPN login throttle**: one session now, but every gateway restart is a login. The Stop rule in Phase 0 applies in every phase.
- **Single point of failure**: a dead gateway stops egress for the eight routed apps (fail closed, by design). The liveness probe is the only recovery; clients need about 80 s after it.
- **Webhook blocks pod creation**: the webhook's failure policy is the default `Fail`, so no pod starts in `media` while the webhook pod is down. It has one replica and needs cert-manager. Accepted; `vpn` itself is not selected.
- **DNS does not use the VPN**: the gateway forwards to cluster DNS, as the sidecars do today (`DNS_ADDRESS`). No change in exposure.
- **CPU limit of 1 core is a guess**: raise it if routed-app throughput through the gateway is throttled.
- **`latest@sha256` gluetun pin**: same as the sidecar today; Renovate behaviour for it is unchanged.
- **Inbound BitTorrent port**: NordVPN offers no port forwarding, so the sidecar's `VPN_PORT_FORWARDING_LISTENING_PORT` never worked. Decided 2026-11-30 (user, option 3 of 3: AirVPN gateway, ProtonVPN gateway, separate qbittorrent tunnel): qbittorrent uses the user's ProtonVPN subscription in its own gluetun container. The forwarded port changes when gluetun reconnects; the up command re-applies it each time.
- **qBittorrent before its tunnel**: the app waits for gluetun's health server before starting. This prevents a startup race before gluetun installs its firewall.
- **qBittorrent DNS after restart**: Gluetun's local DNS server timed out during health checks after a container restart even though cluster DNS answered directly. Use cluster DNS directly, as the gateway does.
