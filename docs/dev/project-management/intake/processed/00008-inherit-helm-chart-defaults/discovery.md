# Discovery: Inherit selected Helm chart defaults in cluster-home

## Classification
Depth: comprehensive | Date: 2026-12-05

Source: `idea.md` and `qa-log.md` beside this file. The B0 result is in `pilot-dry-run.md`.

This item was recorded as intake 00001. It became 00008 on 2026-12-06 because PRD `00001-vpn-pod-gateway-v1` already had that number.

## Decision

Closed on 2026-12-06. No PRD is written for slice A or for slice B. The rest of this document is kept as the record of the analysis.

- **Reason**: the dry run B0 found 11 removable values in 137 (8%), which removes 12 of 288 values lines (4%). The projection for all 36 releases is about 90 lines. This does not pay for a new CI check and 36 guarded commits.
- **Slice A**: not built. Its purpose here was to guard removed values, and no value is removed. No chart default change has caused a problem in this cluster.
- **Who decided**: the operator asked to close all open decisions on 2026-12-06 and did not select an option. The agent applied its recommendation (stop). The decision is reversible.
- **Location**: the item is in `intake/processed/` so that it leaves the queue. It has no PRD.
- **To reopen**: move the folder back to `intake/new/` and run `/create-prd 00008`. `pilot_dry_run.py` repeats the measurement on any release.

This discovery is an epic with two slices. `/create-prd` writes one PRD for each slice: **A** (render-diff check), then **B** (cleanup). B depends on A. One step of B comes before A: the dry-run measurement B0, which commits nothing.

## Problem

The 36 HelmReleases in cluster-home mix real cluster choices with values that only repeat the chart default, and with values copied from old chart versions that the chart may no longer read. A reader cannot tell which lines record a decision. No pain has occurred yet; the operator wants to know if a cleanup is worth the work before the noise grows.

A removed value follows the chart default from then on. Renovate automerges minor and patch chart bumps, so a changed default can reach the cluster in a PR that nobody reads. This exposure exists today for every value the releases never set. The operator does not want to inherit future defaults blindly, so the cleanup needs a guard first.

## Requirements

### Must have

Slice A: render-diff check on chart bumps

- A1. For each PR that changes the chart version of a cluster-home HelmRelease, whoever opened it, CI renders that release at the old chart version and at the new chart version, with the values of the release, and compares the manifests.
- A2. The comparison ignores the kinds of change in a reviewed list kept in the repo. A commit can change the list. The first entries are: the chart-version label, the app-version label, and an image tag or digest. A change of image repository is never ignored.
- A3. When the comparison finds any other change, the PR does not automerge.
- A4. When the comparison finds any other change, CI posts the manifest diff on the PR.
- A5. When the only changes are the ignored kinds, the PR automerges as it does today.
- A6. The check covers all 36 HelmReleases and all 15 chart sources.

Slice B: one-time cleanup

- B0. Before slice A is built, the 4 pilot releases are measured without a commit: candidate values are removed in a scratch copy, the renders are compared, and the number of values lines before and after is reported for each release.
- B1. A value is a removal candidate only when the manifests rendered at the pinned chart version are identical with and without it. This covers default-equal values and values the chart does not read.
- B2. Each cleanup commit changes one HelmRelease.
- B3. A cleanup commit does not change a chart version.
- B4. Each cleanup commit message records the chart version and the removed value paths.
- B5. After each cleanup commit, the HelmRelease reports Ready before work starts on the next release.
- B5a. After each cleanup commit, the pods of the release have the same start time as before the commit.
- B6. The committed cleanup starts with a pilot of the same 4 releases as B0: 2 on upstream charts and 2 on `app-template`.
- B7. The pilot ends with a report that gives, for each pilot release, the number of values lines before and after.
- B8. No release outside the pilot is changed until the operator reads the pilot diffs and records a decision to continue or stop in the slice B PRD.
- B9. No cleanup commit lands before slice A is merged to `master` and confirmed on one real chart PR.

### Nice to have

- The pilot report lists values the chart does not read apart from values that equal a default, so stale leftovers are visible as their own count.

### Out of scope

- Chart version upgrades, including `app-template` 3 to 4.
- Any edit that changes the rendered manifests, even to correct a setting that looks wrong. Such a find is recorded, not fixed here.
- A keep-list of policy categories that stay explicit (rejected in Q2; slice A replaces it).
- A repeatable audit command that compares values with chart `values.yaml` (rejected in Q3).
- A CI lint that flags default-equal values on every PR (rejected in Q3).
- Restructuring of values (shared base values, reordering, reformatting). Cleanup commits only remove lines.
- Clusters other than cluster-home.

## Constraints

- CI has no access to the cluster or its secrets. Flux `${VAR}` placeholders (present in 20 of the release files) cannot be resolved in CI, and Helm `lookup` returns nothing there.
- Renovate automerge of minor and patch updates stays in place for PRs that pass the check.
- One cause for each diff: a removal and a chart bump never share a commit.
- Chart upgrade hooks may run because of a cleanup commit (accepted in Q7).

## Codebase Context

- **Relevant code**: 36 HelmReleases in `cluster-home/operations/**/helmrelease.yaml` plus `cluster-home/operations/media/qbittorrent/qbrr.yaml` and `tqm.yaml`. 20 use bjw-s `app-template` 3.7.3; 16 use other charts (ingress-nginx, longhorn, authentik, kyverno, cert-manager, cloudnative-pg, minio, openfaas, windmill, metrics-server, reloader, descheduler, pod-gateway, and the buvis charts mkdocs-git-sync, snapserver, mopidy). Chart sources: 15 files in `cluster-home/operations/flux-system/sources/`.
- **Conventions**: values are inline in the HelmRelease. There is no `valuesFrom` and no post-renderer. A `# renovate: registryUrl=...` comment sits above `chart:` and `version:` so the regex manager in `renovate.json` matches. Tests are shell scripts with `yq` in `cluster-home/tests/`.
- **Integration points**: `.github/workflows/pr-check.yml` (today only `yamllint` and `ruff`); `renovate.json`, which extends `github>tbouska/renovate-config` (that preset sets `:automergeMinor`, `:automergePatch`, and groups minor and patch updates as "all non-major dependencies").
- **Similar implementations**: none in this repo. There is no render or diff tooling in the repo or in CI. `helm` is installed locally through mise. The community tool `flux-local` does HelmRelease diffs in PRs; this was not evaluated in this session.
- **Measured sample**: `ingress-nginx` 4.15.1 sets about 15 leaf values. Two equal the chart default: `controller.hostNetwork: false` and `controller.service.type: LoadBalancer` (checked with `helm show values` on 2026-12-05).

## Approach

- **Chosen**: measure the yield on 4 releases without a commit (B0), build the guard (slice A), then prove each removal by render and run the committed 4-release pilot before the full pass (slice B).
- **Why**: the guard makes default drift visible for removed values and for the values that are already unset. Render proof is the only method that sees defaults set inside templates (`app-template` does this), Helm list replacement, and `null` handling. The pilot gives a real yield number before 36 releases of work.
- **Rejected alternatives**:
  - Keep-list by category: a default change outside the listed categories still lands unseen.
  - Accept the drift: a changed default can deploy in an automerged PR.
  - Watch-list or report-only check: a watch-list is the keep-list in another place; a report does not stop a bad default.
  - One PRD for both slices: a CI feature and many manifest edits in one change, with two causes for each diff.
  - Cleanup first, check later: removed values are unguarded until the check exists.
  - All 36 releases at once: the yield is unknown; one sample gave 2 of about 15 values.
  - Fold each removal into the next chart bump: two causes in one diff, and long waits.
  - Exclude releases with upgrade hooks: removes the upstream charts, where copied defaults are most likely.

## Success Criteria

- For a fixture chart pair whose new version changes a default, the check fails and its output holds the manifest diff. (A1, A3, A4)
- For a fixture chart pair whose new version changes only kinds in the ignored list, the check passes. (A2, A5)
- For a fixture chart pair whose new version changes an image repository, the check fails. (A2)
- A dry run of the check over all 36 HelmReleases renders each one without error. (A6)
- On the first real Renovate chart PR after the merge of slice A, the check status and the automerge result agree: a failed check means no automerge and a diff on the PR, a passed check means automerge. (A3, A4, A5)
- The B0 report exists, with before and after line counts for the 4 pilot releases, before the build of slice A starts. (B0)
- The first cleanup commit is later than the live confirmation of slice A. (B9)
- For each cleaned release, the diff of the manifests rendered before and after the commit is empty. (B1)
- `git log` for the cleanup shows one HelmRelease file for each commit and no `version:` change. (B2, B3, B4)
- After each cleanup commit, `flux get helmrelease` shows Ready=True at the new revision. (B5)
- After each cleanup commit, `kubectl get pods` for the release shows the same pod start times as before the commit. (B5a)
- The pilot report exists with before and after line counts for 4 releases, and the decision of the operator is recorded in the slice B PRD before any fifth release changes. (B6, B7, B8)

## Risks

- **The CI render differs from the Flux render** (Kubernetes version, API capabilities, `lookup`, unresolved `${VAR}`): render both sides with the same settings so the difference cancels; B5a confirms after each cleanup commit that no pod restarted.
- **The check stops most chart bumps**: many minor bumps change templates, so automerge for charts can become rare. Review the block rate after the first month and adjust the ignored list (A2) with a commit.
- **Grouped Renovate PRs**: the preset groups all minor and patch updates into one PR, so one blocked chart holds back every update in the group. See Open Questions.
- **A hook fails on a storage chart** (Longhorn, CloudNativePG): one release for each commit, and the pilot avoids storage charts.
- **A wrong render proof restarts pods**: restarts of VPN sidecars in a batch have locked the VPN account before. One release for each commit limits this.
- **The pilot yield is low**: B0 shows this before slice A is built, and the operator can stop there. If slice A is built anyway, it keeps its value because it guards the values that are already unset.

## Open Questions

None is open. The item is closed (see Decision). The questions below were not answered and apply only if the item is reopened.

### Slice A, if reopened

- When the render itself fails in CI (chart fetch error, template error), does the PR lose automerge? Proposed: yes.
- How does CI stop a Renovate automerge: a required status check on `master`, or a label? Known on 2026-12-06: `master` has a branch protection rule with the required status check `lint`, so a second required check is possible.
- Do chart bumps leave the "all non-major dependencies" Renovate group so one blocked chart does not hold other updates?

### Slice B

- Answered. B0 ran on 2026-12-06 with ingress-nginx and descheduler (upstream), beets and sabnzbd (`app-template`): 11 of 137 leaf values are removable, 288 values lines become 276. See `pilot-dry-run.md`. Decision: stop.

### Other

- No priority was asked. Assumed: no deadline, because the trigger is a preventive tidy-up.

## Discovery Log

Inferred without a question: the integration points and conventions (from the codebase scan); scope is cluster-home only (from the intake title).

### Q1: What triggers this need?
**Answer**: Noise when reading; stale copied values; preventive tidy-up. Not selected: inherit upstream changes.

### Q2: How should a removed value be protected against a later default change, given that Renovate automerges minor and patch chart bumps?
**Answer**: Render diff on chart bumps: a CI job renders each release before and after a Renovate chart bump and blocks automerge when manifests change. Rejected: keep-list by category; accept the drift.

### Q3: How should the cleanup find and remove the default-equal values?
**Answer**: One-time pass, render-proven: for each release, remove candidates, render before and after at the pinned chart version, commit only when the manifests are identical. Rejected: repeatable audit command; CI lint on every PR.

### Q4: The work has two loosely coupled parts (A: CI render-diff check, B: one-time cleanup). How to package them?
**Answer**: Two PRDs, A then B. B depends on A. Rejected: one PRD for both; cleanup first with the check later.

### Q5: Which releases does the cleanup cover?
**Answer**: Pilot, then decide: clean 4 releases first (2 upstream charts, 2 `app-template`), count the lines removed, continue only if the yield is worth it. Rejected: all 36; upstream charts only.

### Q6: Slice A: which change in a chart bump must stop the automerge?
**Answer**: Any change beyond version noise: ignore chart-version labels and image tag or digest changes; any other manifest change removes automerge and posts the diff on the PR. Rejected: watch-list fields only; report only.

### Q7: Slice B: a removal triggers a Helm upgrade with identical manifests, and its hooks run. What is acceptable?
**Answer**: Hooks may run. One release for each commit, each checked healthy before the next. Rejected: fold into the next chart bump; exclude releases with hooks.

### Q8: What rule decides whether the cleanup continues past the 4 pilot releases?
**Answer**: The operator judges the pilot diffs. No numeric threshold. Rejected: 10% of lines for each chart type; one overall 10% threshold.

### Q9: What is explicitly out of scope for both PRDs?
**Answer**: Chart major upgrades; behaviour changes. Not selected: restructuring values; check on non-Renovate PRs.

### Contradiction check
The intake brief made "the operator wants to inherit future chart defaults" a condition for removal. Q1 shows the operator does not want that. Q2 resolves it: removal is allowed because slice A makes each later default change visible before it merges. No other answers conflict.

### Review decisions (review-discovery-doc, 2026-12-05)
The operator chose these in the review; they changed the requirements above.

1. Slice A criteria test the check result on fixture chart pairs, plus one live confirmation on a real Renovate PR.
2. The ignored kinds of change are a list in the repo that a commit can change. A render of ingress-nginx 4.15.1 showed the app-version label as a third kind.
3. A dry-run pilot (B0) comes before slice A.
4. The check triggers on any PR that changes a chart version, not only on Renovate PRs. This closes the item Q9 left open.
5. A6 and B9 have success criteria; B9 defines "active"; B8 records the decision in the slice B PRD.
6. The no-restart check is a Must-have (B5a).
7. Open Questions are split by the slice they block.
8. Restructuring of values is out of scope. This closes the other item Q9 left open.
