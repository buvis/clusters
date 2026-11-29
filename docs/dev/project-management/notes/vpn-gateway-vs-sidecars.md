# One VPN gateway instead of 9 gluetun sidecars? (2026-08-26)

## What happened to the old gateway

- 2022-2024: `pod-gateway` (k8s-at-home, then angelnu fork) in namespace
  `vpn`, gluetun as its VPN add-on, VXLAN id 43 / 172.16.1.0 over the pod
  network, admission webhook injecting `gateway-init` into `media` pods.
  History shows ~20 "try fixing" commits over its life (gluetun bugs, DNS,
  firewall, health).
- 2024-08-01: Proxmox/Talos rebuild via Terraform, Calico 3.28 (tigera).
- 2024-08-03: `gateway-init can't ping` the gateway. Five attempts in one
  day (network policy shapes, `VPN_BLOCK_OTHER_TRAFFIC`, `SYS_MODULE`,
  `DNS_KEEP_NAMESERVER`), then `c914071a` "Switch to alternative VPN gateway
  solution": sidecars via kyverno, `vpn/` deleted. The same commit set Talos
  CNI to `none` + kube-proxy off.
- 2024-08-05: `6551160e` "Switch CNI to Cilium".

So the gateway was lost in the Calico 3.28 / rebuild window and never
re-tried on Cilium. No evidence it was a Kubernetes-version issue.

## Would one gateway help the stutter incident?

Only indirectly. The stutter came from a sidecar *spinning*, not from the
number of sessions. Nine sidecars = nine chances to draw a rejecting NordVPN
server (8 of 9 did on today's rollout). One gateway = one chance, but when it
loops every routed app loses egress for the 7 min until the probe restarts
it. The livenessProbe from `2fc63888` covers both shapes. What a single
gateway really buys: 1 NordVPN session instead of 9, one place to configure,
~300Mi RAM back.

## Today's substrate (checked live)

Cilium v1.19.3, `routing-mode: tunnel` (vxlan), kube-proxy replacement on,
BGP control plane on, BPF masquerade off (iptables), egress gateway off.
Talos 1.13.4, `/dev/net/tun` via hostPath. NordVPN: OpenVPN creds, no port
forwarding (the `VPN_PORT_FORWARDING_LISTENING_PORT` env is inert).

## Options

### 1. Fewer sidecars (qbittorrent + prowlarr only)  - S

Drop `vpn/gluetun-inject` from sonarr, sonarr-cz, radarr, radarr-cz, lidarr,
bazarr, sabnzbd. Sessions 9 -> 2, fail-closed kept, zero new tech, probe
already guards the two. Cost: *arr metadata/indexer calls go direct; only
matters if the ISP blocks something the *arrs call directly (prowlarr keeps
doing indexer traffic through VPN). sabnzbd is TLS to usenet, never needed it.

### 2. gluetun gateway pod + app proxies  - M

One gluetun Deployment (`HTTPPROXY=on`, SOCKS5 on; both exist in the running
build's settings summary), a Service, and each app's proxy setting
(Sonarr/Radarr/Lidarr/Prowlarr/Bazarr: Settings > General > Proxy;
qBittorrent: SOCKS5 with "use proxy for peer connections"). No VXLAN, no
privileged client pods, 1 session. Cost: fail-open by construction - a lost
proxy setting means direct traffic; FlareSolverr (headless Chrome) does not
reliably honour a proxy; uTP/DHT over SOCKS5 is a libtorrent feature, not a
guarantee.

### 3. pod-gateway (angelnu) on Cilium  - M-L, spike first

The old design: transparent, fail-closed default route via VXLAN. Unknowns:
VXLAN-in-VXLAN inside Cilium's tunnel (MTU 1450 -> 1400 -> VPN 1368, works
on paper), socket-LB interplay, and thin upstream maintenance. It already
cost two days once on Calico. Needs a throwaway spike on a test namespace
before committing.

### 4. Cilium egress gateway + WireGuard on the router  - L, spike first

`CiliumEgressGatewayPolicy` pins routed pods to one node and a fixed egress
IP; the router (orcus) policy-routes that IP through a NordLynx (WireGuard)
tunnel. No sidecars, no proxies, every protocol, fail-closed at the router.
Cost: enabling `bpf.masquerade=true` + `egressGateway.enabled=true` is a
cluster-wide datapath change; the router must do WireGuard + policy routing;
NordLynx needs the account's WireGuard private key (nordvpn app / API token).

## Update 2026-11-29: nine sidecars locked the account out

Two rollouts 36 minutes apart (23:10 and 23:46 CET, 11 sidecar starts in
total) left four sidecars on `AUTH_FAILED` from first boot. They retried every
11 s. By 03:05 CET all nine failed on every server they picked, including
lidarr, which had run untouched for 20 days. It held for 10 hours, about 80
restarts per pod.

Test: scaled all nine to zero for 15 minutes, then started radarr alone. It
connected on the first try, and the other eight connected when started one at
a time (prowlarr needed one server re-pick). So the credentials are valid and
NordVPN throttles the account when failed logins keep coming. With nine
sidecars each retrying 5 times a minute, the throttle feeds itself and the
livenessProbe cannot break it: a restart only adds another login.

This changes the weighing above. One tunnel is no longer only tidier; it
removes the failure that took the whole media stack down. Until then, never
restart the sidecars together: scale to zero, wait, start one at a time.

Also fixed that night: the sidecar now flushes iptables on start
(`add-vpn-sidecar.yaml`). Before, each in-place restart appended the rules
again (75k rules after 8k restarts) until firewall setup outlasted the probe.

## Recommendation

Option 1 now (a 7-line diff, sessions 9 -> 2, nothing new to break). If a
single tunnel is still wanted after that, spike option 4 (cleanest end state)
before option 3 (the one that already failed once).
