# Decision Audit Log: 00009-worker-disk-headroom-v1

PRD: `00009-worker-disk-headroom-v1.md`
Started: 2026-12-29T12:13:11Z
Completed: 2026-12-29T12:13:11Z
Autonomous: 18  |  Deferred: 0  |  Doubts: 0

### [autonomous] 2026-12-29T12:13:11Z

**Decision**: Design review pass 1 failed with 2 blockers at dispatch 3

**Choice**: Fixed both and re-reviewed (pass 2: 0 blockers)

**Rationale**: Design edits are reversible; no review gate skipped. Design: one bash/jq gate plus a runbook with tested blocks

### [autonomous] 2026-12-29T12:13:11Z

**Decision**: Runbook blocks that make safety decisions have no block marker, so no test runs them: health check, restored-config verification, before.yaml read and observation. Mark these blocks and add pass and refuse cases.

**Choice**: auto-fixed

**Rationale**: fixed by review-close

### [autonomous] 2026-12-29T12:13:11Z

**Decision**: The policy test pins configuration this PRD does not touch (PodSecurity, cilium manifest, subnets, install, NTP, worker install disk). These fail on unrelated config edits. Keep the six-value, mount-retention and control-plane isolation cases.

**Choice**: auto-fixed

**Rationale**: fixed by review-close

### [autonomous] 2026-12-29T12:13:11Z

**Decision**: The runbook gives no step on kubectl or talosctl client versions, although the PRD requires versions appropriate to the target. Add a step before the first read that prints both and requires talosctl to match the node Talos version.

**Choice**: auto-fixed

**Rationale**: fixed by review-close

### [autonomous] 2026-12-29T12:13:11Z

**Decision**: The gate accepts malformed node metadata: absent labels pass the control-plane check, and conditions can be an object instead of an array. Validate both container types and add refusal cases.

**Choice**: auto-fixed

**Rationale**: fixed by review-close

### [autonomous] 2026-12-29T12:13:11Z

**Decision**: The design says the runbook advises checking NTP, but the refusal guidance only discusses garbage collection. Tell the operator to check clock synchronization on a future or stale sample.

**Choice**: auto-fixed

**Rationale**: fixed by review-close

### [autonomous] 2026-12-29T12:13:11Z

**Decision**: The canary can pass when every new Pod runs on another worker. Require evidence that the changed worker received the canary workload and record its actual pull timings before continuing.

**Choice**: auto-fixed

**Rationale**: fixed by review-close

### [autonomous] 2026-12-29T12:13:11Z

**Decision**: A node recreated between baseline and record-prior receives the patch before the UID mismatch is detected. Compare the recorded UID with the baseline UID before applying and test replacement during preparation.

**Choice**: auto-fixed

**Rationale**: fixed by review-close

### [autonomous] 2026-12-29T12:13:11Z

**Decision**: Clean up overwrites the saved rollout record with working files even after an integrity refusal. An edited prior.json can destroy the valid recovery copy. Preserve existing record files and reject differences.

**Choice**: auto-fixed

**Rationale**: fixed by review-close

### [autonomous] 2026-12-29T12:13:11Z

**Decision**: Cycle 1: three HIGH (R6 to R8) and five multi-reviewer Medium findings (R1 to R5)

**Choice**: Fix all eight in rework tasks

**Rationale**: Verified the HIGH findings against the runbook; the fixes are small and reversible

### [autonomous] 2026-12-29T12:13:11Z

**Decision**: Cycle 1: fifteen single-reviewer Medium and Low findings (R9 to R23)

**Choice**: Discard into the settled-decisions ledger

**Rationale**: single-voice rule of the decision gate

### [autonomous] 2026-12-29T12:13:11Z

**Decision**: R2: a sidecar pull satisfies the canary while the updated image is cached (R6 recurred once)

**Choice**: fix: match the pull to the target batch image, require the pull duration, add a sidecar-only refusal case (Protocol B: proceed)

**Rationale**: Previous fix required a new pull by a batch Pod but not which image; matching the image is a different approach; recurrence count 1

### [autonomous] 2026-12-29T12:13:11Z

**Decision**: The canary block now requires a new batch Pod on the changed worker, but step 7 does not say how to get the batch scheduled there, so on a multi-worker cluster the batch can land elsewhere and the step cannot pass.

**Choice**: auto-fixed

**Rationale**: fixed by review-close

### [autonomous] 2026-12-29T12:13:11Z

**Decision**: R6 remains incomplete. A successful sidecar pull can satisfy the canary while the updated image is cached. Match the pull to a target batch image and require timing evidence. Add a sidecar-only refusal case.

**Choice**: auto-fixed

**Rationale**: fixed by review-close

### [autonomous] 2026-12-29T12:13:11Z

**Decision**: R16: rollback refuses when the worker config holds an empty field that Talos drops on patch (auto-dismissed by a wrong ledger match)

**Choice**: Restored the finding and added it to the tail sweep although only one reviewer raised it

**Rationale**: Reproduced offline with talosctl 1.13.4; it leaves a live worker with no runbook rollback, and the fix is small and reversible

### [autonomous] 2026-12-29T12:13:11Z

**Decision**: R16: the tail sweep refused the single-voice row

**Choice**: Deferred R16 to batch end instead; it supersedes the earlier cycle 3 entry that put it in the sweep

**Rationale**: tail_sweep_single_voice refusal is not worked around

### [autonomous] 2026-12-29T12:13:11Z

**Decision**: Still holds: both passing canary cases use `example.com/a:1`, and the "batch image cached" case removes every `a:1` message instead of modelling the cache. Add an `already present` event for `a:1` to the fixture, and give the second passing case another `BATCH_IMAGE`.

**Choice**: auto-fixed

**Rationale**: fixed by review-close

### [autonomous] 2026-12-29T12:13:11Z

**Decision**: Still holds: "It prints those pull entries" follows the sidecar sentence, so "those" reads as the pulls that do not count. Write "It prints the matching pull entries."

**Choice**: auto-fixed

**Rationale**: fixed by review-close
