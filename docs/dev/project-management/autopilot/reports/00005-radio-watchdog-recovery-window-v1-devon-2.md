# Task2 adversarial evidence

Eight independently mutated scripts passed all7 tests in isolated copies, each exit0/OK. Durations15.581,15.368,15.327,15.221,15.539,15.680,16.076,15.195 seconds. No canonical production writes; all14 isolated files overwritten with required placeholder.

Wrong implementations: omit sleep15; Content-Type form-urlencoded; jsonrpc9.9; Snapserver timeout3600; clear token for low notifications; low message falsely reports failed recovery; print bearer token; coerce buffering to playing.

Weak points:
1. `test_initial_health_requires_both_services` - confirmation probes can run without the intended 15-second delay - assert the interval between initial checks.
2. `test_delayed_recovery_including_last_attempt_exits_successfully` - JSON-RPC probes can declare form data - assert `Content-Type: application/json` for both services.
3. `test_delayed_recovery_including_last_attempt_exits_successfully` - invalid JSON-RPC envelopes pass because the stub only checks methods - assert `jsonrpc == "2.0"` and request IDs.
4. `test_immediate_recovery_uses_only_mopidy` - Snapserver diagnostics can block for 3600 seconds - assert the diagnostic request timeout.
5. `test_immediate_recovery_uses_only_mopidy` - success notifications can omit the bearer credential - check authentication on notifications from successful recovery runs.
6. `test_immediate_recovery_uses_only_mopidy` - success notifications can falsely report stopped playback and failed recovery - assert the reported recovery outcome and final service states.
7. `test_failed_high_delivery_keeps_failure_summary` - stdout can disclose the bearer credential - assert the fixture token never appears in captured output or termination summaries.
8. `test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe` - untested playback values can be accepted as playing - add an unknown state and require failed recovery.
