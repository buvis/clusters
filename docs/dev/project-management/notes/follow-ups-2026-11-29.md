# Follow-ups after the radarr 503 (2026-11-29)

Tick an item when it is done. Order is by risk, highest first.

## Rule until item 1 is done

Do not restart the VPN apps together. If all sidecars show `AUTH_FAILED`:
scale the nine to zero, wait 15 minutes, start one at a time.

## Plan

- [x] 1. **One NordVPN connection.** Eight media apps use pod-gateway.
      qBittorrent uses a separate ProtonVPN tunnel for port forwarding.
      See `vpn-gateway-vs-sidecars.md`.
- [ ] 2. **Rotate exposed secrets.** Verify rotation of the NordVPN gateway
      WireGuard key and rotate the NordVPN service credentials, radarr API key
      and Kopia password shown in an agent session. Kopia needs a repository
      password change, not only a new value.
- [ ] 3. **Fix the `charts.buvis.net` certificate** in the GitHub Pages
      settings. Zettelkasten, mopidy and snapserver cannot reconcile until
      then.
- [ ] 4. **Migrate Kyverno policies to CEL**, then remove the 3.9.2 pin and
      the Renovate hold. Spike first. See `kyverno-cel-migration.md`.
      Smaller if item 1 removes the sidecar policy.
- [ ] 5. **Grow the worker disks** (22.8 GiB now). A large batch of updates
      evicts pods.
- [ ] 6. **Let Renovate see longhorn and minio charts**: move the
      `# renovate:` comment above `chart:`. Decide first whether a Longhorn
      minor upgrade may automerge.
- [ ] 7. **Replace qbrr** (unmaintained, author points to `qui`), or rename
      `qbrr.yaml` so Renovate sees it.
- [ ] 8. **Small cleanups**: delete the 27 `Evicted` pod records from June and
      `koolna/test-private`; commit `docs/` (it is untracked); check why
      pushes to `master` bypass the `lint` check.
- [ ] 9. **Investigate the Flux Git source hang.** On 2026-12-01 it stayed
      reconciling for over seven minutes despite a 60-second timeout.
      Restarting `source-controller` restored it briefly, then it hung again.
      SSH handshakes to `github.com:22` failed from workers 04 and 05;
      `ssh.github.com:443` worked. Flux now uses port 443 with the same
      verified GitHub host key. The port 22 failure remains unexplained.
- [ ] 10. **Refresh the project capsule.** Its VPN section still describes
      the retired sidecars. Preserve its unrelated uncommitted changes.
- [ ] 11. **Keep the VPN private keys out of pod specs.** Change the NordVPN
      gateway and qBittorrent HelmReleases to reference namespace-local
      Secrets. Coordinate with item 2 and verify both tunnels after rollout.
- [ ] 12. **Check qBittorrent's legacy LAN port.** The LoadBalancer retains
      a static peer port. qBittorrent binds to the dynamic ProtonVPN port on
      `wg0`. Verify whether any LAN client needs the static Service before
      removing it.

## Checks nobody ran yet

- Log in to one app through authentik.
- Open each database after the cnpg chart jump (authentik, windmill, linkace).
