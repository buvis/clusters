HOST TOOL POLICY (takes precedence over shell examples below): Use only your read, glob and grep tools. Never use a shell, including git, rg, test commands, or commands embedded in other tools. No writes, live cluster access, restarts or notifications. All named review scratch inputs are inlined below; never open docs/dev/tmp or autocodex-sessions, other repositories, or personal paths mentioned in precedent. Use repository read tools only for source files when needed. Do not follow links to other review artifacts. Applicable test gate evidence is supplied.

Read [inlined REVIEW CONTEXT] for review context, and [inlined FULL DIFF] for the full diff.

Read [inlined CONTEXT PACK] and treat its full content as prepended context: similar code, reuse precedent, findings precedent, and task prose for this diff's changed symbols.

Use this review checklist:
# Review Dimensions

Detailed checklist for reviewing completed work.

## Plan Compliance

- [ ] Implementation matches task description
- [ ] All acceptance criteria met
- [ ] No scope creep (extra features not requested)
- [ ] No missing pieces from original task

## PRD Coverage

- [ ] All "must have" requirements addressed
- [ ] Success metrics achievable with implementation
- [ ] No PRD sections left unimplemented
- [ ] Dependencies correctly handled

## Simplification

Hunt actively for simplification — do not just tick boxes. The diff under
review is fresh; this is the cheapest moment to cut complexity before it sets.
For every added or changed file, ask "what would make this simpler to read
without changing what it does?" and flag concrete opportunities.

- [ ] **Reduce complexity** — no needless indirection, dead branches, or
      abstractions built for a single caller; nesting <= 4 levels; functions
      under 50 lines
- [ ] **Eliminate redundancy** — no logic duplicated within the diff or against
      existing code; no helper that reimplements a stdlib or existing utility
- [ ] **Improve naming** — names state intent; no opaque abbreviations;
      action-named functions start with a verb
- [ ] **Follow project standards** — conventions from CLAUDE.md / AGENTS.md and
      the surrounding code; no style drift
- [ ] **No dead code** — no commented-out blocks, unused imports, variables, or
      speculatively-added parameters
- [ ] **Appropriate error handling** — explicit, never silently swallowed

**How to flag a simplification:** give the file:line, the current shape, and
the simpler replacement. Flag concrete behavior-preserving simplifications at
🟡 Medium so the decision gate routes them into the rework loop. Do not inflate
them to 🟠 High; that floods the rework loop and can trip the scope alarm.

**Balance — do not over-simplify:** never propose a change that trades clarity
for brevity, drops error handling, collapses a deliberate boundary, or removes
a documented invariant. Simpler means easier to read and maintain, not shorter
at any cost. If a "simplification" would change behavior, it is out of scope —
do not flag it.

## Testing

- [ ] Unit tests for new logic
- [ ] Edge cases covered
- [ ] Error paths tested
- [ ] Integration tests if crossing boundaries
- [ ] Tests actually run and pass
- [ ] No tautological test — every new or changed test fails against the
      pre-change code (the context's fail-first replay block), and no assert
      is constant, self-comparing, or an either-or hedge (the shapes block)

## Security

- [ ] No hardcoded secrets
- [ ] Input validation at boundaries
- [ ] No SQL/command injection risks
- [ ] Auth/authz correctly applied
- [ ] Sensitive data not logged

## Documentation

- [ ] Public APIs documented
- [ ] Complex logic has comments
- [ ] README updated if needed
- [ ] Breaking changes noted

In addition, work through the numbered rubric:
# Review-Work-Completion Rubric

This rubric defines binary pass/fail criteria for consensus review of completed work. Each rule is numbered and stable for tracking coverage. Reviewers must answer "R{n}: pass|fail" for every rule in their prompt.

## Rules

### Tests

R1: Tests cover every new behavior introduced by the diff.
R2: Tests bind to intent, not just observable behavior; no new or changed test is tautological (passes against the pre-change code, or cannot fail as written).
R3: No skipped or xfail tests mask failures.

### Integration

R4: Changed components integrate with existing callers.

### Security

R6: No hardcoded secrets in the codebase.
R7: All user input is validated and sanitized.
R8: No injection-unsafe queries or commands.

### Domain

R9: Implementation matches PRD feature behavior exactly.
R10: Error handling is explicit and not swallowed.
R11: No debug statements, TODOs, or placeholder markers remain.

### Code Quality

R12: Function sizes respect the 50-line limit.
R13: File sizes respect the 800-line limit.

Review the completed work against PRD requirements. Explore the codebase as needed.

OUTPUT FORMAT IS MANDATORY. Follow exactly:
## Agent Output Format (Single Source of Truth)

Each agent outputs issues in this exact format:

```
[{AGENT_NAME}] {emoji} {description} | File: {path or "N/A"} | Task: {id or "general"}
```

**Severity emojis:** 🔴 Critical, 🟠 High, 🟡 Medium, ⚪ Low

**Rules:**
- One issue per line
- Use "N/A" for file if issue is architectural/cross-cutting
- Use "general" for task if issue spans multiple tasks or is a PRD gap
- If zero issues found: `[{AGENT_NAME}] ✅ No issues found`

**Examples:**
```
[ALICE] 🔴 SQL injection in query builder | File: src/db/query.ts | Task: 3
[BOB] 🟠 Missing error handling strategy | File: N/A | Task: general
[CARL] 🟡 PRD section 2.3 not implemented | File: N/A | Task: 5
```

Your agent name is BOB.

PER-RULE VERDICTS ARE MANDATORY. For every rule in the numbered rubric, emit one line:
R{n}: pass   or   R{n}: fail
(one rule per line, no other text on the line, no rationale).

## Sandbox Constraints

You run in a read-only sandbox. Read files with read-only shell commands (`cat`, `sed -n`, `rg`, `ls`); that is how you open [inlined REVIEW CONTEXT], [inlined FULL DIFF], [inlined CONTEXT PACK] and any source file. You CANNOT execute code, tests, linters, or package managers, and you cannot write.

Perform STATIC analysis only:
- Read code for logical correctness, patterns, naming, structure
- Check for missing imports, dead code, type mismatches
- Review against PRD requirements by reading, not executing
- Trace data flow and control flow by reading source

If a criterion requires runtime verification (e.g. "tests pass", "linter clean"), output:
[BOB] ⚪ Cannot statically verify: {criterion description} | File: N/A | Task: {id}

Do NOT run tests, linters, builds, or package managers. Do NOT report failures from blocked execution. Never report an inability to read a file you were told to read: read it with `cat`.

## Two lenses, applied to every changed file

Treat - findings:/Users/bob/git/src/github.com/buvis/agent-skills/docs/dev/project-management/reviews/00117-four-scripts-ignore-help-v1-review-1.md
  | R2 | [1/3] | 🟡 | `import sys` sits inside `main()`, while every other import is at module top (skills/survey/scripts/run.py:1). This is style drift, and a function-local import has no reason here since `sys` is cheap and always needed. Move `import sys` to the top-level import block with `os` and `re`. This does not change behavior. | skills/survey/scripts/run.py:468 | 1 | ALICE |

- findings:/Users/bob/git/src/github.com/buvis/claude-autopilot/docs/dev/project-management/reviews/00282-loop-guards-v1-review-2.md
  | R4 | [2/3] | 🟡 | The `records.py` / `records_park.py` split has a fragile circular import. `records.py` re-exports from `records_park` at the bottom of the module (:579). `records_park` does `from . import records` (:27) and expects `records` to be fully initialised. Importing `cli.records_park` first fails: "ImportError: cannot import name '_finish_park' from partially initialized module 'cli.records_park'". Today only `records` imports it, so all callers work. Any direct `from cli import records_park` breaks, though, and the module docstring invites exactly that. Either import `records_park` lazily inside `do_park`'s callers, or have `records_park` hold no back-import, with `do_stall` injected. If neither, state the "import via records only" constraint in the `records_park` docstring and pin it with a test. | skills/run-autopilot/cli/records_park.py:27 | 9 | ALICE, BOB |

- findings:/Users/bob/git/src/github.com/buvis/agent-plugins/docs/dev/project-management/reviews/00004-artifact-state-contract-review-05.md
  - F3 confirmed by reading `specflow-config.schema.json:7` (`required: ["schemaVersion"]`).

- findings:/Users/bob/git/src/github.com/buvis/agent-plugins/docs/dev/project-management/reviews/00005-behavior-rules-review-01.md
  # Review: 00005-behavior-rules

- findings:/Users/bob/git/src/github.com/buvis/agent-plugins/docs/dev/project-management/reviews/00013-autopilot-session-helpers-v2-review-2.md
  - Bob: ✅ Available (codex `gpt-6-astra`, reasoning high, static-only sandbox, exit 0; cycle-1 thread resumed and re-emitted)

- findings:/Users/bob/git/src/github.com/buvis/agent-plugins/docs/dev/project-management/reviews/00014-autopilot-host-execution-v1-review-2.md
  }, path

- findings:/Users/bob/git/src/github.com/buvis/agent-skills/docs/dev/project-management/reviews/00031-sweep-parallel-with-deadline-v1-review-1.md
  | R8 | [1/4] | 🟡 | `--deadline` is not a hard wall-clock ceiling for the process. After a deadline hit, `scan()` returns at once (`shutdown(wait=False, cancel_futures=True)`). Worker threads already running are still joined by the interpreter's exit hook. Process exit can then trail the deadline by up to the per-call 30s timeout. The `scan()` return is bounded, which is what the spec asks for. | skills/sweep-fix/scripts/sweep.py:385 | 4 | BLAKE |

- findings:/Users/bob/git/src/github.com/buvis/agent-skills/docs/dev/project-management/reviews/00051-qwen-eval-harness-core-v1-audit.md
  ### [autonomous] 2026-09-14T08:11:30Z

**Decision**: All 14 Bob (codex, static-only) High findings were [1/4]; each was handed to an autopilot:victor adversarial verifier in parallel before classification.

**Choice**: 12 confirmed (9 by executed reproduction), F04 half-refuted by execution and downgraded to low (only the JobAssignmentError launch label holds), F16 downgraded to medium (design-scope gap in verify, not a task deviation); none fully refuted

**Rationale**: A static reviewer at 1/4 consensus can be wrong; the cost of a wrong rework task is a whole opus pipeline pass. Evidence per finding is in the review file section Adversarial verification.


- findings:/Users/bob/git/src/github.com/buvis/agent-skills/docs/dev/project-management/reviews/00051-qwen-eval-harness-core-v1-review-2.md
  ### Adversarial verification as findings precedent already recorded for this diff's changed symbols. Weigh it when applying both lenses and the rubric verdicts rather than re-litigating known prior findings.

### 1. Doubt lens (correctness)
Surface residual findings a confident reviewer would wave past:
- spec gaps: PRD says X, code does Y (wrong field names, enum values,
  thresholds, artifact kind);
- missing or incomplete features the PRD requires;
- edge cases, error paths, and failure modes left unhandled;
- tests that cannot fail: they assert the implementation rather than the intent,
  or still pass against the pre-change code (the caller's mechanical test checks
  list every one it found; each is behavior left unpinned).

### 2. De-slop lens (quality)
Flag slop introduced by the changes (do not propose broad refactors):
- over-abstraction / single-caller indirection with no current testability or
  architectural need;
- dead code, code kept in comments, unreachable branches;
- defensive guards for states that cannot occur;
- restating docstrings, "robust" error messages with no context, premature
  configuration, framework-verification tests;
- speculative generality (parameters, hooks, or layers nothing uses yet).
Bias: aggressive on newly-created files (slop concentrates there), conservative
on lightly-touched files (do not destabilize existing behavior).

## Categorize every residual finding

Place EACH finding in exactly one bucket:
- **FIX** — genuinely fixable now: bounded scope, in-scope, actionable.
- **VERIFY** — needs a specific named check to resolve (state the exact check,
  not "look into X").
- **KNOWN** — a real limitation that is out of scope; include a one-line written
  justification.

Output the buckets as three sections, one finding per line:

```
FIX:
- <finding> — <file:line> — <the concrete fix>
VERIFY:
- <finding> — <the exact check to run>
KNOWN:
- <finding> — <why it is out of scope>
```

If a bucket is empty, write the header and `- (none)`.

## Rubric verdicts (REQUIRED — emit verbatim, one per line)

Apply the doubt-review rubric. A rule you cannot evaluate is `fail`; never omit
a line.
- D1: every residual finding is in exactly one of FIX/VERIFY/KNOWN.
- D2: all FIX items are genuinely fixable now (bounded, in-scope, actionable).
- D3: all VERIFY items name the exact check needed (not vague).
- D4: all KNOWN items carry a written out-of-scope justification.
- D5: input finding count equals FIX + VERIFY + KNOWN counts.

Emit exactly:

```
D1: pass|fail
D2: pass|fail
D3: pass|fail
D4: pass|fail
D5: pass|fail
```

Do not modify any files. This is a review only — produce findings and the
rubric verdict lines. No commits.

Cite files repo-relative as path:line (for example skills/work/SKILL.md:166), never absolute and never with a "(lines a-b)" suffix.


## REVIEW CONTEXT (inlined)
# Review Context

## Completed Tasks

| ID | Task | Status | Commit | Description | Shared with |
|----|------|--------|--------|-------------|-------------|
| 1 | Add offline radio watchdog regression tests | completed |  | Add offline radio watchdog regression tests  Location: /Users/bob/git/src/github.com/buvis/clusters/cluster-home/tests/snapcast-watchdog.sh  Reuse: existing inline shell and cluster-home shell-test conventions.  Contract (verbatim): ## Functional Decomposition  ### Capability: Confirm recovery  #### Feature: Poll Mopidy after one ordered restart  - **Description**: Allow playback time to resume before raising a manual-intervention alert. - **Inputs**: The existing two-probe unhealthy decision and Mopidy playback RPC. - **Outputs**: The existing warning followed by either one recovery notification or one high-priority notification. - **Behavior**: Attempt snapserver restart and rollout wait first, then Mopidy restart and rollout wait, once each. Continue to Mopidy even if a snapserver command fails. Start the first recovery probe immediately after the rollout attempts. Start up to 12 probes at ten-second intervals within a 120-second window. Count request time toward the interval. Keep the existing five-second RPC timeout and stop when the window expires. Accept the first `playing`, including on the last attempt. Sample snapserver once after polling for diagnostic context. Only Mopidy decides recovery.  ### Capability: Explain failed recovery  #### Feature: Preserve the last observation  - **Description**: Make failure evidence readable after kubelet logs and ntfy messages expire. - **Inputs**: Result of each deployment's restart request and rollout wait, number of recovery probes, final Mopidy and snapserver states. - **Outputs**: One compact, human-readable termination message and log line on either recovery outcome. Keep the outcome, mopidy, snapserver, probes, snapserver_rollout and mopidy_rollout fields as space-separated key=value pairs. Add snapserver_restart and mopidy_restart for the restart request exit codes. The two rollout fields hold the wait exit codes. - **Behavior**: Record each command outcome separately. A successful wait cannot erase a failed restart request. Write the summary before attempting the final notification. An ntfy delivery failure still exits 1 with evidence intact. Include state and outcomes only. Kubernetes exposes the text written to `/dev/termination-log` in the terminated container status. [Kubernetes termination messages](https://kubernetes.io/docs/tasks/debug/debug-application/determine-reason-pod-failure/)  ## Test Strategy  ### Critical Scenarios  - A healthy initial check, or a healthy second check, exits 0 without restarts or alerts. - Immediate recovery stops polling after one attempt. Recovery on the last attempt also exits 0. Both issue one warning and one low alert, including when snapserver's API is unreachable. - Persistent `stopped` and persistent `unreachable` each exhaust the polling window, exit 1, attempt exactly one high alert and retain the correct final observations. Use a simulated clock and five-second probe latency to verify attempt spacing, the 120-second cap and no sleep after the final attempt. - Exercise failed restart requests and failed rollout waits separately. Assert both deployments are attempted in order exactly once. A failed high-alert delivery leaves the original termination summary intact.  ## Risks  - Slow RPC calls consume the Job budget. Limit polling to 120 seconds including probe time. Keep the existing 120-second rollout waits. Keep snapserver's retries outside the poll. - Kubernetes retains the message only while the pod record exists. Write a short summary of outcomes with no credentials, headers or raw response bodies.  Details: Touch only the listed file. No live mutations or notifications.  Acceptance criteria: Recheck the premise that the manifest reads Mopidy once after the existing 30-second recovery wait and omits the termination summary. If either has changed, report the difference and skip the obsolete edit. Add the offline test. Acceptance: run `bash cluster-home/tests/snapcast-watchdog.sh` against the original manifest and observe a delayed-recovery assertion fail.  Verify: bash cluster-home/tests/snapcast-watchdog.sh (expected red against original manifest) |  |
| 2 | Implement bounded radio recovery polling and retained evidence | completed |  | Implement bounded radio recovery polling and retained evidence  Location: /Users/bob/git/src/github.com/buvis/clusters/cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml  Reuse: existing inline shell and cluster-home shell-test conventions.  Contract (verbatim): ## Functional Decomposition  ### Capability: Confirm recovery  #### Feature: Poll Mopidy after one ordered restart  - **Description**: Allow playback time to resume before raising a manual-intervention alert. - **Inputs**: The existing two-probe unhealthy decision and Mopidy playback RPC. - **Outputs**: The existing warning followed by either one recovery notification or one high-priority notification. - **Behavior**: Attempt snapserver restart and rollout wait first, then Mopidy restart and rollout wait, once each. Continue to Mopidy even if a snapserver command fails. Start the first recovery probe immediately after the rollout attempts. Start up to 12 probes at ten-second intervals within a 120-second window. Count request time toward the interval. Keep the existing five-second RPC timeout and stop when the window expires. Accept the first `playing`, including on the last attempt. Sample snapserver once after polling for diagnostic context. Only Mopidy decides recovery.  ### Capability: Explain failed recovery  #### Feature: Preserve the last observation  - **Description**: Make failure evidence readable after kubelet logs and ntfy messages expire. - **Inputs**: Result of each deployment's restart request and rollout wait, number of recovery probes, final Mopidy and snapserver states. - **Outputs**: One compact, human-readable termination message and log line on either recovery outcome. Keep the outcome, mopidy, snapserver, probes, snapserver_rollout and mopidy_rollout fields as space-separated key=value pairs. Add snapserver_restart and mopidy_restart for the restart request exit codes. The two rollout fields hold the wait exit codes. - **Behavior**: Record each command outcome separately. A successful wait cannot erase a failed restart request. Write the summary before attempting the final notification. An ntfy delivery failure still exits 1 with evidence intact. Include state and outcomes only. Kubernetes exposes the text written to `/dev/termination-log` in the terminated container status. [Kubernetes termination messages](https://kubernetes.io/docs/tasks/debug/debug-application/determine-reason-pod-failure/)  ## Test Strategy  ### Critical Scenarios  - A healthy initial check, or a healthy second check, exits 0 without restarts or alerts. - Immediate recovery stops polling after one attempt. Recovery on the last attempt also exits 0. Both issue one warning and one low alert, including when snapserver's API is unreachable. - Persistent `stopped` and persistent `unreachable` each exhaust the polling window, exit 1, attempt exactly one high alert and retain the correct final observations. Use a simulated clock and five-second probe latency to verify attempt spacing, the 120-second cap and no sleep after the final attempt. - Exercise failed restart requests and failed rollout waits separately. Assert both deployments are attempted in order exactly once. A failed high-alert delivery leaves the original termination summary intact.  ## Risks  - Slow RPC calls consume the Job budget. Limit polling to 120 seconds including probe time. Keep the existing 120-second rollout waits. Keep snapserver's retries outside the poll. - Kubernetes retains the message only while the pod record exists. Write a short summary of outcomes with no credentials, headers or raw response bodies.  Details: Implement the deadline-aware recovery polling algorithm. Preserve schedule, resources and all unrelated behavior. Read-only tests: /Users/bob/git/src/github.com/buvis/clusters/cluster-home/tests/snapcast-watchdog.sh  Acceptance criteria: Implement polling and capture the four rollout command outcomes in the existing inline script (depends on Phase 0). Acceptance: the shell test verifies the cases below, including command order, exact attempt limit and persisted evidence.  Verify: bash cluster-home/tests/snapcast-watchdog.sh Add the PRD release note in CHANGELOG.md in this same fix commit, per global blocking changelog rule. Phase 2 validates the note after behavior verification. Acceptance: the entry names the radio watchdog and its retained failure message. |  |
| 3 | Verify radio recovery release note and delivery | completed |  | Document and verify radio recovery delivery  Location: /Users/bob/git/src/github.com/buvis/clusters/CHANGELOG.md  Reuse: existing inline shell and cluster-home shell-test conventions.  Contract (verbatim): ## Functional Decomposition  ### Capability: Confirm recovery  #### Feature: Poll Mopidy after one ordered restart  - **Description**: Allow playback time to resume before raising a manual-intervention alert. - **Inputs**: The existing two-probe unhealthy decision and Mopidy playback RPC. - **Outputs**: The existing warning followed by either one recovery notification or one high-priority notification. - **Behavior**: Attempt snapserver restart and rollout wait first, then Mopidy restart and rollout wait, once each. Continue to Mopidy even if a snapserver command fails. Start the first recovery probe immediately after the rollout attempts. Start up to 12 probes at ten-second intervals within a 120-second window. Count request time toward the interval. Keep the existing five-second RPC timeout and stop when the window expires. Accept the first `playing`, including on the last attempt. Sample snapserver once after polling for diagnostic context. Only Mopidy decides recovery.  ### Capability: Explain failed recovery  #### Feature: Preserve the last observation  - **Description**: Make failure evidence readable after kubelet logs and ntfy messages expire. - **Inputs**: Result of each deployment's restart request and rollout wait, number of recovery probes, final Mopidy and snapserver states. - **Outputs**: One compact, human-readable termination message and log line on either recovery outcome. Keep the outcome, mopidy, snapserver, probes, snapserver_rollout and mopidy_rollout fields as space-separated key=value pairs. Add snapserver_restart and mopidy_restart for the restart request exit codes. The two rollout fields hold the wait exit codes. - **Behavior**: Record each command outcome separately. A successful wait cannot erase a failed restart request. Write the summary before attempting the final notification. An ntfy delivery failure still exits 1 with evidence intact. Include state and outcomes only. Kubernetes exposes the text written to `/dev/termination-log` in the terminated container status. [Kubernetes termination messages](https://kubernetes.io/docs/tasks/debug/debug-application/determine-reason-pod-failure/)  ## Test Strategy  ### Critical Scenarios  - A healthy initial check, or a healthy second check, exits 0 without restarts or alerts. - Immediate recovery stops polling after one attempt. Recovery on the last attempt also exits 0. Both issue one warning and one low alert, including when snapserver's API is unreachable. - Persistent `stopped` and persistent `unreachable` each exhaust the polling window, exit 1, attempt exactly one high alert and retain the correct final observations. Use a simulated clock and five-second probe latency to verify attempt spacing, the 120-second cap and no sleep after the final attempt. - Exercise failed restart requests and failed rollout waits separately. Assert both deployments are attempted in order exactly once. A failed high-alert delivery leaves the original termination summary intact.  ## Risks  - Slow RPC calls consume the Job budget. Limit polling to 120 seconds including probe time. Keep the existing 120-second rollout waits. Keep snapserver's retries outside the poll. - Kubernetes retains the message only while the pod record exists. Write a short summary of outcomes with no credentials, headers or raw response bodies.  Details: Touch only the listed file. No live mutations or notifications.  Acceptance criteria: Add the Unreleased / Fixed entry (depends on Phase 1). Acceptance: the entry names the radio watchdog and its retained failure message.  Verify: release note describes radio watchdog retained failure message; coordinator runs final YAML lint and read-only delivery checks The release note is written atomically with the task 2 fix because global policy requires it in the fix commit. Validate it and write the delivery report only. Live checks are READ ONLY using the explicit kubeconfig. Never induce failure, restart or send notification. |  |

## Code Changes
Scope: PRD 00005 only. Concurrent unrelated commits in base..HEAD are excluded.
CHANGELOG.md
cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml
cluster-home/tests/snapcast-watchdog.sh
/Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-devon-1.md
/Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-retry.transport.json
/Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-red.txt
/Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat.md
/Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-delivery.md
/Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-implementation-models.md
/Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-prompt.md
/Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-baseline.json
/Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-2-green.txt
/Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-2-red.txt
/Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-retry.md
/Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-verification-runner.txt
/Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-verification.txt
/Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-transport.json
/Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-devon-2.md
/Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-implementation-models.json
/Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-build-evidence.md

## PRD Requirements

---
design: skip
default_model: opus
model_tier_rationale: correctness depends on probe deadlines and distinguishing rollout request failures from wait failures
---

# Radio watchdog recovery window

Source: [Radio watchdog investigation, item 17](../../notes/follow-ups-2026-11-29.md).

## Overview

### Problem Statement

On November 17 and 19 the watchdog exited 1 after its only post-restart Mopidy probe. Neither pod retained the probe result or the rollout outcomes. A local replay reproduced a false alarm when Mopidy reported `stopped` once and would have reported `playing` on the next probe. The evidence cannot establish whether either incident followed that sequence.

### Target Users

The cluster-home operator receives radio-watchdog alerts and uses retained pod status to diagnose failures.

### Success Metrics

Delayed playback recovery exits 0 without a high alert. Persistent failure exits 1 with one high alert attempt and enough evidence in pod status to distinguish failed rollout commands, stopped playback and an unreachable API.

## Functional Decomposition

### Capability: Confirm recovery

#### Feature: Poll Mopidy after one ordered restart

- **Description**: Allow playback time to resume before raising a manual-intervention alert.
- **Inputs**: The existing two-probe unhealthy decision and Mopidy playback RPC.
- **Outputs**: The existing warning followed by either one recovery notification or one high-priority notification.
- **Behavior**: Attempt snapserver restart and rollout wait first, then Mopidy restart and rollout wait, once each. Continue to Mopidy even if a snapserver command fails. Start the first recovery probe immediately after the rollout attempts. Start up to 12 probes at ten-second intervals within a 120-second window. Count request time toward the interval. Keep the existing five-second RPC timeout and stop when the window expires. Accept the first `playing`, including on the last attempt. Sample snapserver once after polling for diagnostic context. Only Mopidy decides recovery.

### Capability: Explain failed recovery

#### Feature: Preserve the last observation

- **Description**: Make failure evidence readable after kubelet logs and ntfy messages expire.
- **Inputs**: Result of each deployment's restart request and rollout wait, number of recovery probes, final Mopidy and snapserver states.
- **Outputs**: One compact, human-readable termination message and log line on either recovery outcome. Keep the outcome, mopidy, snapserver, probes, snapserver_rollout and mopidy_rollout fields as space-separated key=value pairs. Add snapserver_restart and mopidy_restart for the restart request exit codes. The two rollout fields hold the wait exit codes.
- **Behavior**: Record each command outcome separately. A successful wait cannot erase a failed restart request. Write the summary before attempting the final notification. An ntfy delivery failure still exits 1 with evidence intact. Include state and outcomes only. Kubernetes exposes the text written to `/dev/termination-log` in the terminated container status. [Kubernetes termination messages](https://kubernetes.io/docs/tasks/debug/debug-application/determine-reason-pod-failure/)

## Structural Decomposition

### Repository Structure

```text
cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml
cluster-home/tests/snapcast-watchdog.sh
CHANGELOG.md
```

### Module: Watchdog

- **Maps to capability**: Confirm recovery and explain failed recovery.
- **Location**: `cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml`
- **Responsibility**: Run the embedded shell command with the existing service account, schedule, resource limits and 600-second Job deadline.
- **Exports**: Process exit status, notifications and termination message.

### Module: Watchdog regression test

- **Maps to capability**: Verify playback decisions and failure evidence.
- **Location**: `cluster-home/tests/snapcast-watchdog.sh`
- New symbols: `cluster-home/tests/snapcast-watchdog.sh`
- **Responsibility**: Execute the actual manifest command offline after resolving Flux's escaped shell substitutions. Stub curl, kubectl and sleep, and capture the termination message in a temporary file.
- **Exports**: A shell test runnable from the repository root.

### Module: Release notes

- **Maps to capability**: Explain the change to the operator.
- **Location**: `CHANGELOG.md`
- **Responsibility**: Describe the alert change and where to find the failure evidence.
- **Exports**: One radio entry under Unreleased / Fixed.

## Dependency Graph

### Foundation Layer (Phase 0)

- Regression test depends only on the existing manifest and local shell tools.

### Core Layer (Phase 1)

- Watchdog changes depend on the failing regression test.

### Integration Layer (Phase 2)

- Release notes depend on the verified watchdog behavior.

## Implementation Phases

### Phase 0: Foundation

- [ ] Recheck the premise that the manifest reads Mopidy once after the existing 30-second recovery wait and omits the termination summary. If either has changed, report the difference and skip the obsolete edit. Add the offline test. Acceptance: run `bash cluster-home/tests/snapcast-watchdog.sh` against the original manifest and observe a delayed-recovery assertion fail.

**Exit Criteria**: The failure follows from the actual embedded script's exit or alert decision.

### Phase 1: Core

- [ ] Implement polling and capture the four rollout command outcomes in the existing inline script (depends on Phase 0). Acceptance: the shell test verifies the cases below, including command order, exact attempt limit and persisted evidence.

**Exit Criteria**: The offline test passes without cluster access, external notifications or real sleeps.

### Phase 2: Integration

- [ ] Add the Unreleased / Fixed entry (depends on Phase 1). Acceptance: the entry names the radio watchdog and its retained failure message.

**Exit Criteria**: The watchdog shell test, repository YAML lint, and `git diff --check` pass. After normal GitOps delivery, verify the live CronJob contains the termination-message write and inspect the next scheduled Job. Use kubectl or Flux with `--kubeconfig cluster-home/infrastructure/.kube/kubeconfig`. Verify failure paths offline.

## Test Strategy

### Critical Scenarios

- A healthy initial check, or a healthy second check, exits 0 without restarts or alerts.
- Immediate recovery stops polling after one attempt. Recovery on the last attempt also exits 0. Both issue one warning and one low alert, including when snapserver's API is unreachable.
- Persistent `stopped` and persistent `unreachable` each exhaust the polling window, exit 1, attempt exactly one high alert and retain the correct final observations. Use a simulated clock and five-second probe latency to verify attempt spacing, the 120-second cap and no sleep after the final attempt.
- Exercise failed restart requests and failed rollout waits separately. Assert both deployments are attempted in order exactly once. A failed high-alert delivery leaves the original termination summary intact.

## Risks

- Slow RPC calls consume the Job budget. Limit polling to 120 seconds including probe time. Keep the existing 120-second rollout waits. Keep snapserver's retries outside the poll.
- Kubernetes retains the message only while the pod record exists. Write a short summary of outcomes with no credentials, headers or raw response bodies.

## Mechanical facts (computed, do not re-count)

Function line counts from `ast`. Cite these for countable claims; a
finding that contradicts this block is discarded at the review gate.

- `CHANGELOG.md` — skipped (non-python)
- `buvisctl/adapters/flux/flux.py`
  - `FluxAdapter.__init__` — line 10, 3 lines
  - `FluxAdapter.refresh_kubeconfig` — line 14, 2 lines
  - `FluxAdapter.deploy` — line 17, 41 lines
  - `FluxAdapter.bootstrap` — line 59, 20 lines
  - `FluxAdapter.suspend_hr` — line 80, 10 lines
  - `FluxAdapter.resume_hr` — line 91, 10 lines
  - `FluxAdapter.start_application` — line 102, 8 lines
  - `FluxAdapter.stop_application` — line 111, 20 lines
- `cluster-home/operations/flux-system/gotk-components.yaml` — skipped (non-python)
- `cluster-home/operations/media/qbittorrent/helmrelease.yaml` — skipped (non-python)
- `cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml` — skipped (non-python)
- `cluster-home/operations/security/authentik/outpost-restart-cronjob.yaml` — skipped (non-python)
- `cluster-home/operations/storage/minio/helmrelease.yaml` — skipped (non-python)
- `cluster-home/operations/vpn/vpn-gateway/helmrelease.yaml` — skipped (non-python)
- `cluster-home/tests/flux-ssh-port.sh` — skipped (non-python)
- `cluster-home/tests/snapcast-watchdog.sh` — skipped (non-python)
- `docs/dev/project-management/autopilot/autocodex-metrics.jsonl` — skipped (non-python)
- `docs/dev/project-management/autopilot/dispatch-metrics.jsonl` — skipped (non-python)
- `docs/dev/project-management/autopilot/ledger/dispatch-metrics.jsonl` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-baseline.json` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-build-evidence.md` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-delivery.md` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-devon-1.md` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-devon-2.md` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-implementation-models.json` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-implementation-models.md` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-original-log-bytes.zip` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-38bbe0e9382f41a0b716cc885d1529e8.jsonl` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-38bbe0e9382f41a0b716cc885d1529e8.stderr` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-prompt.md` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-retry.jsonl` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-retry.md` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-retry.stderr` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-retry.transport.json` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-transport.json` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat.md` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-red.txt` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-1-model.jsonl` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-1-tess-model.jsonl` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-2-green.txt` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-2-ivan-initial-model.jsonl` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-2-ivan-repair-model.jsonl` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-2-red.txt` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-2-tess-deadline-model.jsonl` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-2-tess-model.jsonl` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-3-model.jsonl` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-verification-runner.txt` — skipped (non-python)
- `docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-verification.txt` — skipped (non-python)
- `docs/dev/project-management/meta/assumptions.md` — skipped (non-python)
- `docs/dev/project-management/meta/project-capsule.md` — skipped (non-python)
- `docs/dev/project-management/notes/flux-ssh-workers-2026-12-06.txt` — skipped (non-python)
- `docs/dev/project-management/notes/follow-ups-2026-11-29.md` — skipped (non-python)
- `docs/dev/project-management/plans/backup-restore-test.md` — skipped (non-python)
- `docs/dev/project-management/prds/backlog/00006-qbrr-to-qui-v1.md` — skipped (non-python)
- `docs/dev/project-management/prds/wip/00005-radio-watchdog-recovery-window-v1.md` — skipped (non-python)
- `docs/dev/project-management/spikes/flux-ssh-port22/SPEC.md` — skipped (non-python)

## Tautological test shapes (computed, do not re-judge)

Each `[MECH]` line is a test whose shape cannot fail as written. Raise
it; step 6 adds any line the table lacks. `mech-check` is the finder.


Checked 0 test function(s) in 0 test file(s).

## Context Pack

Pack file: /Users/bob/git/src/github.com/buvis/clusters/docs/dev/tmp/engram-pack-radio00005-c1-20261206.md

### Findings precedent

- findings:/Users/bob/git/src/github.com/buvis/agent-skills/docs/dev/project-management/reviews/00117-four-scripts-ignore-help-v1-review-1.md
  | R2 | [1/3] | 🟡 | `import sys` sits inside `main()`, while every other import is at module top (skills/survey/scripts/run.py:1). This is style drift, and a function-local import has no reason here since `sys` is cheap and always needed. Move `import sys` to the top-level import block with `os` and `re`. This does not change behavior. | skills/survey/scripts/run.py:468 | 1 | ALICE |

- findings:/Users/bob/git/src/github.com/buvis/claude-autopilot/docs/dev/project-management/reviews/00282-loop-guards-v1-review-2.md
  | R4 | [2/3] | 🟡 | The `records.py` / `records_park.py` split has a fragile circular import. `records.py` re-exports from `records_park` at the bottom of the module (:579). `records_park` does `from . import records` (:27) and expects `records` to be fully initialised. Importing `cli.records_park` first fails: "ImportError: cannot import name '_finish_park' from partially initialized module 'cli.records_park'". Today only `records` imports it, so all callers work. Any direct `from cli import records_park` breaks, though, and the module docstring invites exactly that. Either import `records_park` lazily inside `do_park`'s callers, or have `records_park` hold no back-import, with `do_stall` injected. If neither, state the "import via records only" constraint in the `records_park` docstring and pin it with a test. | skills/run-autopilot/cli/records_park.py:27 | 9 | ALICE, BOB |

- findings:/Users/bob/git/src/github.com/buvis/agent-plugins/docs/dev/project-management/reviews/00004-artifact-state-contract-review-05.md
  - F3 confirmed by reading `specflow-config.schema.json:7` (`required: ["schemaVersion"]`).

- findings:/Users/bob/git/src/github.com/buvis/agent-plugins/docs/dev/project-management/reviews/00005-behavior-rules-review-01.md
  # Review: 00005-behavior-rules

- findings:/Users/bob/git/src/github.com/buvis/agent-plugins/docs/dev/project-management/reviews/00013-autopilot-session-helpers-v2-review-2.md
  - Bob: ✅ Available (codex `gpt-6-astra`, reasoning high, static-only sandbox, exit 0; cycle-1 thread resumed and re-emitted)

- findings:/Users/bob/git/src/github.com/buvis/agent-plugins/docs/dev/project-management/reviews/00014-autopilot-host-execution-v1-review-2.md
  }, path

- findings:/Users/bob/git/src/github.com/buvis/agent-skills/docs/dev/project-management/reviews/00031-sweep-parallel-with-deadline-v1-review-1.md
  | R8 | [1/4] | 🟡 | `--deadline` is not a hard wall-clock ceiling for the process. After a deadline hit, `scan()` returns at once (`shutdown(wait=False, cancel_futures=True)`). Worker threads already running are still joined by the interpreter's exit hook. Process exit can then trail the deadline by up to the per-call 30s timeout. The `scan()` return is bounded, which is what the spec asks for. | skills/sweep-fix/scripts/sweep.py:385 | 4 | BLAKE |

- findings:/Users/bob/git/src/github.com/buvis/agent-skills/docs/dev/project-management/reviews/00051-qwen-eval-harness-core-v1-audit.md
  ### [autonomous] 2026-09-14T08:11:30Z

**Decision**: All 14 Bob (codex, static-only) High findings were [1/4]; each was handed to an autopilot:victor adversarial verifier in parallel before classification.

**Choice**: 12 confirmed (9 by executed reproduction), F04 half-refuted by execution and downgraded to low (only the JobAssignmentError launch label holds), F16 downgraded to medium (design-scope gap in verify, not a task deviation); none fully refuted

**Rationale**: A static reviewer at 1/4 consensus can be wrong; the cost of a wrong rework task is a whole opus pipeline pass. Evidence per finding is in the review file section Adversarial verification.


- findings:/Users/bob/git/src/github.com/buvis/agent-skills/docs/dev/project-management/reviews/00051-qwen-eval-harness-core-v1-review-2.md
  ### Adversarial verification

## Test gate

Tests: 8 passed, 0 failed, 0 skipped (suite run this cycle)


## FULL DIFF (inlined)
diff --git a/CHANGELOG.md b/CHANGELOG.md
index e6a8912f..ac02eb82 100644
--- a/CHANGELOG.md
+++ b/CHANGELOG.md
@@ -16,8 +16,10 @@

 ### Fixed

+- **radio**: allow Mopidy up to two minutes to recover after watchdog restarts and retain a failure message in pod status if recovery misses the deadline
 - **windmill**: request the TLS certificate for windmill.buvis.net instead of an old host
 - **flux**: keep Git sync working when SSH port 22 is blocked
+- **flux**: use GitHub SSH on port 443 when bootstrapping or updating the home cluster
 - **media**: give Byparr 2 GiB to handle Cloudflare challenges
 - **media**: prevent Sabnzbd's legacy VPN sidecar from conflicting with the gateway
 - **media**: remove Prowlarr's stale VPN sidecar after gateway routing
diff --git a/cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml b/cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml
index a262f351..69011797 100644
--- a/cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml
+++ b/cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml
@@ -181,12 +181,18 @@ spec:
                   # mopidy even if snapserver wait fails — half a recovery is worse
                   # than full attempt because mopidy's tcpclientsink to old snapserver
                   # is dead and won't auto-reconnect.
-                  kubectl -n radio rollout restart deployment/snapserver || true
-                  kubectl -n radio rollout status deployment/snapserver --timeout=120s || \
+                  kubectl -n radio rollout restart deployment/snapserver
+                  snapserver_restart=$?
+                  kubectl -n radio rollout status deployment/snapserver --timeout=120s
+                  snapserver_rollout=$?
+                  [ "$snapserver_rollout" -eq 0 ] || \
                     echo "warn: snapserver rollout status failed (continuing anyway)"

-                  kubectl -n radio rollout restart deployment/mopidy || true
-                  kubectl -n radio rollout status deployment/mopidy --timeout=120s || \
+                  kubectl -n radio rollout restart deployment/mopidy
+                  mopidy_restart=$?
+                  kubectl -n radio rollout status deployment/mopidy --timeout=120s
+                  mopidy_rollout=$?
+                  [ "$mopidy_rollout" -eq 0 ] || \
                     echo "warn: mopidy rollout status failed (continuing anyway)"

                   # Give mopidy time to reconnect to snapserver and start playback
@@ -194,12 +200,30 @@ spec:
                   # Recovery success criterion: mopidy reports "playing".
                   # We don't require snapserver=playing because snapserver's HTTP API
                   # is unreliable and would cause false "did not recover" outcomes.
-                  sleep 30
-                  m_after=$(probe_mopidy)
+                  recovery_start=$(date +%s)
+                  recovery_deadline=$((recovery_start + 120))
+                  probes=0
+                  while :; do
+                    m_after=$(probe_mopidy)
+                    probes=$((probes + 1))
+                    now=$(date +%s)
+                    [ "$m_after" = "playing" ] && break
+                    [ "$probes" -ge 12 ] && break
+                    [ "$now" -ge "$recovery_deadline" ] && break
+                    delay=$((recovery_start + probes * 10 - now))
+                    [ "$delay" -gt 0 ] && sleep "$delay"
+                    [ "$(date +%s)" -ge "$recovery_deadline" ] && break
+                  done
                   ss_after=$(probe_snapserver)
                   echo "after restart: mopidy=$m_after snapserver=$ss_after"

-                  if [ "$m_after" = "playing" ]; then
+                  outcome=failed
+                  [ "$m_after" = "playing" ] && [ "$now" -le "$recovery_deadline" ] && outcome=recovered
+                  summary="outcome=$outcome mopidy=$m_after snapserver=$ss_after probes=$probes snapserver_restart=$snapserver_restart snapserver_rollout=$snapserver_rollout mopidy_restart=$mopidy_restart mopidy_rollout=$mopidy_rollout"
+                  echo "$summary" > /dev/termination-log
+                  echo "$summary"
+
+                  if [ "$outcome" = "recovered" ]; then
                     notify "snapcast-watchdog" "low" "white_check_mark,radio" \
                       "Recovered. Mopidy=playing, snapserver=$ss_after."
                     exit 0
diff --git a/cluster-home/tests/snapcast-watchdog.sh b/cluster-home/tests/snapcast-watchdog.sh
new file mode 100644
index 00000000..8bd5d70b
--- /dev/null
+++ b/cluster-home/tests/snapcast-watchdog.sh
@@ -0,0 +1,337 @@
+#!/usr/bin/env bash
+# Execute the manifest shell with an isolated PATH and a simulated clock.
+set -euo pipefail
+repo_root=$(cd "$(dirname "$0")/../.." && pwd)
+python3 - "$repo_root" <<'PYTHON'
+import json
+import os
+from pathlib import Path
+import shutil
+import subprocess
+import sys
+import tempfile
+import unittest
+
+ROOT = Path(sys.argv.pop())
+MANIFEST = ROOT / "cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml"
+source = MANIFEST.read_text()
+block = source.split("                - |\n", 1)[1]
+lines = []
+for line in block.splitlines():
+    if line and not line.startswith("                  "):
+        break
+    lines.append(line[18:])
+SCRIPT = "\n".join(lines).replace("$${", "${") + "\n"
+
+STUB = r'''import json
+import os
+from pathlib import Path
+import sys
+
+root = Path(os.environ["FIXTURE"])
+config = json.loads((root / "config").read_text())
+args = sys.argv[1:]
+name = Path(sys.argv[0]).name
+
+def now():
+    return int((root / "clock").read_text())
+
+def advance(seconds):
+    (root / "clock").write_text(str(now() + seconds))
+
+def event(kind, **values):
+    with (root / "events").open("a") as output:
+        output.write(json.dumps(dict(kind=kind, time=now(), **values)) + "\n")
+
+def count(key):
+    path = root / key
+    value = int(path.read_text()) if path.exists() else 0
+    path.write_text(str(value + 1))
+    return value
+
+if name == "sleep":
+    event("sleep", seconds=int(args[0]))
+    advance(int(args[0]))
+elif name == "date":
+    assert args == ["+%s"], args
+    print(now())
+elif name == "kubectl":
+    assert args[:3] == ["-n", "radio", "rollout"], args
+    action, deployment = args[3:5]
+    deployment = deployment.removeprefix("deployment/")
+    assert deployment in ("snapserver", "mopidy"), args
+    assert action in ("restart", "status"), args
+    if action == "status":
+        assert args[5:] == ["--timeout=120s"], args
+    else:
+        assert len(args) == 5, args
+    key = deployment + ("_restart" if action == "restart" else "_rollout")
+    event("kubectl", action=action, deployment=deployment)
+    if action == "status" and deployment == "mopidy":
+        (root / "recovery_start").write_text(str(now()))
+    sys.exit(config.get(key, 0))
+elif name == "curl":
+    url = args[-1]
+    recovery = (root / "recovery_start").exists()
+    data = next((args[i + 1] for i, value in enumerate(args)
+                 if value in ("-d", "--data", "--data-raw")), "")
+    headers = [args[i + 1] for i, value in enumerate(args) if value in ("-H", "--header")]
+    timeout = args[args.index("--max-time") + 1] if "--max-time" in args else None
+    rpc = json.loads(data) if url in (config["endpoints"]["mopidy"],
+                                         config["endpoints"]["snapserver"]) else None
+    event("request", url=url, headers=headers, timeout=timeout, rpc=rpc)
+    if url == config["endpoints"]["mopidy"]:
+        assert args[args.index("--max-time") + 1] == "5", args
+        key = "recovery" if recovery else "initial"
+        index = count(key + "_mopidy_count")
+        states = config[key]
+        state = states[min(index, len(states) - 1)]
+        event("mopidy", recovery=recovery, state=state,
+              method=json.loads(data).get("method"))
+        if recovery:
+            advance(config.get("latency", 0))
+        if state == "unreachable":
+            sys.exit(28)
+        print(json.dumps({"result": state}))
+    elif url == config["endpoints"]["snapserver"]:
+        state = config.get("snapserver", "playing")
+        event("snapserver", recovery=recovery, state=state,
+              method=json.loads(data).get("method"))
+        body = "" if state == "unreachable" else json.dumps(
+            {"result": {"server": {"streams": [{"status": state}]}}})
+        Path(args[args.index("-o") + 1]).write_text(body)
+        print("HTTP=200 BYTES=" + str(len(body)) + " TIME=0")
+        if not body:
+            sys.exit(7)
+    elif url == config["endpoints"]["notify"]:
+        priority = next(value.split(": ", 1)[1] for value in headers
+                        if value.startswith("Priority: "))
+        summary = root / "termination-log"
+        authenticated = [header for header in headers if header.lower().startswith("authorization:")]
+        authenticated = authenticated == ["Authorization: Bearer " + config["token"]]
+        event("notify", priority=priority, headers=headers, body=data, timeout=timeout,
+              authenticated=authenticated,
+              summary=summary.read_text() if summary.exists() else "")
+        if priority == "high" and config.get("fail_high", False):
+            sys.exit(22)
+    else:
+        raise AssertionError("Unexpected URL: " + url)
+elif name == "jq":
+    query = args[1]
+    data = json.loads(Path(args[2]).read_text() if len(args) > 2 else sys.stdin.read())
+    if query == ".result // empty":
+        print(data.get("result", ""))
+    elif query == ".result.server.streams[0].status // empty":
+        print(data["result"]["server"]["streams"][0].get("status", ""))
+    else:
+        raise AssertionError(query)
+else:
+    raise AssertionError(name)
+'''
+
+
+class WatchdogTests(unittest.TestCase):
+    def run_watchdog(self, **config):
+        config = dict(initial=["stopped", "stopped"], recovery=["playing"],
+                      endpoints=dict(mopidy="http://fixture/mopidy",
+                                     snapserver="http://fixture/snapserver",
+                                     notify="http://fixture/ntfy"), token="offline-fixture") | config
+        with tempfile.TemporaryDirectory(prefix="snapcast-watchdog-") as temporary:
+            root = Path(temporary)
+            (root / "bin").mkdir()
+            (root / "clock").write_text("0")
+            (root / "config").write_text(json.dumps(config))
+            (root / "events").write_text("")
+            stub = root / "stub"
+            stub.write_text("#!" + sys.executable + "\n" + STUB)
+            stub.chmod(0o755)
+            for name in ("curl", "kubectl", "jq", "date", "sleep"):
+                (root / "bin" / name).symlink_to(stub)
+            for name in ("mktemp", "rm", "tr", "wc"):
+                executable = shutil.which(name)
+                self.assertIsNotNone(executable, name + " is required")
+                (root / "bin" / name).symlink_to(executable)
+            script = root / "watchdog.sh"
+            script.write_text(SCRIPT.replace("/dev/termination-log", str(root / "termination-log")))
+            result = subprocess.run(
+                ["/bin/sh", str(script)], text=True, errors="replace", capture_output=True, timeout=10,
+                env=dict(os.environ, PATH=str(root / "bin"), FIXTURE=str(root), LC_ALL="C",
+                         MOPIDY_URL=config["endpoints"]["mopidy"],
+                         SNAPSERVER_URL=config["endpoints"]["snapserver"],
+                         NTFY_URL=config["endpoints"]["notify"], NTFY_TOKEN=config["token"]))
+            events = [json.loads(line) for line in (root / "events").read_text().splitlines()]
+            summary = root / "termination-log"
+            summary = summary.read_text() if summary.exists() else ""
+            output = result.stdout + result.stderr
+            leaked = any(config["token"] in text for text in
+                         [output, summary, *(event.get("summary", "") for event in events)])
+            redact = lambda text: text.replace(config["token"], "[redacted]")
+            return dict(code=result.returncode, output=redact(output),
+                        events=json.loads(redact(json.dumps(events))), summary=redact(summary),
+                        token_leaked=leaked,
+                        end=int((root / "clock").read_text()),
+                        start=int((root / "recovery_start").read_text())
+                        if (root / "recovery_start").exists() else None)
+
+    def select(self, result, kind):
+        return [event for event in result["events"] if event["kind"] == kind]
+
+    def assert_restarts(self, result):
+        commands = self.select(result, "kubectl")
+        self.assertEqual([(event["deployment"], event["action"]) for event in commands],
+                         [("snapserver", "restart"), ("snapserver", "status"),
+                          ("mopidy", "restart"), ("mopidy", "status")])
+
+    def assert_notifications(self, result, final):
+        notifications = self.select(result, "notify")
+        self.assertEqual([event["priority"] for event in notifications], ["default", final])
+        for notification in notifications:
+            self.assertTrue(notification["authenticated"], "notification bearer credential missing or wrong")
+            self.assertEqual(notification["timeout"], "10")
+
+    def assert_rpc_requests(self, result):
+        for request in self.select(result, "request"):
+            if request["rpc"] is None:
+                continue
+            headers = {key.lower(): value.strip() for header in request["headers"]
+                       for key, _, value in [header.partition(":")]}
+            self.assertEqual(headers.get("content-type"), "application/json")
+            self.assertEqual(request["rpc"].get("jsonrpc"), "2.0")
+            self.assertIn("id", request["rpc"])
+            self.assertIn(type(request["rpc"]["id"]), (str, int, float, type(None)))
+
+    def assert_summary(self, result, outcome, mopidy, snapserver, probes, **statuses):
+        expected = dict(outcome=outcome, mopidy=mopidy, snapserver=snapserver, probes=str(probes),
+                        snapserver_restart="0", snapserver_rollout="0",
+                        mopidy_restart="0", mopidy_rollout="0")
+        expected.update({key: str(value) for key, value in statuses.items()})
+        self.assertTrue(result["summary"].strip(), "termination summary missing")
+        fields = dict(part.split("=", 1) for part in result["summary"].split())
+        self.assertEqual(fields, expected)
+        self.assertIn(result["summary"].strip(), result["output"])
+        final = self.select(result, "notify")[-1]
+        self.assertEqual(final["summary"], result["summary"], "summary must precede final notification")
+
+    def assert_polling(self, result, probes, latency=0):
+        recovery = [event for event in self.select(result, "mopidy") if event["recovery"]]
+        self.assertEqual(len(recovery), probes)
+        self.assertEqual([event["time"] - result["start"] for event in recovery],
+                         list(range(0, probes * 10, 10)))
+        diagnostic = [event for event in self.select(result, "snapserver") if event["recovery"]]
+        self.assertEqual(len(diagnostic), 3 if diagnostic[0]["state"] == "unreachable" else 1)
+        self.assertGreaterEqual(diagnostic[0]["time"], recovery[-1]["time"] + latency)
+        self.assertLessEqual(recovery[-1]["time"] + latency - result["start"], 120)
+
+    def test_initial_health_requires_both_services(self):
+        for states in (["playing"], ["stopped", "playing"]):
+            with self.subTest(states=states):
+                result = self.run_watchdog(initial=states)
+                self.assertEqual(result["code"], 0, result["output"])
+                self.assertEqual(self.select(result, "kubectl"), [])
+                self.assertEqual(self.select(result, "notify"), [])
+                expected = [3] if len(states) == 1 else [3, 18]
+                for service in ("mopidy", "snapserver"):
+                    self.assertEqual([event["time"] for event in self.select(result, service)], expected)
+        with self.subTest(mopidy="playing", snapserver="idle"):
+            result = self.run_watchdog(initial=["playing"], snapserver="idle")
+            self.assertEqual(result["code"], 0, result["output"])
+            self.assert_restarts(result)
+            self.assert_notifications(result, "low")
+
+    def test_delayed_recovery_including_last_attempt_exits_successfully(self):
+        for attempts, snapserver in ((3, "playing"), (12, "playing"), (12, "unreachable")):
+            with self.subTest(attempts=attempts, snapserver=snapserver):
+                result = self.run_watchdog(recovery=["stopped"] * (attempts - 1) + ["playing"],
+                                           latency=5, snapserver=snapserver)
+                self.assertEqual(result["code"], 0, "delayed recovery must succeed: " + result["output"])
+                self.assertEqual({event["method"] for event in self.select(result, "mopidy")},
+                                 {"core.playback.get_state"})
+                self.assert_rpc_requests(result)
+                self.assert_restarts(result)
+                self.assert_notifications(result, "low")
+                self.assert_polling(result, attempts, latency=5)
+                self.assert_summary(result, "recovered", "playing", snapserver, attempts)
+
+    def test_immediate_recovery_uses_only_mopidy(self):
+        endpoints = dict(mopidy="http://alternate.invalid/playback/rpc",
+                         snapserver="http://alternate.invalid/audio/jsonrpc",
+                         notify="http://alerts.invalid/topic")
+        for snapserver in ("unreachable", "idle"):
+            with self.subTest(snapserver=snapserver):
+                result = self.run_watchdog(snapserver=snapserver, endpoints=endpoints)
+                self.assertEqual(result["code"], 0, result["output"])
+                self.assertEqual({event["url"] for event in self.select(result, "request")},
+                                 set(endpoints.values()))
+                self.assertEqual({event["method"] for event in self.select(result, "snapserver")},
+                                 {"Server.GetStatus"})
+                for request in self.select(result, "request"):
+                    if request["url"] == endpoints["snapserver"]:
+                        self.assertEqual(request["timeout"], "8")
+                self.assert_restarts(result)
+                self.assert_notifications(result, "low")
+                body = self.select(result, "notify")[-1]["body"].lower()
+                self.assertIn("playing", body)
+                self.assertIn(snapserver, body)
+                self.assertRegex(body, r"recover(?:ed|y.*success)|resum(?:ed|ing)|restored")
+                self.assertNotRegex(body, r"not\s+recover|recovery\s+fail|\bstopped\b")
+                self.assert_polling(result, 1)
+                self.assert_summary(result, "recovered", "playing", snapserver, 1)
+
+    def test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe(self):
+        for state in ("stopped", "unreachable", "paused", "buffering"):
+            with self.subTest(state=state):
+                result = self.run_watchdog(recovery=[state], latency=5)
+                self.assertEqual(result["code"], 1, result["output"])
+                self.assert_restarts(result)
+                self.assert_notifications(result, "high")
+                self.assert_polling(result, 12, latency=5)
+                self.assertEqual(result["end"] - result["start"], 115)
+                self.assert_summary(result, "failed", state, "playing", 12)
+
+    def test_expired_window_never_starts_another_probe(self):
+        # Simulate a clock jump while a request is in flight.
+        result = self.run_watchdog(recovery=["stopped"], latency=60)
+        recovery = [event for event in self.select(result, "mopidy") if event["recovery"]]
+        self.assertEqual(result["code"], 1, result["output"])
+        self.assertEqual([event["time"] - result["start"] for event in recovery], [0, 60])
+        self.assertEqual(result["end"] - result["start"], 120)
+        self.assert_summary(result, "failed", "stopped", "playing", 2)
+
+    def test_playing_observed_after_deadline_retains_failure_evidence(self):
+        # A forward clock jump crosses the deadline during the first recovery probe.
+        result = self.run_watchdog(recovery=["playing"], latency=121)
+        self.assertEqual(result["code"], 1, result["output"])
+        self.assert_restarts(result)
+        self.assert_notifications(result, "high")
+        recovery = [event for event in self.select(result, "mopidy") if event["recovery"]]
+        self.assertEqual([event["time"] - result["start"] for event in recovery], [0])
+        self.assertEqual(result["end"] - result["start"], 121)
+        self.assertEqual([event for event in self.select(result, "sleep")
+                          if event["time"] >= result["start"] + 120], [])
+        self.assert_summary(result, "failed", "playing", "playing", 1)
+
+    def test_restart_and_rollout_failures_are_kept_separate(self):
+        for field in ("snapserver_restart", "snapserver_rollout", "mopidy_restart", "mopidy_rollout"):
+            with self.subTest(field=field):
+                result = self.run_watchdog(**{field: 7})
+                self.assertEqual(result["code"], 0, result["output"])
+                self.assert_restarts(result)
+                self.assert_notifications(result, "low")
+                self.assert_summary(result, "recovered", "playing", "playing", 1, **{field: 7})
+
+    def test_failed_high_delivery_keeps_failure_summary(self):
+        token = "different-offline-bearer-token"
+        result = self.run_watchdog(recovery=["stopped"], fail_high=True, token=token)
+        self.assertFalse(result["token_leaked"], "bearer credential disclosed in output or termination summary")
+        self.assertEqual(result["code"], 1, result["output"])
+        self.assert_notifications(result, "high")
+        notifications = self.select(result, "notify")
+        body = notifications[-1]["body"].lower()
+        self.assertIn("stopped", body)
+        self.assertIn("playing", body)
+        self.assertRegex(body, r"fail|unhealthy|not.*recover|manual.*intervention|still.*stopped")
+        self.assert_summary(result, "failed", "stopped", "playing", 12)
+
+
+unittest.main(verbosity=2)
+PYTHON
diff --git a/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-baseline.json b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-baseline.json
new file mode 100644
index 00000000..14416a0d
--- /dev/null
+++ b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-baseline.json
@@ -0,0 +1,18 @@
+{
+  "observed_at": "2026-12-05T22:52:45.267480+00:00",
+  "cronjob_uid": "fd405723-c79b-4eca-94a6-559c403f9a6a",
+  "schedule": "*/2 * * * *",
+  "lastScheduleTime": "2026-12-05T22:52:00Z",
+  "termination_write_present": false,
+  "recovery_sleep_30": true,
+  "failed_pods": [
+    {
+      "name": "snapcast-watchdog-29915080-lws8m",
+      "uid": "f7cb0d5f-cbe9-4fb8-b44f-f2674cd4efba"
+    },
+    {
+      "name": "snapcast-watchdog-29917474-whkcc",
+      "uid": "8385991c-0311-4c86-968b-14a38132c7a7"
+    }
+  ]
+}
diff --git a/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-build-evidence.md b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-build-evidence.md
new file mode 100644
index 00000000..791d3103
--- /dev/null
+++ b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-build-evidence.md
@@ -0,0 +1,87 @@
+# PRD 00005 build evidence
+
+## Scope and plan
+
+Only PRD 00005. Preserve failed pods. No live restarts, test notifications, induced failures or cluster mutations. Failure paths run offline. Normal GitOps delivery only.
+
+Three ordered tasks: actual-shell offline tests, bounded polling and termination evidence, release notes and delivery verification. All classified opus (test and docs floor; polling algorithmic risk). Native mapping: gpt-6.1-sol/high. Tasks are each below 65K estimated tokens plus 20K headroom. No unresolved questions.
+
+## Routing
+
+Fast-track renderer exited 2: `framework: the PRD names no test_*.py or test_*.sh file`. Canonical fallback sets lane_effective=full and lane_reason=uncardable. No lane review ran.
+
+Source row 2 selects native Claude Opus for backend opus tasks. Host role swap selects native OpenAI gpt-6.1-sol/high workers, with an independent Anthropic Claude Opus/xhigh completion review route via driver Kiro/Copilot. Native Claude weekly quota is exhausted until 10:00 Prague; do not retry before reset. Actual worker metadata will be retained separately. The coordinator does not implement task code.
+
+## Research and reuse
+
+Existing manifest premise confirmed: sleep 30 followed by one Mopidy probe, no termination summary. Existing shell tests and inline manifest pattern reused. GitHub code search for `termination-log rollout status language:Shell` found unrelated operational scripts; no reusable dependency is needed. No new utility or package introduced. Kubernetes docs confirm termination log default and rollout status timeout:
+- https://kubernetes.io/docs/tasks/debug/debug-application/determine-reason-pod-failure/
+- https://kubernetes.io/docs/reference/kubectl/generated/kubectl_rollout/kubectl_rollout_status/
+
+## Baseline failed pods (read-only, 2026-12-05)
+
+```text
+NAME                               UID                                    PHASE
+snapcast-watchdog-29915080-lws8m   f7cb0d5f-cbe9-4fb8-b44f-f2674cd4efba   Failed
+snapcast-watchdog-29917474-whkcc   8385991c-0311-4c86-968b-14a38132c7a7   Failed
+```
+
+Plan refinement: task 2 includes CHANGELOG.md so the user-visible fix and its required release note land atomically. Task 3 validates the note and writes delivery evidence. No scope added.
+
+## Task 1 verification
+
+Committed actual-shell offline tests at a5d2f705. Main-session review verified seven behavior tests with real command exit, notification and termination-message assertions; boundary/error cases are included. Red run: `bash cluster-home/tests/snapcast-watchdog.sh`, 7 tests, 13 expected failure entries, exit 1. Delayed recovery produces `1 != 0 : delayed recovery must succeed`. No harness errors. See sibling `-red.txt`.
+
+Mechanical tautology checker inspected 0 functions because the test is a shell file with embedded Python; main-session review supplies the semantic check. Style checker exits 0. Split-hygiene checker explicitly refuses non-Python paths (exit 2); this shell test has no applicable `.py` candidate. No claim of automated Python shape coverage. Self-deslop and per-task Pat are skipped for the test-only diff under their documented rules.
+
+Task 1 observed metadata source: `/Users/bob/.codex/sessions/2026/12/05/rollout-2026-12-05T23-51-16-01a24867-9019-7363-ae55-5a44a481bce0.jsonl`, turn_context line 10. Native worker `/root/ivan_tests` session 01a24867-9019-7363-ae55-5a44a481bce0; dispatch3ed56d7e; model gpt-6.1-sol, effort high, provider openai. Raw metadata bytes copied to sibling task-1-model.jsonl.
+
+## Delivery boundary
+
+The installed loop defers pushes until finalize. This build session does not push an unreviewed PRD or force Flux reconciliation. Task 3 validates release notes and records the read-only delivery checks to run after normal GitOps delivery. The live CronJob and next naturally scheduled Job verification remain required for finalize, not claimed complete in this build. No restart, test Job, induced failure, or test notification is permitted. Preserve both recorded failed pod UIDs.
+
+Task1 strengthening: all8 Devon weak points strengthened, no in-contract dismissal. Commit47ee24c1. Expected-red run7 tests/14 assertion failure entries/exit1. Extracted embedded Python has7 test functions; mechanical tautology and split-hygiene checks pass. Tess actual metadata copied from `/Users/bob/.codex/sessions/2026/12/05/rollout-2026-12-05T23-58-49-01a2486e-7b8f-7bb0-91c7-11e89549d11c.jsonl` to sibling task-1-tess-model.jsonl.
+
+## Bug-pattern sweep
+
+Searched cluster-home/operations YAML for `m_after=`, `sleep 30`, `Restart did not recover`, and `probe_mopidy`: only this watchdog matches. The regression guard executes the actual manifest with simulated time, rather than a second implementation. The related hidden failure is a failed restart request followed by a successful wait; separate restart/wait fields and tests cover it in this PRD. No adjacent production edits are needed.
+
+## Task2 pre-implementation verification
+
+Task2 received its own opus Devon gate against earlier-task tests. All8 proven gaps were strengthened, no in-contract dismissal. Valid JSON-RPC IDs remain flexible instead of pinning id1. Test commit f3943ed4. Main red check:7 tests,15 assertion failure entries,exit1; see sibling task-2-red.txt. No harness errors. Mechanical tautology checker inspected7 extracted Python test functions, no findings; split hygiene passes. The first extracted style invocation used a shell-path diff and exited2 (candidate not inspected); rebuilt the diff for the extracted path, then style exits0. No implementation or test requirement was weakened.
+
+Task2 test author actual metadata copied from `/Users/bob/.codex/sessions/2026/12/06/rollout-2026-12-06T00-08-12-01a24877-12c1-7bf3-9043-e149fd37733d.jsonl` to sibling task-2-tess-model.jsonl.
+
+Task2 initial implementor raw model metadata copied from `/Users/bob/.codex/sessions/2026/12/06/rollout-2026-12-06T00-12-07-01a2487a-a901-7702-ba5f-f68f1aaae894.jsonl` to sibling task-2-ivan-initial-model.jsonl. Worker reports7 tests passed/exit0. Main requirement review identified a missing late-playing deadline test and insufficient release-note wording; these are repaired before accepting task completion. No original tests are weakened.
+
+Main deadline regression:8 tests,7 pass,1 fails; AssertionError0!=1, candidate reports `outcome=recovered mopidy=playing snapserver=playing probes=1` after simulated121-second clock jump. First opus attempt recorded escalated with actual gpt-6.1-sol. The next bounded feedback attempt uses operator-authorized gpt-6-astra/high at logical opus; source initial+one-feedback budget preserved. No Fable dispatch and no new Devon round.
+
+Task2 repair actual metadata copied from `/Users/bob/.codex/sessions/2026/12/06/rollout-2026-12-06T00-17-02-01a2487f-2863-75a3-88ef-d9c0765a61b0.jsonl` to sibling task-2-ivan-repair-model.jsonl. Actual gpt-6-astra/high, logical opus. Main narrow verification after fix commit5dd99336:8 tests passed,0 failures,exit0 (20.813 seconds), see task-2-green.txt. Self-deslop skips as trivial:32 insertions-7 deletions=25 net lines (<30),2 files. No changed production `.py` files, style gate clean; extracted test style and split hygiene both clean.
+
+## Per-task review transport
+
+Pat's first Kiro process served claude-sonnet-5.5/high. The completion-review transport had requested xhigh and correctly rejected that mismatch; its raw result is retained and is not an accepted review. Pat's installed source requires Sonnet/high, unlike the Opus/xhigh completion roster. The one source-permitted runner retry therefore uses the same guarded Kiro transport with high requested explicitly, not an accepted downgrade or a completion-review receipt. No native Claude retry, nesting-guard change, permission bypass or denied-path relocation. Both raw runs are retained.
+
+Pat retry accepted: Kiro claude-sonnet-5.5/high, actual metadata verified, no permission denial. Parser returned3 LOW findings, no blocking correctness findings. Dispositions: (1) retain strict elapsed-time window because PRD says120 seconds including probe time; a clock jump past it is failed within-window recovery even if the last observation is playing. The regression preserves that observation. (2) Reject a rename-only suggestion: `now` is set unconditionally immediately after every recovery probe and is not changed by the later Snapserver diagnostic. No uninitialized/stale observation defect. (3) Reject claimed scope breach: separate Tess-owned test commits f3943ed4 and5a525443 preceded the fix; Ivan's test files remained read-only. Complete raw outputs and transport metadata remain in sibling pat files. No LOW is silently repaired in this loop. No completion lens ran here.
+
+Task3 docs-only verification: radio release note validated, delivery report written with explicit PENDING checks and both baseline failed-pod UIDs. No live verification claimed. Tess/Devon/red-check/Pat skipped because no executable or test contract changes. Style clean, split hygiene skipped:no-tests, self-deslop skipped:trivial (one docs file). Actual model metadata copied from `/Users/bob/.codex/sessions/2026/12/06/rollout-2026-12-06T00-22-12-01a24883-e2b4-72a1-ad80-c21c0874bc53.jsonl`. All3 tasks complete locally; PRD completion remains gated by fresh review and delivery checks.
+
+## Final phase verification
+
+Observed 2026-12-05T23:25:30.284636+00:00. Canonical `autopilot verify --gate-command 'python3 docs/dev/tmp/verify-radio-build.py' --cycle1` ran the improvised local shell suite once: radio8 tests passed,0 failures,0 skipped; qbittorrent-port.sh and vpn-private-keys.sh also exit0. The CLI wrote last-verification.json at HEAD8601d446, dirty=false,recorded=true. Raw command results copied to sibling verification.txt. No pytest suite exists in this repo; the improvised test runner covers all3 cluster-home shell tests.
+
+Separate required checks: repository `mise exec -- yamllint -c .github/yamllint.config.yaml .` exit0 with2 pre-existing missing-document-start warnings: cluster-home/test-area/koolna.yaml:1 and docs/dev/tmp/vpn-gateway-values.yaml:1. These files are outside PRD00005 and untouched. Follow-up: add YAML document starts during their owning maintenance work; these warnings are not hidden or fixed here. `mise exec -- ruff check buvisctl/` exits0 (`All checks passed!`). `git diff --check` exits0.
+
+Task1: style_gate clean; split_hygiene clean (extracted embedded Python). Task2 final: style_gate clean; split_hygiene clean. Task3: style_gate clean; split_hygiene skipped:no-tests. Assumptions are in meta/assumptions.md. No live failure paths, notifications, restarts or manual Jobs were exercised. Live delivery remains PENDING per sibling delivery.md.
+
+Fresh failed-pod preservation check (read-only):
+
+```text
+NAME                               UID                                    PHASE
+snapcast-watchdog-29915080-lws8m   f7cb0d5f-cbe9-4fb8-b44f-f2674cd4efba   Failed
+snapcast-watchdog-29917474-whkcc   8385991c-0311-4c86-968b-14a38132c7a7   Failed
+```
+
+Cleanup: removed this phase's isolated mutant trees and consumed scratch prompts, task payloads and extracted test copies. No worktrees or branches were created. Active verification helper and gate log remain for the fresh review; their durable snapshots are in sibling verification-runner.txt and verification.txt. No foreign files changed. The only two YAML warnings remain in their owning files.
+
+Handoff commit recovery: record-store's broad pathspec included active host coordinator logs under autocodex-sessions/. Formatting hooks changed smart quotes, then the live log appended again during the permitted retry and collided with pre-commit's stash restoration. Those coordinator-only runtime files are outside the PRD implementation evidence. They are left unstaged, not deleted or committed; no formatting hook is bypassed. All worker turn_context and Kiro reviewer raw files are unchanged. The archive original-log-bytes.zip preserves the three available pre-format staged files (Pat prompt and two red outputs), with a SHA-256 manifest; it does not claim to contain original coordinator log bytes. A scoped commit records the prepared PRD artifacts and model audit with the same hooks enabled. No further broad record-store retry, implementation repair, review cycle or next gate runs here.
diff --git a/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-delivery.md b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-delivery.md
new file mode 100644
index 00000000..6c1a81a2
--- /dev/null
+++ b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-delivery.md
@@ -0,0 +1,42 @@
+# Radio watchdog delivery
+
+Status: **PENDING** live delivery verification.
+
+The fix is in local commit `5dd99336`. Finalize must wait for the required fresh completion review, then use the normal GitOps push. No push or live cluster call was made for this report.
+
+## Local check
+
+The radio entry under `CHANGELOG.md` / Unreleased / Fixed names the watchdog and says a failure message stays in pod status if recovery misses the deadline. The entry meets the requested check. No tests were written or rerun for this docs-only task.
+
+## Previously observed baseline
+
+Source: `00005-radio-watchdog-recovery-window-v1-baseline.json`, observed at `2026-12-05T22:52:45.267480+00:00`. These values are historical evidence, not fresh measurements.
+
+- CronJob UID: `fd405723-c79b-4eca-94a6-559c403f9a6a`.
+- Schedule: `*/2 * * * *`; last schedule: `2026-12-05T22:52:00Z`.
+- Termination-message write was absent; the 30-second recovery sleep was present.
+
+## Finalize read-only checks
+
+1. Complete the required fresh completion review before the normal GitOps push.
+2. Read CronJobs with `kubectl --kubeconfig cluster-home/infrastructure/.kube/kubeconfig get cronjobs --all-namespaces -o json`.
+3. Locate the watchdog CronJob and confirm its shell writes the failure message to `/dev/termination-log`.
+4. Compare the complete delivered shell with the manifest shell from commit `5dd99336`.
+5. Wait for the next naturally scheduled Job after delivery.
+6. Read Jobs with `kubectl --kubeconfig cluster-home/infrastructure/.kube/kubeconfig get jobs --all-namespaces -o json`.
+7. Confirm the new Job belongs to the watchdog CronJob.
+8. Read pods with `kubectl --kubeconfig cluster-home/infrastructure/.kube/kubeconfig get pods --all-namespaces -o json`.
+9. Inspect that Job's pod status, termination message, and container exit code.
+10. Check the historical failed pods against the UID checklist below.
+11. Record the delivery revision, observation time, Job and pod UIDs, status, message, and exit code here.
+
+Healthy scheduled Jobs exit before recovery. They cannot prove the failure paths. The offline test covers those paths; this task did not rerun it.
+
+### Historical failed-pod UID checklist
+
+- [ ] `snapcast-watchdog-29915080-lws8m`: `f7cb0d5f-cbe9-4fb8-b44f-f2674cd4efba`.
+- [ ] `snapcast-watchdog-29917474-whkcc`: `8385991c-0311-4c86-968b-14a38132c7a7`.
+
+Compare exact UIDs if the pods remain. Record any absence or mismatch; do not treat a reused name as the original pod. Do not delete these pods during verification.
+
+No test Job, restart, induced failure, notification, or forced reconciliation is authorized for these checks. Leave live delivery verification **PENDING** until the read-only checks have recorded the normal GitOps delivery.
diff --git a/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-devon-1.md b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-devon-1.md
new file mode 100644
index 00000000..0fcfc116
--- /dev/null
+++ b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-devon-1.md
@@ -0,0 +1,17 @@
+# Task 1 adversarial evidence
+
+Eight independently mutated scripts passed all seven tests in isolated copies. No canonical production writes.
+
+Wrong implementations: override runtime URLs; omit bearer header; use core.playback.stop; use Server.DeleteStream; skip initial Snapserver; claim healthy in failure notice; accept paused as recovery; notification timeout999999.
+
+Each runner exit0 and OK. Durations respectively13.252,16.197,16.197,16.189,14.182,16.200,16.198,16.182 seconds.
+
+Weak points:
+1. test_immediate_recovery_uses_only_mopidy - hardcoded fixture URLs ignore runtime inputs - run with different supplied endpoint URLs and assert each request uses them.
+2. test_failed_high_delivery_keeps_failure_summary - notifications omit bearer authentication - assert the exact Authorization header uses the supplied token.
+3. test_delayed_recovery_including_last_attempt_exits_successfully - a probe sends core.playback.stop instead of reading playback state - parse -d and assert the expected Mopidy RPC method.
+4. test_immediate_recovery_uses_only_mopidy - diagnostics send Server.DeleteStream instead of requesting status - parse -d and assert Server.GetStatus.
+5. test_healthy_initial_or_second_probe_does_not_restart_or_notify - initial health ignores Snapserver completely - add persistent mopidy=playing, snapserver=idle and assert restart and notification.
+6. test_failed_high_delivery_keeps_failure_summary - a failure notification falsely says Everything is healthy - capture notification bodies and assert outcome and observed states.
+7. test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe - paused playback counts as recovery - include persistent paused and assert failure after the bounded recovery window.
+8. test_failed_high_delivery_keeps_failure_summary - notification delivery uses a 999999-second timeout - assert the notification request has its intended finite --max-time.
diff --git a/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-devon-2.md b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-devon-2.md
new file mode 100644
index 00000000..80f579af
--- /dev/null
+++ b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-devon-2.md
@@ -0,0 +1,15 @@
+# Task2 adversarial evidence
+
+Eight independently mutated scripts passed all7 tests in isolated copies, each exit0/OK. Durations15.581,15.368,15.327,15.221,15.539,15.680,16.076,15.195 seconds. No canonical production writes; all14 isolated files overwritten with required placeholder.
+
+Wrong implementations: omit sleep15; Content-Type form-urlencoded; jsonrpc9.9; Snapserver timeout3600; clear token for low notifications; low message falsely reports failed recovery; print bearer token; coerce buffering to playing.
+
+Weak points:
+1. `test_initial_health_requires_both_services` - confirmation probes can run without the intended 15-second delay - assert the interval between initial checks.
+2. `test_delayed_recovery_including_last_attempt_exits_successfully` - JSON-RPC probes can declare form data - assert `Content-Type: application/json` for both services.
+3. `test_delayed_recovery_including_last_attempt_exits_successfully` - invalid JSON-RPC envelopes pass because the stub only checks methods - assert `jsonrpc == "2.0"` and request IDs.
+4. `test_immediate_recovery_uses_only_mopidy` - Snapserver diagnostics can block for 3600 seconds - assert the diagnostic request timeout.
+5. `test_immediate_recovery_uses_only_mopidy` - success notifications can omit the bearer credential - check authentication on notifications from successful recovery runs.
+6. `test_immediate_recovery_uses_only_mopidy` - success notifications can falsely report stopped playback and failed recovery - assert the reported recovery outcome and final service states.
+7. `test_failed_high_delivery_keeps_failure_summary` - stdout can disclose the bearer credential - assert the fixture token never appears in captured output or termination summaries.
+8. `test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe` - untested playback values can be accepted as playing - add an unknown state and require failed recovery.
diff --git a/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-implementation-models.json b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-implementation-models.json
new file mode 100644
index 00000000..0729f326
--- /dev/null
+++ b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-implementation-models.json
@@ -0,0 +1,111 @@
+{
+  "fingerprint": "00c58f22802d68b2a1fa6ef5ef991d06a9458537f4321471a8da38b635270f30",
+  "snapshot": {
+    "prd": "00005-radio-watchdog-recovery-window-v1.md",
+    "cycle": 1,
+    "work_start_sha": "d1f284e172e0e23c870b1cf11d3be579c3f195a0",
+    "tasks": [
+      {
+        "id": "1",
+        "attempts": [
+          {
+            "attempt": 1,
+            "actual_model": "gpt-6.1-sol",
+            "actual_provider": "openai",
+            "implementor": "codex",
+            "outcome": "completed"
+          }
+        ]
+      },
+      {
+        "id": "2",
+        "attempts": [
+          {
+            "attempt": 1,
+            "actual_model": "gpt-6.1-sol",
+            "actual_provider": "openai",
+            "implementor": "codex",
+            "outcome": "escalated"
+          },
+          {
+            "attempt": 2,
+            "actual_model": "gpt-6-astra",
+            "actual_provider": "openai",
+            "implementor": "codex",
+            "outcome": "completed"
+          }
+        ]
+      },
+      {
+        "id": "3",
+        "attempts": [
+          {
+            "attempt": 1,
+            "actual_model": "gpt-6.1-sol",
+            "actual_provider": "openai",
+            "implementor": "codex",
+            "outcome": "completed"
+          }
+        ]
+      }
+    ]
+  },
+  "evidence": [
+    {
+      "task": "1",
+      "role": "implementation",
+      "model": "gpt-6.1-sol",
+      "path": "docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-1-model.jsonl",
+      "line": 1,
+      "sha256": "17ef15be6d9262d466193ec2edd5b8fe6cbea6e9f8f987bc636ad79ab42cab88"
+    },
+    {
+      "task": "1",
+      "role": "implementation",
+      "model": "gpt-6.1-sol",
+      "path": "docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-1-tess-model.jsonl",
+      "line": 1,
+      "sha256": "18fd8f005c345821812b2f2ee11fb73a6c0e89e9212ea100364a3b5779a4648d"
+    },
+    {
+      "task": "2",
+      "role": "implementation",
+      "model": "gpt-6.1-sol",
+      "path": "docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-2-tess-model.jsonl",
+      "line": 1,
+      "sha256": "1d30cefe34b2c1be4bfa96093b0f7754cd8ac1bc97954676180733a9c1e84d85"
+    },
+    {
+      "task": "2",
+      "role": "implementation",
+      "model": "gpt-6.1-sol",
+      "path": "docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-2-tess-deadline-model.jsonl",
+      "line": 1,
+      "sha256": "5ecddcdb1edd2f24e44a720f3f1ca45c0e1e08d6b6cae67541657ae0757b1f2d"
+    },
+    {
+      "task": "2",
+      "role": "implementation",
+      "model": "gpt-6.1-sol",
+      "path": "docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-2-ivan-initial-model.jsonl",
+      "line": 1,
+      "sha256": "5255635f80b21010c606a1126f53755c902037d3ba8e42f1881e1ef816145f23"
+    },
+    {
+      "task": "2",
+      "role": "implementation",
+      "model": "gpt-6-astra",
+      "path": "docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-2-ivan-repair-model.jsonl",
+      "line": 1,
+      "sha256": "2632719a21e772d14945f2768b0e49c7e58ca697ad4e40f9b42e0cc8f651793c"
+    },
+    {
+      "task": "3",
+      "role": "implementation",
+      "model": "gpt-6.1-sol",
+      "path": "docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-3-model.jsonl",
+      "line": 1,
+      "sha256": "961705fee6fca2c7a99c88ee7b6ac88ff87e40c60239043e7c378a541468432e"
+    }
+  ]
+}
diff --git a/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-implementation-models.md b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-implementation-models.md
new file mode 100644
index 00000000..9ceaf5ae
--- /dev/null
+++ b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-implementation-models.md
@@ -0,0 +1,19 @@
+# PRD00005 implementation model audit
+
+The JSON audit binds PRD,cycle1,work_start_sha and all implementation attempts. Raw turn_context lines are copied byte-for-byte from native worker session logs, not model names mined from prompts. Their SHA-256 excludes the newline. Agent paths and original session-file paths are correlated in the build evidence. Native dispatch ledger IDs: task1 Ivan3ed56d7e/Tess7d8bd6a3; task2 Tess729f812b/deadlinef33fcdc3, Ivaneb223a63/repair719f0315; task3 Ivan0e784bd8. All logical tiers are opus; the actual models below govern routing.
+
+| Task | Native agent | Observed model/effort | Retained raw evidence | Turn ID |
+|---|---|---|---|---|
+| 1 | `/root/ivan_tests` | `gpt-6.1-sol` / high | `00005-radio-watchdog-recovery-window-v1-task-1-model.jsonl:1` | `01a24867-9033-7931-8eb5-be1957c4c648` |
+| 1 | `/root/tess_strengthen` | `gpt-6.1-sol` / high | `00005-radio-watchdog-recovery-window-v1-task-1-tess-model.jsonl:1` | `01a2486e-7bc0-7911-8149-3957c6f254b8` |
+| 2 | `/root/tess_polling` | `gpt-6.1-sol` / high | `00005-radio-watchdog-recovery-window-v1-task-2-tess-model.jsonl:1` | `01a24877-12e1-7ff0-b1fa-6f644efc5c5f` |
+| 2 | `/root/tess_deadline` | `gpt-6.1-sol` / high | `00005-radio-watchdog-recovery-window-v1-task-2-tess-deadline-model.jsonl:1` | `01a2487d-9343-7932-be2b-5bf1ad3cd5ac` |
+| 2 | `/root/ivan_polling` | `gpt-6.1-sol` / high | `00005-radio-watchdog-recovery-window-v1-task-2-ivan-initial-model.jsonl:1` | `01a2487a-a92a-7fa0-8289-b43cf91adefc` |
+| 2 | `/root/ivan_deadline` | `gpt-6-astra` / high | `00005-radio-watchdog-recovery-window-v1-task-2-ivan-repair-model.jsonl:1` | `01a2487f-2887-7ee1-99cb-5535686c2333` |
+| 3 | `/root/ivan_delivery` | `gpt-6.1-sol` / high | `00005-radio-watchdog-recovery-window-v1-task-3-model.jsonl:1` | `01a24883-e2d3-7202-8644-817eefa5e1a5` |
+
+Task1 includes both initial test authoring and strengthening. Task2 includes both test writers, initial implementation and the bounded Astra repair. Initial gpt-6.1-sol contribution remains in attempt1 with outcome escalated; final gpt-6-astra/high contribution is attempt2 completed. The trigger is the verified late-playing regression, not the opus label alone. This was the initial+one-feedback budget, not Fable. Task3 is delivery-handoff documentation, not a claim of live verification.
+
+The original implementation work starts at d1f284e1 and includes the separate test commits a5d2f705,47ee24c1,f3943ed4,5a525443, fix5dd99336 and docs8601d446. All test writers and contributing attempts are included. Devon only modified isolated disposable copies, restored them, and contributed no canonical code. The coordinator performed planning, deterministic gates and work-management writes; no application implementation. Kiro Pat was read-only. Those models are excluded from implementation provenance.
+
+Every observed contributing model is OpenAI GPT. The required fresh completion roster is Anthropic Claude Opus/xhigh for Alice,Blake,Bob across the entire change. Native Claude is quota-exhausted until10:00 Prague; use authorized Kiro/Copilot alternatives with observed Opus/xhigh evidence. Pat's Sonnet/high transport and verdict are per-task evidence only, not completion receipts. No completion lens ran in the build session.
diff --git a/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-prompt.md b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-prompt.md
new file mode 100644
index 00000000..56800934
--- /dev/null
+++ b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-prompt.md
@@ -0,0 +1,385 @@
+
+You are Pat, the per-task code reviewer. Review the single task's committed
+diff below. This review is READ-ONLY: report findings, change nothing.
+
+## Task
+
+Subject: Implement bounded radio recovery polling and retained evidence
+
+Description:
+Implement bounded radio recovery polling and retained evidence
+
+Location: /Users/bob/git/src/github.com/buvis/clusters/cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml
+
+Reuse: existing inline shell and cluster-home shell-test conventions.
+
+Contract (verbatim):
+## Functional Decomposition
+
+### Capability: Confirm recovery
+
+#### Feature: Poll Mopidy after one ordered restart
+
+- **Description**: Allow playback time to resume before raising a manual-intervention alert.
+- **Inputs**: The existing two-probe unhealthy decision and Mopidy playback RPC.
+- **Outputs**: The existing warning followed by either one recovery notification or one high-priority notification.
+- **Behavior**: Attempt snapserver restart and rollout wait first, then Mopidy restart and rollout wait, once each. Continue to Mopidy even if a snapserver command fails. Start the first recovery probe immediately after the rollout attempts. Start up to 12 probes at ten-second intervals within a 120-second window. Count request time toward the interval. Keep the existing five-second RPC timeout and stop when the window expires. Accept the first `playing`, including on the last attempt. Sample snapserver once after polling for diagnostic context. Only Mopidy decides recovery.
+
+### Capability: Explain failed recovery
+
+#### Feature: Preserve the last observation
+
+- **Description**: Make failure evidence readable after kubelet logs and ntfy messages expire.
+- **Inputs**: Result of each deployment's restart request and rollout wait, number of recovery probes, final Mopidy and snapserver states.
+- **Outputs**: One compact, human-readable termination message and log line on either recovery outcome. Keep the outcome, mopidy, snapserver, probes, snapserver_rollout and mopidy_rollout fields as space-separated key=value pairs. Add snapserver_restart and mopidy_restart for the restart request exit codes. The two rollout fields hold the wait exit codes.
+- **Behavior**: Record each command outcome separately. A successful wait cannot erase a failed restart request. Write the summary before attempting the final notification. An ntfy delivery failure still exits 1 with evidence intact. Include state and outcomes only. Kubernetes exposes the text written to `/dev/termination-log` in the terminated container status. [Kubernetes termination messages](https://kubernetes.io/docs/tasks/debug/debug-application/determine-reason-pod-failure/)
+
+## Test Strategy
+
+### Critical Scenarios
+
+- A healthy initial check, or a healthy second check, exits 0 without restarts or alerts.
+- Immediate recovery stops polling after one attempt. Recovery on the last attempt also exits 0. Both issue one warning and one low alert, including when snapserver's API is unreachable.
+- Persistent `stopped` and persistent `unreachable` each exhaust the polling window, exit 1, attempt exactly one high alert and retain the correct final observations. Use a simulated clock and five-second probe latency to verify attempt spacing, the 120-second cap and no sleep after the final attempt.
+- Exercise failed restart requests and failed rollout waits separately. Assert both deployments are attempted in order exactly once. A failed high-alert delivery leaves the original termination summary intact.
+
+## Risks
+
+- Slow RPC calls consume the Job budget. Limit polling to 120 seconds including probe time. Keep the existing 120-second rollout waits. Keep snapserver's retries outside the poll.
+- Kubernetes retains the message only while the pod record exists. Write a short summary of outcomes with no credentials, headers or raw response bodies.
+
+Details:
+Implement the deadline-aware recovery polling algorithm. Preserve schedule, resources and all unrelated behavior. Read-only tests: /Users/bob/git/src/github.com/buvis/clusters/cluster-home/tests/snapcast-watchdog.sh
+
+Acceptance criteria:
+Implement polling and capture the four rollout command outcomes in the existing inline script (depends on Phase 0). Acceptance: the shell test verifies the cases below, including command order, exact attempt limit and persisted evidence.
+
+Verify: bash cluster-home/tests/snapcast-watchdog.sh
+Add the PRD release note in CHANGELOG.md in this same fix commit, per global blocking changelog rule. Phase 2 validates the note after behavior verification. Acceptance: the entry names the radio watchdog and its retained failure message.
+
+Acceptance criteria:
+Implement polling and capture the four rollout command outcomes in the existing inline script (depends on Phase 0). Acceptance: the shell test verifies the cases below, including command order, exact attempt limit and persisted evidence.
+
+Verify: bash cluster-home/tests/snapcast-watchdog.sh
+Add the PRD release note in CHANGELOG.md in this same fix commit, per global blocking changelog rule. Phase 2 validates the note after behavior verification. Acceptance: the entry names the radio watchdog and its retained failure message.
+
+## Diff under review
+
+```diff
+diff --git a/CHANGELOG.md b/CHANGELOG.md
+index e6a8912f..fc8d6ff2 100644
+--- a/CHANGELOG.md
++++ b/CHANGELOG.md
+@@ -16,6 +16,7 @@
+
+ ### Fixed
+
++- **radio**: allow Mopidy up to two minutes to recover after watchdog restarts and retain a failure message in pod status if recovery misses the deadline
+ - **windmill**: request the TLS certificate for windmill.buvis.net instead of an old host
+ - **flux**: keep Git sync working when SSH port 22 is blocked
+ - **media**: give Byparr 2 GiB to handle Cloudflare challenges
+diff --git a/cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml b/cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml
+index a262f351..69011797 100644
+--- a/cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml
++++ b/cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml
+@@ -181,12 +181,18 @@ spec:
+                   # mopidy even if snapserver wait fails — half a recovery is worse
+                   # than full attempt because mopidy's tcpclientsink to old snapserver
+                   # is dead and won't auto-reconnect.
+-                  kubectl -n radio rollout restart deployment/snapserver || true
+-                  kubectl -n radio rollout status deployment/snapserver --timeout=120s || \
++                  kubectl -n radio rollout restart deployment/snapserver
++                  snapserver_restart=$?
++                  kubectl -n radio rollout status deployment/snapserver --timeout=120s
++                  snapserver_rollout=$?
++                  [ "$snapserver_rollout" -eq 0 ] || \
+                     echo "warn: snapserver rollout status failed (continuing anyway)"
+
+-                  kubectl -n radio rollout restart deployment/mopidy || true
+-                  kubectl -n radio rollout status deployment/mopidy --timeout=120s || \
++                  kubectl -n radio rollout restart deployment/mopidy
++                  mopidy_restart=$?
++                  kubectl -n radio rollout status deployment/mopidy --timeout=120s
++                  mopidy_rollout=$?
++                  [ "$mopidy_rollout" -eq 0 ] || \
+                     echo "warn: mopidy rollout status failed (continuing anyway)"
+
+                   # Give mopidy time to reconnect to snapserver and start playback
+@@ -194,12 +200,30 @@ spec:
+                   # Recovery success criterion: mopidy reports "playing".
+                   # We don't require snapserver=playing because snapserver's HTTP API
+                   # is unreliable and would cause false "did not recover" outcomes.
+-                  sleep 30
+-                  m_after=$(probe_mopidy)
++                  recovery_start=$(date +%s)
++                  recovery_deadline=$((recovery_start + 120))
++                  probes=0
++                  while :; do
++                    m_after=$(probe_mopidy)
++                    probes=$((probes + 1))
++                    now=$(date +%s)
++                    [ "$m_after" = "playing" ] && break
++                    [ "$probes" -ge 12 ] && break
++                    [ "$now" -ge "$recovery_deadline" ] && break
++                    delay=$((recovery_start + probes * 10 - now))
++                    [ "$delay" -gt 0 ] && sleep "$delay"
++                    [ "$(date +%s)" -ge "$recovery_deadline" ] && break
++                  done
+                   ss_after=$(probe_snapserver)
+                   echo "after restart: mopidy=$m_after snapserver=$ss_after"
+
+-                  if [ "$m_after" = "playing" ]; then
++                  outcome=failed
++                  [ "$m_after" = "playing" ] && [ "$now" -le "$recovery_deadline" ] && outcome=recovered
++                  summary="outcome=$outcome mopidy=$m_after snapserver=$ss_after probes=$probes snapserver_restart=$snapserver_restart snapserver_rollout=$snapserver_rollout mopidy_restart=$mopidy_restart mopidy_rollout=$mopidy_rollout"
++                  echo "$summary" > /dev/termination-log
++                  echo "$summary"
++
++                  if [ "$outcome" = "recovered" ]; then
+                     notify "snapcast-watchdog" "low" "white_check_mark,radio" \
+                       "Recovered. Mopidy=playing, snapserver=$ss_after."
+                     exit 0
+diff --git a/cluster-home/tests/snapcast-watchdog.sh b/cluster-home/tests/snapcast-watchdog.sh
+index 2d02a586..8bd5d70b 100644
+--- a/cluster-home/tests/snapcast-watchdog.sh
++++ b/cluster-home/tests/snapcast-watchdog.sh
+@@ -72,10 +72,14 @@ elif name == "kubectl":
+     sys.exit(config.get(key, 0))
+ elif name == "curl":
+     url = args[-1]
+-    event("request", url=url)
+     recovery = (root / "recovery_start").exists()
+     data = next((args[i + 1] for i, value in enumerate(args)
+                  if value in ("-d", "--data", "--data-raw")), "")
++    headers = [args[i + 1] for i, value in enumerate(args) if value in ("-H", "--header")]
++    timeout = args[args.index("--max-time") + 1] if "--max-time" in args else None
++    rpc = json.loads(data) if url in (config["endpoints"]["mopidy"],
++                                         config["endpoints"]["snapserver"]) else None
++    event("request", url=url, headers=headers, timeout=timeout, rpc=rpc)
+     if url == config["endpoints"]["mopidy"]:
+         assert args[args.index("--max-time") + 1] == "5", args
+         key = "recovery" if recovery else "initial"
+@@ -100,12 +104,13 @@ elif name == "curl":
+         if not body:
+             sys.exit(7)
+     elif url == config["endpoints"]["notify"]:
+-        headers = [args[i + 1] for i, value in enumerate(args) if value == "-H"]
+         priority = next(value.split(": ", 1)[1] for value in headers
+                         if value.startswith("Priority: "))
+         summary = root / "termination-log"
+-        timeout = args[args.index("--max-time") + 1] if "--max-time" in args else None
++        authenticated = [header for header in headers if header.lower().startswith("authorization:")]
++        authenticated = authenticated == ["Authorization: Bearer " + config["token"]]
+         event("notify", priority=priority, headers=headers, body=data, timeout=timeout,
++              authenticated=authenticated,
+               summary=summary.read_text() if summary.exists() else "")
+         if priority == "high" and config.get("fail_high", False):
+             sys.exit(22)
+@@ -156,8 +161,14 @@ class WatchdogTests(unittest.TestCase):
+                          NTFY_URL=config["endpoints"]["notify"], NTFY_TOKEN=config["token"]))
+             events = [json.loads(line) for line in (root / "events").read_text().splitlines()]
+             summary = root / "termination-log"
+-            return dict(code=result.returncode, output=result.stdout + result.stderr, events=events,
+-                        summary=summary.read_text() if summary.exists() else "",
++            summary = summary.read_text() if summary.exists() else ""
++            output = result.stdout + result.stderr
++            leaked = any(config["token"] in text for text in
++                         [output, summary, *(event.get("summary", "") for event in events)])
++            redact = lambda text: text.replace(config["token"], "[redacted]")
++            return dict(code=result.returncode, output=redact(output),
++                        events=json.loads(redact(json.dumps(events))), summary=redact(summary),
++                        token_leaked=leaked,
+                         end=int((root / "clock").read_text()),
+                         start=int((root / "recovery_start").read_text())
+                         if (root / "recovery_start").exists() else None)
+@@ -172,8 +183,22 @@ class WatchdogTests(unittest.TestCase):
+                           ("mopidy", "restart"), ("mopidy", "status")])
+
+     def assert_notifications(self, result, final):
+-        self.assertEqual([event["priority"] for event in self.select(result, "notify")],
+-                         ["default", final])
++        notifications = self.select(result, "notify")
++        self.assertEqual([event["priority"] for event in notifications], ["default", final])
++        for notification in notifications:
++            self.assertTrue(notification["authenticated"], "notification bearer credential missing or wrong")
++            self.assertEqual(notification["timeout"], "10")
++
++    def assert_rpc_requests(self, result):
++        for request in self.select(result, "request"):
++            if request["rpc"] is None:
++                continue
++            headers = {key.lower(): value.strip() for header in request["headers"]
++                       for key, _, value in [header.partition(":")]}
++            self.assertEqual(headers.get("content-type"), "application/json")
++            self.assertEqual(request["rpc"].get("jsonrpc"), "2.0")
++            self.assertIn("id", request["rpc"])
++            self.assertIn(type(request["rpc"]["id"]), (str, int, float, type(None)))
+
+     def assert_summary(self, result, outcome, mopidy, snapserver, probes, **statuses):
+         expected = dict(outcome=outcome, mopidy=mopidy, snapserver=snapserver, probes=str(probes),
+@@ -204,6 +229,9 @@ class WatchdogTests(unittest.TestCase):
+                 self.assertEqual(result["code"], 0, result["output"])
+                 self.assertEqual(self.select(result, "kubectl"), [])
+                 self.assertEqual(self.select(result, "notify"), [])
++                expected = [3] if len(states) == 1 else [3, 18]
++                for service in ("mopidy", "snapserver"):
++                    self.assertEqual([event["time"] for event in self.select(result, service)], expected)
+         with self.subTest(mopidy="playing", snapserver="idle"):
+             result = self.run_watchdog(initial=["playing"], snapserver="idle")
+             self.assertEqual(result["code"], 0, result["output"])
+@@ -218,6 +246,7 @@ class WatchdogTests(unittest.TestCase):
+                 self.assertEqual(result["code"], 0, "delayed recovery must succeed: " + result["output"])
+                 self.assertEqual({event["method"] for event in self.select(result, "mopidy")},
+                                  {"core.playback.get_state"})
++                self.assert_rpc_requests(result)
+                 self.assert_restarts(result)
+                 self.assert_notifications(result, "low")
+                 self.assert_polling(result, attempts, latency=5)
+@@ -235,13 +264,21 @@ class WatchdogTests(unittest.TestCase):
+                                  set(endpoints.values()))
+                 self.assertEqual({event["method"] for event in self.select(result, "snapserver")},
+                                  {"Server.GetStatus"})
++                for request in self.select(result, "request"):
++                    if request["url"] == endpoints["snapserver"]:
++                        self.assertEqual(request["timeout"], "8")
+                 self.assert_restarts(result)
+                 self.assert_notifications(result, "low")
++                body = self.select(result, "notify")[-1]["body"].lower()
++                self.assertIn("playing", body)
++                self.assertIn(snapserver, body)
++                self.assertRegex(body, r"recover(?:ed|y.*success)|resum(?:ed|ing)|restored")
++                self.assertNotRegex(body, r"not\s+recover|recovery\s+fail|\bstopped\b")
+                 self.assert_polling(result, 1)
+                 self.assert_summary(result, "recovered", "playing", snapserver, 1)
+
+     def test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe(self):
+-        for state in ("stopped", "unreachable", "paused"):
++        for state in ("stopped", "unreachable", "paused", "buffering"):
+             with self.subTest(state=state):
+                 result = self.run_watchdog(recovery=[state], latency=5)
+                 self.assertEqual(result["code"], 1, result["output"])
+@@ -260,6 +297,19 @@ class WatchdogTests(unittest.TestCase):
+         self.assertEqual(result["end"] - result["start"], 120)
+         self.assert_summary(result, "failed", "stopped", "playing", 2)
+
++    def test_playing_observed_after_deadline_retains_failure_evidence(self):
++        # A forward clock jump crosses the deadline during the first recovery probe.
++        result = self.run_watchdog(recovery=["playing"], latency=121)
++        self.assertEqual(result["code"], 1, result["output"])
++        self.assert_restarts(result)
++        self.assert_notifications(result, "high")
++        recovery = [event for event in self.select(result, "mopidy") if event["recovery"]]
++        self.assertEqual([event["time"] - result["start"] for event in recovery], [0])
++        self.assertEqual(result["end"] - result["start"], 121)
++        self.assertEqual([event for event in self.select(result, "sleep")
++                          if event["time"] >= result["start"] + 120], [])
++        self.assert_summary(result, "failed", "playing", "playing", 1)
++
+     def test_restart_and_rollout_failures_are_kept_separate(self):
+         for field in ("snapserver_restart", "snapserver_rollout", "mopidy_restart", "mopidy_rollout"):
+             with self.subTest(field=field):
+@@ -272,14 +322,10 @@ class WatchdogTests(unittest.TestCase):
+     def test_failed_high_delivery_keeps_failure_summary(self):
+         token = "different-offline-bearer-token"
+         result = self.run_watchdog(recovery=["stopped"], fail_high=True, token=token)
++        self.assertFalse(result["token_leaked"], "bearer credential disclosed in output or termination summary")
+         self.assertEqual(result["code"], 1, result["output"])
+         self.assert_notifications(result, "high")
+         notifications = self.select(result, "notify")
+-        for notification in notifications:
+-            self.assertEqual([header for header in notification["headers"]
+-                              if header.lower().startswith("authorization:")],
+-                             ["Authorization: Bearer " + token])
+-            self.assertEqual(notification["timeout"], "10")
+         body = notifications[-1]["body"].lower()
+         self.assertIn("stopped", body)
+         self.assertIn("playing", body)
+```
+
+## Recorded verification
+
+The task's tests were run before this review. This is what they reported:
+
+Command: bash cluster-home/tests/snapcast-watchdog.sh
+exit=0
+test_delayed_recovery_including_last_attempt_exits_successfully (__main__.WatchdogTests.test_delayed_recovery_including_last_attempt_exits_successfully) ... ok
+test_expired_window_never_starts_another_probe (__main__.WatchdogTests.test_expired_window_never_starts_another_probe) ... ok
+test_failed_high_delivery_keeps_failure_summary (__main__.WatchdogTests.test_failed_high_delivery_keeps_failure_summary) ... ok
+test_immediate_recovery_uses_only_mopidy (__main__.WatchdogTests.test_immediate_recovery_uses_only_mopidy) ... ok
+test_initial_health_requires_both_services (__main__.WatchdogTests.test_initial_health_requires_both_services) ... ok
+test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe (__main__.WatchdogTests.test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe) ... ok
+test_playing_observed_after_deadline_retains_failure_evidence (__main__.WatchdogTests.test_playing_observed_after_deadline_retains_failure_evidence) ... ok
+test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) ... ok
+
+----------------------------------------------------------------------
+Ran 8 tests in 20.813s
+
+OK
+
+
+Judge only from this prompt: the diff above, the task text, and this recorded
+result. Do not read other files, run commands, or re-run the tests. What is not
+in this prompt is not evidence, and a finding you cannot ground in what is here
+is one you should not report.
+
+# Simplification Mandate (step 5.7 reviewer-prompt appendix)
+
+Append this block **verbatim** to every per-task code-reviewer prompt (see
+`SKILL.md` step 5.7). It ships inside the prompt, so it must stay
+self-contained.
+
+> Beyond bugs, actively hunt for simplification in the diff under review. For
+> every added or changed file, ask "what would make this simpler to read
+> without changing what it does?" and flag concrete behavior-preserving
+> opportunities to: reduce complexity (needless indirection, dead branches,
+> single-caller abstractions, nesting deeper than 4 levels, functions over 50
+> lines); eliminate redundancy (logic duplicated within the diff or against
+> existing code, a helper that reimplements a stdlib or existing utility);
+> improve naming (names that state intent, no opaque abbreviations); and
+> remove dead code. Follow CLAUDE.md / AGENTS.md conventions and the
+> surrounding code's style.
+>
+> Report each concrete behavior-preserving simplification as a LOW finding,
+> with file:line, the current shape, and the simpler replacement. LOW findings
+> are carried to the PRD-level review, never retried here.
+>
+> Do not over-simplify: never propose a change that trades clarity for
+> brevity, drops error handling, collapses a deliberate boundary, or removes a
+> documented invariant. Simpler means easier to read and maintain, not shorter
+> at any cost. If a change would alter behavior, it is out of scope — do not
+> flag it.
+
+
+## Reporting contract
+
+Report one finding per line, in exactly this shape:
+
+SEVERITY | file:line | issue | fix
+
+Severities are CRITICAL, HIGH, MEDIUM, LOW.
+
+Severity has a fixed meaning here, and it decides what happens next. MEDIUM is
+reserved for a correctness or security defect this diff introduces that its own
+tests do not catch: a wrong result, an unhandled error path, data loss,
+injection, secret exposure, or a missing authorization check. Style, naming,
+duplication, structure and maintainability are LOW, and so is every
+behavior-preserving simplification, whatever its size. A LOW is noted and
+carried to the PRD-level review; it is never retried in this loop.
+
+If the diff has no findings, emit the literal line:
+
+NO FINDINGS
+
+## Closure verdicts (only when the description carries a findings block)
+
+When the Description above contains a `### Findings (verbatim)` block, this is
+a rework task and each quoted finding is a claim to check. Before your findings
+lines, emit one verdict per quoted finding, in this shape:
+
+CLOSURE | resolved|unresolved | <the finding, quoted> | <one line of evidence from the diff>
+
+Judge each finding against the diff, not against the commit message and not
+against how clean the code reads. A diff that improves the file while leaving
+the quoted defect reachable is `unresolved`. Quote the line that resolves it,
+or say what still reaches the defect. Emit a verdict for every quoted finding,
+including ones you judge already fixed elsewhere.
diff --git a/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-retry.md b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-retry.md
new file mode 100644
index 00000000..bb37557f
--- /dev/null
+++ b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-retry.md
@@ -0,0 +1,5 @@
+LOW | cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:224 | The contract says to accept the first `playing`, including on the last attempt. This code marks the run `failed` and sends a high alert when Mopidy reports `playing` but `now` (read after the probe) is past the deadline. Normally a probe starts at most 110s in and ends within the 5s timeout, so this is hard to reach. If it does happen, the watchdog raises a false manual-intervention alert while Mopidy is playing. The new test `test_playing_observed_after_deadline_retains_failure_evidence` locks this behavior in. | Decide whether this deliberate stricter rule is wanted. If not, drop `[ "$now" -le "$recovery_deadline" ]` and its test. If it is wanted, add a comment saying why a late `playing` counts as failure.
+
+LOW | cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:224 | The outcome check reuses the loop variable `now` after the loop. That couples it to the last iteration and is easy to break with a later edit. | Assign a clearly named variable such as `last_probe_end=$now` inside the loop, or compute the late-observation flag in the loop before `break`.
+
+LOW | cluster-home/tests/snapcast-watchdog.sh:1 | The task lists this test file as read-only, but the commit changes it. It adds `assert_rpc_requests`, a token-leak check and a new late-`playing` test, and it moves the per-notification auth and timeout assertions into `assert_notifications`. No assertion is removed, but the edit breaks the stated scope. | Confirm that the Phase 0 owner approved these test edits. If not, move them to a separate commit or phase.
diff --git a/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-retry.transport.json b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-retry.transport.json
new file mode 100644
index 00000000..80343f91
--- /dev/null
+++ b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-retry.transport.json
@@ -0,0 +1,15 @@
+{
+  "ok": true,
+  "backend": "kiro",
+  "models": [
+    "claude-sonnet-5.5"
+  ],
+  "efforts": [
+    "high"
+  ],
+  "session": "sess_a83c69e6-988e-4e72-bf32-68753d58e38a",
+  "raw": "/Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-retry.jsonl",
+  "error": "MCP server \"calcard\" failed to connect: Connection closed",
+  "permission_denied": false,
+  "source_required_effort": "high"
+}
diff --git a/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-transport.json b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-transport.json
new file mode 100644
index 00000000..67057a45
--- /dev/null
+++ b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-transport.json
@@ -0,0 +1,14 @@
+{
+  "ok": false,
+  "backend": "kiro",
+  "models": [
+    "claude-sonnet-5.5"
+  ],
+  "efforts": [
+    "high"
+  ],
+  "session": "sess_41295a1a-06a4-4a26-a26a-22ba0c4ad1d1",
+  "raw": "/Users/bob/git/src/github.com/buvis/clusters/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat-38bbe0e9382f41a0b716cc885d1529e8.jsonl",
+  "error": "review model/effort evidence does not match requested route",
+  "permission_denied": false
+}
diff --git a/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat.md b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat.md
new file mode 100644
index 00000000..2b066ce5
--- /dev/null
+++ b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-pat.md
@@ -0,0 +1,5 @@
+LOW | cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:~219 | The outcome rule `[ "$m_after" = "playing" ] && [ "$now" -le "$recovery_deadline" ]` turns a first `playing` observation into `failed` and a high alert when the clock passes the deadline during that probe. The contract says to accept the first `playing`. The 5-second curl timeout makes this reachable only through a clock jump, so it is an edge case. The new test `test_playing_observed_after_deadline_retains_failure_evidence` locks in the stricter reading. | Decide which reading is intended. Either drop the `$now` check and the test, or record the stricter reading in the contract. The result would be a "failed" alert that reports `mopidy=playing`.
+
+LOW | cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:~212 | The `[ "$now" -ge "$recovery_deadline" ] && break` check before the sleep duplicates the check after the sleep. When `now` is at or past the deadline, `delay` is already ≤ 0 for probes ≤ 11, so the pre-sleep check is behavior-preserving to remove. After the sleep, `now` is stale, so the post-sleep check is the only one that uses a fresh clock. | Remove the pre-sleep deadline check. The `delay > 0` guard and the post-sleep `date` check already cover it. Alternatively, refresh `now` once after the sleep and keep a single deadline check.
+
+LOW | cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml:~196 | The comment "Give mopidy time to reconnect…" still sits above the new loop, but the fixed `sleep 30` it described is gone. | Reword the comment to describe the polling window: up to 12 probes at 10-second spacing within 120 seconds.
diff --git a/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-red.txt b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-red.txt
new file mode 100644
index 00000000..53b7db8c
--- /dev/null
+++ b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-red.txt
@@ -0,0 +1,193 @@
+test_delayed_recovery_including_last_attempt_exits_successfully (__main__.WatchdogTests.test_delayed_recovery_including_last_attempt_exits_successfully) ...
+  test_delayed_recovery_including_last_attempt_exits_successfully (__main__.WatchdogTests.test_delayed_recovery_including_last_attempt_exits_successfully) (attempts=3, snapserver='playing') ... FAIL
+  test_delayed_recovery_including_last_attempt_exits_successfully (__main__.WatchdogTests.test_delayed_recovery_including_last_attempt_exits_successfully) (attempts=12, snapserver='playing') ... FAIL
+  test_delayed_recovery_including_last_attempt_exits_successfully (__main__.WatchdogTests.test_delayed_recovery_including_last_attempt_exits_successfully) (attempts=12, snapserver='unreachable') ... FAIL
+test_expired_window_never_starts_another_probe (__main__.WatchdogTests.test_expired_window_never_starts_another_probe) ... FAIL
+test_failed_high_delivery_keeps_failure_summary (__main__.WatchdogTests.test_failed_high_delivery_keeps_failure_summary) ... FAIL
+test_healthy_initial_or_second_probe_does_not_restart_or_notify (__main__.WatchdogTests.test_healthy_initial_or_second_probe_does_not_restart_or_notify) ... ok
+test_immediate_recovery_uses_only_mopidy (__main__.WatchdogTests.test_immediate_recovery_uses_only_mopidy) ...
+  test_immediate_recovery_uses_only_mopidy (__main__.WatchdogTests.test_immediate_recovery_uses_only_mopidy) (snapserver='unreachable') ... FAIL
+  test_immediate_recovery_uses_only_mopidy (__main__.WatchdogTests.test_immediate_recovery_uses_only_mopidy) (snapserver='idle') ... FAIL
+test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe (__main__.WatchdogTests.test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe) ...
+  test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe (__main__.WatchdogTests.test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe) (state='stopped') ... FAIL
+  test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe (__main__.WatchdogTests.test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe) (state='unreachable') ... FAIL
+test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) ...
+  test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) (field='snapserver_restart') ... FAIL
+  test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) (field='snapserver_rollout') ... FAIL
+  test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) (field='mopidy_restart') ... FAIL
+  test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) (field='mopidy_rollout') ... FAIL
+
+======================================================================
+FAIL: test_delayed_recovery_including_last_attempt_exits_successfully (__main__.WatchdogTests.test_delayed_recovery_including_last_attempt_exits_successfully) (attempts=3, snapserver='playing')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 198, in test_delayed_recovery_including_last_attempt_exits_successfully
+AssertionError: 1 != 0 : delayed recovery must succeed: probe1:
+  mopidy=stopped  snapserver=playing
+probe2:
+  mopidy=stopped  snapserver=playing
+unhealthy in 2 probes (mopidy: stopped->stopped, snapserver: playing->playing), restarting
+ntfy: sent (default) -- Stream stuck (mopidy: stopped→stopped, snapserver: playing→playing). Restarting snapserver, then mopidy.
+after restart: mopidy=stopped snapserver=playing
+ntfy: sent (high) -- Restart did not recover (mopidy=stopped, snapserver=playing). Manual intervention needed.
+[probe_snapserver] attempt 1 rc=0 HTTP=200 BYTES=60 TIME=0 file_bytes=60 err:
+[probe_snapserver] attempt 1 rc=0 HTTP=200 BYTES=60 TIME=0 file_bytes=60 err:
+[probe_snapserver] attempt 1 rc=0 HTTP=200 BYTES=60 TIME=0 file_bytes=60 err:
+
+
+======================================================================
+FAIL: test_delayed_recovery_including_last_attempt_exits_successfully (__main__.WatchdogTests.test_delayed_recovery_including_last_attempt_exits_successfully) (attempts=12, snapserver='playing')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 198, in test_delayed_recovery_including_last_attempt_exits_successfully
+AssertionError: 1 != 0 : delayed recovery must succeed: probe1:
+  mopidy=stopped  snapserver=playing
+probe2:
+  mopidy=stopped  snapserver=playing
+unhealthy in 2 probes (mopidy: stopped->stopped, snapserver: playing->playing), restarting
+ntfy: sent (default) -- Stream stuck (mopidy: stopped→stopped, snapserver: playing→playing). Restarting snapserver, then mopidy.
+after restart: mopidy=stopped snapserver=playing
+ntfy: sent (high) -- Restart did not recover (mopidy=stopped, snapserver=playing). Manual intervention needed.
+[probe_snapserver] attempt 1 rc=0 HTTP=200 BYTES=60 TIME=0 file_bytes=60 err:
+[probe_snapserver] attempt 1 rc=0 HTTP=200 BYTES=60 TIME=0 file_bytes=60 err:
+[probe_snapserver] attempt 1 rc=0 HTTP=200 BYTES=60 TIME=0 file_bytes=60 err:
+
+
+======================================================================
+FAIL: test_delayed_recovery_including_last_attempt_exits_successfully (__main__.WatchdogTests.test_delayed_recovery_including_last_attempt_exits_successfully) (attempts=12, snapserver='unreachable')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 198, in test_delayed_recovery_including_last_attempt_exits_successfully
+AssertionError: 1 != 0 : delayed recovery must succeed: probe1:
+  mopidy=stopped  snapserver=unreachable
+probe2:
+  mopidy=stopped  snapserver=unreachable
+unhealthy in 2 probes (mopidy: stopped->stopped, snapserver: unreachable->unreachable), restarting
+ntfy: sent (default) -- Stream stuck (mopidy: stopped→stopped, snapserver: unreachable→unreachable). Restarting snapserver, then mopidy.
+after restart: mopidy=stopped snapserver=unreachable
+ntfy: sent (high) -- Restart did not recover (mopidy=stopped, snapserver=unreachable). Manual intervention needed.
+[probe_snapserver] attempt 1 rc=7 HTTP=200 BYTES=0 TIME=0 file_bytes=0 err:
+[probe_snapserver] attempt 2 rc=7 HTTP=200 BYTES=0 TIME=0 file_bytes=0 err:
+[probe_snapserver] attempt 3 rc=7 HTTP=200 BYTES=0 TIME=0 file_bytes=0 err:
+[probe_snapserver] attempt 1 rc=7 HTTP=200 BYTES=0 TIME=0 file_bytes=0 err:
+[probe_snapserver] attempt 2 rc=7 HTTP=200 BYTES=0 TIME=0 file_bytes=0 err:
+[probe_snapserver] attempt 3 rc=7 HTTP=200 BYTES=0 TIME=0 file_bytes=0 err:
+[probe_snapserver] attempt 1 rc=7 HTTP=200 BYTES=0 TIME=0 file_bytes=0 err:
+[probe_snapserver] attempt 2 rc=7 HTTP=200 BYTES=0 TIME=0 file_bytes=0 err:
+[probe_snapserver] attempt 3 rc=7 HTTP=200 BYTES=0 TIME=0 file_bytes=0 err:
+
+
+======================================================================
+FAIL: test_expired_window_never_starts_another_probe (__main__.WatchdogTests.test_expired_window_never_starts_another_probe)
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 230, in test_expired_window_never_starts_another_probe
+AssertionError: Lists differ: [30] != [0, 60]
+
+First differing element 0:
+30
+0
+
+Second list contains 1 additional elements.
+First extra element 1:
+60
+
+- [30]
++ [0, 60]
+
+======================================================================
+FAIL: test_failed_high_delivery_keeps_failure_summary (__main__.WatchdogTests.test_failed_high_delivery_keeps_failure_summary)
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 247, in test_failed_high_delivery_keeps_failure_summary
+  File "<stdin>", line 168, in assert_summary
+AssertionError: '' is not true : termination summary missing
+
+======================================================================
+FAIL: test_immediate_recovery_uses_only_mopidy (__main__.WatchdogTests.test_immediate_recovery_uses_only_mopidy) (snapserver='unreachable')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 211, in test_immediate_recovery_uses_only_mopidy
+  File "<stdin>", line 178, in assert_polling
+AssertionError: Lists differ: [30] != [0]
+
+First differing element 0:
+30
+0
+
+- [30]
+?  -
+
++ [0]
+
+======================================================================
+FAIL: test_immediate_recovery_uses_only_mopidy (__main__.WatchdogTests.test_immediate_recovery_uses_only_mopidy) (snapserver='idle')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 211, in test_immediate_recovery_uses_only_mopidy
+  File "<stdin>", line 178, in assert_polling
+AssertionError: Lists differ: [30] != [0]
+
+First differing element 0:
+30
+0
+
+- [30]
+?  -
+
++ [0]
+
+======================================================================
+FAIL: test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe (__main__.WatchdogTests.test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe) (state='stopped')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 221, in test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe
+  File "<stdin>", line 177, in assert_polling
+AssertionError: 1 != 12
+
+======================================================================
+FAIL: test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe (__main__.WatchdogTests.test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe) (state='unreachable')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 221, in test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe
+  File "<stdin>", line 177, in assert_polling
+AssertionError: 1 != 12
+
+======================================================================
+FAIL: test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) (field='snapserver_restart')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 241, in test_restart_and_rollout_failures_are_kept_separate
+  File "<stdin>", line 168, in assert_summary
+AssertionError: '' is not true : termination summary missing
+
+======================================================================
+FAIL: test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) (field='snapserver_rollout')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 241, in test_restart_and_rollout_failures_are_kept_separate
+  File "<stdin>", line 168, in assert_summary
+AssertionError: '' is not true : termination summary missing
+
+======================================================================
+FAIL: test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) (field='mopidy_restart')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 241, in test_restart_and_rollout_failures_are_kept_separate
+  File "<stdin>", line 168, in assert_summary
+AssertionError: '' is not true : termination summary missing
+
+======================================================================
+FAIL: test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) (field='mopidy_rollout')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 241, in test_restart_and_rollout_failures_are_kept_separate
+  File "<stdin>", line 168, in assert_summary
+AssertionError: '' is not true : termination summary missing
+
+----------------------------------------------------------------------
+Ran 7 tests in 8.028s
+
+FAILED (failures=13)
+
+exit=1
diff --git a/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-2-green.txt b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-2-green.txt
new file mode 100644
index 00000000..819af21c
--- /dev/null
+++ b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-2-green.txt
@@ -0,0 +1,15 @@
+test_delayed_recovery_including_last_attempt_exits_successfully (__main__.WatchdogTests.test_delayed_recovery_including_last_attempt_exits_successfully) ... ok
+test_expired_window_never_starts_another_probe (__main__.WatchdogTests.test_expired_window_never_starts_another_probe) ... ok
+test_failed_high_delivery_keeps_failure_summary (__main__.WatchdogTests.test_failed_high_delivery_keeps_failure_summary) ... ok
+test_immediate_recovery_uses_only_mopidy (__main__.WatchdogTests.test_immediate_recovery_uses_only_mopidy) ... ok
+test_initial_health_requires_both_services (__main__.WatchdogTests.test_initial_health_requires_both_services) ... ok
+test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe (__main__.WatchdogTests.test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe) ... ok
+test_playing_observed_after_deadline_retains_failure_evidence (__main__.WatchdogTests.test_playing_observed_after_deadline_retains_failure_evidence) ... ok
+test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) ... ok
+
+----------------------------------------------------------------------
+Ran 8 tests in 20.813s
+
+OK
+
+exit=0
diff --git a/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-2-red.txt b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-2-red.txt
new file mode 100644
index 00000000..788b17bb
--- /dev/null
+++ b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-task-2-red.txt
@@ -0,0 +1,211 @@
+test_delayed_recovery_including_last_attempt_exits_successfully (__main__.WatchdogTests.test_delayed_recovery_including_last_attempt_exits_successfully) ...
+  test_delayed_recovery_including_last_attempt_exits_successfully (__main__.WatchdogTests.test_delayed_recovery_including_last_attempt_exits_successfully) (attempts=3, snapserver='playing') ... FAIL
+  test_delayed_recovery_including_last_attempt_exits_successfully (__main__.WatchdogTests.test_delayed_recovery_including_last_attempt_exits_successfully) (attempts=12, snapserver='playing') ... FAIL
+  test_delayed_recovery_including_last_attempt_exits_successfully (__main__.WatchdogTests.test_delayed_recovery_including_last_attempt_exits_successfully) (attempts=12, snapserver='unreachable') ... FAIL
+test_expired_window_never_starts_another_probe (__main__.WatchdogTests.test_expired_window_never_starts_another_probe) ... FAIL
+test_failed_high_delivery_keeps_failure_summary (__main__.WatchdogTests.test_failed_high_delivery_keeps_failure_summary) ... FAIL
+test_immediate_recovery_uses_only_mopidy (__main__.WatchdogTests.test_immediate_recovery_uses_only_mopidy) ...
+  test_immediate_recovery_uses_only_mopidy (__main__.WatchdogTests.test_immediate_recovery_uses_only_mopidy) (snapserver='unreachable') ... FAIL
+  test_immediate_recovery_uses_only_mopidy (__main__.WatchdogTests.test_immediate_recovery_uses_only_mopidy) (snapserver='idle') ... FAIL
+test_initial_health_requires_both_services (__main__.WatchdogTests.test_initial_health_requires_both_services) ... ok
+test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe (__main__.WatchdogTests.test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe) ...
+  test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe (__main__.WatchdogTests.test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe) (state='stopped') ... FAIL
+  test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe (__main__.WatchdogTests.test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe) (state='unreachable') ... FAIL
+  test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe (__main__.WatchdogTests.test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe) (state='paused') ... FAIL
+  test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe (__main__.WatchdogTests.test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe) (state='buffering') ... FAIL
+test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) ...
+  test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) (field='snapserver_restart') ... FAIL
+  test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) (field='snapserver_rollout') ... FAIL
+  test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) (field='mopidy_restart') ... FAIL
+  test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) (field='mopidy_rollout') ... FAIL
+
+======================================================================
+FAIL: test_delayed_recovery_including_last_attempt_exits_successfully (__main__.WatchdogTests.test_delayed_recovery_including_last_attempt_exits_successfully) (attempts=3, snapserver='playing')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 241, in test_delayed_recovery_including_last_attempt_exits_successfully
+AssertionError: 1 != 0 : delayed recovery must succeed: probe1:
+  mopidy=stopped  snapserver=playing
+probe2:
+  mopidy=stopped  snapserver=playing
+unhealthy in 2 probes (mopidy: stopped->stopped, snapserver: playing->playing), restarting
+ntfy: sent (default) -- Stream stuck (mopidy: stopped→stopped, snapserver: playing→playing). Restarting snapserver, then mopidy.
+after restart: mopidy=stopped snapserver=playing
+ntfy: sent (high) -- Restart did not recover (mopidy=stopped, snapserver=playing). Manual intervention needed.
+[probe_snapserver] attempt 1 rc=0 HTTP=200 BYTES=60 TIME=0 file_bytes=60 err:
+[probe_snapserver] attempt 1 rc=0 HTTP=200 BYTES=60 TIME=0 file_bytes=60 err:
+[probe_snapserver] attempt 1 rc=0 HTTP=200 BYTES=60 TIME=0 file_bytes=60 err:
+
+
+======================================================================
+FAIL: test_delayed_recovery_including_last_attempt_exits_successfully (__main__.WatchdogTests.test_delayed_recovery_including_last_attempt_exits_successfully) (attempts=12, snapserver='playing')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 241, in test_delayed_recovery_including_last_attempt_exits_successfully
+AssertionError: 1 != 0 : delayed recovery must succeed: probe1:
+  mopidy=stopped  snapserver=playing
+probe2:
+  mopidy=stopped  snapserver=playing
+unhealthy in 2 probes (mopidy: stopped->stopped, snapserver: playing->playing), restarting
+ntfy: sent (default) -- Stream stuck (mopidy: stopped→stopped, snapserver: playing→playing). Restarting snapserver, then mopidy.
+after restart: mopidy=stopped snapserver=playing
+ntfy: sent (high) -- Restart did not recover (mopidy=stopped, snapserver=playing). Manual intervention needed.
+[probe_snapserver] attempt 1 rc=0 HTTP=200 BYTES=60 TIME=0 file_bytes=60 err:
+[probe_snapserver] attempt 1 rc=0 HTTP=200 BYTES=60 TIME=0 file_bytes=60 err:
+[probe_snapserver] attempt 1 rc=0 HTTP=200 BYTES=60 TIME=0 file_bytes=60 err:
+
+
+======================================================================
+FAIL: test_delayed_recovery_including_last_attempt_exits_successfully (__main__.WatchdogTests.test_delayed_recovery_including_last_attempt_exits_successfully) (attempts=12, snapserver='unreachable')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 241, in test_delayed_recovery_including_last_attempt_exits_successfully
+AssertionError: 1 != 0 : delayed recovery must succeed: probe1:
+  mopidy=stopped  snapserver=unreachable
+probe2:
+  mopidy=stopped  snapserver=unreachable
+unhealthy in 2 probes (mopidy: stopped->stopped, snapserver: unreachable->unreachable), restarting
+ntfy: sent (default) -- Stream stuck (mopidy: stopped→stopped, snapserver: unreachable→unreachable). Restarting snapserver, then mopidy.
+after restart: mopidy=stopped snapserver=unreachable
+ntfy: sent (high) -- Restart did not recover (mopidy=stopped, snapserver=unreachable). Manual intervention needed.
+[probe_snapserver] attempt 1 rc=7 HTTP=200 BYTES=0 TIME=0 file_bytes=0 err:
+[probe_snapserver] attempt 2 rc=7 HTTP=200 BYTES=0 TIME=0 file_bytes=0 err:
+[probe_snapserver] attempt 3 rc=7 HTTP=200 BYTES=0 TIME=0 file_bytes=0 err:
+[probe_snapserver] attempt 1 rc=7 HTTP=200 BYTES=0 TIME=0 file_bytes=0 err:
+[probe_snapserver] attempt 2 rc=7 HTTP=200 BYTES=0 TIME=0 file_bytes=0 err:
+[probe_snapserver] attempt 3 rc=7 HTTP=200 BYTES=0 TIME=0 file_bytes=0 err:
+[probe_snapserver] attempt 1 rc=7 HTTP=200 BYTES=0 TIME=0 file_bytes=0 err:
+[probe_snapserver] attempt 2 rc=7 HTTP=200 BYTES=0 TIME=0 file_bytes=0 err:
+[probe_snapserver] attempt 3 rc=7 HTTP=200 BYTES=0 TIME=0 file_bytes=0 err:
+
+
+======================================================================
+FAIL: test_expired_window_never_starts_another_probe (__main__.WatchdogTests.test_expired_window_never_starts_another_probe)
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 291, in test_expired_window_never_starts_another_probe
+AssertionError: Lists differ: [30] != [0, 60]
+
+First differing element 0:
+30
+0
+
+Second list contains 1 additional elements.
+First extra element 1:
+60
+
+- [30]
++ [0, 60]
+
+======================================================================
+FAIL: test_failed_high_delivery_keeps_failure_summary (__main__.WatchdogTests.test_failed_high_delivery_keeps_failure_summary)
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 315, in test_failed_high_delivery_keeps_failure_summary
+  File "<stdin>", line 203, in assert_summary
+AssertionError: '' is not true : termination summary missing
+
+======================================================================
+FAIL: test_immediate_recovery_uses_only_mopidy (__main__.WatchdogTests.test_immediate_recovery_uses_only_mopidy) (snapserver='unreachable')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 272, in test_immediate_recovery_uses_only_mopidy
+  File "<stdin>", line 213, in assert_polling
+AssertionError: Lists differ: [30] != [0]
+
+First differing element 0:
+30
+0
+
+- [30]
+?  -
+
++ [0]
+
+======================================================================
+FAIL: test_immediate_recovery_uses_only_mopidy (__main__.WatchdogTests.test_immediate_recovery_uses_only_mopidy) (snapserver='idle')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 272, in test_immediate_recovery_uses_only_mopidy
+  File "<stdin>", line 213, in assert_polling
+AssertionError: Lists differ: [30] != [0]
+
+First differing element 0:
+30
+0
+
+- [30]
+?  -
+
++ [0]
+
+======================================================================
+FAIL: test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe (__main__.WatchdogTests.test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe) (state='stopped')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 282, in test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe
+  File "<stdin>", line 212, in assert_polling
+AssertionError: 1 != 12
+
+======================================================================
+FAIL: test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe (__main__.WatchdogTests.test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe) (state='unreachable')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 282, in test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe
+  File "<stdin>", line 212, in assert_polling
+AssertionError: 1 != 12
+
+======================================================================
+FAIL: test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe (__main__.WatchdogTests.test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe) (state='paused')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 282, in test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe
+  File "<stdin>", line 212, in assert_polling
+AssertionError: 1 != 12
+
+======================================================================
+FAIL: test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe (__main__.WatchdogTests.test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe) (state='buffering')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 282, in test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe
+  File "<stdin>", line 212, in assert_polling
+AssertionError: 1 != 12
+
+======================================================================
+FAIL: test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) (field='snapserver_restart')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 302, in test_restart_and_rollout_failures_are_kept_separate
+  File "<stdin>", line 203, in assert_summary
+AssertionError: '' is not true : termination summary missing
+
+======================================================================
+FAIL: test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) (field='snapserver_rollout')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 302, in test_restart_and_rollout_failures_are_kept_separate
+  File "<stdin>", line 203, in assert_summary
+AssertionError: '' is not true : termination summary missing
+
+======================================================================
+FAIL: test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) (field='mopidy_restart')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 302, in test_restart_and_rollout_failures_are_kept_separate
+  File "<stdin>", line 203, in assert_summary
+AssertionError: '' is not true : termination summary missing
+
+======================================================================
+FAIL: test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) (field='mopidy_rollout')
+----------------------------------------------------------------------
+Traceback (most recent call last):
+  File "<stdin>", line 302, in test_restart_and_rollout_failures_are_kept_separate
+  File "<stdin>", line 203, in assert_summary
+AssertionError: '' is not true : termination summary missing
+
+----------------------------------------------------------------------
+Ran 7 tests in 8.965s
+
+FAILED (failures=15)
+
+exit=1
diff --git a/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-verification-runner.txt b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-verification-runner.txt
new file mode 100644
index 00000000..20a0e8c4
--- /dev/null
+++ b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-verification-runner.txt
@@ -0,0 +1,31 @@
+import re
+import subprocess
+import sys
+commands = [
+    ["bash", "cluster-home/tests/snapcast-watchdog.sh"],
+    ["bash", "cluster-home/tests/qbittorrent-port.sh"],
+    ["bash", "cluster-home/tests/vpn-private-keys.sh"],
+]
+failed = 0
+passed = 0
+skipped = 0
+for index, command in enumerate(commands):
+    result = subprocess.run(command, capture_output=True, text=True, errors="replace", timeout=600)
+    output = result.stdout + result.stderr
+    print("COMMAND: " + " ".join(command), flush=True)
+    print(output, end="", flush=True)
+    print("COMMAND_EXIT: " + str(result.returncode), flush=True)
+    if index == 0:
+        count = re.search(r"Ran (\d+) tests?", output)
+        if count is None:
+            print("Cannot parse unittest test count", flush=True)
+            failed += 1
+        elif result.returncode == 0:
+            passed = int(count.group(1))
+        else:
+            failed += 1
+    elif result.returncode != 0:
+        failed += 1
+exit_code = int(failed > 0)
+print(f"PASS {passed} FAIL {failed} SKIP {skipped} EXIT {exit_code}", flush=True)
+sys.exit(exit_code)
diff --git a/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-verification.txt b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-verification.txt
new file mode 100644
index 00000000..14cf5633
--- /dev/null
+++ b/docs/dev/project-management/autopilot/reports/00005-radio-watchdog-recovery-window-v1-verification.txt
@@ -0,0 +1,20 @@
+COMMAND: bash cluster-home/tests/snapcast-watchdog.sh
+test_delayed_recovery_including_last_attempt_exits_successfully (__main__.WatchdogTests.test_delayed_recovery_including_last_attempt_exits_successfully) ... ok
+test_expired_window_never_starts_another_probe (__main__.WatchdogTests.test_expired_window_never_starts_another_probe) ... ok
+test_failed_high_delivery_keeps_failure_summary (__main__.WatchdogTests.test_failed_high_delivery_keeps_failure_summary) ... ok
+test_immediate_recovery_uses_only_mopidy (__main__.WatchdogTests.test_immediate_recovery_uses_only_mopidy) ... ok
+test_initial_health_requires_both_services (__main__.WatchdogTests.test_initial_health_requires_both_services) ... ok
+test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe (__main__.WatchdogTests.test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe) ... ok
+test_playing_observed_after_deadline_retains_failure_evidence (__main__.WatchdogTests.test_playing_observed_after_deadline_retains_failure_evidence) ... ok
+test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) ... ok
+
+----------------------------------------------------------------------
+Ran 8 tests in 22.094s
+
+OK
+COMMAND_EXIT: 0
+COMMAND: bash cluster-home/tests/qbittorrent-port.sh
+COMMAND_EXIT: 0
+COMMAND: bash cluster-home/tests/vpn-private-keys.sh
+COMMAND_EXIT: 0
+PASS 8 FAIL 0 SKIP 0 EXIT 0


## CONTEXT PACK (inlined)
Portfolio freshness: NOT refreshed this cycle (current repo only)

8 changed symbol(s) omitted (beyond the 40-symbol cap).

## Similar code

- clusters:/Users/bob/git/src/github.com/buvis/clusters/cluster-home/tests/vpn-private-keys.sh:1-13
  #!/usr/bin/env bash
set -euo pipefail

ops="$(dirname "$0")/../operations"

# WireGuard keys must come from a Secret, never sit as a literal in the pod spec.
yq --exit-status '
  .spec.values.controllers.main.containers.gluetun.env.WIREGUARD_PRIVATE_KEY.valueFrom.secretKeyRef.name == "vpn-gateway-wireguard"
' "$ops/vpn/vpn-gateway/helmrelease.yaml" >/dev/null

yq --exit-status '
  .spec.values.controllers.qbittorrent.containers.gluetun.env.WIREGUARD_PRIVATE_KEY.valueFrom.secretKeyRef.name == "qbittorrent-wireguard"
' "$ops/media/qbittorrent/helmrelease.yaml" >/dev/null

- clusters:/Users/bob/git/src/github.com/buvis/clusters/cluster-home/tests/qbittorrent-port.sh:1-15
  #!/usr/bin/env bash
set -euo pipefail

manifest="$(dirname "$0")/../operations/media/qbittorrent/helmrelease.yaml"

# qBittorrent must reuse the port saved by Gluetun's forwarding hook on app restart.
yq --exit-status '
  .spec.values.controllers.qbittorrent.containers.app.env as $app_env |
  (($app_env | has("QBT_WEBUI_PORT")) and ($app_env | has("QBT_TORRENTING_PORT") | not))
' "$manifest" >/dev/null

# The Service must expose only http 8080; gluetun admits only inbound 8080.
yq --exit-status '.spec.values.service.app.ports | has("bittorrent") | not' "$manifest" >/dev/null
# The http port must stay, as the only port, on 8080.
yq --exit-status '.spec.values.service.app.ports | (((keys | length) == 1) and has("http") and (.http.port == 8080) and (.http.targetPort == 8080))' "$manifest" >/dev/null

- clusters:/Users/bob/git/src/github.com/buvis/clusters/buvisctl/adapters/cilium/cilium.py:119-129
      def _update_upgrade_compatibility(self, version):
        major_minor = ".".join(version.split(".")[:2])
        values_path = cfg.cilium.path_values

        with open(values_path) as f:
            values = yaml.safe_load(f)

        values["upgradeCompatibility"] = major_minor

        with open(values_path, "w") as f:
            yaml.dump(values, f, default_flow_style=False, sort_keys=False)

- clusters:/Users/bob/git/src/github.com/buvis/clusters/buvisctl/adapters/config/flux.py:4-24
  class FluxConfig:

    def __init__(self, config_dict):
        self.sops_key_fingerprint = config_dict.get("sops_key_fingerprint", "")
        self.url_slack_webhook = config_dict.get("url_slack_webhook", "")

        if config_dict.get("repository"):
            self.path_cluster_config = config_dict["repository"].get(
                "path_cluster_config", "")

            current_dir = os.path.basename(os.getcwd())

            if self.path_cluster_config.startswith(current_dir):
                self.path_cluster_config = self.path_cluster_config[
                    len(current_dir) + 1:]
            self.path_manifests_dir = config_dict["repository"].get(
                "dir_manifests", "")
            self.repository_owner = config_dict["repository"].get("owner", "")
            self.repository_name = config_dict["repository"].get("name", "")
            self.repository_branch = config_dict["repository"].get(
                "branch", "")

- clusters:/Users/bob/git/src/github.com/buvis/clusters/buvisctl/adapters/console/console.py:10-36
  class ConsoleAdapter:

    def __init__(self):
        self.console = Console(log_path=False)

    def success(self, message):
        self.console.print(f"{CHECKMARK} {message}")

    def failure(self, message, details=""):
        if details:
            self.console.print(
                f"{CROSSMARK} {message} \n\nDetails:\n\n {details}")
        else:
            self.console.print(f"{CROSSMARK} {message}")

    def panic(self, message, details=""):
        self.failure(message, details)
        sys.exit()

    def status(self, message):
        return self.console.status(message, spinner="arrow3")

    def capture(self):
        return self.console.capture()

    def confirm(self, message):
        return Confirm.ask(message)

- clusters:/Users/bob/git/src/github.com/buvis/clusters/buvisctl/adapters/kubernetes/kubernetes.py:11-18
      def __init__(self):
        config.load_kube_config()
        self.api = client.CoreV1Api()
        self.apps_api = client.AppsV1Api()
        self.batch_api = client.BatchV1Api()
        self.client = client.ApiClient()
        self.dynamic_client = dynamic.DynamicClient(self.client)
        self.watch = watch.Watch()

## Reuse precedent

## Findings precedent

- findings:/Users/bob/git/src/github.com/buvis/agent-skills/docs/dev/project-management/reviews/00117-four-scripts-ignore-help-v1-review-1.md
  | R2 | [1/3] | 🟡 | `import sys` sits inside `main()`, while every other import is at module top (skills/survey/scripts/run.py:1). This is style drift, and a function-local import has no reason here since `sys` is cheap and always needed. Move `import sys` to the top-level import block with `os` and `re`. This does not change behavior. | skills/survey/scripts/run.py:468 | 1 | ALICE |

- findings:/Users/bob/git/src/github.com/buvis/claude-autopilot/docs/dev/project-management/reviews/00282-loop-guards-v1-review-2.md
  | R4 | [2/3] | 🟡 | The `records.py` / `records_park.py` split has a fragile circular import. `records.py` re-exports from `records_park` at the bottom of the module (:579). `records_park` does `from . import records` (:27) and expects `records` to be fully initialised. Importing `cli.records_park` first fails: "ImportError: cannot import name '_finish_park' from partially initialized module 'cli.records_park'". Today only `records` imports it, so all callers work. Any direct `from cli import records_park` breaks, though, and the module docstring invites exactly that. Either import `records_park` lazily inside `do_park`'s callers, or have `records_park` hold no back-import, with `do_stall` injected. If neither, state the "import via records only" constraint in the `records_park` docstring and pin it with a test. | skills/run-autopilot/cli/records_park.py:27 | 9 | ALICE, BOB |

- findings:/Users/bob/git/src/github.com/buvis/agent-plugins/docs/dev/project-management/reviews/00004-artifact-state-contract-review-05.md
  - F3 confirmed by reading `specflow-config.schema.json:7` (`required: ["schemaVersion"]`).

- findings:/Users/bob/git/src/github.com/buvis/agent-plugins/docs/dev/project-management/reviews/00005-behavior-rules-review-01.md
  # Review: 00005-behavior-rules

- findings:/Users/bob/git/src/github.com/buvis/agent-plugins/docs/dev/project-management/reviews/00013-autopilot-session-helpers-v2-review-2.md
  - Bob: ✅ Available (codex `gpt-6-astra`, reasoning high, static-only sandbox, exit 0; cycle-1 thread resumed and re-emitted)

- findings:/Users/bob/git/src/github.com/buvis/agent-plugins/docs/dev/project-management/reviews/00014-autopilot-host-execution-v1-review-2.md
  }, path

- findings:/Users/bob/git/src/github.com/buvis/agent-skills/docs/dev/project-management/reviews/00031-sweep-parallel-with-deadline-v1-review-1.md
  | R8 | [1/4] | 🟡 | `--deadline` is not a hard wall-clock ceiling for the process. After a deadline hit, `scan()` returns at once (`shutdown(wait=False, cancel_futures=True)`). Worker threads already running are still joined by the interpreter's exit hook. Process exit can then trail the deadline by up to the per-call 30s timeout. The `scan()` return is bounded, which is what the spec asks for. | skills/sweep-fix/scripts/sweep.py:385 | 4 | BLAKE |

- findings:/Users/bob/git/src/github.com/buvis/agent-skills/docs/dev/project-management/reviews/00051-qwen-eval-harness-core-v1-audit.md
  ### [autonomous] 2026-09-14T08:11:30Z

**Decision**: All 14 Bob (codex, static-only) High findings were [1/4]; each was handed to an autopilot:victor adversarial verifier in parallel before classification.

**Choice**: 12 confirmed (9 by executed reproduction), F04 half-refuted by execution and downgraded to low (only the JobAssignmentError launch label holds), F16 downgraded to medium (design-scope gap in verify, not a task deviation); none fully refuted

**Rationale**: A static reviewer at 1/4 consensus can be wrong; the cost of a wrong rework task is a whole opus pipeline pass. Evidence per finding is in the review file section Adversarial verification.


- findings:/Users/bob/git/src/github.com/buvis/agent-skills/docs/dev/project-management/reviews/00051-qwen-eval-harness-core-v1-review-2.md
  ### Adversarial verification

## Task prose

### Batch 202612051542
- [x] 00003-cluster-hygiene-v1 (1 cycle)
- [ ] 00005-radio-watchdog-recovery-window-v1 (only authorized PRD; build)

---
name: autopilot-park-recovery-and-reseal
description: "Close out a budget-parked converged autopilot PRD by hand, re-seal the autopilot delivery pins in the right order, and the knobs that prevent the next park"
metadata:
  node_type: memory
  type: project
  originSessionId: d962a91d-3219-49af-826f-6754f094723a
  modified: 2026-11-28T15:01:14.695Z
---

Done once on 2026-11-15 for AP00018 v2 (record: `docs/dev/project-management/reviews/00018-autopilot-controller-kernel-v2-closeout.md`).

**Why:** the installed wrapper (autopilot 0.10.0, `cli/loop_decision.py`) parks a PRD when its loop spend passes `_AUTOPILOT_PRD_BUDGET_USD` (default 300, `0` disables), even right after convergence, and every later PRD gates on `ls prds/done/<dep>`, so one park drains the batch. The state reset drops the queued tail-sweep tasks.

**How to apply:**
- Park reco

---
design: skip
default_model: opus
model_tier_rationale: correctness depends on probe deadlines and distinguishing rollout request failures from wait failures
---

# Radio watchdog recovery window

Source: [Radio watchdog investigation, item 17](../../notes/follow-ups-2026-11-29.md).

## Overview

### Problem Statement

On November 17 and 19 the watchdog exited 1 after its only post-restart Mopidy probe. Neither pod retained the probe result or the rollout outcomes. A local replay reproduced a false alarm when Mopidy reported `stopped` once and would have reported `playing` on the next probe. The evidence cannot establish whether either incident followed that sequence.

### Target Users

The cluster-home operator receives radio-watchdog alerts and uses retained pod status to diagnose failures.

### Success Metrics

Delayed playback recovery exits 0 without a high alert. Persistent failure exits 1 with one high alert attempt and enough evidence in pod status to distinguish failed ro

## Coordinator offline boundary reproduction (not a reviewer conclusion)
late-wake probe starts: [0, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 118]
poll duration including last request: 123
exit: 1 summary: outcome=failed mopidy=stopped snapserver=playing probes=12 snapserver_restart=0 snapserver_rollout=0 mopidy_restart=0 mopidy_rollout=0

The sleep stub adds eight seconds when the recovery clock reaches110; curl retains five-second latency. No canonical source changes. Check whether the strict120-second requirement holds when waking with only two seconds left.
