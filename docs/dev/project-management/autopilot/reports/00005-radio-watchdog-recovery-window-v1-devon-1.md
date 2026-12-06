# Task 1 adversarial evidence

Eight independently mutated scripts passed all seven tests in isolated copies. No canonical production writes.

Wrong implementations: override runtime URLs; omit bearer header; use core.playback.stop; use Server.DeleteStream; skip initial Snapserver; claim healthy in failure notice; accept paused as recovery; notification timeout999999.

Each runner exit0 and OK. Durations respectively13.252,16.197,16.197,16.189,14.182,16.200,16.198,16.182 seconds.

Weak points:
1. test_immediate_recovery_uses_only_mopidy - hardcoded fixture URLs ignore runtime inputs - run with different supplied endpoint URLs and assert each request uses them.
2. test_failed_high_delivery_keeps_failure_summary - notifications omit bearer authentication - assert the exact Authorization header uses the supplied token.
3. test_delayed_recovery_including_last_attempt_exits_successfully - a probe sends core.playback.stop instead of reading playback state - parse -d and assert the expected Mopidy RPC method.
4. test_immediate_recovery_uses_only_mopidy - diagnostics send Server.DeleteStream instead of requesting status - parse -d and assert Server.GetStatus.
5. test_healthy_initial_or_second_probe_does_not_restart_or_notify - initial health ignores Snapserver completely - add persistent mopidy=playing, snapserver=idle and assert restart and notification.
6. test_failed_high_delivery_keeps_failure_summary - a failure notification falsely says Everything is healthy - capture notification bodies and assert outcome and observed states.
7. test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe - paused playback counts as recovery - include persistent paused and assert failure after the bounded recovery window.
8. test_failed_high_delivery_keeps_failure_summary - notification delivery uses a 999999-second timeout - assert the notification request has its intended finite --max-time.
