# Follow-ups after the radarr 503 (2026-11-29)

Tick an item when it is done. Order is by risk, highest first.

## Rule until item 1 is done

Do not restart the VPN apps together. If all sidecars show `AUTH_FAILED`:
scale the nine to zero, wait 15 minutes, start one at a time.

## Plan

- [x] 1. **One VPN-A connection.** Eight media apps use pod-gateway.
      qBittorrent uses a separate VPN-B tunnel for port forwarding.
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
      2026-12-05: growing is ruled out (Proxmox host disks fully allocated,
      no rebuild wanted). The spike now tunes kubelet image GC instead.
- [ ] 6. **Let Renovate see longhorn and minio charts**: move the
      `# renovate:` comment above `chart:`. Decide first whether a Longhorn
      minor upgrade may automerge. Decided 2026-12-05: Longhorn never
      auto-merges; `buvisctl` gates each step (PRD 00002). MinIO: PRD 00003.
      MinIO part done 2026-12-05 (PRD 00003): the comment sits above
      `chart: minio`. Longhorn stays open under PRD 00002.
- [ ] 7. **Replace qbrr with qui for newly added torrents.** The spike verified
      tracker recovery. Cutover is tracked in [PRD 00006](../prds/backlog/00006-qbrr-to-qui-v1.md).
      It waits for `SECRET_QUI_USERNAME`, `SECRET_QUI_PASSWORD` and
      `SECRET_QUI_SESSION_SECRET` (maintainer, SOPS; session secret at least
      32 characters, never changed later).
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
- [x] 9. **Keep the home Flux Git source on SSH port 443.** On 2026-12-01 it stayed
      reconciling for over seven minutes despite a 60-second timeout.
      Restarting `source-controller` restored it briefly, then it hung again.
      SSH handshakes to `github.com:22` failed from workers 04 and 05;
      `ssh.github.com:443` worked. Flux now uses port 443 with the same
      verified GitHub host key. The port 22 failure remains unexplained.
      On 2026-12-06 all seven workers completed SSH on port 443. On port 22,
      worker 03 stalled during key exchange and workers 06 and 07 timed out
      connecting. Workers 04 and 05 passed this time. All seven received small
      pings and rejected 1500-byte packets with fragmentation disabled.
      Keep `ssh.github.com:443` for sync, bootstrap and updates. The evidence
      supports this endpoint choice without a firewall or MTU change.
      [Worker measurements](flux-ssh-workers-2026-12-06.txt)
- [x] 10. **Refresh the project capsule.** Done 2026-12-04. Its VPN section still describes
      the retired sidecars. Preserve its unrelated uncommitted changes.
- [x] 11. **Keep the VPN private keys out of pod specs.** Both gluetun
      containers read `WIREGUARD_PRIVATE_KEY` through `secretKeyRef`
      (`vpn/vpn-gateway-wireguard`, `media/qbittorrent-wireguard`).
      Regression test: `bash cluster-home/tests/vpn-private-keys.sh`.
- [x] 12. **Check qBittorrent's legacy LAN port.** The LoadBalancer retains
      a static peer port. qBittorrent binds to the dynamic VPN-B port on
      `wg0`. Verify whether any LAN client needs the static Service before
      removing it. Verified dead 2026-12-04: gluetun admits only 8080
      inbound. Removal: PRD 00003. Removed 2026-12-05; the live Service
      exposes only `http`. `SECRET_VPN_BT_FORWARD_PORT` is now unused.
- [x] 13. **Renew the zettelkasten GitLab token.** `SECRET_ZETTELKASTEN_REPO_CREDENTIALS`
      fails with "HTTP Basic: Access denied" (2026-12-05), so the
      mkdocs-git-sync pod crash-loops and gtd/zettelkasten stays not Ready.
      Replace the value with SOPS, push, then force-reconcile the release.
      Done 2026-12-05: the site is now `bim` (repo `gitlab.com/buvis/bim`,
      `SECRET_BIM_REPO_CREDENTIALS`, bim.buvis.net, folder `notes`) and the
      clone works. The build still fails in the mkdocs-zettelkasten plugin:
      see item 20.
- [x] 14. **Fix the windmill certificate.** The HTTP-01 challenge for
      `windmill.bobiste.cz` has been pending for 222 days. The name resolves to
      Cloudflare proxy addresses, so the challenge never reaches the cluster.
      Cause (2026-12-05): the TLS host was an old leftover; the ingress serves
      windmill.buvis.net. Fixed to that host. Issuance now fails like every
      other new order: item 18 (PRD 00004).
      Done 2026-12-28: PRD 00004 moved the issuers to DNS-01. `windmill-crt`
      was already Ready since 2026-12-07 (valid to 2027-03-07), so it was
      skipped. The leftover pending Challenge for `windmill.bobiste.cz` was
      deleted, and its solver pod, Service and Ingress are gone.
- [ ] 15. **Remove the test-private leftovers.** The Secret
      `koolna/test-private-git` (created 2026-04-14, no owner) still holds a
      GitHub PAT that no workspace uses now. The same PAT sits in the
      gitignored, never committed `cluster-home/test-area/koolna-test-private.yaml`.
      It was never public, so no rotation is needed. Delete the Secret; let
      the PAT expire or delete it on GitHub as tidy-up. Secret deleted
      2026-12-05 (no Koolna left, no workload referenced it). Open: the
      local file and the PAT itself.
- [x] 16. **Drop `SECRET_VPN_BT_FORWARD_PORT`** from `cluster-secrets.yaml`
      (SOPS, maintainer hand-off). Nothing uses it since PRD 00003.
      Inbound peers now reach qBittorrent through VPN-B's forwarded port
      (dynamic, in the gluetun log as `port forwarded is`), never through the
      home connection. Also remove any UniFi or cluster-router port forward
      for the old static port to `SVC_IP_BITTORRENT`: nothing listens there.
      Done 2026-12-05: key dropped from SOPS, UniFi and pf forwards removed.
- [x] 17. **Investigate the two failed radio watchdog Jobs.** Both pods entered
      `Failed`. Their watchdog containers terminated with `Error`, exit 1, and
      zero restarts. Times below are UTC.

      | Pod | Node | Pod start | Watchdog start / finish | Job marked failed |
      |---|---|---|---|---|
      | `snapcast-watchdog-29915080-lws8m` | buvis-worker-07 | Nov 17 08:40:00 | 08:40:03 / 08:41:17 | 08:41:20 |
      | `snapcast-watchdog-29917474-whkcc` | buvis-worker-01 | Nov 19 00:34:00 | 00:34:03 / 00:35:46 | 00:35:49 |

      Both Jobs recorded `BackoffLimitExceeded` after one failure with zero
      retries. The containers ran for 74 s and 103 s, below the 600 s deadline.
      Neither recorded an OOM kill. Both retained scripts have one explicit
      exit 1: after two unhealthy checks, attempt to restart snapserver then
      Mopidy, wait 30 s, and alert if one Mopidy probe does not return
      `playing`. An unreachable API takes the same path as stopped playback.

      Kubernetes could no longer serve either container log or any matching
      Job or pod events. The retained rollout histories start on Nov 29 for
      snapserver and Dec 5 for Mopidy. The script tolerates rollout errors,
      so successful restarts at the incident times cannot be confirmed.
      ntfy's 12-hour cache had expired and its current log starts Nov 28.
      Delivery of either manual-intervention alert, the exact probe results,
      and any link to CPU steal on feynman remain unknown.

      At Dec 5 21:29 UTC the CronJob retained three failed Jobs (`29915080`,
      `29917474`, `29931770`) and one success (`29941768`, Dec 5 21:28).
      These are the configured history limits. The Nov 28 22:50 failure also
      recorded `BackoffLimitExceeded`, but its pod was gone and its exit cause
      is unknown. Both November 17/19 pods were kept. The cluster stayed read-only.

      **Proposed fix and regression test.** Poll Mopidy for a bounded recovery
      window after the rollouts. On failure, write the rollout results and
      final probe state to the container termination message. A local replay
      of the retained script with mocked commands confirmed that it exits 1
      after the first post-restart `stopped` even when the next reply would
      be `playing`. Test that sequence for exit 0 and no high alert. Test
      persistent `stopped` and `unreachable` for exit 1, one high alert and
      the recorded cause. In each case assert only one restart per deployment.
      Shipped 2026-12-06. The next scheduled Job reported both services playing
      and exited 0 at 14:38 UTC. Both historical pods retained their original UIDs.
      See the [delivery report](../autopilot/reports/00005-radio-watchdog-recovery-window-v1-delivery.md).
- [x] 18. **ACME HTTP-01 fails for every new order.** Since 2026-12-05 Let's
      Encrypt's secondary validation gets a Cloudflare 522 for every
      `*.buvis.net` host. All other certificates renew from 2026-12-29 and
      expire from 2027-01-28. Fix: PRD 00004 (DNS-01 through Cloudflare).
      It waits for `SECRET_CLOUDFLARE_DNS_TOKEN` (maintainer, SOPS).
      Done 2026-12-28: PRD 00004 moved both ClusterIssuers to DNS-01 through
      Cloudflare. `bim-crt` was issued at 05:41 UTC and `proxy-outpost-tls`
      (25 hosts) by 07:04 UTC, both valid to 2027-03-28. All 29 Certificates
      are Ready. First unattended renewals, the first proof for the others:
      `ntfy-crt` 2026-12-29 03:02 UTC, `linkace-crt` 03:52 UTC, most others
      from 2026-12-30 00:29 UTC.
- [ ] 19. **Split the Flux root Kustomization from the apps**, so a new
      `SECRET_*` key no longer stalls every Kustomization. Next: spike
      `spikes/flux-layout-split/SPEC.md`.
      2026-12-10 (backlog review B4): the spike is done. PRD 00007 builds
      the home split, rehearses it on kind and writes the procedure
      `plans/flux-layout-split.md`. It delivers nothing live. The office
      cluster moved to PRD 00011 (hold). The maintainer delivers to home.
      Flux can skip commits that arrive together, so push one revision at
      a time. Stop rule: if a check fails, stop the delivery. Do not push
      the next revision. Keep pruning disabled on each owner that loses
      objects. Record the last verified revision in this item.
    1. Make sure that PRD 00007 is in `docs/dev/project-management/prds/done/`.
    2. Open a shell in the `cluster-home` directory.
    3. Read the home procedure in `plans/flux-layout-split.md`.
    4. Push only the next revision that the procedure names.
    5. Run the checkpoint check that the procedure gives for that revision. Expected result: the check passes.
    6. Do steps 4 and 5 again for each remaining revision.
    7. Record the final revision, the UID check result and the inventory check result in this item.
    8. Tick this item.
- [ ] 20. **Make mkdocs-zettelkasten build the bim vault.** 0.6.1 and master
      crash on three different notes patterns. Next: spike
      `docs/dev/project-management/spikes/real-vault-build/SPEC.md` in
      buvis/mkdocs-zettelkasten.
- [ ] 21. **Decide on windmill.** It runs one job (`f/personal/vim_tip_daily`,
      daily 06:06) and costs nine pods and a database. Keep it or remove it.
- [x] 22. **Radio watchdog recovery window** (PRD 00005). Deployed and verified on 2026-12-06. See item 17.
- [ ] 23. **Test the restore of the backups.** No restore was ever tested:
      not from the Kopia repository on the NAS, not from B2, not for
      Postgres. Plan: `plans/backup-restore-test.md` (reviewed for harm on
      2026-12-06; it changes no production object). Nothing ran. Next: the
      maintainer's go-ahead for stage A.
- [ ] 24. **Repair what the restore plan found.** 19 findings. The highest:
      `buvisctl restore` can empty a volume, the Kopia server has no
      authentication, no etcd backup exists, and the barman sidecar is
      0.6.0 under an operator 0.16.0. Next: one PRD after item 23. The plan
      lists its 13 tasks in order ("Tasks of the PRD").
- [ ] 25. **Make the descheduler policy in git run.** The HelmRelease gives
      the policy under `deschedulerPolicy.strategies`, the format of an old
      API version. The descheduler reads only `profiles`, so the default
      of chart 0.37.0 runs (measured 2026-12-06). Not in effect, for
      example: `RemoveFailedPods` and the restart threshold of 50. Next:
      write the same policy as `profiles`, compare the rendered ConfigMap
      with the running one, then merge. `RemoveFailedPods` is the plugin
      that removes `Evicted` pod records like those of item 8.
- [ ] 26. **Find why four CronJobs do not succeed.** `media/tqm-tagging`
      and `media/tqm-cleanup`: last success 2026-05-04. `media/tqm-orphan`
      and `security/outpost-restart`: no success on record (measured
      2026-12-05). In git each one has a schedule and is not suspended.
      Next: read the Job and pod state and the logs (read-only). Then
      repair the cause in git, or remove the CronJob if its purpose is
      gone.
- [ ] 27. **Remove the authentik redis leftovers.** The claim
      `security/redis-data-authentik-redis-master-0` (8Gi) is detached, and
      no redis StatefulSet exists (measured 2026-12-05). The HelmRelease
      still has a `redis:` block with `persistence.enabled: false`. Next:
      confirm that chart 2026.11.0 has no redis, remove the block, delete
      the claim. The delete is permanent, so it needs the maintainer.
- [ ] 28. **Catch up Longhorn from 1.9.1 to 1.13.0.** Attended runbook,
      moved out of PRD 00002 (decided 2026-12-10, backlog review B1).
      PRD 00002 builds the gated command and runs no upgrade. Each upgrade
      is permanent, because Longhorn cannot downgrade. One step can take
      two hours or more. Stop rule: if a step fails, stop the catch-up.
      Do not retry the step. Do not roll back. Keep the error text and the
      output of `mise exec -- kubectl -n storage get volumes.longhorn.io`.
    1. Make sure that PRD 00002 is in `docs/dev/project-management/prds/done/`.
    2. Open a shell in the `cluster-home` directory. mise then sets `KUBECONFIG` and the path to `buvisctl`.
    3. Run `mise exec -- kubectl -n storage get settings.longhorn.io current-longhorn-version -o jsonpath='{.value}'`. Expected result: `v1.9.1`.
    4. Open `https://charts.longhorn.io/index.yaml`.
    5. Write down the latest patch version of 1.10, 1.11 and 1.12.
    6. Run `mise exec -- buvisctl update longhorn 1.9.2`. Expected result: the command completes without an error.
    7. Run `mise exec -- buvisctl update longhorn <latest 1.10 patch>`. Expected result: the command completes without an error.
    8. Run `mise exec -- buvisctl update longhorn <latest 1.11 patch>`. Expected result: the command completes without an error.
    9. Run `mise exec -- buvisctl update longhorn <latest 1.12 patch>`. Expected result: the command completes without an error.
    10. Run `mise exec -- buvisctl update longhorn 1.13.0`. Expected result: the command completes without an error.
    11. Run the command of step 3 again. Expected result: `v1.13.0`.
    12. Tick this item.

Items 25 to 27 were seen during the work on item 23. Next for all three:
one hygiene PRD after the restore tests, so that the tests have a quiet
cluster.

## Checks nobody ran yet

- Log in to one app through authentik. The maintainer applied the bim
  Terraform change on 2026-12-05; no login was tested yet.
- [x] Open each database after the cnpg chart jump: on 2026-12-05 authentik
  (244 tables), windmill (147) and linkace (23) opened on `buvis-pg-cluster`.
