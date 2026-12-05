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
- [x] 3. **Fix the `charts.buvis.net` certificate** in the GitHub Pages
      settings. Zettelkasten, mopidy and snapserver cannot reconcile until
      then. Cause (2026-12-05): Pages for `buvis/helm-charts` has the CNAME
      but GitHub never issued a certificate (`https_enforced: false`), so it
      serves its `*.github.io` one. Remove and re-add the custom domain in
      that repo's Pages settings, wait for the certificate, then enforce HTTPS.
- [ ] 4. **Migrate Kyverno policies to CEL**, then remove the 3.9.2 pin and
      the Renovate hold. Spike first. See `kyverno-cel-migration.md`.
      Smaller now: item 1 removed the sidecar policy.
      Next: spike `spikes/kyverno-cel/SPEC.md`.
- [ ] 5. **Grow the worker disks** (22.8 GiB now). A large batch of updates
      evicts pods. Next: spike `spikes/worker-disks/SPEC.md`.
- [ ] 6. **Let Renovate see longhorn and minio charts**: move the
      `# renovate:` comment above `chart:`. Decide first whether a Longhorn
      minor upgrade may automerge. Decided 2026-12-05: Longhorn never
      auto-merges; `buvisctl` gates each step (PRD 00002). MinIO: PRD 00003.
      MinIO part done 2026-12-05 (PRD 00003): the comment sits above
      `chart: minio`. Longhorn stays open under PRD 00002.
- [ ] 7. **Replace qbrr** (unmaintained, author points to `qui`), or rename
      `qbrr.yaml` so Renovate sees it. Next: spike `spikes/qbrr-to-qui/SPEC.md`.
- [x] 8. **Small cleanups**: delete the 27 `Evicted` pod records from June and
      `koolna/test-private`; commit `docs/` (it is untracked); check why
      pushes to `master` bypass the `lint` check. Pods and test-private:
      PRD 00003. `docs/` is tracked now. Lint bypass (2026-12-05): classic branch protection requires `lint`
      with `enforcement_level: non_admins`, so admin pushes skip it by design,
      and `pr-check.yml` ran only on PRs. Lint now also runs on push to
      `master`, so a bad direct push shows a red run.
      Done 2026-12-05 (PRD 00003): deleted 26 Evicted June pods (10
      kube-tools/kyverno-reports-controller, 8 openfaas/prometheus, 8
      storage/csi-attacher) and the `koolna/test-private` Koolna with its
      pod, Service and both PVCs. No premise failed. The Secret
      `koolna/test-private-git` has no owner, so it remains: see item 15.
- [ ] 9. **Investigate the Flux Git source hang.** On 2026-12-01 it stayed
      reconciling for over seven minutes despite a 60-second timeout.
      Restarting `source-controller` restored it briefly, then it hung again.
      SSH handshakes to `github.com:22` failed from workers 04 and 05;
      `ssh.github.com:443` worked. Flux now uses port 443 with the same
      verified GitHub host key. The port 22 failure remains unexplained.
      Next: spike `spikes/flux-ssh-port22/SPEC.md`.
- [x] 10. **Refresh the project capsule.** Done 2026-12-04. Its VPN section still describes
      the retired sidecars. Preserve its unrelated uncommitted changes.
- [x] 11. **Keep the VPN private keys out of pod specs.** Both gluetun
      containers read `WIREGUARD_PRIVATE_KEY` through `secretKeyRef`
      (`vpn/vpn-gateway-wireguard`, `media/qbittorrent-wireguard`).
      Regression test: `bash cluster-home/tests/vpn-private-keys.sh`.
- [x] 12. **Check qBittorrent's legacy LAN port.** The LoadBalancer retains
      a static peer port. qBittorrent binds to the dynamic ProtonVPN port on
      `wg0`. Verify whether any LAN client needs the static Service before
      removing it. Verified dead 2026-12-04: gluetun admits only 8080
      inbound. Removal: PRD 00003. Removed 2026-12-05; the live Service
      exposes only `http`. `SECRET_VPN_BT_FORWARD_PORT` is now unused.
- [ ] 13. **Renew the zettelkasten GitLab token.** `SECRET_ZETTELKASTEN_REPO_CREDENTIALS`
      fails with "HTTP Basic: Access denied" (2026-12-05), so the
      mkdocs-git-sync pod crash-loops and gtd/zettelkasten stays not Ready.
      Replace the value with SOPS, push, then force-reconcile the release.
- [ ] 14. **Fix the windmill certificate.** The HTTP-01 challenge for
      `windmill.bobiste.cz` has been pending for 222 days. The name resolves to
      Cloudflare proxy addresses, so the challenge never reaches the cluster.
- [ ] 15. **Remove the test-private leftovers.** The Secret
      `koolna/test-private-git` (created 2026-04-14, no owner) still holds a
      GitHub PAT that no workspace uses now. The same PAT sits in the
      gitignored, never committed `cluster-home/test-area/koolna-test-private.yaml`.
      It was never public, so no rotation is needed. Delete the Secret; let
      the PAT expire or delete it on GitHub as tidy-up.
- [ ] 16. **Drop `SECRET_VPN_BT_FORWARD_PORT`** from `cluster-secrets.yaml`
      (SOPS, maintainer hand-off). Nothing uses it since PRD 00003.
- [ ] 17. **Two Failed `radio/snapcast-watchdog` job pods** (2026-11-17,
      2026-11-19) are not evictions. Check why the job failed.

## Checks nobody ran yet

- Log in to one app through authentik.
- [x] Open each database after the cnpg chart jump: on 2026-12-05 authentik
  (244 tables), windmill (147) and linkace (23) opened on `buvis-pg-cluster`.
