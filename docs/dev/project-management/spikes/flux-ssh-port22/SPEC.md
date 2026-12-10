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

## Run the prototype

From this directory, run `bash demo.sh`. Docker runs the probe in a container with only loopback networking. Its port 22 listener sends an SSH banner and then stalls. Its port 443 listener runs OpenSSH with a temporary host key.

Run `bash demo.sh healthy` to complete both handshakes. Both scenarios run the same packet-size checks against the address used for port 22. The stalled scenario also runs tracepath.

Run `bash render.sh` to print the scratch namespace and seven node-pinned pods. Each pod logs both endpoints, the actual IPv4 address, the last SSH step, and the final diagnostic line. Rendering requires no cluster access.

## Observed in the sandbox

| Endpoint | Last step | Handshake |
| --- | --- | --- |
| Loopback 22 | Client sent key exchange init | Incomplete at deadline |
| Loopback 443 | Server refused login without credentials | Complete |

Both small and large IPv4 packets passed on the deliberately stalled path. The probe sent two packets of each size. A stall at key exchange alone cannot identify an MTU fault. UDP tracepath and ICMP ping use different protocols from SSH and can encounter different filtering.

## Assumptions

- IPv4 covers the path of interest (guess). The probe records each peer address because the GitHub hostnames can resolve differently.
- Receiving the server's new keys with its ED25519 host key verified counts as a completed SSH handshake (guess). The pod trusts the [published GitHub key](https://api.github.com/meta) and sends no credentials.
- A pod in the scratch namespace can represent the source-controller network path (guess). Namespace policy, node placement, and SSH client differences can affect the result.

## Worker evidence

The original December 1 command results add detail to commits `bfb6cc1c` and `64968cf3`. Times below are UTC. The key scans used ED25519 with a five-second timeout.

| Source | TCP to port 22 | Key scan on 22 at 22:34 | Key scan on 443 at 22:34 | Packet sizes |
| --- | --- | --- | --- | --- |
| higgs workers 01, 02, 03 | Unknown | Unknown | Unknown | Unmeasured |
| feynman worker 04 | Unknown | Failed | Passed | Unmeasured |
| feynman worker 05 | Connected to 4.159.197.192 at 21:12 | Failed | Passed | Unmeasured |
| feynman workers 06, 07 | Unknown | Unknown | Unknown | Unmeasured |
| Workstation | Connected during successful key scan | Passed | Passed | Unmeasured |

Worker 05 could open TCP on port 22 at the earlier sample. The later key scans discarded stderr, so the exact failing SSH step is unknown. The workstation control establishes that GitHub served SSH on port 22 during the comparison. It cannot locate the failure on either Proxmox host.

## Live measurement, December 6

Seven scratch pods ran on cluster-home from 00:08 to 00:10 CET. All reached the same IPv4 address for each endpoint. Each worker made one SSH attempt per endpoint. Port 22 used `140.82.121.3`. Port 443 used `140.82.121.36`. [Timestamped probe output (UTC)](worker-measurement-2026-12-06.txt)

| Workers | Proxmox host | Port 22 | Port 443 |
| --- | --- | --- | --- |
| 01, 02 | higgs | Completed key exchange | Completed key exchange |
| 03 | higgs | Waited for the server's ECDH key exchange reply until the probe deadline | Completed key exchange |
| 04, 05 | feynman | Completed key exchange | Completed key exchange |
| 06, 07 | feynman | TCP connection timed out | Completed key exchange |

All seven workers received both 84-byte IPv4 ping replies from the port 22 peer. All seven reported `sendmsg: Message too large` for both 1500-byte IPv4 packets with fragmentation disabled. The send errors occurred on workers with both SSH outcomes. They do not establish an MTU black hole. All three UDP traces on failed SSH paths hit their time limit.

Port 22 failures crossed Proxmox hosts and occurred at two protocol stages. Workers 04 and 05, which failed on December 1, passed this time. The December 1 TCP check on worker 05 also used a different GitHub IP. This single sample cannot identify the cause of the earlier incident or establish a failure rate.

Flux reported its Git source Ready on port 443 before and after the probes. The scratch namespace was removed and its absence verified. Six pods finished in Succeeded phase. Pod 03 finished in Failed phase after emitting both SSH outcomes and both packet-size summaries. Its final termination reason was not captured.

## Measurement criteria

- Does the failure still reproduce, at which step, and on which workers?
- Do affected workers show packet-size-dependent loss to the same resolved address? What do healthy workers show?

Compare worker results from the same time window. Record the peer IPv4 address, last SSH step, and replies at each packet size. Compare workers that reached the same address with the same payload sizes. If both sizes time out, ICMP filtering and path loss remain indistinguishable. If all handshakes pass, record the incident as unreproduced during that window.

Sandbox verification on December 6: the healthy fixture completed both handshakes. The stalled fixture stopped after sending key exchange init on port 22 and completed port 443. Both fixtures received two of two replies at both 56 and 1472 bytes of payload.

Closed 2026-12-06. Keep Flux on port 443. [Decision and worker measurements, item 9](../../notes/follow-ups-2026-11-29.md)
