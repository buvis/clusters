# PRD00005 implementation model audit

The JSON audit binds PRD,cycle1,work_start_sha and all implementation attempts. Raw turn_context lines are copied byte-for-byte from native worker session logs, not model names mined from prompts. Their SHA-256 excludes the newline. Agent paths and original session-file paths are correlated in the build evidence. Native dispatch ledger IDs: task1 Ivan3ed56d7e/Tess7d8bd6a3; task2 Tess729f812b/deadlinef33fcdc3, Ivaneb223a63/repair719f0315; task3 Ivan0e784bd8. All logical tiers are opus; the actual models below govern routing.

| Task | Native agent | Observed model/effort | Retained raw evidence | Turn ID |
|---|---|---|---|---|
| 1 | `/root/ivan_tests` | `gpt-6.1-sol` / high | `00005-radio-watchdog-recovery-window-v1-task-1-model.jsonl:1` | `01a24867-9033-7931-8eb5-be1957c4c648` |
| 1 | `/root/tess_strengthen` | `gpt-6.1-sol` / high | `00005-radio-watchdog-recovery-window-v1-task-1-tess-model.jsonl:1` | `01a2486e-7bc0-7911-8149-3957c6f254b8` |
| 2 | `/root/tess_polling` | `gpt-6.1-sol` / high | `00005-radio-watchdog-recovery-window-v1-task-2-tess-model.jsonl:1` | `01a24877-12e1-7ff0-b1fa-6f644efc5c5f` |
| 2 | `/root/tess_deadline` | `gpt-6.1-sol` / high | `00005-radio-watchdog-recovery-window-v1-task-2-tess-deadline-model.jsonl:1` | `01a2487d-9343-7932-be2b-5bf1ad3cd5ac` |
| 2 | `/root/ivan_polling` | `gpt-6.1-sol` / high | `00005-radio-watchdog-recovery-window-v1-task-2-ivan-initial-model.jsonl:1` | `01a2487a-a92a-7fa0-8289-b43cf91adefc` |
| 2 | `/root/ivan_deadline` | `gpt-6-astra` / high | `00005-radio-watchdog-recovery-window-v1-task-2-ivan-repair-model.jsonl:1` | `01a2487f-2887-7ee1-99cb-5535686c2333` |
| 3 | `/root/ivan_delivery` | `gpt-6.1-sol` / high | `00005-radio-watchdog-recovery-window-v1-task-3-model.jsonl:1` | `01a24883-e2d3-7202-8644-817eefa5e1a5` |

Task1 includes both initial test authoring and strengthening. Task2 includes both test writers, initial implementation and the bounded Astra repair. Initial gpt-6.1-sol contribution remains in attempt1 with outcome escalated; final gpt-6-astra/high contribution is attempt2 completed. The trigger is the verified late-playing regression, not the opus label alone. This was the initial+one-feedback budget, not Fable. Task3 is delivery-handoff documentation, not a claim of live verification.

The original implementation work starts at d1f284e1 and includes the separate test commits a5d2f705,47ee24c1,f3943ed4,5a525443, fix5dd99336 and docs8601d446. All test writers and contributing attempts are included. Devon only modified isolated disposable copies, restored them, and contributed no canonical code. The coordinator performed planning, deterministic gates and work-management writes; no application implementation. Kiro Pat was read-only. Those models are excluded from implementation provenance.

Every observed contributing model is OpenAI GPT. The required fresh completion roster is Anthropic Claude Opus/xhigh for Alice,Blake,Bob across the entire change. Native Claude is quota-exhausted until10:00 Prague; use authorized Kiro/Copilot alternatives with observed Opus/xhigh evidence. Pat's Sonnet/high transport and verdict are per-task evidence only, not completion receipts. No completion lens ran in the build session.
