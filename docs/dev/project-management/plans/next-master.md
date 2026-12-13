# Renovate PR triage of 2026-12-13

The safe changes are on `master`. The three major upgrades are parked: they
carry no security fix, and Renovate does not automerge a major.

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
>>> 7. Rename the old env vars of the arr apps to the native names
   The HelmReleases of radarr, radarr-cz, sonarr, sonarr-cz, lidarr and
   prowlarr set names from the old image entrypoint: `RADARR__API_KEY`,
   `RADARR__APPLICATION_URL`, `SONARR__API_KEY`, `SONARR__APPLICATION_URL`,
   `LIDARR_API_KEY` and four `PROWLARR__*` vars. The entrypoint of the
   home-operations images does not read them, as far as its source shows.
   Checked on 2026-12-13, read-only: in radarr, radarr-cz, sonarr, sonarr-cz
   and lidarr the API key in `/config/config.xml` equals the env var. Thus a
   rename changes no key today. The equal keys do not prove that the apps
   ignore the old names.
   Recommended: rename each API key var to `<APP>__AUTH__APIKEY`, so that a
   rebuilt volume gets the same key (the exporter sidecars and Prowlarr use
   it). Remove the vars that have no native name. Check the names in the
   Servarr wiki before the edit.
   The change restarts six pods. It waits for a decision of the person.

## Later: parked major upgrades

Do one app at a time. Each upgrade migrates the database one way, so a
rollback needs the old data: take the snapshot first.
The prepared branches are in `~/git/src/worktrees/clusters/`. They are not
pushed. Remove each worktree and branch after its upgrade.

- [ ] Upgrade radarr and radarr-cz to 7 (#4940)
  Version 7.1.0 is a build of the develop channel, as the current build is.
  No manifest change is necessary: both apps use SQLite, and their live
  authentication settings stay valid.
  - [ ] Take a Longhorn snapshot of `radarr-config` and `radarr-cz-config`
  - [ ] Merge #4940
  - [ ] Check that both apps start
- [ ] Upgrade lidarr to 4 (#5114)
  Version 4.0.0 is a build of the develop channel. No manifest change is
  necessary.
  - [ ] Take a Longhorn snapshot of `lidarr-config`
  - [ ] Merge #5114
  - [ ] Check that Lidarr starts
- [ ] Upgrade tdarr to 3 (#4875 and #4876)
  Do not merge #4875 or #4876 alone: the server and the node must change
  together.
  tdarr 3 turns authentication on for a new install. The live setting
  `auth: false` is in `/app/configs`, which is not on the PVC. Thus the server
  needs `env: auth: "false"`. Commit `285fab4b5` on the local branch
  `feature/tdarr-3` adds it. That rests on the tdarr docs, not on a test.
  - [ ] Cordon each worker that has less than 9 GiB of free image disk
    A tdarr image needs about 5 GiB (estimate), and eviction starts near
    3.4 GiB free. On 2026-12-13: `buvis-worker-03` 5.5 GiB and
    `buvis-worker-04` 5.2 GiB. Measure again before the upgrade.
  - [ ] Take a Longhorn snapshot of `tdarr-config`
  - [ ] Rebase `feature/tdarr-3` on `master` and push it to `master`
    It holds both image bumps (3.12.00) and the authentication setting.
    Renovate then closes #4875 and #4876.
  - [ ] Check that `tdarr-node` shows as connected in the tdarr UI
    tdarr 3.08 moved to FFmpeg 8. If a flow fails, set `ffmpegVersion: "7"`
    on the node.
  - [ ] Uncordon the workers
- [ ] Turn on tdarr authentication (optional)
  The release notes recommend it. The node then needs an API key from a
  secret (`seededApiKey` on the server, `apiKey` on the node).
