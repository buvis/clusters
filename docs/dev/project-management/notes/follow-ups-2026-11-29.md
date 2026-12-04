# Follow-ups after the radarr 503 (2026-11-29)

Tick an item when it is done. Order is by risk, highest first.

## Rule until item 1 is done

Do not restart the VPN apps together. If all sidecars show `AUTH_FAILED`:
scale the nine to zero, wait 15 minutes, start one at a time.

## Plan

- [x] 1. **One NordVPN connection.** Eight media apps use pod-gateway.
      qBittorrent uses a separate ProtonVPN tunnel for port forwarding.
      See `vpn-gateway-vs-sidecars.md`.
- [x] 2. **Close the credential rotation follow-up.** On 2026-12-03, the
      maintainer confirmed the credentials stayed private and decided
      rotation was unnecessary.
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
- [x] 10. **Refresh the project capsule.** Done 2026-12-04. Its VPN section still describes
      the retired sidecars. Preserve its unrelated uncommitted changes.
- [x] 11. **Keep the VPN private keys out of pod specs.** Both gluetun
      containers read `WIREGUARD_PRIVATE_KEY` through `secretKeyRef`
      (`vpn/vpn-gateway-wireguard`, `media/qbittorrent-wireguard`).
      Regression test: `bash cluster-home/tests/vpn-private-keys.sh`.
- [ ] 12. **Check qBittorrent's legacy LAN port.** The LoadBalancer retains
      a static peer port. qBittorrent binds to the dynamic ProtonVPN port on
      `wg0`. Verify whether any LAN client needs the static Service before
      removing it.

## Checks nobody ran yet

- Log in to one app through authentik.
- Open each database after the cnpg chart jump (authentik, windmill, linkace).
