---
prd: 00001-vpn-pod-gateway-v1.md
cycle: 2
date: 2026-12-02
head_sha: 92a1bdf67556b8e33b951ce1212a4a3be04176b6
reviewers: alice,blake,bob
---

# Review 2: PRD 00001 One VPN gateway for the media apps

Diff range: 7a82e38dd554aef7570acf9c416e2a41a636a29f..HEAD (cycle 1 head, incremental). Four commits: 92a1bdf6 (the rework) plus three Renovate/Flux bumps (924e19ae, 1f6f3a13, ddb0c75f); the only file those touch inside the diff is `cluster-home/infrastructure/terraform/main.tf` (proxmox provider `~> 0.125.0`). The reviewed diff was path-scoped to exclude `docs/dev/project-management`; worktree edits to the PRD, capsule and follow-ups were given to Alice only as evidence (`review-worktree-evidence-20261202r2.diff`).
codex_rung_guard: not fired

## Run notes (read first)

- Mode: standalone staging (no `--state`), so `state.json`, dispatch rows, telemetry and the autopilot state stayed untouched. Task rows came from a scratch copy (`review-tasks-20261202r2.json`). `state.json` still lists tasks 4-8 as `pending` and `cycle: null` (stale, as in cycle 1; not corrected).
- Reviewer routing:
  - Alice: Claude subagent `autopilot:alice` (legacy engine; `consensus_engine: legacy`). Incremental: prior findings plus dispositions fed in.
  - Blake: Claude subagent `autopilot:blake`, blind. Prompt held the PRD, rubric and test-gate line only. No diff, no file list, no history, no cycle-1 dispositions, no pack.
  - Bob: Claude fallback (`autopilot:worker-opus`, model `opus`) running Bob's exact assembled, inlined doubt prompt. `codex-run.sh` exited 3 ("refusing nested dispatch (already inside a CLI agent)") again. The guard was not bypassed. No independent OpenAI voice this cycle, and no `codex_thread_id` to stamp or resume.
  - Carl: not run (same nested-dispatch refusal in cycle 1, not latched; this cycle's roster was set to alice,blake,bob by instruction). Eve: not active (`doubt_reviewer: codex`, no codex-implemented task; guard not fired).
- Secrets: no secret hunks in the reviewed diff. Reviewers were told not to open secret files, kubeconfig contents or credential logs, and to make no cluster or network calls.
- Pack: ok. `review-stage` errors: none. The pack's "Findings precedent" block holds unrelated findings from other repos (noise, no effect on verdicts).
- Consolidation was model-side after `consolidate_findings.py`. The script ran but merged three row pairs only after suffix stripping (`:150`~`:148`, `:1`~`:7`, `:7`~`:17`) and folded Bob's "test passes when the path is renamed" point into the generic test row, losing it. The table below is merged by hand from the three raw outputs. The script's 10-row table and the raw outputs stay in `docs/dev/tmp/*-output-20261202r2.txt`.
- Consolidator checks against the repo and by command:
  - `bash cluster-home/tests/qbittorrent-port.sh` exits 0 at HEAD. The same yq assertion on the cycle-1 manifest (blob `7a82e38d`) exits 1 (`false`), so the test fails against the old code (fail-first holds).
  - The same yq with a wrong container key (`.containers.renamed.env`) prints `true` and exits 0, so Bob's vacuity claim holds (F3).
  - `rg -i byparr CHANGELOG.md` finds nothing (F4 holds).
  - `git status` shows `follow-ups-2026-11-29.md`, the PRD and the capsule modified and uncommitted. Follow-up items 11 (keys out of pod specs) and 12 (legacy LAN port) exist only in that uncommitted file.
  - PRD worktree lines 162-164 record the post-fix in-place restart ("kept the forwarded port and `wg0` binding", 2026-12-02), which weakens Bob's "no evidence" VERIFY (F5). The Phase 2 paragraph (lines 186-195) still names Flux revision `ddb0c75f`, not a post-fix revision.
- Cycle 1 dispositions as verified this cycle:
  - F1: env override gone (diff). The Service port stays (see F1 below).
  - F2: `annotations: null` and `preserveValues: false` gone from sabnzbd, prowlarr and qbittorrent (diff). The Helm render equivalence was not re-run (no helm or network in this session); it rests on the rework's claim.
  - F3 and F10: comments present (`helmrelease.yaml:54`, `:94`).
  - F4, F8, F9, F11: dispositions stand, no new evidence against them.
  - F5: evidence recorded in the uncommitted PRD only.
  - F6: capsule edited, unstaged.
  - F7: partly fixed (vpn-gateway and radarr-cz entries added; no Byparr entry).
- Repo gate (`.github/workflows/pr-check.yml`: `yamllint -c .github/yamllint.config.yaml .`, `ruff check buvisctl/`): the staged gate run was skipped ("working tree dirty outside the store: docs/dev/.gitkeep"; the dirty tree is kept on purpose). Run by hand at HEAD instead: yamllint with the repo config on the three changed HelmReleases exit 0; `ruff check buvisctl/` all checks passed. The only test in the repo is the new script, so the `Tests:` line counts it as 1 passed. It is not a full-suite claim.
- Mechanical test checks: the staged tautology/replay blocks held no `[MECH]` lines. The fail-first replay was done by hand (above).
- Cluster-side acceptance (Flux revision, egress IPs, `listen_port`) was not checked. This worker session may not touch the cluster.

## Consolidated findings

| Ref | Consensus | Severity | Issue | File | Task | Found By |
|-----|-----------|----------|-------|------|------|----------|
| F1 | [3/3] | ⚪ | Cycle 1 F1 is half fixed. The startup env override is gone, but the LoadBalancer `bittorrent` Service port still uses `${SECRET_VPN_BT_FORWARD_PORT}` (the old NordVPN port) for `port` and `targetPort`. Gluetun allows inbound 8080 only and qBittorrent now binds the dynamic ProtonVPN port, so nothing answers on it. The manifest does not say why it stays. The tracking item (follow-up 12) sits in an uncommitted file. Add a one-line comment in the manifest, or commit the follow-up note. | cluster-home/operations/media/qbittorrent/helmrelease.yaml:150 | 8 | ALICE, BLAKE, BOB |
| F2 | [3/3] | ⚪ | The new regression test runs nowhere. `pr-check.yml` runs only yamllint and ruff, nothing else references the script, the mode is 644, and `yq` is not declared. It guards the manifest only when someone runs it by hand. Add `bash cluster-home/tests/qbittorrent-port.sh` to `pr-check.yml` (check that the runner has mikefarah `yq`) or say in the PRD that it is a manual check. | .github/workflows/pr-check.yml:17 (test: cluster-home/tests/qbittorrent-port.sh:1) | 8 | ALICE, BLAKE, BOB |
| F3 | [1/3] | 🟡 | The test passes for the wrong reason when the path is wrong. `.spec.values.controllers.qbittorrent.containers.app.env` resolves to null after a rename or move of the `app` container key, and `null \| has(...) \| not` is `true`. Verified by the consolidator with a wrong key. Assert the path exists first, for example `.env \| (. != null) and (has("QBT_TORRENTING_PORT") \| not)`. | cluster-home/tests/qbittorrent-port.sh:7 | 8 | BOB |
| F4 | [2/3] | ⚪ | Cycle 1 F7 is half fixed. CHANGELOG has the vpn-gateway and radarr-cz canary entries, but none for the Byparr 2Gi memory fix (9d92983a), which F7 listed and the rework claimed as updated. Verified: `byparr` appears nowhere in CHANGELOG. Add a Fixed entry, or record why a Byparr change gets none (F4 of cycle 1 called it a separate change). | CHANGELOG.md:17 | general | ALICE, BOB |
| F5 | [1/3] | ⚪ | The post-fix live evidence is in the uncommitted PRD only, and it does not name the Flux revision of the restart check. Bob raised this as 🟡 ("no evidence"); the consolidator downgraded it because PRD lines 162-164 record the in-place restart. The Phase 2 paragraph still names `ddb0c75f` (pre-rework manifests). Commit the PRD and record that the restart ran at or after `92a1bdf6`. | docs/dev/project-management/prds/wip/00001-vpn-pod-gateway-v1.md:162 | 8 | BOB |
| F6 | [1/3] | ⚪ | `settings.automaticPortSetup: false` is not in the spec and looks like a leftover from the old qBittorrent setup. Not touched by the rework (outside the incremental diff). | cluster-home/operations/media/qbittorrent/helmrelease.yaml:127 | 4 | BLAKE |
| F7 | [1/3] | ⚪ | The up command also sends `random_port:false` and `upnp:false`, and the down command sends `listen_port:0` with interface `lo`. The spec names only `listen_port` and `current_network_interface` plus a reset. Small and harmless; not touched by the rework. | cluster-home/operations/media/qbittorrent/helmrelease.yaml:95 | 4 | BLAKE |
| F8 | [1/3] | ⚪ | The qBittorrent app container waits on gluetun's health server (`127.0.0.1:9999`) before it starts. The PRD's Risks section accepts this, the Behavior text does not list it. Not touched by the rework (the rework only added a comment above it). | cluster-home/operations/media/qbittorrent/helmrelease.yaml:55 | 4 | BLAKE |
| F9 | [1/3] | ⚪ | WireGuard private keys stay plain `env` values in the pod specs. The PRD requires this and follow-up 11 tracks the change (cycle 1 F8). Reported as a known exposure, not a deviation. Follow-up 11 is in the uncommitted notes file. | cluster-home/operations/vpn/vpn-gateway/helmrelease.yaml:71 | 2 | BLAKE |
| F10 | [1/3] | ⚪ | The Phase 0 exit criterion "every app pod unchanged" did not hold literally (the Prowlarr pod was replaced). The PRD records the deviation, so this is no defect. Phase 1 and 2 cluster acceptance was not verified here (read-only, no cluster calls). | docs/dev/project-management/prds/wip/00001-vpn-pod-gateway-v1.md:159 | general | BLAKE |

## Cycle 1 findings: status

| Cycle 1 | Status this cycle |
|---------|-------------------|
| F1 | Partly resolved: env override removed; Service port remains (now F1). |
| F2 | Resolved in the diff; render equivalence not re-run here. |
| F3, F10 | Resolved (comments). |
| F4 | Not re-raised; stands as a separate Byparr change. |
| F5 | Evidence exists in the uncommitted PRD; not committed (now F5). |
| F6 | Capsule edited, unstaged; not re-reviewed. |
| F7 | Partly resolved (now F4). |
| F8 | Tracked as follow-up 11, uncommitted (now F9). |
| F9 | Not re-raised; PRD records live API checks. |
| F11 | Not re-raised; stands as a required chart dependency. |

## Alice

Consensus lens (Claude, `autopilot:alice`, incremental). Findings F1, F2, F4. Verified the rework against cycle 1: env override dropped, comments present, Helm leftovers removed, changelog partly updated. Verdicts: R1-R4, R6-R13 pass (no R5 line, as in cycle 1).

## Blake

Blind lens (Claude, `autopilot:blake`, PRD and rubric only). Findings F1, F2, F6, F7, F8, F9, F10. Confirmed against the PRD in git: gateway values, eight `setGateway` files, retired policy, watchdog and spike, follow-up item 1 ticked, `remove-cpu-limits.yaml` comment. Verdicts: B1-B19 pass.

## Bob

Doubt and de-slop lens (Claude fallback, `autopilot:worker-opus`; codex refused nested dispatch). Findings F1, F2, F3, F4, F5. Bucket counts: FIX 4, VERIFY 1, KNOWN 0. His VERIFY item (`flux get hr` at `92a1bdf6`, restart only the app container, then read `listen_port` and `current_network_interface`) names an exact command but is not runnable in this session and was not queued (no cycle state). R1-R4, R6-R13 pass.

D1: pass
D2: pass
D3: pass
D4: pass
D5: pass

## Auto-dismissed (ledger)

None (no ledger file for this PRD).

Verdict: 10 findings
Tests: 1 passed, 0 failed, 0 skipped (cluster-home/tests/qbittorrent-port.sh run by hand at HEAD 92a1bdf6; staged gate skipped on the dirty tree; fail-first replay exits 1 on 7a82e38d; yamllint and ruff clean)
