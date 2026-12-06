# Decision Audit Log: 00005-radio-watchdog-recovery-window-v1

PRD: `00005-radio-watchdog-recovery-window-v1.md`
Started: 2026-12-06T14:40:02Z
Completed: 2026-12-06T14:40:02Z
Autonomous: 18  |  Deferred: 0  |  Doubts: 0

### [autonomous] 2026-12-06T14:40:02Z

**Decision**: A late sleep wake can start a five-second recovery RPC at 118 seconds and finish polling at 123 seconds, violating the strict 120-second window. Reserve the full RPC budget before starting each probe.

**Choice**: queued for rework

**Rationale**: verified deadline defect; pending tasks 4 and 5, not yet fixed

### [autonomous] 2026-12-06T14:40:02Z

**Decision**: The offline sleep stub always wakes exactly on time. Add a late-wake regression that asserts no RPC starts without enough remaining budget and polling ends by 120 seconds.

**Choice**: queued for rework

**Rationale**: verified deadline defect; pending tasks 4 and 5, not yet fixed

### [autonomous] 2026-12-06T14:40:02Z

**Decision**: A playing result received after the deadline is marked failed; reviewers propose accepting any playing result from a started probe.

**Choice**: discarded

**Rationale**: strict 120-second deadline; preserve late-response evidence

### [autonomous] 2026-12-06T14:40:02Z

**Decision**: The deadline check before sleep is redundant because the post-sleep check also stops an expired window.

**Choice**: discarded

**Rationale**: verified disposition in cycle-1 review

### [autonomous] 2026-12-06T14:40:02Z

**Decision**: The existing after-restart log line repeats the state fields printed by the new summary.

**Choice**: discarded

**Rationale**: verified disposition in cycle-1 review

### [autonomous] 2026-12-06T14:40:02Z

**Decision**: Notification regex alternatives and the RPC id type assertion are weak; reviewers suggest exact message fragments and removing the type assertion.

**Choice**: discarded

**Rationale**: verified disposition in cycle-1 review

### [autonomous] 2026-12-06T14:40:02Z

**Decision**: Reviewers cannot statically verify YAML lint, diff checks, and post-delivery CronJob and natural Job checks.

**Choice**: discarded

**Rationale**: local gates passed; parent-owned post-delivery verification remains in delivery report

### [autonomous] 2026-12-06T14:40:02Z

**Decision**: Pre-existing rollout restart requests have no request timeout and could consume the Job budget before retained evidence is written.

**Choice**: discarded

**Rationale**: pre-existing restart RPC timeout limitation outside this PRD

### [autonomous] 2026-12-06T14:40:02Z

**Decision**: The shell test embeds Python and stubs jq rather than testing real jq parsing.

**Choice**: discarded

**Rationale**: verified disposition in cycle-1 review

### [autonomous] 2026-12-06T14:40:02Z

**Decision**: Medium-only findings require ordinary rework and fresh completion review under the operator instruction

**Choice**: queued ordinary rework

**Rationale**: operator explicitly requires rework and fresh review gates; no Tail sweep shortcut or cap increase

### [autonomous] 2026-12-06T14:40:02Z

**Decision**: The PRD asks for "One radio entry under Unreleased / Fixed", but the changelog now has two radio entries. The new entry describes a fix to behavior that was never released, so users cannot see it as a separate change. Fold its meaning into the existing radio entry, for example "...and never start a recovery probe that could run past the deadline".

**Choice**: auto-fixed

**Rationale**: fixed by review-close

### [autonomous] 2026-12-06T14:40:02Z

**Decision**: The late-wake test lets the clock jump only to 118 s, so it does not pin the full 5-second reserve. If someone changes the check at cronjob.yaml:216 to `now + 3` or `now + 4`, the test still passes. A probe could then start at 116 or 117 s and run past 120 s. Fix: add a wake at 116 s, where no second probe may start. Add a wake at 115 s, where the second probe must start and end by 120 s. These two cases pin the reserve at exactly 5 s. (Prior findings R1 and R2 are resolved. The task-5 red run shows 6 subtest failures against the old manifest, and the suite is now green with 9 tests.)

**Choice**: auto-fixed

**Rationale**: fixed by review-close

### [autonomous] 2026-12-06T14:40:02Z

**Decision**: The PRD asks for "One radio entry under Unreleased / Fixed", but the changelog now has two radio entries. The new entry describes a fix to behavior that was never released, so users cannot see it as a separate change. Fold its meaning into the existing radio entry, for example "...and never start a recovery probe that could run past the deadline".

**Choice**: queued Tail sweep

**Rationale**: Verified: two entries describe one unreleased radio change. Sweep into one user-visible entry, including retained outcome evidence.

### [autonomous] 2026-12-06T14:40:02Z

**Decision**: The late-wake test lets the clock jump only to 118 s, so it does not pin the full 5-second reserve. If someone changes the check at cronjob.yaml:216 to `now + 3` or `now + 4`, the test still passes. A probe could then start at 116 or 117 s and run past 120 s. Fix: add a wake at 116 s, where no second probe may start. Add a wake at 115 s, where the second probe must start and end by 120 s. These two cases pin the reserve at exactly 5 s. (Prior findings R1 and R2 are resolved. The task-5 red run shows 6 subtest failures against the old manifest, and the suite is now green with 9 tests.)

**Choice**: queued Tail sweep

**Rationale**: Verified: the 118-second wake catches the original defect but does not pin the exact five-second reserve or equality at 120 seconds. Sweep 115/116 boundary cases while preserving the original late-wake regression.

### [autonomous] 2026-12-06T14:40:02Z

**Decision**: The Phase 2 exit criterion is still open: no one has verified the live CronJob after GitOps delivery or inspected the next scheduled Job. The coordinator says the parent does this after review convergence.

**Choice**: discarded

**Rationale**: Discarded: parent owns GitOps publication from a separate release checkout and subsequent CI, rendered CronJob and next natural Job checks. Delivery report retains this required external dependency. Review must not mutate the cluster.

### [autonomous] 2026-12-06T14:40:02Z

**Decision**: The new check at line 216 makes the check before the sleep at line 212 unreachable. When `now >= deadline` after 11 or fewer probes, `delay` is negative, so the script does not sleep. Line 216 then breaks on the same pass. This is the cycle-1 finding R4, which was discarded. The new budget check makes the redundancy certain. Deleting line 212 does not change behavior.

**Choice**: discarded

**Rationale**: Discarded: single-voice. Existing pre-sleep guard is bounded and retains explicit deadline handling. No behavior defect.

### [autonomous] 2026-12-06T14:40:02Z

**Decision**: The summary copies the `mopidy=` and `snapserver=` values unchanged from the JSON responses (`.result`, `.streams[0].status`). A value that is not a string, or that contains a space, breaks the space-separated key=value format. It also places response-derived text in pod status, but the PRD allows state and outcomes only. Mopidy and snapserver currently return enumerated strings, so the risk is low.

**Choice**: discarded

**Rationale**: Discarded: single-voice. Services currently return enumerated playback states; unexpected response normalization is outside the pinned rework.

### [autonomous] 2026-12-06T14:40:02Z

**Decision**: The literal `5` in the deadline check repeats `probe_mopidy`'s `--max-time 5`, but nothing links the two. If someone changes the curl timeout, the reserved time will be wrong with no warning.

**Choice**: discarded

**Rationale**: Discarded: single-voice. Both budgets are currently five seconds; no runtime mismatch. Exact boundary tests will pin the required reserve.
