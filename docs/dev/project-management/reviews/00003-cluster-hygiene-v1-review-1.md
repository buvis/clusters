---
prd: docs/dev/project-management/prds/wip/00003-cluster-hygiene-v1.md
review: 1
date: 2026-12-05
head_sha: cd33cd214decaa55b9fc5a05b56cfab25597436c
codex_thread_id: 01a24817-d7c6-7e11-a8fd-e6f1888f0574
reviewers: alice,blake,bob,carl
agents:
  alice: available
  blake: available
  bob: available
  carl: available
  eve: disabled
dispatch_rows:
  bob: cb1fa596
  carl: ff038a06
---

# Review 1: PRD 00003 Cluster hygiene

Diff range: `65e21d6fa4eda453182234d672c8ae1bc6e01e68..cd33cd214decaa55b9fc5a05b56cfab25597436c`

codex_rung_guard: not fired

## Scope and setup

- Full review, cycle 1. The range also holds peer commits that are not PRD 00003 (gtd/mkdocs-zettelkasten HelmRelease, plans/backup-restore-test.md, autopilot ledgers, project capsule). Every reviewer was told to scope to the PRD 00003 files. Carl reviewed them anyway (R2, R5, R6).
- Reviewers:
  - Alice: `autopilot:alice` subagent, legacy consensus engine.
  - Blake: `autopilot:blake`, blind, PRD and rubric only.
  - Bob: codex, with an inlined prompt and the doubt lens.
  - Carl: `gemini-run.sh`, backend copilot, model gemini-3.8-flash.
- Eve did not run. `doubt_reviewer` is codex and no task was implemented by codex.
- Pack: ok. Staging errors: none. Consolidation: `consolidate_findings.py`, run by script with no ledger (cycle 1).
- Test gate: the staged gate was skipped because the working tree is dirty outside the store. The dirty file is `cluster-home/operations/windmill/windmill/helmrelease.yaml`, an uncommitted change from before this session that is not part of PRD 00003. Both repo test scripts were run by hand at HEAD and each exited 0.
- Verification-check queue: `00003-cluster-hygiene-v1-checks-1.json` holds 2 Flux readiness checks from Bob's VERIFY bucket (R12).

## Consolidated Findings

| Ref | Consensus | Severity | Issue | File | Task | Found By |
|-----|-----------|----------|-------|------|------|----------|
| R1 | [3/4] | 🟡 | The test script has four checks beyond the one the PRD contract asks for (lines 14-21), and most are redundant or hedged. Line 15 (`keys \| length == 1` plus `has("http")`) already covers line 13 (`has("bittorrent") \| not`). Line 19 uses `== null or == true` and `== null or == "TCP"` hedges, so it cannot fail on an omitted or unset value. Line 21 repeats the task's premise (`FIREWALL_INPUT_PORTS == "8080"`) and is unrelated to the Service port. Line 17 (`[.spec.values.service[].ports[]] \| length == 1`) will fail if anyone adds a second, legitimate Service block. Simpler shape: keep the contract check on line 13 and the line 15 port-shape check, and drop lines 17, 19 and 21. | cluster-home/tests/qbittorrent-port.sh:14 | 2 | ALICE, BLAKE, BOB |
| R2 | [1/4] | 🟠 | Dirty working tree file causes automated test gate to be skipped | cluster-home/operations/windmill/windmill/helmrelease.yaml:113 | general | CARL |
| R3 | [1/4] | 🟡 | Item 8 says no deletion premise failed, but item 15 identifies an ignored YAML file for `test-private`. The prescribed `rg` search skips that file. Inspect only its document kinds, names, and namespaces. If it defines the deleted Koolna, correct item 8 to record the exception. Keep Secret values out of the output. | docs/dev/project-management/notes/follow-ups-2026-11-29.md:76 | 4 | BOB |
| R4 | [1/4] | 🟡 | Item 15 records a GitHub PAT in an ownerless Secret and an ignored plaintext file. Revocation and removal are tracked there. PRD 00003 authorized deletion of the workspace, pod, Service, and PVCs. | docs/dev/project-management/notes/follow-ups-2026-11-29.md:76 | 4 | BOB |
| R5 | [1/4] | 🟡 | Out-of-scope modifications to mkdocs-zettelkasten helmrelease | cluster-home/operations/gtd/mkdocs-zettelkasten/helmrelease.yaml:53 | general | CARL |
| R6 | [1/4] | 🟡 | Missing CHANGELOG entries for user-visible fix(gtd) commits | CHANGELOG.md:30 | general | CARL |
| R7 | [1/4] | ⚪ | The test check at line 13 and the PRD acceptance command are not wired to CI or pre-commit. This is not a regression, because the old test had the same status. | cluster-home/tests/qbittorrent-port.sh:13 | 2 | ALICE |
| R8 | [1/4] | ⚪ | The follow-up note adds items 15, 16 and 17 (leftover Secret `koolna/test-private-git`, unused `SECRET_VPN_BT_FORWARD_PORT`, two snapcast-watchdog Failed pods). The spec did not request them. They record real findings in a durable place and change no behavior. | docs/dev/project-management/notes/follow-ups-2026-11-29.md:76 | 5 | BLAKE |
| R9 | [1/4] | ⚪ | Item 8 is ticked `[x]` as a whole. The note body says "27 Evicted" but the Done line says 26 were deleted, and the note does not reconcile the two. The 26 matches the spec. | docs/dev/project-management/notes/follow-ups-2026-11-29.md:34 | 5 | BLAKE |
| R10 | [1/4] | ⚪ | The "premise re-check before deletion" step and the "no premise failed" claim cannot be verified, because the deletions are done and leave no trace except the note. The live end state matches the spec. | docs/dev/project-management/notes/follow-ups-2026-11-29.md:44 | 3 | BLAKE |
| R11 | [1/4] | ⚪ | The HelmRelease `gtd/bim` is not Ready ("stalled resources ... Failed"). The Success Criteria name only Flux Kustomizations and media HelmReleases. The note already tracks this as item 13, so it is not caused by this PRD. | N/A | general | BLAKE |
| R12 | [1/4] | ⚪ | The recorded live Service result covers its port name. The review also requires Flux readiness after the push. Check the post-push record for `Ready=True` on every Flux Kustomization and media HelmRelease. The corresponding checks are `kubectl get kustomizations.kustomize.toolkit.fluxcd.io -A` and `kubectl -n media get helmreleases.helm.toolkit.fluxcd.io`, using the cluster-home kubeconfig. | N/A | general | BOB |
| R13 | [1/4] | ⚪ | Hardcoded manifest path prevents overriding manifest in test runner | cluster-home/tests/qbittorrent-port.sh:4 | 2 | CARL |

## Alice

Consensus lens. Findings R1 (🟡) and R7 (⚪). She checked these items:

- The MinIO acceptance regex.
- The qBittorrent Service: the `http` port, the `lbipam` annotation and `FIREWALL_INPUT_PORTS` stay; the bittorrent block is gone. The new check fails against the old manifest.
- The live Service ports (`http` only).
- No June Evicted pod remains.
- No `test-private` object remains. The Koolna operator and webui are present.
- The CHANGELOG `### Removed` line.
- The ticks for follow-up items 8, 12 and 6.

R1-R4, R6-R13: pass.

## Blake

Blind lens, given the PRD and the rubric only. Findings R1 (merged), R8, R9, R10 and R11, all ⚪. He confirmed every Success Criterion live:

- The MinIO regex.
- The qBittorrent Service holds only `http`.
- No June Evicted pod remains.
- No `test-private` object remains.
- Every Kustomization is True at cd33cd21.
- Every media HelmRelease is True.

B1-B19: pass.

## Bob

Doubt lens, on codex. FIX: R1 (merged; port count across Services and the duplicate `has("http")`). VERIFY: R3 and R12. KNOWN: R4. R2: fail (scope growth in the test). The other R verdicts pass.

D1: pass
D2: pass
D3: pass
D4: pass
D5: pass

## Carl

Gemini 3.8 Flash on the copilot backend. Findings R2, R5, R6 and R13. R2, R5 and R6 are about peer commits or the dirty working tree outside PRD 00003. R1: fail (scope). The other R verdicts pass.

Verdict: 13 findings
Tests: 2 passed, 0 failed, 0 skipped (cluster-home/tests/qbittorrent-port.sh and vpn-private-keys.sh run by hand at HEAD cd33cd21; staged gate skipped on the dirty tree)
