# Spike: pod-gateway on Cilium

## Idea (verbatim, follow-ups-2026-11-29.md item 1)

> **One VPN connection.** Spike pod-gateway in a test namespace. If it
> fails, plan the Cilium egress gateway instead. Interim option: keep the
> sidecar only on qbittorrent and prowlarr.
> See `vpn-gateway-vs-sidecars.md`.

## Smallest outcome that demonstrates it

A client pod in a test namespace, mutated by the pod-gateway webhook, whose
internet traffic leaves through the gateway pod over VXLAN, while cluster
services and DNS still work, and which loses internet (fail-closed) when the
gateway is gone.

- Stage A: gateway without VPN. Answers the Cilium unknowns (VXLAN inside
  Cilium's VXLAN, MTU, socket-LB, DNS). No NordVPN login.
- Stage B: add gluetun to the gateway. Client's public IP must be NordVPN's.
  One extra NordVPN login (session 10 of 10). Only after A passes.

## Guessed contract

- Chart `pod-gateway` 7.1.1 (angelnu), image v1.13.0, webhook v3.12.0 (guess: current chart works on k8s 1.35)
- Namespaces: `spike-vpn` (gateway + webhook), `spike-vpn-client` (label `routed-gateway=true`)
- Applied with `helm install` by hand, not through Flux, so nothing lands in git-managed state
- VXLAN id 43, 172.16.1.0/24 (same as 2022-2024) (guess: no clash)
- `NOT_ROUTED_TO_GATEWAY_CIDRS` = pod, service, LB and host CIDRs
- Both namespaces need PodSecurity `privileged` (guess)
- The webhook's MutatingWebhookConfiguration is cluster-scoped but selects only namespaces with the label (guess: cannot touch other namespaces)

## Result, stage A (2026-11-29, live in `spike-vpn` / `spike-vpn-client`)

Criteria 1-4 pass. Stage B (criterion 5) did not run.

- 1 pass. `gateway-init` pings the gateway and gets a DHCP lease, but only
  with `VXLAN_PORT: 4789`. The default (0 = kernel 8472) is Cilium's tunnel
  port; Cilium drops it from pods: `Encapsulation traffic is prohibited`.
- 2 pass. Default route `172.16.1.1 dev vxlan0`, first hop is the gateway,
  10 MB in 1.0 s, 1450-byte ping with DF set passes. vxlan0 MTU is 1450 (not
  lowered; the path still carried it).
- 3 pass, only with `GATEWAY_ENABLE_DNSSEC: false`. With DNSSEC on, dnsmasq
  marks every outside name BOGUS (cluster DNS returns no root DNSKEY).
  Stage B may differ: gluetun brings its own resolver.
- 4 pass. Gateway at 0 replicas: no internet, no default route, ClusterIP
  still answers. Gateway back: client recovers alone in about 80 s.

## Result, stage B (2026-11-29, `-f values-a.yaml -f values-b.yaml`)

Criterion 5 passes. Gateway scaled to 0 after the test, so it holds no
NordVPN session.

- Tunnel up on the first login. Client public IP 187.15.112.227 (NordVPN,
  Stockholm) from worker-02 through the gateway on worker-04.
- 10 MB in 1.5 s. Gluetun set tun0 MTU to 1368; a 1450-byte DF packet gets
  `Frag needed (mtu = 1368)` from the gateway, so path-MTU discovery works.
- Kill switch is by rule, not exercised: gateway `FORWARD` policy DROP, the
  only accept is `-o tun0`. Stopping the tunnel under load was not tested.
- Gluetun needs only `NET_ADMIN`. No privileged mode, no `/dev/net` hostPath.
- The 2024 gluetun env is dead: `DOT` + `DNS_KEEP_NAMESERVER` fail
  validation, `FIREWALL: off` is ignored (firewall comes up). Use
  `FIREWALL_ENABLED_DISABLING_IT_SHOOTS_YOU_IN_YOUR_FOOT: off`.
- DNS does not go through the VPN. Gluetun's DNS server cannot bind :53
  (dnsmasq has it), so dnsmasq forwards to cluster DNS. Same as the sidecars
  today (`DNS_ADDRESS` = cluster DNS).

Open for the PRD: gateway liveness probe (AUTH_FAILED loop is now one pod,
but every routed app waits on it), `routed-gateway` label on `media`,
networkpolicy shape on Cilium (chart default uses ipBlock, not tested),
port forward to qbittorrent (`publicPorts`, not tested), webhook is
fail-closed for pod creation in routed namespaces (webhook down = no new
media pods), client recovery takes about 80 s after a gateway restart.

Wrong guesses and finds:

- `media` still has the label `routed-gateway=true` from 2024. The chart's
  default selector would have mutated every new media pod. The spike uses
  `spike-routed-gateway` and `gatewayDefault: false`.
- Upstream is not dead: chart 7.1.1 on bjw-s common 5.0.1.
- Cross-node works too: `client2` on worker-02, gateway on worker-07, 10 MB
  in 0.9 s, 1450-byte DF ping passes.
- The webhook needs cert-manager (present).

Run: `helm --kubeconfig cluster-home/infrastructure/.kube/kubeconfig upgrade --install spike pod-gateway --repo https://angelnu.github.io/helm-charts --version 7.1.1 -n spike-vpn -f values-a.yaml`,
then `kubectl apply -f client.yaml`.

Remove: `helm uninstall spike -n spike-vpn`, then delete both namespaces.

## Pass criteria

1. Client pod starts; `gateway-init` pings the gateway (the step that failed on Calico, 2024-08-03).
2. Client default route is the VXLAN interface; internet works (curl of a 1 MB file, no MTU stall).
3. Cluster DNS name and a ClusterIP service resolve and answer from the client.
4. Delete the gateway pod: client internet stops (fail-closed), and recovers when the gateway returns.
5. Stage B: client public IP differs from the home IP.
