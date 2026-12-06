---
prd: 00005-radio-watchdog-recovery-window-v1.md
cycle: 2
review: 2
date: 2026-12-06
head_sha: fa0300db5be09f239ab1a4e9c90114d16ba02935
reviewers: alice,blake,bob
agents:
  alice: available
  blake: available
  bob: available
  carl: disabled
  eve: disabled
dispatch_rows:
  bob: 8b2e59c9
---

# Radio watchdog completion review, cycle 2

Diff range: d1f284e172e0e23c870b1cf11d3be579c3f195a0..fa0300db5be09f239ab1a4e9c90114d16ba02935
autocodex_alice_anthropic_receipt: /Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/radio00005-c2-20261206-alice-output.txt.receipt.json
autocodex_blake_anthropic_receipt: /Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/radio00005-c2-20261206-blake-output.txt.receipt.json
autocodex_bob_anthropic_receipt: /Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/radio00005-c2-20261206-bob-output.txt.receipt.json
provider_review_guard: satisfied
codex_rung_guard: not fired

The model-provider guard supersedes the legacy launcher guard. Eve did not run. All three fresh isolated Copilot reviews served claude-opus-5.5 at xhigh. adapter.bob_gap validated each receipt against this cycle's implementation fingerprint, exact output and raw evidence, successful completion and full rubric. Kiro medium-effort outputs remain rejected. Blake received only PRD and gate results. Alice and Bob received full PRD code diff, context and prior findings. Carl is not applicable to this shell/Kubernetes change.

## Consolidated Findings

| Ref | Consensus | Severity | Issue | File | Task | Found By |
|-----|-----------|----------|-------|------|------|----------|
| R1 | [3/3] | ⚪ | The PRD asks for "One radio entry under Unreleased / Fixed", but the changelog now has two radio entries. The new entry describes a fix to behavior that was never released, so users cannot see it as a separate change. Fold its meaning into the existing radio entry, for example "...and never start a recovery probe that could run past the deadline". | CHANGELOG.md:19 | 4 | ALICE, BLAKE, BOB |
| R2 | [2/3] | ⚪ | The late-wake test lets the clock jump only to 118 s, so it does not pin the full 5-second reserve. If someone changes the check at cronjob.yaml:216 to `now + 3` or `now + 4`, the test still passes. A probe could then start at 116 or 117 s and run past 120 s. Fix: add a wake at 116 s, where no second probe may start. Add a wake at 115 s, where the second probe must start and end by 120 s. These two cases pin the reserve at exactly 5 s. (Prior findings R1 and R2 are resolved. The task-5 red run shows 6 subtest failures against the old manifest, and the suite is now green with 9 tests.) | cluster-home/tests/snapcast-watchdog.sh:304 | 5 | ALICE, BOB |
| R3 | [2/3] | ⚪ | The Phase 2 exit criterion is still open: no one has verified the live CronJob after GitOps delivery or inspected the next scheduled Job. The coordinator says the parent does this after review convergence. | N/A | 2 | BLAKE, BOB |
| R4 | [1/3] | ⚪ | The new check at line 216 makes the check before the sleep at line 212 unreachable. When `now >= deadline` after 11 or fewer probes, `delay` is negative, so the script does not sleep. Line 216 then breaks on the same pass. This is the cycle-1 finding R4, which was discarded. The new budget check makes the redundancy certain. Deleting line 212 does not change behavior. | cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:212 | 4 | ALICE |
| R5 | [1/3] | ⚪ | The summary copies the `mopidy=` and `snapserver=` values unchanged from the JSON responses (`.result`, `.streams[0].status`). A value that is not a string, or that contains a space, breaks the space-separated key=value format. It also places response-derived text in pod status, but the PRD allows state and outcomes only. Mopidy and snapserver currently return enumerated strings, so the risk is low. | cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:97 | 1 | BLAKE |
| R6 | [1/3] | ⚪ | The literal `5` in the deadline check repeats `probe_mopidy`'s `--max-time 5`, but nothing links the two. If someone changes the curl timeout, the reserved time will be wrong with no warning. | cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:216 | 4 | BOB |

### Auto-dismissed (ledger)

- [BLAKE] ⚪ A `playing` result that arrives after the 120-second deadline is still classified `failed`. The high alert then reads "Restart did not recover (mopidy=playing, ...)", which contradicts the PRD rule "accept the first playing". In production this needs a process stall, or a probe that starts at second 115 and responds near the 5-second timeout, so the risk is low. A failed outcome while Mopidy reports playing should get its own alert wording. | File: cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:222 — strict 120-second deadline; preserve late-response evidence
- [BLAKE] ⚪ The test stubs `jq` and ignores the `-r` flag, but the PRD asks for stubs of curl, kubectl and sleep only (the date stub is needed for the simulated clock). If someone removes `-r` from the manifest, real jq returns `"playing"` in quotes and every recovery fails, but this test does not catch it. | File: cluster-home/tests/snapcast-watchdog.sh:152 — verified disposition in cycle-1 review

## Dispositions

- R1: Verified: two entries describe one unreleased radio change. Sweep into one user-visible entry, including retained outcome evidence.
- R2: Verified: the 118-second wake catches the original defect but does not pin the exact five-second reserve or equality at 120 seconds. Sweep 115/116 boundary cases while preserving the original late-wake regression.
- R3: Discarded: parent owns GitOps publication from a separate release checkout and subsequent CI, rendered CronJob and next natural Job checks. Delivery report retains this required external dependency. Review must not mutate the cluster.
- R4: Discarded: single-voice. Existing pre-sleep guard is bounded and retains explicit deadline handling. No behavior defect.
- R5: Discarded: single-voice. Services currently return enumerated playback states; unexpected response normalization is outside the pinned rework.
- R6: Discarded: single-voice. Both budgets are currently five seconds; no runtime mismatch. Exact boundary tests will pin the required reserve.

Mechanical checks found no tautological Python tests (shell test embeds Python). Automated fail-first replay was not invoked for this shell harness; committed task-5 red evidence is retained. No prior failed verification queue exists. All source rubric verdicts follow verbatim.

## Alice

[ALICE] ⚪ The late-wake test lets the clock jump only to 118 s, so it does not pin the full 5-second reserve. If someone changes the check at cronjob.yaml:216 to `now + 3` or `now + 4`, the test still passes. A probe could then start at 116 or 117 s and run past 120 s. Fix: add a wake at 116 s, where no second probe may start. Add a wake at 115 s, where the second probe must start and end by 120 s. These two cases pin the reserve at exactly 5 s. (Prior findings R1 and R2 are resolved. The task-5 red run shows 6 subtest failures against the old manifest, and the suite is now green with 9 tests.) | File: cluster-home/tests/snapcast-watchdog.sh:304 | Task: 5
[ALICE] ⚪ The PRD asks for "One radio entry under Unreleased / Fixed", but the changelog now has two radio entries. The new entry describes a fix to behavior that was never released, so users cannot see it as a separate change. Fold its meaning into the existing radio entry, for example "...and never start a recovery probe that could run past the deadline". | File: CHANGELOG.md:19 | Task: 4
[ALICE] ⚪ The new check at line 216 makes the check before the sleep at line 212 unreachable. When `now >= deadline` after 11 or fewer probes, `delay` is negative, so the script does not sleep. Line 216 then breaks on the same pass. This is the cycle-1 finding R4, which was discarded. The new budget check makes the redundancy certain. Deleting line 212 does not change behavior. | File: cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:212 | Task: 4

R1: pass
R2: pass
R3: pass
R4: pass
R6: pass
R7: pass
R8: pass
R9: pass
R10: pass
R11: pass
R12: pass
R13: pass

## Blake

[BLAKE] ⚪ A `playing` result that arrives after the 120-second deadline is still classified `failed`. The high alert then reads "Restart did not recover (mopidy=playing, ...)", which contradicts the PRD rule "accept the first playing". In production this needs a process stall, or a probe that starts at second 115 and responds near the 5-second timeout, so the risk is low. A failed outcome while Mopidy reports playing should get its own alert wording. | File: cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:222 | Task: 1
[BLAKE] ⚪ The summary copies the `mopidy=` and `snapserver=` values unchanged from the JSON responses (`.result`, `.streams[0].status`). A value that is not a string, or that contains a space, breaks the space-separated key=value format. It also places response-derived text in pod status, but the PRD allows state and outcomes only. Mopidy and snapserver currently return enumerated strings, so the risk is low. | File: cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:97 | Task: 1
[BLAKE] ⚪ The test stubs `jq` and ignores the `-r` flag, but the PRD asks for stubs of curl, kubectl and sleep only (the date stub is needed for the simulated clock). If someone removes `-r` from the manifest, real jq returns `"playing"` in quotes and every recovery fails, but this test does not catch it. | File: cluster-home/tests/snapcast-watchdog.sh:152 | Task: 0
[BLAKE] ⚪ The Unreleased Fixed section has two radio watchdog entries, but the PRD asks for one. Line 19 describes an internal timing guard, not a user-visible effect. Line 20 says the message is kept "if recovery misses the deadline", but the code writes the summary on both outcomes. | File: CHANGELOG.md:19 | Task: 2
[BLAKE] ⚪ The Phase 2 exit criterion is still open: no one has verified the live CronJob after GitOps delivery or inspected the next scheduled Job. The coordinator says the parent does this after review convergence. | File: N/A | Task: 2

B1: pass
B2: pass
B3: pass
B4: pass
B5: pass
B6: pass
B7: pass
B8: pass
B9: pass
B10: pass
B11: pass
B12: pass
B13: pass
B14: pass
B15: pass
B16: pass
B17: pass
B18: pass
B19: pass

## Bob

**Prior findings check**
- **R1 (late wake could push polling past 120 s): resolved.** `cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:216` now stops the loop before a probe that cannot finish its 5-second timeout by the deadline. Normal runs still end at 115 s.
- **R2 (no late-wake test): resolved.** The new test is at `cluster-home/tests/snapcast-watchdog.sh:307`. The red-run evidence shows it failed six times against the old manifest. Polling ended at 123 s there.
- **R3–R6, R8, R9:** These were set aside or deferred in cycle 1, and the rework kept that behavior. I did not raise them again.
- **R7:** The coordinator ran YAML lint and `git diff --check` locally. The live check stays with the parent after delivery.
- **Regressions:** I found none in the rework.

[BOB] ⚪ The late-wake test only wakes the loop at 118 s. If the reserved time were changed to 3 or 4 seconds (`now + 3`), all 9 tests would still pass, yet a probe could start at 116 s and run to 121 s. Changing `-le` to `-lt` in the outcome check would also pass. Add a wake at 115 s (the probe runs, gets `playing` at 120 s, outcome recovered, probes=2) and a wake at 116 s (no probe). | File: cluster-home/tests/snapcast-watchdog.sh:308 | Task: 5
[BOB] ⚪ The literal `5` in the deadline check repeats `probe_mopidy`'s `--max-time 5`, but nothing links the two. If someone changes the curl timeout, the reserved time will be wrong with no warning. | File: cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:216 | Task: 4
[BOB] ⚪ The changelog now has two radio entries for one unreleased change. The new entry describes an internal detail, but the changelog rule asks for the effect users see. | File: CHANGELOG.md:19 | Task: 4
[BOB] ⚪ Cannot statically verify: Phase 2 live CronJob contains the termination-log write and the next scheduled Job (after GitOps delivery) | File: N/A | Task: 3

FIX:
- The late-wake test does not pin the exact 5-second reservation or the `-le` outcome boundary — cluster-home/tests/snapcast-watchdog.sh:308 — Run the test with `late_wake` set to 115 and expect: exit 0, low alert, `recovered playing playing 2`, end−start=120. Run it with `late_wake` set to 116 and expect: one probe, failed, end−start ≤ 120.
- The literal `5` is tied to the curl timeout with no link — cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:216 — Add the comment `# Start another probe only if probe_mopidy's 5 s timeout fits in the window.`
- The changelog has a duplicate radio entry — CHANGELOG.md:19 — Merge it into line 20, for example: "...allow Mopidy up to two minutes, including probe time, to recover...". Delete line 19.
VERIFY:
- (none)
KNOWN:
- The live CronJob and next natural Job cannot be checked here — Cycle 1 (R7) made the parent responsible for this check after release convergence. This review may not access the cluster.

R1: pass
R2: pass
R3: pass
R4: pass
R6: pass
R7: pass
R8: pass
R9: pass
R10: pass
R11: pass
R12: pass
R13: pass

```
D1: pass
D2: pass
D3: pass
D4: pass
D5: pass
```

Verdict: 6 findings
Tests: 9 passed, 0 failed, 0 skipped (suite run this cycle)

YAML lint exit 0 with two pre-existing document-start warnings. Ruff check buvisctl/ exit 0. git diff --check exit 0. Other repository shell checks qbittorrent-port and vpn-private-keys exit 0.
