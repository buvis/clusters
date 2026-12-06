# Spike: why GitHub SSH on port 22 hangs from the cluster

## Idea (verbatim, follow-up item 9)

> Investigate the Flux Git source hang. On 2026-12-01 it stayed reconciling for over seven minutes despite a 60-second timeout. Restarting `source-controller` restored it briefly, then it hung again. SSH handshakes to `github.com:22` failed from workers 04 and 05; `ssh.github.com:443` worked. Flux now uses port 443 with the same verified GitHub host key. The port 22 failure remains unexplained.

## Smallest end-to-end outcome

A read-only probe that shows, per worker (01-07), whether an SSH handshake to `github.com:22` and `ssh.github.com:443` completes, and where the port-22 one stops:

1. One short-lived pod per node in a scratch namespace `spike-ssh` (netshoot image, `nodeName` pinned), running `ssh -v -o BatchMode=yes -o ConnectTimeout=10 -T git@github.com` on both ports with no key, recording the last protocol step reached.
2. On a failing node, `tracepath -p 22 github.com` and a large-packet test to find whether the stop is a path MTU problem.

Flux stays on port 443. No firewall or node config changes.

## Guessed contract

- Only feynman workers (04-07) fail, so the cause sits on that Proxmox host's bridge or uplink (guess).
- The handshake stalls after key exchange init, the classic sign of a path MTU black hole on large packets (guess).
- The ISP or home firewall does not block port 22 outright, because higgs workers succeed (guess).

## Graduates to

Either a PRD that fixes the MTU or bridge setting on feynman, or a closing note in follow-up item 9 that port 443 is the permanent choice with the evidence attached.

Closed 2026-12-06. Keep Flux on port 443. [Decision and worker measurements, item 9](../../notes/follow-ups-2026-11-29.md)
