---
prd: docs/dev/project-management/prds/wip/00009-worker-disk-headroom-v1.md
review: 1
date: 2026-12-28
head_sha: 1b6965e03fecddb21299b58ba42729146357a1f1
codex_thread_id: 01a2bd67-31df-7570-bc63-386c567a62ab
reviewers: alice,blake,bob
agents:
  alice: available
  blake: available
  bob: available
  carl: unavailable
dispatch_rows:
  bob: 3928d89e
  carl: 298f6c95
---

# Review: 00009-worker-disk-headroom-v1

Diff range: `926e8b2c2f09d53a01e521a0c77cfe4c3ed0e5b2..1b6965e03fecddb21299b58ba42729146357a1f1`

codex_rung_guard: not fired

Reviewed: 4 completed tasks, full review, cycle 1.

Carl (UI lens) is unavailable for this cycle. The first run exited 1 with `Model "gemini-3.8-flash" is not available`. The one retry asked for the native `gemini` CLI, which is not installed. The diff has no UI files.

Consolidation: the script merged four pairs of citations after suffix stripping, and one merge was wrong (Bob's secret-marker check was folded into the CLI version row). The table below is corrected by hand: that finding has its own row, and three pairs that name one defect are joined (untested blocks, CLI versions, NTP).

## Consolidated Findings

| Ref | Consensus | Severity | Issue | File | Task | Found By |
|-----|-----------|----------|-------|------|------|----------|
| R1 | [3/3] | 🟡 | Runbook blocks that make safety decisions have no block marker, so no test runs them: health check, restored-config verification, before.yaml read and observation. Mark these blocks and add pass and refuse cases. | cluster-home/infrastructure/talos/worker-disk-rollout.md:125 | 3 | ALICE, BLAKE, BOB |
| R2 | [2/3] | 🟡 | The policy test pins configuration this PRD does not touch (PodSecurity, cilium manifest, subnets, install, NTP, worker install disk). These fail on unrelated config edits. Keep the six-value, mount-retention and control-plane isolation cases. | cluster-home/tests/worker-disk-policy.sh:117 | 1 | ALICE, BOB |
| R3 | [2/3] | 🟡 | The runbook gives no step on kubectl or talosctl client versions, although the PRD requires versions appropriate to the target. Add a step before the first read that prints both and requires talosctl to match the node Talos version. | cluster-home/infrastructure/talos/worker-disk-rollout.md:41 | 3 | ALICE, BLAKE |
| R4 | [2/3] | 🟡 | The gate accepts malformed node metadata: absent labels pass the control-plane check, and conditions can be an object instead of an array. Validate both container types and add refusal cases. | cluster-home/infrastructure/talos/check-worker-disk.sh:51 | 2 | BLAKE, BOB |
| R5 | [2/3] | 🟡 | The design says the runbook advises checking NTP, but the refusal guidance only discusses garbage collection. Tell the operator to check clock synchronization on a future or stale sample. | cluster-home/infrastructure/talos/worker-disk-rollout.md:399 | 3 | ALICE, BOB |
| R6 | [1/3] | 🟠 | The canary can pass when every new Pod runs on another worker. Require evidence that the changed worker received the canary workload and record its actual pull timings before continuing. | cluster-home/infrastructure/talos/worker-disk-rollout.md:360 | 3 | BOB |
| R7 | [1/3] | 🟠 | A node recreated between baseline and record-prior receives the patch before the UID mismatch is detected. Compare the recorded UID with the baseline UID before applying and test replacement during preparation. | cluster-home/infrastructure/talos/worker-disk-rollout.md:219 | 3 | BOB |
| R8 | [1/3] | 🟠 | Clean up overwrites the saved rollout record with working files even after an integrity refusal. An edited prior.json can destroy the valid recovery copy. Preserve existing record files and reject differences. | cluster-home/infrastructure/talos/worker-disk-rollout.md:566 | 3 | BOB |
| R9 | [1/3] | 🟡 | The runbook makes a gate PASS a precondition for applying the policy. A worker too full to pass cannot receive the GC policy that would free space. | cluster-home/infrastructure/talos/worker-disk-rollout.md:169 | 3 | BLAKE |
| R10 | [1/3] | 🟡 | The replay table omits the tested Tdarr version 2.96.01. | cluster-home/infrastructure/talos/worker-disk-rollout.md:403 | 3 | BOB |
| R11 | [1/3] | 🟡 | The eviction comparison discards event identity and count, so a repeated event can compare equal to its baseline. | cluster-home/infrastructure/talos/worker-disk-rollout.md:102 | 3 | BOB |
| R12 | [1/3] | 🟡 | Missing boot IDs compare equal when absent from both observations. | cluster-home/infrastructure/talos/worker-disk-rollout.md:133 | 3 | BOB |
| R13 | [1/3] | 🟡 | Setup uses the default temporary directory, which TMPDIR can place inside the checkout. | cluster-home/infrastructure/talos/worker-disk-rollout.md:62 | 3 | BOB |
| R14 | [1/3] | 🟡 | The kubectl stub normalizes separate and joined context arguments, so the test cannot enforce the single-word context flag. | cluster-home/tests/worker-disk-policy.sh:199 | 2 | BOB |
| R15 | [1/3] | 🟡 | refuses_any reruns the gate for each acceptable diagnostic. | cluster-home/tests/worker-disk-policy.sh:271 | 2 | BOB |
| R16 | [1/3] | 🟡 | The policy test discards a worker-patch parser failure with an unconditional success fallback. | cluster-home/tests/worker-disk-policy.sh:94 | 1 | BOB |
| R17 | [1/3] | 🟡 | The write stubs produce no realistic output, so no test shows that the two Talos writes never print a secret. | cluster-home/infrastructure/talos/worker-disk-rollout.md:270 | 3 | BOB |
| R18 | [1/3] | ⚪ | The health check never compares the effective kubelet values after the canary. | cluster-home/infrastructure/talos/worker-disk-rollout.md:131 | 3 | ALICE |
| R19 | [1/3] | ⚪ | The rollback needs a whole-config digest, which is stricter than the spec. | cluster-home/infrastructure/talos/worker-disk-rollout.md:469 | 3 | BLAKE |
| R20 | [1/3] | ⚪ | The runbook gives no method to measure PEAK_MIB for other images. | cluster-home/infrastructure/talos/worker-disk-rollout.md:402 | 3 | BLAKE |
| R21 | [1/3] | ⚪ | No step confirms log retention or reviews canary timing before the next worker. | cluster-home/infrastructure/talos/worker-disk-rollout.md:379 | 3 | BLAKE |
| R22 | [1/3] | ⚪ | The gate checks only evictionHard, not a stricter evictionSoft threshold. | cluster-home/infrastructure/talos/check-worker-disk.sh:60 | 2 | BLAKE |
| R23 | [1/3] | ⚪ | Another writer can change the config between the final read and rollback. The approved design accepts this. | cluster-home/infrastructure/talos/worker-disk-rollout.md:14 | 3 | BOB |

## Alice

Five findings: R1, R2, R3, R5 (medium) and R18 (low). Consensus rules R1, R2 and R9 fail. R3, R4, R6 to R8 and R10 to R13 pass.

She started a full run of the policy test script; the whole script was run again after her report, with no failing case.

## Blake

Findings in R1, R3, R4, R9 and R19 to R22. Blind rule B1 fails. B2 to B19 pass.

His run of the full test script was refused. It was run again in the main session, with no failing case.

## Bob

Three high findings (R6 to R8), the other rows marked BOB, and R23. Consensus rules R1, R2, R7, R9 and R10 fail. R3, R4, R6, R8 and R11 to R13 pass.

His VERIFY item is R17. Not queued: command shape (it needs a disposable node and names no project verification command).

D1: pass
D2: pass
D3: pass
D4: pass
D5: pass

## Test runs

All on 2026-12-28 at the reviewed commit, with no cluster contact.

- Every `cluster-home/tests` script plus pre-commit on the 12 changed files, inside `uv run`: 8 passed, 0 failed.
- Outside `uv run`, `flux-ssh-port.sh` fails because the Python `kubernetes` module is missing. This is the environment, not this PRD.
- `bash cluster-home/tests/worker-disk-policy.sh`: every case passes.

Verdict: 23 findings
Tests: 8 passed, 0 failed, 0 skipped (suite run this cycle)
