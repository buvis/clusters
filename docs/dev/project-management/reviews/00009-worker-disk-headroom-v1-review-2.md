---
prd: docs/dev/project-management/prds/wip/00009-worker-disk-headroom-v1.md
review: 2
date: 2026-12-29
head_sha: a9aef76892ac0275625e8508eeb495fc732db88a
codex_thread_id: 01a2bd67-31df-7570-bc63-386c567a62ab
reviewers: alice,blake,bob
agents:
  alice: available
  blake: available
  bob: available
  carl: unavailable
dispatch_rows:
  bob: 486446b3
  carl: 537cbdf2
---

# Review: 00009-worker-disk-headroom-v1

Diff range: `1b6965e03fecddb21299b58ba42729146357a1f1..a9aef76892ac0275625e8508eeb495fc732db88a`

codex_rung_guard: not fired

Reviewed: the rework tasks 5, 6 and 7, incremental review, cycle 2.

Carl (UI lens) is unavailable. Both runs exited 1 with `Model "gemini-3.8-flash" is not available`. The diff has no UI files.

The previous session ended while Alice and Blake ran. Both were resumed and returned full reports.

## Consolidated Findings

| Ref | Consensus | Severity | Issue | File | Task | Found By |
|-----|-----------|----------|-------|------|------|----------|
| R1 | [2/3] | ⚪ | The canary block now requires a new batch Pod on the changed worker, but step 7 does not say how to get the batch scheduled there, so on a multi-worker cluster the batch can land elsewhere and the step cannot pass. | cluster-home/infrastructure/talos/worker-disk-rollout.md:393 | 5 | ALICE, BLAKE |
| R2 | [1/3] | 🟠 | R6 remains incomplete. A successful sidecar pull can satisfy the canary while the updated image is cached. Match the pull to a target batch image and require timing evidence. Add a sidecar-only refusal case. | cluster-home/infrastructure/talos/worker-disk-rollout.md:437 | 5 | BOB |
| R3 | [1/3] | 🟡 | The health block refuses a changed Talos version or kubelet version (cluster-home/infrastructure/talos/worker-disk-rollout.md:158-159), but no case changes `osImage` or `kubeletVersion`, so deleting either check leaves the health cases green. Add `.node.osImage` and `.node.kubeletVersion` mutations to the `health refuses` list. | cluster-home/tests/worker-disk-policy-rollout-checks.sh:118 | 5 | ALICE |
| R4 | [1/3] | 🟡 | Rollback needs `applied.sha256`, which only a successful `record-applied` writes. If the patch reports failure after taking effect, `record-applied` refuses, or `$WORK` is lost before it runs, a changed worker has no runbook rollback, even with `prior.json` saved and all six candidate values present. The abort rules cover "before `apply`" and "after `record-applied`", not the gap between them | cluster-home/infrastructure/talos/worker-disk-rollout.md:37 | general | BLAKE |
| R5 | [1/3] | 🟡 | R8 still rewrites identical recovery files after comparison. Skip existing files in the copy loop and test that saving an identical record performs no writes. | cluster-home/infrastructure/talos/worker-disk-rollout.md:641 | 5 | BOB |
| R6 | [1/3] | 🟡 | The versions block introduces an exception to the explicit Talos context, node and variable-guard contract. Supply the required arguments and guards, then remove the exception from the stub and scope checks. | cluster-home/infrastructure/talos/worker-disk-rollout.md:82 | 5 | BOB |
| R7 | [1/3] | 🟡 | BATCH_START validation accepts impossible dates and silently exits on malformed input. Parse and round-trip the timestamp, report the offending field and test invalid calendar dates. | cluster-home/infrastructure/talos/worker-disk-rollout.md:427 | 5 | BOB |
| R8 | [1/3] | 🟡 | The new read-before and verify-restored tests omit the required empty-variable checks. Exercise empty TALOS_CONTEXT, NODE_IP and WORK for both blocks and assert zero Talos calls. | cluster-home/tests/worker-disk-policy-rollout-checks.sh:152 | 5 | BOB |
| R9 | [1/3] | 🟡 | health_refuses, canary_refuses and save_refuses duplicate record backup, refusal and directory comparison. Extract one shared refusal helper that preserves all three checks. | cluster-home/tests/worker-disk-policy-rollout-checks.sh:105 | 5 | BOB |
| R10 | [1/3] | 🟡 | The version parser relies on synthetic Talos output. Run `talosctl version --client --short` with v1.13.4 and confirm the documented sed expression extracts exactly `v1.13.4`. | cluster-home/infrastructure/talos/worker-disk-rollout.md:84 | 5 | BOB |
| R11 | [1/3] | ⚪ | The apply block rechecks identity, record, overlay and prior values, but not Ready, disk pressure or Longhorn health. Those come from the earlier baseline and gate steps, so they can be out of date at the write | cluster-home/infrastructure/talos/worker-disk-rollout.md:272 | general | BLAKE |
| R12 | [1/3] | ⚪ | The gate discards all kubectl stderr and does not retry. Token expiry, a wrong context, RBAC denial and a network failure all show as the same "kubectl get ... failed" line. It fails closed | cluster-home/infrastructure/talos/check-worker-disk.sh:28 | general | BLAKE |
| R13 | [1/3] | ⚪ | The spec's repository structure lists one test file. The implementation adds two sourced files, `worker-disk-policy-rollout.sh` and `worker-disk-policy-rollout-checks.sh` | cluster-home/tests/worker-disk-policy.sh:480 | general | BLAKE |
| R14 | [1/3] | ⚪ | Dispatch IDs 3928d89e and 298f6c95 each have conflicting completion durations in both metrics files. Correcting the Autopilot metrics producer falls outside this worker-disk PRD. | docs/dev/project-management/autopilot/dispatch-metrics.jsonl:171 | general | BOB |

### Auto-dismissed (ledger)

- BLAKE, medium, worker-disk-rollout.md:28: the gate PASS precondition before apply. Settled in cycle 1 as single-voice.
- BLAKE, low, check-worker-disk.sh:62: the gate ignores `evictionSoft`. Settled in cycle 1 as single-voice.

## Alice

R3 and R1. Consensus rule R1 fails, all other rules pass. The eight fixed findings of cycle 1 are resolved in the code.

## Blake

R1, R4 and R11 to R13, plus the two dismissed rows. Blind rules B1 to B19 pass.

## Bob

R2, R5 to R10 and R14. Consensus rules R1, R2, R7, R9 and R10 fail. R3, R4, R6, R8 and R11 to R13 pass.

His VERIFY item is R10. Checked in this cycle: the local client is Talos v1.13.4 and prints `Talos v1.13.4`, which the documented sed expression matches.

D1: pass
D2: pass
D3: pass
D4: pass
D5: pass

## Test runs

The gate result of commit b590efb was reused. The later commit a9aef76 changes only review records. No cluster was contacted.

Verdict: 14 findings
Tests: 9 passed, 0 failed, 0 skipped (reused from last-verification.json at b590efb)
