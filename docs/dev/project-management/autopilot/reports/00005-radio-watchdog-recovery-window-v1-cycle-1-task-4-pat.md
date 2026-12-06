CLOSURE | resolved | "A late sleep wake can start a five-second recovery RPC at 118 seconds and finish polling at 123 seconds, violating the strict 120-second window. Reserve the full RPC budget before starting each probe." | The loop now re-reads `now=$(date +%s)` after the sleep and breaks on `[ "$((now + 5))" -gt "$recovery_deadline" ]`. This check runs whether or not a sleep happened, so no probe starts without the full 5-second budget. The recorded run reports the late-wake stopped and playing cases passing, and the late-response failure-evidence test still passing.

NO FINDINGS
