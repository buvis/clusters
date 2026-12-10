# Backlog review - clusters - 2026-12-10

Verdict: GO (0 Blocking open). B3, B5 and B6 were applied in the apply pass; B1, B2 and B4 were resolved in the decision walk of 2026-12-10 (see "Decisions applied"). The four actions below are done. 00004, 00006 and 00007 still wait on their eligibility checks (token, keys, kind).

Mode: report-only (skill steps 1-7). No PRD was edited, moved or renamed. Steps 8-9 did not run.

Minimal actions to reach GO:

1. 00010: fix two acceptance commands that cannot pass (in-place edits, B5 and B6).
2. 00006: name the source of the qui admin login (author decision, B2), then write the live cutover as explicit tasks (B3).
3. 00002: take the live catch-up out of the unattended loop, or accept it explicitly (author decision, B1).
4. 00007: take the post-review live delivery and the office cluster out of the PRD (author decision, B4).

## Map

| # | PRD | template | lines | subsystems | depends on | verdict |
|---|---|---|---|---|---|---|
| 00002 | longhorn-gated-upgrades-v1 | standard | 210 | buvisctl (Python), renovate.json, longhorn HelmRelease | live cluster (read-only preflight); catch-up is follow-ups item 28 | READY |
| 00004 | acme-dns01-cloudflare-v1 | minimal | 68 | cert-manager issuers and flags, tests, live issuance | `SECRET_CLOUDFLARE_DNS_TOKEN` from the maintainer (eligibility-gated) | READY |
| 00006 | qbrr-to-qui-v1 | standard | 155 | media/qui (new), qbrr removal, disposable-cluster tests, live cutover | Docker + disposable cluster; `SECRET_QUI_*` keys from the maintainer (eligibility-gated) | READY |
| 00007 | flux-layout-split-v1 | standard | 181 | Flux bootstrap for home, buvisctl, workflow, kind tests, delivery plan | kind (eligibility-gated) + Docker; live delivery is follow-ups item 19 | READY |
| 00009 | worker-disk-headroom-v1 | standard | 155 | Talos worker patch, gate script, runbook, tests | talosctl (v1.13.4 installed) | READY |
| 00010 | kyverno-cel-migration-v1 | standard | 191 | Kyverno policies, tests, chart pin, Renovate hold, live cut-over | kyverno CLI v1.20 (installed), live cluster | READY |
| 00011 | flux-layout-split-office-v1 (in `hold/`) | minimal | 67 | Flux bootstrap for office, office Makefile | office kubeconfig and real source branch (unknown; `eligibility: /usr/bin/false`) | HOLD |

Inventory: `backlog/` holds only the six `NNNNN-{slug}-v{n}.md` files. `wip/` and `hold/` are empty. `done/` holds 00001, 00003, 00005. Intake holds 00008 (closed without a PRD). No `discovery/` directory. Sequence numbers are unique across all of them and across every git ref.

Mechanical checks: `check_links.py` returned two rows for the backlog, both in 00007 (lines 83 and 92) for `docs/dev/project-management/plans/flux-layout-split.md`. The PRD declares that file as its own output, so both are forward references, not findings. `ground_prd.py` on `backlog/` exited 0: 64 `ok`, 60 `declared-new`, no `missing`, `unresolved` or `unverified` row.

## Findings

### Blocking

- **B1** [00002] B Executability, "Phase 2: Integration", task "Catch-up: ... run `bin/buvisctl update longhorn` once per step: 1.9.2, 1.10.x, 1.11.x, 1.12.x, 1.13.0": five live storage upgrades that the PRD itself calls irreversible ("Downgrade is not supported"), each one command that blocks through waits of 30 + 60 + 30 minutes, with a stop rule that leaves the cluster mid-path "for a human". The PRD's own Target Users line says the maintainer "runs storage upgrades from a workstation", and its Renovate note says "Do not merge. Run `buvisctl update longhorn <version>`". -> fails as: unattended hang (a multi-hour live operation whose failure path needs a human, inside a per-task implementor session). Fix: split. Keep 00002 as tool + policy (Phase 0, Phase 1, Phase 2 task 1) with headless acceptance. Move the catch-up to an attended runbook or to a second PRD parked in `hold/`. Remove Success Metric 4 and the catch-up clauses of the Phase 2 Exit Criteria from 00002. Needs the author.
- **B2** [00006] B Executability, Feature "Preserve the instance and reconcile its login", Inputs: "a stable qui administrative login". The PRD names no Secret key for it, and no key for the session secret that decrypts the stored login. `cluster-secrets.yaml` holds only `SECRET_QB_USERNAME`, `SECRET_QB_PASSWORD` and `SECRET_QB_VPN_KEY` for this app. A new SOPS key is a maintainer hand-off (project capsule) and stalls `flux-system` until it exists (the defect 00007 exists to fix). The spike used a throwaway literal login through `POST /api/auth/setup`. -> fails as: unattended hang (needs a SOPS edit mid-loop) or wrong-TDD lock-in (the implementor invents a credential source). Fix: name the keys. Either (a) the maintainer adds `SECRET_QUI_USERNAME`, `SECRET_QUI_PASSWORD` and `SECRET_QUI_SESSION_SECRET` before the run and the PRD gets an `eligibility:` line like 00004's, or (b) the PRD states that the qui login reuses `SECRET_QB_USERNAME` / `SECRET_QB_PASSWORD` and where the session secret comes from. Needs the author.
- **B3** [00006] C Coherence, Feature "Hand off tracker retries" versus Phase 2 task "Retire the qbrr release and update the changelog". The Feature fixes a live order: "Stage qui with monitoring disabled. Verify its stored instance connects. Stop qbrr and verify its pod has stopped before enabling qui." No task deploys qui live in the staged state, and the one live task says only "after ordered Flux reconciliation" with "read-only checks" and no command. -> fails as: rework thrash (the reviewer holds the Feature's three-step order, the implementor has one task and no checkable command). Fix: replace that task with three task lines, each one pushed commit plus reconcile: (1) add the qui release with monitoring disabled - Acceptance: `kubectl -n media get helmrelease qui -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}'` prints `True` and the configure job reports the instance connected with monitoring off; (2) Premise re-check, then `git rm cluster-home/operations/media/qbittorrent/qbrr.yaml` - Acceptance: `kubectl -n media get helmrelease qbrr` returns NotFound and no qbrr pod is listed; (3) enable monitoring and add the CHANGELOG line - Acceptance: the configure job reports monitoring on, one qui replica Ready, HelmReleases `qbittorrent` and `tqm` Ready. State the kubeconfig flag as 00010 does.
- **B4** [00007] B Executability, "Phase 2: Integration", Exit Criteria: "After implementation review, deliver the reviewed revisions individually and record actual home completion before publishing the first office change ... An unavailable target stays explicitly pending. A single push of all transition commits cannot satisfy release acceptance." The loop's review runs after the build, so this criterion can only be met after the loop has already judged the PRD. The office target has no kubeconfig in the repo (`cluster-office/infrastructure/` holds `manifests`, `router`, `talos`), and its tracked source names branch `main`, which does not exist. -> fails as: rework thrash (the reviewer sees an unmet exit criterion that the implementor is told not to meet yet), then unattended hang on the office target. Fix: reshape. The PRD ends at "kind rehearsal of both layouts passes and the runbook `docs/dev/project-management/plans/flux-layout-split.md` exists". Live delivery to home becomes an attended step tracked in follow-ups item 19. Office becomes its own PRD, parked in `hold/` until its real source and reachability are known. Needs the author.
- **B5** [00010] B Executability, Phase 0 task 3 Acceptance: "`kubectl run tz-probe -n default --image=busybox:1.38 --dry-run=server -o yaml --limits=cpu=100m`". `kubectl run` has no `--limits` flag (checked with `kubectl run --help` on the installed client: the flag is absent). Phase 1 task 1 and Phase 2 task 1 reuse the same probe ("the `tz-probe` dry-run from Phase 0"). -> fails as: rework thrash (three acceptance criteria error out as written; the implementor must substitute a command the PRD does not give). Fix: replace `--limits=cpu=100m` with `--overrides='{"spec":{"containers":[{"name":"tz-probe","image":"busybox:1.38","resources":{"limits":{"cpu":"100m"}}}]}}'`.
- **B6** [00010] B Executability, Phase 1 task 1 Acceptance: "`rg -l "kyverno.io/v1|kyverno.io/v2" cluster-home/operations/kube-tools/kyverno/policies` lists only `create-backup-jobs.yaml`". The pattern also matches `apiVersion: policies.kyverno.io/v1`, which Phase 0 put into the other four files. The command lists five files and the criterion can never hold. -> fails as: rework thrash. Fix: change the pattern to `rg -l "^apiVersion: kyverno\.io/"`.

### Non-blocking

- **N1** [00002] C, "Phase 0: Foundation", Exit Criteria: "config committed and pushed ... If it still reads `0` ten minutes after the reconcile, set it with `kubectl -n storage patch settings.longhorn.io ...` and record that in the PRD". No task owns the push, the reconcile or the fallback patch. plan-tasks copies task Acceptance, not exit criteria. If the setting stays `0`, engines never follow and the first catch-up step waits 60 minutes and panics. Fix: add a third Phase 0 task: "Commit, push, `flux reconcile kustomization flux-system --with-source`; if the live setting still reads `0` after ten minutes, patch it" - Acceptance: `kubectl -n storage get settings.longhorn.io concurrent-automatic-engine-upgrade-per-node-limit -o jsonpath='{.value}'` prints `3`.
- **N2** [00002] B, Phase 0 task 1 Acceptance: "covering `rejects_skipped_minor` ..." and the `New symbols:` list. pytest collects only `test_*` functions by default, so a test named exactly as written is never run. Fix: write the names as `test_rejects_skipped_minor` and so on, in the task lines and the `New symbols:` line.
- **N3** [00002] B, Phase 2 task 1 Acceptance: "`bin/buvisctl update longhorn 1.11.0` run from `cluster-home`". `bin/` is at the repo root, and the script needs `PYTHONPATH` and `KUBECONFIG` from the mise env. Fix: "from `cluster-home`, `mise exec -- buvisctl update longhorn 1.11.0`".
- **N4** [00002] C, "Dependency Graph": it names `config policy` and `catch-up`, which are not Modules. Capability "Upgrade policy in config" has no Module block, and `pyproject.toml`, `renovate.json`, the longhorn `helmrelease.yaml` and `cluster-home/tests/longhorn-upgrade-policy.sh` appear in no Module `Location`. Fix: add `### Module: config policy` with those four paths as `Location`.
- **N5** [00002] B, Phase 0 task 2 Acceptance: "`npx --yes --package renovate -- renovate-config-validator renovate.json`" downloads the Renovate package at run time. No done PRD or CI file in this repo uses it. Fix: keep it only if the sandbox allows that download; else drop it and rely on the `jq` assertions of the policy test.
- **N6** [00002] A/F: 212 lines, over create-prd's ~200-line split rule. The B1 split fixes it.
- **N7** [00004] B, Phase 1 task 3: "Record the result in follow-up item 14 and the new item for the 522 failures" with Acceptance "`rg -n "DNS-01" ...follow-ups-2026-11-29.md` matches". Item 18 already exists and already contains "DNS-01", so the criterion passes today with no work. Fix: "tick items 14 and 18" - Acceptance: `rg -n "^- \[x\] 1[48]\." docs/dev/project-management/notes/follow-ups-2026-11-29.md` prints two lines.
- **N8** [00004] B, Phase 1 task 1 Acceptance: the ClusterIssuer `status.conditions[0].status` is very likely `True` already under HTTP-01. Fix: also assert `kubectl get clusterissuer letsencrypt-production -o jsonpath='{.spec.acme.solvers[0].dns01.cloudflare.apiTokenSecretRef.name}'` prints `cloudflare-api-token`.
- **N9** [00004] B, "## Tasks": no task states the kubeconfig flag that the project capsule requires for every `kubectl` and `flux` call. Fix: add 00010's sentence ("Every live check uses `kubectl --kubeconfig cluster-home/infrastructure/.kube/kubeconfig` ...") under `## Tasks`.
- **N10** [00006] B, Feature "Preserve the instance and reconcile its login": "the tested qui version pinned by digest" gives no digest. The spike ran `ghcr.io/autobrr/qui:v1.37.0` without one. Fix: write the full image reference with its `sha256` into the Feature.
- **N11** [00006, 00007, 00009] D, the `Source:` lines. The cited `SPEC.md` paths exist on `master`, but there they hold the pre-spike stub (the "Guessed contract" list). The converged text exists only on the local branches `spike/qbrr-to-qui` (`663a3ec9`), `spike/flux-layout-split` (`4a5c037b`) and `spike/worker-disks` (`126c1376`), which are not on `origin`. A design session that opens the path reads guesses. Fix: merge the three SPEC files into `master`, or write the source as `git show <sha>:<path>` in each PRD.
- **N12** [00006, 00007] B: both need a disposable cluster. 00007 names kind; `kind` is not installed (`which kind` and `mise which kind` find nothing), and tool installs go through warrant. 00006 names no tool (the spike used k3s in a privileged Docker container). Docker is installed; whether the agent sandbox reaches its daemon was not checked. Fix: name the tool in 00006, and add `eligibility: command -v kind && docker info` (or the k3s equivalent) to both.
- **N13** [00007] B, all seven task lines: the Acceptance clauses are prose ("the inventory check detects a duplicate ...") with no command. Only "Test Strategy" names `bash cluster-home/tests/flux-layout-split.sh`, without scenarios. Fix: give each task a scenario argument as 00009 does (`... flux-layout-split.sh inventory`, `regression`, `home`, `office`, `bootstrap`, `writers`, `delivery`).
- **N14** [00007] C Path rule, "Repository Structure": the tree lists directories (`cluster-home/flux/`, `cluster-home/operations/flux-system/`), and the fifteen moved files and `apps.yaml` / `children.yaml` appear only in a table and a `New symbols:` line. The PRD falls back to the full lane, and the plan-expansion gate counts directories the tree never names. Fix: list every target file in the tree.
- **N15** [00007] F: two clusters, the CLI, a workflow, a Makefile and a staged multi-revision migration behind seven coarse task lines. The plan-expansion gate stalls a PRD whose plan exceeds 15 tasks. This is a prediction; the gate was not run. See Reshapes.
- **N16** [00007] H, Feature "Preserve identity while ownership moves": "replace the bridge with the explicit app list". The project capsule's invariant says "a new dir needs no registration". No task updates the capsule or the README, and 00006 adds a new directory `cluster-home/operations/media/qui/`. Fix: state whether a new app directory needs an entry in `cluster-home/operations/kustomization.yaml`, and add a task that updates the capsule invariant.
- **N17** [00009] A: `**Goal**`, `**Tasks**` and `**Exit Criteria**` lack the template's colon, and `**New symbols**:` is bold where create-prd writes `New symbols:`. The grounding script accepted them. Fix: match the template wording.
- **N18** [00009] C: no task records the result in follow-ups item 5, where 00004 and 00010 update their items. Fix: add it to the CHANGELOG task.
- **N19** [00010] A, Phase 0 task 1: "text unchanged" as "a second YAML document". `spikes/kyverno-cel/final/inject-timezone.yaml` starts without a `---` line. Fix: say "preceded by a `---` separator line".
- **N20** [00002 x 00010] E: 00002's preflight check 5 needs `lastSuccessfulTime` within 36 hours on every `-snapshot` CronJob. 00010's cut-over recreates all 19, so they have no success until the next 03:00 run and `buvisctl update longhorn` refuses until then. Harmless in drain order (00002 first). Fix: add one sentence to 00010's Risks.
- **N21** [00007 x 00004, 00010] E Cross-invalidation: 00004 and 00010 push and then run `flux reconcile kustomization flux-system --with-source`. After 00007 is delivered, the root no longer applies app payloads. Fix: if 00007 lands first, set `catchup: force` on the PRDs that follow it; simpler, run 00004 and 00010 before 00007.
- **N22** [00002 x 00007] E: both edit `buvisctl/adapters/flux/flux.py`. The edits are additive and compatible. No action.

### Questions

- **Q1** [00007] Does the office cluster still exist and sync? Its tracked source and its Makefile name branch `main`; only `master` exists. If it is gone, drop office from the PRD instead of splitting it out.
- **Q2** [00009] Feature "Earlier space-based collection and serial pulls", Inputs: "the pinned Talos version". Which pin: the installer image in `cluster-home/infrastructure/talos/patch-all.yaml` (v1.13.4)? Name the file.
- **Q3** [00006] Feature "Hand off tracker retries": "A short gap in retries is acceptable during the handoff (guess)". Confirm and remove the marker.
- **Q4** [00002] Risks: "Longhorn may not apply a changed `defaultSettings` value on a values-only upgrade (guess)". N1 covers the fallback; confirm the marker can stay.

## Reshapes

- **00002 split** (B1): part 1 keeps 00002 (tool, tests, Renovate rule, Flux remediation). The catch-up to 1.13.0 becomes an attended runbook or a new PRD at the tail, parked in `hold/`. Reason: irreversible multi-hour live work with a human stop rule.
- **00007 split** (B4, N15): part 1 keeps 00007 (home layout, kind rehearsal, bootstrap and update writers, runbook). Live home delivery is attended. Office takes a new number and goes to `hold/` until Q1 is answered.
- **Order**: run 00004 and 00010 before 00007 is delivered (N21). The current numbers already give that order inside one drain, provided 00007's live delivery stays outside the loop.

## Gaps

- 00004 waits on a human. `SECRET_CLOUDFLARE_DNS_TOKEN` is not in `cluster-home/operations/flux-system/extras/cluster-secrets.yaml` today, so `autopilot select` skips the PRD on every drain. Certificates renew from 2026-12-29 and expire from 2027-01-28. The maintainer must add the key before the batch.
- Follow-ups items 23 and 24 (restore test, 19 repair findings such as "`buvisctl restore` can empty a volume" and "no etcd backup") have no PRD. 00002 and 00010 both lean on the Kopia backups that were never restore-tested. Recommend `/assess-evolution`.
- Follow-ups items 25 to 27 (descheduler policy, four failing CronJobs, authentik redis leftovers) have no PRD; the notes plan one hygiene PRD after the restore tests.
- No PRD removes 00009's cost: the worker rollout itself stays an operator task with no tracking item beyond follow-ups item 5 (N18).
- Outside the backlog: the repo root holds an untracked directory named `00003-cluster-hygiene-v1.md/` (empty `backlog`, `done`, `hold`, `wip` inside) and an empty `reviews/`. Both look like leftovers of a mis-rooted run. Not touched.

## End state after this batch

With all six done as written, Longhorn is on 1.13.0 behind a gated command, certificates issue through DNS-01, qui replaces qbrr, Kyverno runs CEL policies on chart 3.10 with Renovate free again, workers have an image-GC policy and a headroom gate, and Flux bootstrap is split from apps. What stays unfinished: the worker rollout (operator), the office half of the Flux split (unreachable target), the restore tests and their repairs, and the capsule, which still states "Kyverno is held at chart 3.9.2" and "a new dir needs no registration". As written today, the loop can run 00009 cleanly, 00004 once the token exists, and would thrash or hang on the other four.

## Frontmatter tuning

| PRD | suggestion | why |
|---|---|---|
| 00002 | none after the split | `design: run` and `default_model: opus` fit |
| 00004 | none | `eligibility:` already holds it for the token |
| 00006 | add `eligibility:` for the disposable-cluster tool and, under B2 option (a), for the new keys | avoids a mid-loop stop on a missing tool or key |
| 00007 | add `eligibility: command -v kind && docker info`; consider `rework_cap: 3` only if N15 is not fixed | kind is not installed |
| 00009 | none | |
| 00010 | none | `design: skip` fits: the policy text is given |

All frontmatter keys in the six PRDs are recognized, and every value is valid.

## Checks not run

- Live cluster state: nothing was read from the cluster. Unverified: Longhorn version and engine images, HelmRelease readiness, the 19 snapshot CronJobs and their last success, the `policies.kyverno.io` CRDs and `status.conditionStatus.ready`, certificate state, whether the office cluster exists.
- External claims: Longhorn 1.13.0 as current and its upgrade rules, Kyverno 3.10 behaviour, qui's API and settings names, Renovate's `separateMultipleMinor`, the `busybox:1.38` tag, cert-manager flag names.
- `ground_prd.py` ran on `backlog/` only; `wip/` is empty.
- The plan-expansion gate (`autopilot check-plan`) and the lane classifier were not run; N14 and N15 are predictions.
- Docker daemon reach from the agent sandbox and the presence of `go` (the kind fallback) were not checked.
- N5 rests on an `rg` for `npx` in done PRDs and CI that returned nothing; no known-hit control was run for that search.
- Lens D ran inline (six PRDs, under the skill's subagent threshold).
- Skill steps 8 (interactive resolution) and 9 (apply pass) were skipped by instruction.

## Decisions applied

Apply pass 2026-12-10: text fixes only, for the Blocking findings that need no author decision. The edits are uncommitted. No cluster command ran.

- B1 [00002]: resolved 2026-12-10, maintainer chose an attended runbook. See D14 below: the runbook is follow-ups item 28.
- B2 [00006]: deferred. Needs the author (source of the qui login and session secret).
- B3 [00006]: applied. The last Phase 2 task is now three tasks (add qui live with monitoring disabled, retire qbrr, enable monitoring and changelog), each with commit, push and reconcile. The kubeconfig sentence from 00010 is under `## Implementation Phases`. Grounding: `qbrr.yaml` holds HelmRelease `media/qbrr`; HelmReleases `qbittorrent` and `tqm` exist in the same directory. The clauses "the configure job reports ..." stay prose: the PRD does not name the job or the monitoring switch, and B2 still gates the live tasks.
- B4 [00007]: deferred. Needs the author (reshape).
- B5 [00010]: applied. Phase 0 task 3 uses `--overrides` in place of `--limits=cpu=100m`. The absence of `--limits` was not checked again in this pass (no `kubectl` run by instruction); the review recorded it from `kubectl run --help`.
- B6 [00010]: applied. Phase 1 task 1 uses `rg -l "^apiVersion: kyverno\.io/"`. Checked against the repo: the five legacy files carry `apiVersion: kyverno.io/v1` at column 0 and the spike `final/` files carry `apiVersion: policies.kyverno.io/v1`, which the new pattern does not match.

Checks after the edits: `check_links.py` returns the same two forward-reference rows in 00007 (lines 83 and 92) and none in 00006 or 00010. `ground_prd.py` on `backlog/` exits 0: 67 `ok`, 60 `declared-new`, no other status.

Non-blocking findings, questions and reshapes were not touched.

- N11 [00006, 00007, 00009]: resolved 2026-12-10. The spike branches were merged into `master` (`a8f24f47`, `a981c437`, `185dbedc`) and pushed; `git diff <cited sha> HEAD` over each spike directory is empty. The `Source:` lines now cite the `SPEC.md` path on `master` and no longer name the deleted branches.

### Decision walk 2026-12-10

The maintainer decided B1, B2 and B4; this pass applied the decisions. The edits are uncommitted. No cluster command ran and no secret was decrypted.

- D14 / B1 [00002]: resolved, split. 00002 keeps Phase 0, Phase 1 and Phase 2 task 1. The catch-up task, Success Metric 4 and the catch-up clauses of the Phase 2 Exit Criteria are removed; the Phase 2 goal is now "The command works." The catch-up is the attended runbook in follow-ups item 28 (12 numbered steps in Simplified Technical English, with the PRD's stop rule: stop, do not retry, do not roll back, keep the error text and the volume list). An "Out of scope" line under `Source:` points to item 28. This supersedes the B1 line above, which had 00002 write the runbook into item 6.
- D15 / B2 [00006]: resolved, option (a). Feature "Preserve the instance and reconcile its login" (Inputs) and Module "qui release" name `SECRET_QUI_USERNAME`, `SECRET_QUI_PASSWORD` and `SECRET_QUI_SESSION_SECRET`, which the maintainer adds before the run. A new frontmatter `eligibility:` line, modelled on 00004's, passes only when `grep -c` counts all three key names in `cluster-home/operations/flux-system/extras/cluster-secrets.yaml`. Control: `rg` found `SECRET_QB_USERNAME` at line 26 of that file, so SOPS keeps key names in plaintext there; none of the three QUI keys is in the file today, so the selector skips 00006 until the maintainer adds them. `SECRET_QUI_SESSION_SECRET` stays explicit: the qui v1.37.0 configuration reference says `sessionSecret` is "auto-generated" but not where it is kept, and a changed value "breaks decryption of stored instance passwords". The configure job and the monitoring switch stay unnamed in the acceptance text: neither the PRD nor the repo names them (the spike fixture sets `reannounceSettings.enabled` through the qui instance API, but nothing calls it the monitoring switch, and no Job name exists).
- D16 / B4 [00007]: resolved, reshape. 00007 now ends when the kind rehearsal of the home layout passes and `plans/flux-layout-split.md` exists. The Phase 2 goal and Exit Criteria and the three Success Metrics state that end; Phase 2 task 2 now writes the plan, and the Exit Criteria forbid pushing a transition revision to `master`, the branch home tracks. Live home delivery is the attended steps added to follow-ups item 19. New `eligibility: command -v kind`. kind 0.33.0 was installed through warrant later on 2026-12-10 (`mise use -g`), and `docker info` reaches Docker Desktop 29.9.2 from the agent sandbox (N12). The office target moved out of 00007 (Repository Structure rows, the seven office rows of the move table, office New symbols, the "Build and rehearse office" task, office acceptance clauses) into the new `docs/dev/project-management/prds/hold/00011-flux-layout-split-office-v1.md`, on the create-prd minimal template, with `eligibility: /usr/bin/false`. Its Problem names the unknowns: no office kubeconfig in the repo, and tracked branch `main`, which `git ls-remote --heads origin` does not list. Number 00011: the highest prefix in `prds/`, `intake/` and `discovery/` on every ref (`git log --all` over the project-management tree, plus `git ls-tree` on `origin/master` and `origin/renovate/all-non-major-dependencies`) was 00010; no `discovery/` directory exists.

Checks after the walk: `ground_prd.py` on `backlog/` and `hold/` exits 0: 81 `ok`, 69 `declared-new`, no `missing`, `unresolved` or `unverified` row. `check_links.py` reports seven new rows, all forward references to `plans/flux-layout-split.md` (00007 lines 29, 163 and 165; 00011 lines 45 and 62), the file that 00007 creates. Not verified: 00006's eligibility command was not run (it uses `grep`, which this session may not run); its pattern was checked with `rg` against the three `SECRET_QB_*` keys and counted 3. 00002 is still 210 lines (N6).
