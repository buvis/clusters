# Radio stutter: root cause (2026-08-26)

## Verdict

Mopidy and snapserver are fine. They run on `buvis-worker-06`, a VM whose CPU
is being stolen by the hypervisor. Proxmox host `feynman` (8 cores) has sat at
98% CPU since 2026-07-13 00:00Z. Two `gluetun` VPN sidecars burn ~3.5 cores
each in a busy loop after OpenVPN `AUTH_FAILED`. 4 VMs x 7 vCPU = 28 vCPU on 8
cores means every VM on feynman gets descheduled constantly.

## Evidence (all confirmed today)

| Fact | Value |
|---|---|
| feynman load / idle / sys | load 19.9 on 8 cores, 0% idle, 51% sy |
| feynman CPU history (pvesh rrddata year) | 44% until 12 Jul 18:00Z, 92% at 13 Jul 00:00Z, 98% ever since |
| worker-06 steal (2 x /proc/stat via talosctl, ~1 min apart) | steal 45.5% of jiffies, user+sys 25%, idle 12% |
| worker-06 steal since boot | 1.48G steal jiffies vs 0.39G user (33% lifetime) |
| media/qbittorrent gluetun | 3504m CPU, PID 1 `gluetun-entrypoint` has 577M+754M ticks (~154 CPU-days) |
| media/bazarr gluetun (worker-04) | 3727m CPU, same loop |
| gluetun log | `AUTH_FAILED` every ~12s, 6776 hits in the 24h of retained log |
| gluetun container start | 2026-07-12T19:08Z (bazarr), 19:28Z (qbittorrent) - matches onset |
| radarr gluetun, same creds | connected fine 24 Aug (us12124.nordvpn.com) - creds valid |
| WAN now | ping 1.1.1.1 avg 12.1ms, stddev 1.2ms, 0 loss; stream pulls 100KB/s |
| LAN to snapclient `hall` (RPi 10.5.0.106) | avg 3.5ms, stddev 0.6ms, 0 loss |
| mopidy source | `http://strm112.1.fm/x_mobile_mp3` (WAN HTTP stream) |
| snapserver | buffer 2000ms, flac, chunk 20ms, one client (`hall`, latency 0) |
| snapcast-watchdog restarts | last 4: 23 Aug 21:08, 24 Aug 17:45, 25 Aug 10:50, 26 Aug 00:18 (about daily) |

## Chain

1. NordVPN rejects the qbittorrent and bazarr sessions (same creds work for
   radarr, so most likely the account's device/session cap with 9 sidecars).
2. gluetun at the pinned digest (`ad6b604e...`) spins at ~100% x 3.5 cores
   while openvpn restarts every 12s. That is a gluetun bug, auth failure
   should idle-wait.
3. Two such sidecars on two VMs on feynman = 7 of 8 physical cores gone.
4. worker-06 (mopidy + snapserver) sees 45% steal. Mopidy's GStreamer
   pipeline paces output with a real-time clock; snapserver stamps 20ms
   chunks on arrival. Multi-hundred-ms stalls show up as idle/resync at the
   snapclient = stutter. The 2000ms buffer covers network jitter, not a
   starved producer.
5. Side effects: watchdog probes time out and restart the radio stack daily;
   `qbrr` and `tqm-tagging` CrashLoopBackOff because qbittorrent has no VPN.

## Not the cause (checked)

- Resource limits: no CPU limits on mopidy/snapserver, memory well under.
- Pod placement / Cilium: both on one node, eTP=Local, BGP announced. ICMP to
  LB IPs loops at orcus (TTL exceeded) but TCP works - cosmetic.
- WAN / LAN / NFS: clean; the stream is HTTP anyway.
- Longhorn: mopidy-data is config only, not on the audio path.

## Applied 2026-08-26 09:33-09:40 CEST (decision: fix VPN auth, keep pods running)

- `kubectl -n media rollout restart deployment/bazarr` -> new gluetun connected
  first try (ch374, Zurich), 1m CPU. worker-04 47% -> 13%.
- `rollout restart deployment/prowlarr` (was also AUTH_FAILED, not spinning)
  -> connected (London).
- `rollout restart deployment/qbittorrent` twice -> 1st: AUTH_FAILED on fresh
  server nz134; 2nd: handshake hangs on 107.173.69.195 (dead server).
- feynman: idle 0% -> 41%, load 19.9 -> 14.4 and falling.
- worker-06 steal (2 samples ~2 min apart): 45.5% -> 6.8%, idle 81%.
- snapserver stream `playing`, client `hall` connected throughout.

- 09:40:24 qbittorrent connected on the 3rd server it tried (ch-nl19). All 9
  sidecars up. Not a device cap.

Reading: creds are valid. Mechanism of the 45-day loop: on `AUTH_FAILED`
OpenVPN does a soft restart and "preserves the recently used remote address",
so it retries the same rejecting server forever; gluetun only re-picks a server
on TLS/handshake errors. Some NordVPN servers reject auth (server-side, e.g.
decommissioned or moved to NordLynx-only) while others accept the same creds.
The ~3.5-core spin in `gluetun-entrypoint` is a separate gluetun bug that
appears after hours of this loop (prowlarr looped for 2 days at 1m CPU; the
two 45-day loopers spun). gluetun image: `latest` built 2026-07-19, commit
78f6076, 27405 hardcoded servers, no server-list updater configured.

## Prevention applied (commit 2fc63888)

`kyverno/policies/add-vpn-sidecar.yaml`: exec livenessProbe
`/gluetun-entrypoint healthcheck` (initialDelay 120s, period 30s, 10 failures
= ~5 min without tunnel) so kubelet restarts the sidecar and gluetun re-picks
a server. Reconciled via `flux reconcile`, then `rollout restart` of the 9
VPN-injected workloads; verified every pod carries the probe.

Day-one result: on the 09:49 rollout, 8 of 9 sidecars picked a rejecting
server (radarr: TLS timeout, then AUTH_FAILED every 12s 09:50:31-09:56:47).
kubelet killed each at the 7-minute mark (initialDelay 120s + 10 x 30s), the
replacements connected within 2 min (bazarr needed two rounds), all healthy
6h later with restart count 1-2 and no further restarts. Without the probe
this would have been the July incident again, on 8 pods.

Residual (not chased): feynman shows 40-50% sys and load ~5-7 even with no
spinner, and the worker VMs log hardirq time about equal to user time
(/proc/stat irq column). Steal on worker-06 sits at 7-13% now vs 45% before.
Separate virtualization-overhead question (virtio/timer), file if the radio
still hiccups.

Not applied: CPU limit on the sidecar. `policies/remove-cpu-limits.yaml`
strips `limits.cpu` from every Pod at admission, so it would need an
exception (foreach precondition `element.name != gluetun`) first. Decided
2026-08-26: skip it, the probe covers the failure mode. Revisit only if a
sidecar ever spins while its tunnel is healthy.

## Fix options

1. Stop the loop now: scale qbittorrent and bazarr to 0 (or delete their pods
   and let them sit) until VPN auth is sorted. Instant relief for feynman.
2. Sort VPN auth: check NordVPN device count / regenerate service credentials;
   or route only qbittorrent through VPN and drop the sidecar from the 8 apps
   that do not need it.
3. Bump gluetun (Renovate pin) and file/verify the busy-loop upstream so a
   future auth failure cannot take a host down.
4. Right-size feynman: 4 x 7 vCPU on 8 cores is 3.5x oversubscribed; 4 x 4 or
   3 x 5 is sane. And/or pin radio to the other host's workers (01-03) with
   nodeAffinity.
5. Watchdog: raise probe timeouts once steal is gone; today it is masking the
   real fault with daily restarts.
