---
prd: docs/dev/project-management/prds/wip/00009-worker-disk-headroom-v1.md
review: 3
date: 2026-12-29
head_sha: 13c5bc8212b64e54922b5f823db4235e3ad73e0d
codex_thread_id: 01a2bd67-31df-7570-bc63-386c567a62ab
reviewers: alice,blake,bob
agents:
  alice: available
  blake: available
  bob: available
  carl: unavailable
dispatch_rows:
  bob: 01c71b5b
  carl: 580f851e
---

# Review: 00009-worker-disk-headroom-v1

Diff range: `a9aef76892ac0275625e8508eeb495fc732db88a..13c5bc8212b64e54922b5f823db4235e3ad73e0d`

codex_rung_guard: not fired

Incremental review, cycle 3. Reviewed: task 8 and commit 13c5bc821.

Commit 13c5bc821 landed during the first pass. The maintainer's own codex session made it, on their request. Alice and Bob reviewed again at that commit. Blake audited the code at that commit.

Carl (UI lens) is unavailable. Both runs exited 1 with `Model "gemini-3.8-flash" is not available`. The diff has no UI files.

The first pass of Bob raised one HIGH: step 7 could leave other workers cordoned. Commit 13c5bc821 removed the cordon step.

## Consolidated Findings

| Ref | Consensus | Severity | Issue | File | Task | Found By |
|-----|-----------|----------|-------|------|------|----------|
| R1 | [2/3] | 🟡 | Still holds: both passing canary cases use `example.com/a:1`, and the "batch image cached" case removes every `a:1` message instead of modelling the cache. Add an `already present` event for `a:1` to the fixture, and give the second passing case another `BATCH_IMAGE`. | cluster-home/tests/worker-disk-policy-rollout-checks.sh:235 | 8 | ALICE, BOB |
| R2 | [2/3] | ⚪ | Still holds: "It prints those pull entries" follows the sidecar sentence, so "those" reads as the pulls that do not count. Write "It prints the matching pull entries." | cluster-home/infrastructure/talos/worker-disk-rollout.md:465 | 8 | ALICE, BOB |
| R3 | [1/3] | 🟡 | The canary must be a single Deployment pinned by hostname `nodeSelector`, so a multi-workload batch such as the tested Tdarr pair cannot be the canary. The check reads a local manifest, not what Flux releases. The fallback test Deployment has no manifest, create or delete command, and its pull says nothing about the real batch although the canary block can still print OK | cluster-home/infrastructure/talos/worker-disk-rollout.md:103 | general | BLAKE |
| R4 | [1/3] | 🟡 | The canary still accepts `in unknown` or an empty duration. Validate the duration after the exact image prefix and add refusal cases that retain the `in ` delimiter. | cluster-home/infrastructure/talos/worker-disk-rollout.md:482 | 8 | BOB |
| R5 | [1/3] | 🟡 | An unrecognized Kubernetes version makes jq `capture` emit nothing, so the block exits without explaining the refusal. Report which version failed parsing and assert the diagnostic in the existing invalid-version test. | cluster-home/infrastructure/talos/worker-disk-rollout.md:85 | general | BOB |
| R6 | [1/3] | 🟡 | The second-manifest test emits consecutive JSON objects without YAML document separators. A parser error can satisfy the refusal independently of the document-count check. Supply two valid YAML documents and assert the placement refusal message. | cluster-home/tests/worker-disk-policy-rollout-checks.sh:360 | general | BOB |
| R7 | [1/3] | ⚪ | Still holds: the canary match stops at `" in "`, so a message ending `in unknown` is accepted. The kubelet formats that field from a Go duration, so I know of no real input that reaches this. | cluster-home/infrastructure/talos/worker-disk-rollout.md:482 | 8 | ALICE |
| R8 | [1/3] | ⚪ | Still holds: the canary refusal says "no new image pull for a Pod of this batch" when the only problem is that `BATCH_IMAGE` differs from the Pod spec string. Name `BATCH_IMAGE` and its value in the message. | cluster-home/infrastructure/talos/worker-disk-rollout.md:484 | 8 | ALICE |
| R9 | [1/3] | ⚪ | The instruction to start a `mise exec kubectl@1.35.12` shell "before setting the inputs" comes after the inputs, `setup` and record-directory steps. An operator working top to bottom reads it too late. Move it to the start of step 1. | cluster-home/infrastructure/talos/worker-disk-rollout.md:75 | general | ALICE |
| R10 | [1/3] | ⚪ | `save-record` now skips files that already exist in the record, but no test detects it: with the `[ -e "$RECORD/$name" ]` guard removed, the `rollout` section still passes. Make the record files read-only in `saves_again`. | cluster-home/tests/worker-disk-policy-rollout-checks.sh:294 | general | ALICE |
| R11 | [1/3] | ⚪ | Step 5 says to repeat the gate and the health check immediately before the write, but gives no block or new LABEL (the observe block refuses an existing one). The apply block runs neither and does not re-read the running config to compare it with `before.yaml` | cluster-home/infrastructure/talos/worker-disk-rollout.md:297 | general | BLAKE |
| R12 | [1/3] | ⚪ | Recovery creates a second `WORK` directory, but clean-up only removes the current `${WORK}`. No command removes the old one, which holds raw machine configs with secrets | cluster-home/infrastructure/talos/worker-disk-rollout.md:699 | general | BLAKE |
| R13 | [1/3] | ⚪ | The gate discards all kubectl stderr, so token expiry, network failure, RBAC denial and a missing node all report only "kubectl get ... failed" | cluster-home/infrastructure/talos/check-worker-disk.sh:29 | general | BLAKE |
| R14 | [1/3] | ⚪ | An invalid NODE or PEAK_MIB exits 2 with only a usage line, naming neither the node nor the reason, although the spec asks every refusal to name both | cluster-home/infrastructure/talos/check-worker-disk.sh:8 | general | BLAKE |
| R15 | [1/3] | ⚪ | The refusal message still omits BATCH_IMAGE. Include the requested image so the operator can identify an incorrect tag or digest. | cluster-home/infrastructure/talos/worker-disk-rollout.md:484 | 8 | BOB |
| R16 | [1/3] | 🟡 | The runbook's expected-config model allows only for Talos dropping an empty `machine.registries`, but `talosctl machineconfig patch` (1.13.4) also drops empty `env`, `files`, `sysctls` and `nodeTaints`. If the running config holds one, the patch succeeds, then record-applied and rollback both refuse, leaving the worker patched with no runbook way back. Treat every empty field that the patch drops as equal, in the expected checksum and in record-applied, and test it. | cluster-home/infrastructure/talos/worker-disk-rollout.md:328 | general | BLAKE |

R16 was auto-dismissed by the ledger matcher against the cycle 2 entry on the Talos version parser. That match is wrong: the two findings are unrelated. R16 is restored. The orchestrator reproduced the field drop offline with talosctl 1.13.4.

## Alice

R1 and R2, plus R7 to R10. Consensus rule R1 fails, all other rules pass. No defect found in the recovery files, the version check or the target block.

## Blake

R3, R11 to R14 and R16. Blind rules B1 to B19 pass.

## Bob

R1, R2, R4, R5, R6 and R15. Consensus rules R1, R2, R9 and R10 fail. R3, R4, R6, R7, R8 and R11 to R13 pass.

D1: pass
D2: pass
D3: pass
D4: pass
D5: pass

## Test runs

The suite ran at 13c5bc821 in this cycle. No cluster was contacted by the reviewers.

Verdict: 16 findings
Tests: 9 passed, 0 failed, 0 skipped (suite run this cycle)
