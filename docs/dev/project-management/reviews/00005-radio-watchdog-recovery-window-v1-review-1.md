---
prd: 00005-radio-watchdog-recovery-window-v1.md
cycle: 1
review: 1
date: 2026-12-06
agents:
  alice: available
  blake: available
  bob: available
  carl: disabled
  eve: disabled
dispatch_rows:
  bob: d4638946
head_sha: 6d7b0f889ae8543a87193de7ac9ab34fe3351bde
reviewers: alice,blake,bob
---

# Radio watchdog completion review, cycle 1

Diff range: d1f284e172e0e23c870b1cf11d3be579c3f195a0..6d7b0f889ae8543a87193de7ac9ab34fe3351bde
autocodex_alice_anthropic_receipt: /Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/radio00005-c1-copilot-20261206-alice-output.txt.receipt.json
autocodex_blake_anthropic_receipt: /Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/radio00005-c1-copilot-20261206-blake-output.txt.receipt.json
autocodex_bob_anthropic_receipt: /Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/radio00005-c1-copilot-20261206-bob-output.txt.receipt.json
provider_review_guard: satisfied
codex_rung_guard: not fired

The model-provider guard supersedes the legacy launcher guard. Eve did not run. All three isolated Copilot reviews served claude-opus-5.5 at xhigh. All receipts, hashes, raw successful output, complete rubrics, and tool policy were validated through adapter.bob_gap. Existing Kiro medium-effort outputs remain rejected. Blake received only the PRD and test gate; no implementation context or sibling findings. Carl is not applicable to this shell/Kubernetes change.

## Consolidated Findings

| Ref | Consensus | Severity | Issue | File | Found By |
|-----|-----------|----------|-------|------|----------|
| R1 | [2/3] | 🟡 | A late sleep wake can start a five-second recovery RPC at 118 seconds and finish polling at 123 seconds, violating the strict 120-second window. Reserve the full RPC budget before starting each probe. | cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:215 | ALICE, BOB |
| R2 | [2/3] | 🟡 | The offline sleep stub always wakes exactly on time. Add a late-wake regression that asserts no RPC starts without enough remaining budget and polling ends by 120 seconds. | cluster-home/tests/snapcast-watchdog.sh:54 | ALICE, BOB |
| R3 | [3/3] | 🟡 | A playing result received after the deadline is marked failed; reviewers propose accepting any playing result from a started probe. | cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:221 | ALICE, BLAKE, BOB |
| R4 | [1/3] | 🟡 | The deadline check before sleep is redundant because the post-sleep check also stops an expired window. | cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:212 | BOB |
| R5 | [2/3] | ⚪ | The existing after-restart log line repeats the state fields printed by the new summary. | cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:218 | ALICE, BOB |
| R6 | [2/3] | ⚪ | Notification regex alternatives and the RPC id type assertion are weak; reviewers suggest exact message fragments and removing the type assertion. | cluster-home/tests/snapcast-watchdog.sh:201 | ALICE, BOB |
| R7 | [2/3] | ⚪ | Reviewers cannot statically verify YAML lint, diff checks, and post-delivery CronJob and natural Job checks. | N/A | BLAKE, BOB |
| R8 | [1/3] | ⚪ | Pre-existing rollout restart requests have no request timeout and could consume the Job budget before retained evidence is written. | cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:184 | BLAKE |
| R9 | [1/3] | ⚪ | The shell test embeds Python and stubs jq rather than testing real jq parsing. | cluster-home/tests/snapcast-watchdog.sh:148 | BLAKE |

## Dispositions and evidence

The consolidator ran successfully but merged distinct same-file claims into its first row. The coordinator split those claims and corrected finder counts using the raw outputs above. No finding was dropped.

- R1 and R2: fix. A fresh offline replay in this session again measured starts 0,10,...,100,118 and a 123-second poll. The normal suite passes 8 tests, so it does not catch this defect. Preserve a five-second RPC timeout, 12-probe maximum, immediate first probe and request-time-aware spacing. Do not start a request unless its full budget fits. Preserve final observations and all restart/wait outcomes.
- R3: discard the proposed removal of the final deadline check. The explicit requirement limits polling to 120 seconds including request time. A response at 121 seconds cannot prove timely recovery. Keep the existing late-response failure-evidence test. The late-wake fix prevents the realistic request overrun without accepting deliberately out-of-window results.
- R4: discard, single-voice simplification. It is not a separate behavior defect. The bounded loop repair may replace checks where needed.
- R5: discard. The PRD requires one compact summary and log line, both present; it does not prohibit the pre-existing diagnostic echo. Removing existing diagnostic output is not required for this fix.
- R6: discard. The tests bind to recovery/failure meaning rather than fixed wording, and reject contradictory messages. RPC ids permit JSON-RPC legal types. Removing these checks or pinning exact prose is not required by the PRD.
- R7: local checks resolved: YAML lint exit 0 with two existing document-start warnings (cluster-home/test-area/koolna.yaml and docs/dev/tmp/vpn-gateway-values.yaml), Ruff exit 0, git diff --check exit 0. Delivery remains PENDING in the existing delivery report. The parent owns release-checkout GitOps publication, CI, rendered CronJob and next natural Job checks after convergence. This is a delivery precondition, not an implementation repair. Bob's chained/piped VERIFY command is not queued because its shape is forbidden; no live checks run here.
- R8: outside this PRD. This behavior predates the change, and the PRD preserves rollout behavior. Retained here as a follow-up limitation; proposed separate scope is to bound restart RPCs and preserve evidence on Job deadline. No unrelated repair is queued.
- R9: discard. Python is already a repository dependency. The PRD specifies a runnable shell entry point and offline stubs, not a pure-shell implementation or a ban on jq stubs. The actual manifest script runs through /bin/sh.

## Evidence storage

Exact prompts, raw reviewer JSONL, stderr, output text and receipts are preserved in `docs/dev/project-management/autopilot/reports/radio00005-c1-copilot-20261206-immutable-evidence.zip`, with a SHA-256 manifest. Extracted originals remain local and unchanged for receipt validation. They are intentionally not staged: formatting hooks append newlines to reviewer output and would invalidate receipt hashes. The archive preserves exact bytes without bypassing hooks. Restore exact bytes from it if needed. No full host session transcript is included.

The stock record-store stages the entire management tree, including the unrelated backup-restore plan. The explicit operator exclusion takes precedence; this handoff uses a scoped store commit. State, card and brief are disposable by the installed retention policy; a durable handoff-state snapshot records the queued phase and tasks.

## Required next gate

The source normally converges on Medium/Low-only findings and uses a Tail sweep without another completion review. The operator explicitly requires verified findings to pass rework and fresh review gates. This request takes precedence: queue ordinary decision-gate rework, keep cycle 1 until that work completes, then phase-done --outcome rework and a fresh cycle 2. This is not a Tail sweep or convergence. No cap increase, implementation change, or next PRD selection occurs in this session.

Rework must keep cluster access read-only, preserve historical failed pods, and test failure paths offline. The unrelated backup-restore plan and full host transcripts must remain unstaged. Do not push this checkout; the parent publishes selected application commits from a separate release checkout.

## Alice

[ALICE] 🟡 Late sleep wake breaks the 120 s cap, and the watchdog can discard a real `playing`. The post-sleep guard only stops after the deadline has passed. If `sleep` wakes late (for example at 118 s), probe 12 still starts and can run to about 123 s. The coordinator's late-wake replay shows exactly this: the probe started at 118 s and the poll lasted 123 s. This breaks the PRD risk rule "Limit polling to 120 seconds including probe time". If that late probe returns `playing` after 120 s, the `now -le deadline` check at line 221 sets outcome=failed. The watchdog then sends a high alert while Mopidy plays, which breaks "Accept the first `playing`, including on the last attempt". Fix: put one check before each probe and break when `$(date +%s)` is later than `recovery_deadline - 5` (5 s is the RPC timeout). This one check replaces both deadline checks (lines 212 and 215). Then accept `playing` from any probe the loop started. | File: cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:215 | Task: 2
[ALICE] 🟡 No test makes the post-sleep deadline guard fire. The `sleep` stub always wakes exactly on time, so after any sleep the clock is at most start+110 s. The guard at cronjob.yaml:215 therefore never fires in any of the 8 tests. Deleting it leaves the suite green. In `test_expired_window_never_starts_another_probe`, the pre-sleep check at line 212 stops the loop, not this guard. Add a late-wake case: let the stub overshoot one sleep. Assert that no probe starts after the cutoff and that the last probe ends by 120 s. | File: cluster-home/tests/snapcast-watchdog.sh:54 | Task: 1
[ALICE] ⚪ Two notify-body checks accept many possible wordings, for example `recover(?:ed|y.*success)|resum(?:ed|ing)|restored` and `fail|unhealthy|not.*recover|...`. The manifest sends fixed text ("Recovered." and "Restart did not recover ... Manual intervention needed."). Assert those exact phrases (line 275 and line 332), so a wording change to a wrong message cannot pass. | File: cluster-home/tests/snapcast-watchdog.sh:275 | Task: 1
[ALICE] ⚪ The log line "after restart: mopidy=$m_after snapserver=$ss_after" now repeats fields that the summary line at line 224 also prints. Remove it to keep one compact log line, as the PRD asks. | File: cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:218 | Task: 2

R1: fail
R2: pass
R3: pass
R4: pass
R6: pass
R7: pass
R8: pass
R9: fail
R10: pass
R11: pass
R12: pass
R13: pass

## Blake

[BLAKE] ⚪ The spec says to accept the first `playing` result. If a probe starts inside the window but returns `playing` after the deadline, the script still marks the run failed. It exits 1 and sends a high alert that reads "Restart did not recover (mopidy=playing...)", which contradicts itself. The test locks this in. With the 5 s curl timeout and the last probe starting at +110 s, this needs a clock jump or a stall. | File: cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:221 | Task: 1
[BLAKE] ⚪ The `rollout restart` requests have no `--request-timeout`. The fixed waits add up to about 493 s, so two hung restart requests could push the Job past its 600 s deadline before the summary is written. That would lose all failure evidence. This was already true before the change, but the PRD lists Job budget as a risk. | File: cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:184 | Task: 1
[BLAKE] ⚪ The spec asks for a shell test that stubs curl, kubectl and sleep using local shell tools. The test is a bash wrapper around an embedded Python 3.9+ program (`removeprefix`, dict `|`). It also replaces real `jq` with a Python stub that handles only two queries, so the real jq parsing used in the manifest is never run. No other test in cluster-home/tests needs Python. | File: cluster-home/tests/snapcast-watchdog.sh:148 | Task: 0
[BLAKE] ⚪ There is no evidence for parts of the Phase 2 exit criteria: yamllint, `git diff --check`, and the post-delivery check of the live CronJob and next Job. The supplied test gate covers only the watchdog shell test, and policy forbids live cluster access. | File: N/A | Task: 2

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

[BOB] 🟡 A late sleep wake-up can push polling past the 120-second limit, which breaks "Limit polling to 120 seconds including probe time". The loop only checks that a probe starts before the deadline, so a probe can start at second 118 or 119 and finish at about 123. The coordinator's offline reproduction showed exactly this: the last probe started at 118 and polling ended at 123. No test covers a sleep that wakes late. | File: cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:215 | Task: 2
[BOB] 🟡 A `playing` result that arrives after the deadline is counted as a failure. The watchdog then sends a high alert that reads "did not recover (mopidy=playing ...)". This goes against the PRD rules "Accept the first `playing`, including on the last attempt" and "Only Mopidy decides recovery", and against the success metric that delayed recovery exits 0. The test `test_playing_observed_after_deadline_retains_failure_evidence` locks in this behavior. With the 5-second curl timeout, this guard only fires after a late wake-up or a clock jump, and in both cases it produces a false alarm. | File: cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:221 | Task: 2
[BOB] 🟡 The deadline check before the sleep is redundant. When `now >= deadline`, `delay` is always negative because the loop only gets there with 11 or fewer probes. So the check after the sleep (line 215) breaks on the same pass. Remove line 212. | File: cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:212 | Task: 2
[BOB] ⚪ The old `after restart: mopidy=... snapserver=...` log line is still there. The new summary line, which carries the same states, follows right after it. That gives two log lines where the PRD asks for one. | File: cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:218 | Task: 2
[BOB] ⚪ Some test assertions on unchanged behavior are weak. The RPC id check accepts any type in `(str, int, float, NoneType)`. The checks on notification text use loose regex alternations that accept almost any wording. These add coupling to the test but pin little. | File: cluster-home/tests/snapcast-watchdog.sh:201 | Task: 1
[BOB] ⚪ Cannot statically verify: Phase 2 exit criteria (repository YAML lint, `git diff --check`, and the live CronJob containing the termination-log write after GitOps delivery) | File: N/A | Task: 3

FIX:
- The last probe can start at 118 or 119 seconds and run past 120 seconds — cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:215 — Replace the check after the sleep with `[ $(( $(date +%s) + 5 )) -gt "$recovery_deadline" ] && break`, so a probe starts only if its 5-second RPC timeout ends inside the window. In the test file, add an `oversleep` option to the sleep stub. Add a test that asserts the last probe starts no later than start+115 and that polling ends by 120.
- A `playing` result after the deadline becomes `failed` plus a high alert — cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:221 — Remove `&& [ "$now" -le "$recovery_deadline" ]`, so any `playing` from a probe that started inside the window counts as recovered. Change cluster-home/tests/snapcast-watchdog.sh:300 to expect exit 0, a low alert and `outcome=recovered`.
- Redundant deadline check before the sleep — cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:212 — Delete the line. The check after the sleep already ends the loop.
- Duplicate log line next to the summary — cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:218 — Delete the `after restart:` echo. The summary line already carries both states.
- Weak assertions on unchanged behavior — cluster-home/tests/snapcast-watchdog.sh:201 — Remove the RPC id type check. Replace the regex alternations at line 275 with checks on the exact message fragments.

VERIFY:
- Phase 2 delivery and lint gates — Run `yamllint cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml` and `git diff --check`. Then run `kubectl --kubeconfig cluster-home/infrastructure/.kube/kubeconfig -n radio get cronjob snapcast-watchdog -o jsonpath='{.spec.jobTemplate.spec.template.spec.containers[0].command[2]}' | grep -c termination-log`. Expect at least 1.

KNOWN:
- (none)

R1: pass
R2: pass
R3: pass
R4: pass
R6: pass
R7: pass
R8: pass
R9: fail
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

Verdict: 9 findings
Tests: 8 passed, 0 failed, 0 skipped (suite run this cycle)
