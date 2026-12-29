# Renovate PR triage of 2026-12-13

State on 2026-12-25: the safe changes and Radarr 7 are on `master` and live.
Lidarr 4 and tdarr 3 are parked: they carry no security fix, and Renovate does
not automerge a major.

Start here, in a new session:

- Skip each step that says `(waiting for ...)` until that thing has happened.
- Rule of the user: "whatever you do must be reversible and safe".
  Change one app at a time, know the way back first, stop at the first failure.
- A push to `master` deploys to the live cluster through Flux.

1. Land oauthlib 4.0.1 and the hold on the kubernetes Python client DONE 2026-12-13.
   Commits `5b5f1c583` and `710dd6e99` on `master`. #4511 is closed.
   The hold is in `pyproject.toml`, `requirements.txt` and
   `.github/renovate/allowedVersions.json`. Raise it when the cluster moves
   past Kubernetes 1.35 and buvisctl is ported to the newer client.
   Not tested with the refreshed lock: the create, patch and delete paths of
   buvisctl. The read paths passed against the cluster.
2. Check that #5129 and #5123 are closed DONE 2026-12-13.
3. Stop the duplicate security PRs DONE 2026-12-13 (dropped, no change made).
   Dependabot and Renovate each opened a PR for oauthlib (#5123 and #5129).
   The repository has no switch: an enforced security configuration of the
   organization keeps Dependabot security updates on. The duplicate is
   harmless: when one fix lands, the two bots close their PRs (seen on
   2026-12-13). Dependabot also stays as a backup if Renovate stops.
   To change it anyway: organization Settings, Advanced Security,
   Configurations. Edit the configuration (row "Security updates"), or
   detach this repository ("No configuration") and then use the repository
   switch.
4. Delete the stale remote branches DONE 2026-12-13.
   Deleted 15 branches: 13 `flux/update-*` (v2.8.2 to v2.10.1),
   `renovate/openfaas-15.x` and `renovate/lock-file-maintenance`.
   Kept: `flux/update-v2.10.2` and the four branches of the open PRs.
   The Flux workflow leaves a branch after each merge. For the next cleanup:
   list with `git branch -r --list "origin/flux/update-*"`, and
   delete with `git push origin --delete <branch>`.
5. Declare `pyyaml` and `requests` in `pyproject.toml` DONE 2026-12-13.
   `buvisctl/adapters/talos/talos.py` imports `requests`.
   `buvisctl/adapters/config/config.py` and
   `buvisctl/adapters/cilium/cilium.py` import `yaml`.
   Commit `2d25acf9e` declares both in `pyproject.toml` and
   `requirements.txt`. No version changes in `uv.lock`.
6. Fix the yamllint warning in the kyverno-cel spike DONE 2026-12-13.
   `docs/dev/project-management/spikes/kyverno-cel/final/inject-timezone.yaml`
   had no `---` line. Commit `5a444ce93` adds it.
7. Rename the old env vars of the arr apps to the native names DONE 2026-12-20.
   Commits `f54c6c11e` (radarr-cz, the canary, 2026-12-13) and `2a95e9fe5`
   (radarr, sonarr, sonarr-cz, lidarr and prowlarr, 2026-12-17).
   New names: `<APP>__AUTH__APIKEY` for the API keys, and for prowlarr
   `PROWLARR__APP__INSTANCENAME`, `PROWLARR__SERVER__PORT`,
   `PROWLARR__LOG__LEVEL` and `PROWLARR__LOG__ANALYTICSENABLED`. The source
   of the four apps confirms them. `*__APPLICATION_URL` is removed: the apps
   have no env var for it.
   Checked after each rollout: the pod runs, the live API key equals the env
   var, and the API answers with that key. On 2026-12-20 each `app`
   container has zero restarts.
   Effect: these values are now set in Git. A change in the app UI (an API
   key reset; for prowlarr also port, log level, instance name and
   analytics) has no effect.
   The `SABNZBD__*` names in sabnzbd are correct: its entrypoint reads them.

## Open work and parked major upgrades

For the upgrades: do one app at a time. Each upgrade migrates the database one
way, so a rollback needs the old data: take the snapshot first.
Renovate keeps the PRs current. Versions on 2026-12-20: lidarr 4.0.0,
tdarr 3.14.00.
One local worktree remains: `~/git/src/worktrees/clusters/tdarr-3` (branch
`feature/tdarr-3`, not pushed). Remove it after the tdarr upgrade.

- [x] Upgrade radarr and radarr-cz to 7 (#4940)
  The PR follows the develop channel, as the current build does.
  No manifest change is necessary: both apps use SQLite, and their live
  authentication settings stay valid.
  Done 2026-12-23 with direct commits, not with the PR: `2d520fc37`
  (radarr-cz, the canary) and `1944b8002` (radarr). Renovate closed #4940.
  Before: the migration and the restore were rehearsed on copies in isolated
  pods. After: movies, profiles, indexers and clients are the same as before,
  zero restarts, no error in the log.
  Rollback data: the Longhorn snapshots `radarr-cz-config-pre-v7-20261222`
  and `radarr-config-pre-v7-20261222` (namespace `storage`), and a 6.4.4
  backup of 2026-12-23 in `/config/Backups/manual` of each app.
  To roll back one app: suspend its HelmRelease, scale it to 0, replace
  `radarr.db` with the one from the backup (remove `radarr.db-wal` and
  `radarr.db-shm`), revert its commit, then resume. Never start 6.4.4 on the
  migrated database. The rehearsal proved that 6.4.4 runs from the backup.
  A Longhorn snapshot revert was not tested.
  - [x] Take a Longhorn snapshot of `radarr-config` and `radarr-cz-config`
  - [x] Merge #4940
  - [x] Check that both apps start
- [x] Add the Cloudflare token to the home secrets file before 2026-12-29
  Done 2026-12-27 with `54649b910`: the token is live in the cluster, and the
  two minio secrets are gone. Cloudflare accepts the token for `buvis.net`.
  It has DNS Edit and Zone Read, for that zone only, with no expiration.
  PRD 00004 cannot start without it. The file needs the GPG key of the user;
  the agent sandbox blocks it. The user does this in a normal terminal:
  1. In the Cloudflare dashboard (profile, API tokens), create a user token
     from the template "Edit zone DNS". Add the permission Zone, Read:
     cert-manager needs it to find the zone. Zone `buvis.net` only, no
     expiration, no IP filter.
  2. Copy the token. In this repository, run (tested on a dummy file):
     `pbpaste | tr -d '[:space:]' | jq -Rs . | sops set --value-stdin cluster-home/operations/flux-system/extras/cluster-secrets.yaml '["stringData"]["SECRET_CLOUDFLARE_DNS_TOKEN"]'`
  3. Run the two `sops unset` commands of the step "Remove the unused minio
     secrets".
  An agent can commit and push the encrypted file.
  An agent checks the result without printing the value. This prints `true`:
  `kubectl --kubeconfig cluster-home/infrastructure/.kube/kubeconfig -n flux-system get secret cluster-secret-vars -o json | jq '.data | has("SECRET_CLOUDFLARE_DNS_TOKEN")'`
- [x] Run PRD 00004 acme-dns01-cloudflare
  Urgent: the certificates renew from 2026-12-29 and expire from 2027-01-28.
  The PRD expects each renewal through HTTP-01 to fail. On 2026-12-25
  `gtd/bim-crt` and `security/proxy-outpost-tls` were not ready, each after 19
  failed attempts. `windmill/windmill-crt` is ready (revision 1), so the
  re-issue task of the PRD skips it.
  Run: `/autopilot:run-autopilot 00004-acme-dns01-cloudflare-v1.md`
  Without the file name, autopilot selects a PRD itself.
- [ ] Check the first unattended DNS-01 renewals (waiting for 2026-12-30)
  Wait check: `test "$(date +%Y%m%d)" -ge 20261230`
  The first proof of PRD 00004 without a manual start. `smarthome/ntfy-crt` and
  `gtd/linkace-crt` renew on 2026-12-29, most others from 2026-12-30.
  Check: `kubectl --kubeconfig cluster-home/infrastructure/.kube/kubeconfig get certificate -A -o custom-columns=NS:.metadata.namespace,NAME:.metadata.name,READY:.status.conditions[0].status,FROM:.status.notBefore`
  Expect: each certificate due by then is `True` with a new `FROM` date.
  `get challenge -A` shows none in state `invalid`.
- [x] Run PRD 00009 worker-disk-headroom
  Nothing blocks this one. It builds a kubelet policy, a read-only disk check
  and a runbook. It changes no live node.
  Run: `/autopilot:run-autopilot 00009-worker-disk-headroom-v1.md`
  Without the file name, autopilot selects a PRD itself.
- [x] Fix R16 in the worker disk runbook, with a test, before the rollout
  In `cluster-home/infrastructure/talos/worker-disk-rollout.md`: talosctl
  1.13.4 drops empty `env`, `files`, `sysctls` and `nodeTaints` on patch. The
  comparisons allow this only for `machine.registries`, so a worker with one of
  these is patched and then rollback refuses. An agent can do this step.
>>> - [ ] Roll out the worker disk policy with the runbook of PRD 00009 (waiting for next window)
  Wait check: ask: On 2026-12-29, worker-03 passed after Home Assistant mount recovery. Worker-02 passed after removal of two completed Beets backup Pods. Both volumes stayed mounted. Free image space rose from 4.42 to 13.55 GiB by 22:03 CET. Worker-07 passed after removal of five completed backup Pods. All six volumes stayed mounted. Free image space rose from 4.70 to 7.37 GiB by 22:34 CET, below the tested Tdarr pair budget. Worker-01 passed after removal of the completed Jellyseerr backup Pod. Its volume stayed mounted. Free image space rose from 5.53 to 13.89 GiB by 23:04 CET. Worker-04 passed after removal of nine completed backup Pods. All nine volumes stayed mounted. Free image space rose from 5.73 to 13.30 GiB by 23:22 CET. On 2026-12-30, worker-05 passed after removal of the completed Prowlarr backup Pod. Both volumes stayed mounted. Free image space rose from 7.23 to 8.36 GiB by 00:36 CET, below the tested Tdarr pair budget. Recheck space before any large pull. Private recovery records are under ~/.local/state/clusters/worker-disk/. Get approval and a quiet window before changing the last worker, worker-06. Check PostgreSQL health and the primary location first. Before the kubelet restart, check attached volumes for completed or failed Pods (Longhorn issue 13723). Stop if any remain.
  This changes live Talos nodes, one worker at a time. Ask the user for a go
  and a maintenance window first.
- [ ] Upgrade lidarr to 4 (#5114) (waiting for a stable release 4 of Lidarr)
  Wait check: `gh api repos/Lidarr/Lidarr/releases --jq '.[] | select(.prerelease | not) | .tag_name' | grep -q '^v4'`
  Version 4.0.0 is a build of the develop channel. No manifest change is
  necessary. On 2026-12-24 upstream still marked it as a pre-release, and the
  newest stable release was 3.1.6. The database is 982 MB.
  Check: `gh api repos/Lidarr/Lidarr/releases --jq '.[0:4][] | [.tag_name, .prerelease] | @tsv'`
  This upgrade is not approved yet. When release 4 is stable, rehearse the
  migration on a copy as for radarr, then ask the user for a go.
  - [ ] Take a Longhorn snapshot of `lidarr-config`
  - [ ] Merge #5114
  - [ ] Check that Lidarr starts
- [ ] Upgrade tdarr to 3 (#4875 and #4876) (waiting for the worker disk rollout)
  Wait check: `grep -q '^- \[x\] Roll out the worker disk policy' docs/dev/project-management/plans/next-master.md`
  The files of PRD 00009 alone free no disk: the rollout step must be done.
  This upgrade is not approved yet. Ask the user for a go first.
  Do not merge #4875 or #4876 alone: the server and the node must change
  together.
  tdarr 3 turns authentication on for a new install. The live setting
  `auth: false` is in `/app/configs`, which is not on the PVC. Thus the server
  needs `env: auth: "false"`. The top commit of the local branch
  `feature/tdarr-3` adds it. That rests on the tdarr docs, not on a test.
  - [ ] Cordon each worker that has less than 9 GiB of free image disk
    A tdarr image needs about 5 GiB (estimate), and eviction starts near
    3.4 GiB free. On 2026-12-22 only `buvis-worker-06` had more than 9 GiB
    (12.6 GiB; the others had 4.0 to 7.9 GiB). Two tdarr images on that one
    node would leave about 2.6 GiB, so this step does not work until a second
    worker has the space. Measure again before the upgrade.
  - [ ] Take a Longhorn snapshot of `tdarr-config`
  - [ ] Push both image bumps and the authentication setting in one push
    In a checkout of `master`, run:
    `git cherry-pick origin/renovate/haveagitgat-tdarr-3.x origin/renovate/haveagitgat-tdarr_node-3.x feature/tdarr-3`
    Then run `git push origin master`. The cherry-pick applied without a
    conflict on 2026-12-20. Renovate rebased both branches since then, so
    fetch first and look at the result before the push. Renovate then closes
    #4875 and #4876.
  - [ ] Check that `tdarr-node` shows as connected in the tdarr UI
    tdarr 3.08 moved to FFmpeg 8. If a flow fails, set `ffmpegVersion: "7"`
    on the node.
  - [ ] Uncordon the workers
- [ ] Turn on tdarr authentication (optional)
  The release notes recommend it. The node then needs an API key from a
  secret (`seededApiKey` on the server, `apiKey` on the node).
- [ ] Delete the two radarr pre-v7 snapshots if Radarr 7 is stable (waiting for 2027-01-06)
  Wait check: `test "$(date +%Y%m%d)" -ge 20270106`
  First check that both apps run without errors. Both snapshots existed on
  2026-12-25. The deletion is final. Run:
  `kubectl --kubeconfig cluster-home/infrastructure/.kube/kubeconfig -n storage delete snapshots.longhorn.io radarr-config-pre-v7-20261222 radarr-cz-config-pre-v7-20261222`
- [ ] Renew the Trakt login of the list Weekly Top in radarr (waiting for the user)
  Wait check: false
  Trakt answers 401. It failed the same way before the upgrade to 7. In the
  radarr UI: Settings, Import Lists, Weekly Top, sign in to Trakt, Test, Save.
- [ ] Remove the dead indexer Demonoid Clone in Prowlarr (waiting for the user)
  Wait check: false
  Prowlarr reports that it has no definition for it, so it cannot work. In
  the Prowlarr UI: Indexers, Demonoid Clone, Delete.
- [x] Decide: keep or remove minio, which holds no data and has no user in Git
  Answer of the user, 2026-12-24: remove it, with its source, its two secrets
  and the empty volume. Removed the same day with `e2c2b2c56`: the release,
  the source, the volume and the leftover TLS secret are gone from the
  cluster. The two values in the secrets file have their own step below.
  Reason: the bucket `thanos` was empty since 2025-08-26, and quay.io answers
  401 for the images.
- [x] Decide: remove the unused exporters of lidarr, radarr, radarr-cz, sonarr and sonarr-cz
  Answer of the user, 2026-12-24: remove them now, one app at a time.
  Done the same day with `kubectl`, not with a commit: Git and the Helm
  manifests did not have them any more. Removed the container `exporter`
  (exportarr v2.3.0) from lidarr, radarr-cz, sonarr and sonarr-cz, and the
  service `<app>-exporter` (ClusterIP, port 7373) of all five apps. After it,
  each app was healthy with the same health messages as before.
  To go back: `kubectl -n media rollout undo deploy/<app>`.
- [x] Remove the unused minio secrets from the home cluster secrets file
  The file needs the GPG key of the user, and the agent sandbox blocks it.
  Do not edit the file by hand: a wrong checksum stops Flux. The values do no
  harm while they stay. In a normal terminal, in this repository, run:
  `sops unset cluster-home/operations/flux-system/extras/cluster-secrets.yaml '["stringData"]["SECRET_MINIO_ROOT_PASSWORD"]'`
  `sops unset cluster-home/operations/flux-system/extras/cluster-secrets.yaml '["stringData"]["SECRET_MINIO_THANOS_SECRET_KEY"]'`
  Then commit and push that file.
