# PRD 00005 build evidence

## Scope and plan

Only PRD 00005. Preserve failed pods. No live restarts, test notifications, induced failures or cluster mutations. Failure paths run offline. Normal GitOps delivery only.

Three ordered tasks: actual-shell offline tests, bounded polling and termination evidence, release notes and delivery verification. All classified opus (test and docs floor; polling algorithmic risk). Native mapping: gpt-6.1-sol/high. Tasks are each below 65K estimated tokens plus 20K headroom. No unresolved questions.

## Routing

Fast-track renderer exited 2: `framework: the PRD names no test_*.py or test_*.sh file`. Canonical fallback sets lane_effective=full and lane_reason=uncardable. No lane review ran.

Source row 2 selects native Claude Opus for backend opus tasks. Host role swap selects native OpenAI gpt-6.1-sol/high workers, with an independent Anthropic Claude Opus/xhigh completion review route via driver Kiro/Copilot. Native Claude weekly quota is exhausted until 10:00 Prague; do not retry before reset. Actual worker metadata will be retained separately. The coordinator does not implement task code.

## Research and reuse

Existing manifest premise confirmed: sleep 30 followed by one Mopidy probe, no termination summary. Existing shell tests and inline manifest pattern reused. GitHub code search for `termination-log rollout status language:Shell` found unrelated operational scripts; no reusable dependency is needed. No new utility or package introduced. Kubernetes docs confirm termination log default and rollout status timeout:
- https://kubernetes.io/docs/tasks/debug/debug-application/determine-reason-pod-failure/
- https://kubernetes.io/docs/reference/kubectl/generated/kubectl_rollout/kubectl_rollout_status/

## Baseline failed pods (read-only, 2026-12-05)

```text
NAME                               UID                                    PHASE
snapcast-watchdog-29915080-lws8m   f7cb0d5f-cbe9-4fb8-b44f-f2674cd4efba   Failed
snapcast-watchdog-29917474-whkcc   8385991c-0311-4c86-968b-14a38132c7a7   Failed
```

Plan refinement: task 2 includes CHANGELOG.md so the user-visible fix and its required release note land atomically. Task 3 validates the note and writes delivery evidence. No scope added.

## Task 1 verification

Committed actual-shell offline tests at a5d2f705. Main-session review verified seven behavior tests with real command exit, notification and termination-message assertions; boundary/error cases are included. Red run: `bash cluster-home/tests/snapcast-watchdog.sh`, 7 tests, 13 expected failure entries, exit 1. Delayed recovery produces `1 != 0 : delayed recovery must succeed`. No harness errors. See sibling `-red.txt`.

Mechanical tautology checker inspected 0 functions because the test is a shell file with embedded Python; main-session review supplies the semantic check. Style checker exits 0. Split-hygiene checker explicitly refuses non-Python paths (exit 2); this shell test has no applicable `.py` candidate. No claim of automated Python shape coverage. Self-deslop and per-task Pat are skipped for the test-only diff under their documented rules.

Task 1 observed metadata source: `/Users/bob/.codex/sessions/2026/12/05/rollout-2026-12-05T23-51-16-01a24867-9019-7363-ae55-5a44a481bce0.jsonl`, turn_context line 10. Native worker `/root/ivan_tests` session 01a24867-9019-7363-ae55-5a44a481bce0; dispatch3ed56d7e; model gpt-6.1-sol, effort high, provider openai. Raw metadata bytes copied to sibling task-1-model.jsonl.

## Delivery boundary

The installed loop defers pushes until finalize. This build session does not push an unreviewed PRD or force Flux reconciliation. Task 3 validates release notes and records the read-only delivery checks to run after normal GitOps delivery. The live CronJob and next naturally scheduled Job verification remain required for finalize, not claimed complete in this build. No restart, test Job, induced failure, or test notification is permitted. Preserve both recorded failed pod UIDs.

Task1 strengthening: all8 Devon weak points strengthened, no in-contract dismissal. Commit47ee24c1. Expected-red run7 tests/14 assertion failure entries/exit1. Extracted embedded Python has7 test functions; mechanical tautology and split-hygiene checks pass. Tess actual metadata copied from `/Users/bob/.codex/sessions/2026/12/05/rollout-2026-12-05T23-58-49-01a2486e-7b8f-7bb0-91c7-11e89549d11c.jsonl` to sibling task-1-tess-model.jsonl.

## Bug-pattern sweep

Searched cluster-home/operations YAML for `m_after=`, `sleep 30`, `Restart did not recover`, and `probe_mopidy`: only this watchdog matches. The regression guard executes the actual manifest with simulated time, rather than a second implementation. The related hidden failure is a failed restart request followed by a successful wait; separate restart/wait fields and tests cover it in this PRD. No adjacent production edits are needed.

## Task2 pre-implementation verification

Task2 received its own opus Devon gate against earlier-task tests. All8 proven gaps were strengthened, no in-contract dismissal. Valid JSON-RPC IDs remain flexible instead of pinning id1. Test commit f3943ed4. Main red check:7 tests,15 assertion failure entries,exit1; see sibling task-2-red.txt. No harness errors. Mechanical tautology checker inspected7 extracted Python test functions, no findings; split hygiene passes. The first extracted style invocation used a shell-path diff and exited2 (candidate not inspected); rebuilt the diff for the extracted path, then style exits0. No implementation or test requirement was weakened.

Task2 test author actual metadata copied from `/Users/bob/.codex/sessions/2026/12/06/rollout-2026-12-06T00-08-12-01a24877-12c1-7bf3-9043-e149fd37733d.jsonl` to sibling task-2-tess-model.jsonl.

Task2 initial implementor raw model metadata copied from `/Users/bob/.codex/sessions/2026/12/06/rollout-2026-12-06T00-12-07-01a2487a-a901-7702-ba5f-f68f1aaae894.jsonl` to sibling task-2-ivan-initial-model.jsonl. Worker reports7 tests passed/exit0. Main requirement review identified a missing late-playing deadline test and insufficient release-note wording; these are repaired before accepting task completion. No original tests are weakened.

Main deadline regression:8 tests,7 pass,1 fails; AssertionError0!=1, candidate reports `outcome=recovered mopidy=playing snapserver=playing probes=1` after simulated121-second clock jump. First opus attempt recorded escalated with actual gpt-6.1-sol. The next bounded feedback attempt uses operator-authorized gpt-6-astra/high at logical opus; source initial+one-feedback budget preserved. No Fable dispatch and no new Devon round.

Task2 repair actual metadata copied from `/Users/bob/.codex/sessions/2026/12/06/rollout-2026-12-06T00-17-02-01a2487f-2863-75a3-88ef-d9c0765a61b0.jsonl` to sibling task-2-ivan-repair-model.jsonl. Actual gpt-6-astra/high, logical opus. Main narrow verification after fix commit5dd99336:8 tests passed,0 failures,exit0 (20.813 seconds), see task-2-green.txt. Self-deslop skips as trivial:32 insertions-7 deletions=25 net lines (<30),2 files. No changed production `.py` files, style gate clean; extracted test style and split hygiene both clean.

## Per-task review transport

Pat's first Kiro process served claude-sonnet-5.5/high. The completion-review transport had requested xhigh and correctly rejected that mismatch; its raw result is retained and is not an accepted review. Pat's installed source requires Sonnet/high, unlike the Opus/xhigh completion roster. The one source-permitted runner retry therefore uses the same guarded Kiro transport with high requested explicitly, not an accepted downgrade or a completion-review receipt. No native Claude retry, nesting-guard change, permission bypass or denied-path relocation. Both raw runs are retained.

Pat retry accepted: Kiro claude-sonnet-5.5/high, actual metadata verified, no permission denial. Parser returned3 LOW findings, no blocking correctness findings. Dispositions: (1) retain strict elapsed-time window because PRD says120 seconds including probe time; a clock jump past it is failed within-window recovery even if the last observation is playing. The regression preserves that observation. (2) Reject a rename-only suggestion: `now` is set unconditionally immediately after every recovery probe and is not changed by the later Snapserver diagnostic. No uninitialized/stale observation defect. (3) Reject claimed scope breach: separate Tess-owned test commits f3943ed4 and5a525443 preceded the fix; Ivan's test files remained read-only. Complete raw outputs and transport metadata remain in sibling pat files. No LOW is silently repaired in this loop. No completion lens ran here.

Task3 docs-only verification: radio release note validated, delivery report written with explicit PENDING checks and both baseline failed-pod UIDs. No live verification claimed. Tess/Devon/red-check/Pat skipped because no executable or test contract changes. Style clean, split hygiene skipped:no-tests, self-deslop skipped:trivial (one docs file). Actual model metadata copied from `/Users/bob/.codex/sessions/2026/12/06/rollout-2026-12-06T00-22-12-01a24883-e2b4-72a1-ad80-c21c0874bc53.jsonl`. All3 tasks complete locally; PRD completion remains gated by fresh review and delivery checks.

## Final phase verification

Observed 2026-12-05T23:25:30.284636+00:00. Canonical `autopilot verify --gate-command 'python3 docs/dev/tmp/verify-radio-build.py' --cycle1` ran the improvised local shell suite once: radio8 tests passed,0 failures,0 skipped; qbittorrent-port.sh and vpn-private-keys.sh also exit0. The CLI wrote last-verification.json at HEAD8601d446, dirty=false,recorded=true. Raw command results copied to sibling verification.txt. No pytest suite exists in this repo; the improvised test runner covers all3 cluster-home shell tests.

Separate required checks: repository `mise exec -- yamllint -c .github/yamllint.config.yaml .` exit0 with2 pre-existing missing-document-start warnings: cluster-home/test-area/koolna.yaml:1 and docs/dev/tmp/vpn-gateway-values.yaml:1. These files are outside PRD00005 and untouched. Follow-up: add YAML document starts during their owning maintenance work; these warnings are not hidden or fixed here. `mise exec -- ruff check buvisctl/` exits0 (`All checks passed!`). `git diff --check` exits0.

Task1: style_gate clean; split_hygiene clean (extracted embedded Python). Task2 final: style_gate clean; split_hygiene clean. Task3: style_gate clean; split_hygiene skipped:no-tests. Assumptions are in meta/assumptions.md. No live failure paths, notifications, restarts or manual Jobs were exercised. Live delivery remains PENDING per sibling delivery.md.

Fresh failed-pod preservation check (read-only):

```text
NAME                               UID                                    PHASE
snapcast-watchdog-29915080-lws8m   f7cb0d5f-cbe9-4fb8-b44f-f2674cd4efba   Failed
snapcast-watchdog-29917474-whkcc   8385991c-0311-4c86-968b-14a38132c7a7   Failed
```

Cleanup: removed this phase's isolated mutant trees and consumed scratch prompts, task payloads and extracted test copies. No worktrees or branches were created. Active verification helper and gate log remain for the fresh review; their durable snapshots are in sibling verification-runner.txt and verification.txt. No foreign files changed. The only two YAML warnings remain in their owning files.

Handoff commit recovery: record-store's broad pathspec included active host coordinator logs under autocodex-sessions/. Formatting hooks changed smart quotes, then the live log appended again during the permitted retry and collided with pre-commit's stash restoration. Those coordinator-only runtime files are outside the PRD implementation evidence. They are left unstaged, not deleted or committed; no formatting hook is bypassed. All worker turn_context and Kiro reviewer raw files are unchanged. The archive original-log-bytes.zip preserves the three available pre-format staged files (Pat prompt and two red outputs), with a SHA-256 manifest; it does not claim to contain original coordinator log bytes. A scoped commit records the prepared PRD artifacts and model audit with the same hooks enabled. No further broad record-store retry, implementation repair, review cycle or next gate runs here.
