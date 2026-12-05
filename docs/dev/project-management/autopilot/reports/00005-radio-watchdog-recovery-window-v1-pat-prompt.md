
You are Pat, the per-task code reviewer. Review the single task's committed
diff below. This review is READ-ONLY: report findings, change nothing.

## Task

Subject: Implement bounded radio recovery polling and retained evidence

Description:
Implement bounded radio recovery polling and retained evidence

Location: /Users/bob/git/src/github.com/buvis/clusters/cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml

Reuse: existing inline shell and cluster-home shell-test conventions.

Contract (verbatim):
## Functional Decomposition

### Capability: Confirm recovery

#### Feature: Poll Mopidy after one ordered restart

- **Description**: Allow playback time to resume before raising a manual-intervention alert.
- **Inputs**: The existing two-probe unhealthy decision and Mopidy playback RPC.
- **Outputs**: The existing warning followed by either one recovery notification or one high-priority notification.
- **Behavior**: Attempt snapserver restart and rollout wait first, then Mopidy restart and rollout wait, once each. Continue to Mopidy even if a snapserver command fails. Start the first recovery probe immediately after the rollout attempts. Start up to 12 probes at ten-second intervals within a 120-second window. Count request time toward the interval. Keep the existing five-second RPC timeout and stop when the window expires. Accept the first `playing`, including on the last attempt. Sample snapserver once after polling for diagnostic context. Only Mopidy decides recovery.

### Capability: Explain failed recovery

#### Feature: Preserve the last observation

- **Description**: Make failure evidence readable after kubelet logs and ntfy messages expire.
- **Inputs**: Result of each deployment's restart request and rollout wait, number of recovery probes, final Mopidy and snapserver states.
- **Outputs**: One compact, human-readable termination message and log line on either recovery outcome. Keep the outcome, mopidy, snapserver, probes, snapserver_rollout and mopidy_rollout fields as space-separated key=value pairs. Add snapserver_restart and mopidy_restart for the restart request exit codes. The two rollout fields hold the wait exit codes.
- **Behavior**: Record each command outcome separately. A successful wait cannot erase a failed restart request. Write the summary before attempting the final notification. An ntfy delivery failure still exits 1 with evidence intact. Include state and outcomes only. Kubernetes exposes the text written to `/dev/termination-log` in the terminated container status. [Kubernetes termination messages](https://kubernetes.io/docs/tasks/debug/debug-application/determine-reason-pod-failure/)

## Test Strategy

### Critical Scenarios

- A healthy initial check, or a healthy second check, exits 0 without restarts or alerts.
- Immediate recovery stops polling after one attempt. Recovery on the last attempt also exits 0. Both issue one warning and one low alert, including when snapserver's API is unreachable.
- Persistent `stopped` and persistent `unreachable` each exhaust the polling window, exit 1, attempt exactly one high alert and retain the correct final observations. Use a simulated clock and five-second probe latency to verify attempt spacing, the 120-second cap and no sleep after the final attempt.
- Exercise failed restart requests and failed rollout waits separately. Assert both deployments are attempted in order exactly once. A failed high-alert delivery leaves the original termination summary intact.

## Risks

- Slow RPC calls consume the Job budget. Limit polling to 120 seconds including probe time. Keep the existing 120-second rollout waits. Keep snapserver's retries outside the poll.
- Kubernetes retains the message only while the pod record exists. Write a short summary of outcomes with no credentials, headers or raw response bodies.

Details:
Implement the deadline-aware recovery polling algorithm. Preserve schedule, resources and all unrelated behavior. Read-only tests: /Users/bob/git/src/github.com/buvis/clusters/cluster-home/tests/snapcast-watchdog.sh

Acceptance criteria:
Implement polling and capture the four rollout command outcomes in the existing inline script (depends on Phase 0). Acceptance: the shell test verifies the cases below, including command order, exact attempt limit and persisted evidence.

Verify: bash cluster-home/tests/snapcast-watchdog.sh
Add the PRD release note in CHANGELOG.md in this same fix commit, per global blocking changelog rule. Phase 2 validates the note after behavior verification. Acceptance: the entry names the radio watchdog and its retained failure message.

Acceptance criteria:
Implement polling and capture the four rollout command outcomes in the existing inline script (depends on Phase 0). Acceptance: the shell test verifies the cases below, including command order, exact attempt limit and persisted evidence.

Verify: bash cluster-home/tests/snapcast-watchdog.sh
Add the PRD release note in CHANGELOG.md in this same fix commit, per global blocking changelog rule. Phase 2 validates the note after behavior verification. Acceptance: the entry names the radio watchdog and its retained failure message.

## Diff under review

```diff
diff --git a/CHANGELOG.md b/CHANGELOG.md
index e6a8912f..fc8d6ff2 100644
--- a/CHANGELOG.md
+++ b/CHANGELOG.md
@@ -16,6 +16,7 @@

 ### Fixed

+- **radio**: allow Mopidy up to two minutes to recover after watchdog restarts and retain a failure message in pod status if recovery misses the deadline
 - **windmill**: request the TLS certificate for windmill.buvis.net instead of an old host
 - **flux**: keep Git sync working when SSH port 22 is blocked
 - **media**: give Byparr 2 GiB to handle Cloudflare challenges
diff --git a/cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml b/cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml
index a262f351..69011797 100644
--- a/cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml
+++ b/cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml
@@ -181,12 +181,18 @@ spec:
                   # mopidy even if snapserver wait fails — half a recovery is worse
                   # than full attempt because mopidy's tcpclientsink to old snapserver
                   # is dead and won't auto-reconnect.
-                  kubectl -n radio rollout restart deployment/snapserver || true
-                  kubectl -n radio rollout status deployment/snapserver --timeout=120s || \
+                  kubectl -n radio rollout restart deployment/snapserver
+                  snapserver_restart=$?
+                  kubectl -n radio rollout status deployment/snapserver --timeout=120s
+                  snapserver_rollout=$?
+                  [ "$snapserver_rollout" -eq 0 ] || \
                     echo "warn: snapserver rollout status failed (continuing anyway)"

-                  kubectl -n radio rollout restart deployment/mopidy || true
-                  kubectl -n radio rollout status deployment/mopidy --timeout=120s || \
+                  kubectl -n radio rollout restart deployment/mopidy
+                  mopidy_restart=$?
+                  kubectl -n radio rollout status deployment/mopidy --timeout=120s
+                  mopidy_rollout=$?
+                  [ "$mopidy_rollout" -eq 0 ] || \
                     echo "warn: mopidy rollout status failed (continuing anyway)"

                   # Give mopidy time to reconnect to snapserver and start playback
@@ -194,12 +200,30 @@ spec:
                   # Recovery success criterion: mopidy reports "playing".
                   # We don't require snapserver=playing because snapserver's HTTP API
                   # is unreliable and would cause false "did not recover" outcomes.
-                  sleep 30
-                  m_after=$(probe_mopidy)
+                  recovery_start=$(date +%s)
+                  recovery_deadline=$((recovery_start + 120))
+                  probes=0
+                  while :; do
+                    m_after=$(probe_mopidy)
+                    probes=$((probes + 1))
+                    now=$(date +%s)
+                    [ "$m_after" = "playing" ] && break
+                    [ "$probes" -ge 12 ] && break
+                    [ "$now" -ge "$recovery_deadline" ] && break
+                    delay=$((recovery_start + probes * 10 - now))
+                    [ "$delay" -gt 0 ] && sleep "$delay"
+                    [ "$(date +%s)" -ge "$recovery_deadline" ] && break
+                  done
                   ss_after=$(probe_snapserver)
                   echo "after restart: mopidy=$m_after snapserver=$ss_after"

-                  if [ "$m_after" = "playing" ]; then
+                  outcome=failed
+                  [ "$m_after" = "playing" ] && [ "$now" -le "$recovery_deadline" ] && outcome=recovered
+                  summary="outcome=$outcome mopidy=$m_after snapserver=$ss_after probes=$probes snapserver_restart=$snapserver_restart snapserver_rollout=$snapserver_rollout mopidy_restart=$mopidy_restart mopidy_rollout=$mopidy_rollout"
+                  echo "$summary" > /dev/termination-log
+                  echo "$summary"
+
+                  if [ "$outcome" = "recovered" ]; then
                     notify "snapcast-watchdog" "low" "white_check_mark,radio" \
                       "Recovered. Mopidy=playing, snapserver=$ss_after."
                     exit 0
diff --git a/cluster-home/tests/snapcast-watchdog.sh b/cluster-home/tests/snapcast-watchdog.sh
index 2d02a586..8bd5d70b 100644
--- a/cluster-home/tests/snapcast-watchdog.sh
+++ b/cluster-home/tests/snapcast-watchdog.sh
@@ -72,10 +72,14 @@ elif name == "kubectl":
     sys.exit(config.get(key, 0))
 elif name == "curl":
     url = args[-1]
-    event("request", url=url)
     recovery = (root / "recovery_start").exists()
     data = next((args[i + 1] for i, value in enumerate(args)
                  if value in ("-d", "--data", "--data-raw")), "")
+    headers = [args[i + 1] for i, value in enumerate(args) if value in ("-H", "--header")]
+    timeout = args[args.index("--max-time") + 1] if "--max-time" in args else None
+    rpc = json.loads(data) if url in (config["endpoints"]["mopidy"],
+                                         config["endpoints"]["snapserver"]) else None
+    event("request", url=url, headers=headers, timeout=timeout, rpc=rpc)
     if url == config["endpoints"]["mopidy"]:
         assert args[args.index("--max-time") + 1] == "5", args
         key = "recovery" if recovery else "initial"
@@ -100,12 +104,13 @@ elif name == "curl":
         if not body:
             sys.exit(7)
     elif url == config["endpoints"]["notify"]:
-        headers = [args[i + 1] for i, value in enumerate(args) if value == "-H"]
         priority = next(value.split(": ", 1)[1] for value in headers
                         if value.startswith("Priority: "))
         summary = root / "termination-log"
-        timeout = args[args.index("--max-time") + 1] if "--max-time" in args else None
+        authenticated = [header for header in headers if header.lower().startswith("authorization:")]
+        authenticated = authenticated == ["Authorization: Bearer " + config["token"]]
         event("notify", priority=priority, headers=headers, body=data, timeout=timeout,
+              authenticated=authenticated,
               summary=summary.read_text() if summary.exists() else "")
         if priority == "high" and config.get("fail_high", False):
             sys.exit(22)
@@ -156,8 +161,14 @@ class WatchdogTests(unittest.TestCase):
                          NTFY_URL=config["endpoints"]["notify"], NTFY_TOKEN=config["token"]))
             events = [json.loads(line) for line in (root / "events").read_text().splitlines()]
             summary = root / "termination-log"
-            return dict(code=result.returncode, output=result.stdout + result.stderr, events=events,
-                        summary=summary.read_text() if summary.exists() else "",
+            summary = summary.read_text() if summary.exists() else ""
+            output = result.stdout + result.stderr
+            leaked = any(config["token"] in text for text in
+                         [output, summary, *(event.get("summary", "") for event in events)])
+            redact = lambda text: text.replace(config["token"], "[redacted]")
+            return dict(code=result.returncode, output=redact(output),
+                        events=json.loads(redact(json.dumps(events))), summary=redact(summary),
+                        token_leaked=leaked,
                         end=int((root / "clock").read_text()),
                         start=int((root / "recovery_start").read_text())
                         if (root / "recovery_start").exists() else None)
@@ -172,8 +183,22 @@ class WatchdogTests(unittest.TestCase):
                           ("mopidy", "restart"), ("mopidy", "status")])

     def assert_notifications(self, result, final):
-        self.assertEqual([event["priority"] for event in self.select(result, "notify")],
-                         ["default", final])
+        notifications = self.select(result, "notify")
+        self.assertEqual([event["priority"] for event in notifications], ["default", final])
+        for notification in notifications:
+            self.assertTrue(notification["authenticated"], "notification bearer credential missing or wrong")
+            self.assertEqual(notification["timeout"], "10")
+
+    def assert_rpc_requests(self, result):
+        for request in self.select(result, "request"):
+            if request["rpc"] is None:
+                continue
+            headers = {key.lower(): value.strip() for header in request["headers"]
+                       for key, _, value in [header.partition(":")]}
+            self.assertEqual(headers.get("content-type"), "application/json")
+            self.assertEqual(request["rpc"].get("jsonrpc"), "2.0")
+            self.assertIn("id", request["rpc"])
+            self.assertIn(type(request["rpc"]["id"]), (str, int, float, type(None)))

     def assert_summary(self, result, outcome, mopidy, snapserver, probes, **statuses):
         expected = dict(outcome=outcome, mopidy=mopidy, snapserver=snapserver, probes=str(probes),
@@ -204,6 +229,9 @@ class WatchdogTests(unittest.TestCase):
                 self.assertEqual(result["code"], 0, result["output"])
                 self.assertEqual(self.select(result, "kubectl"), [])
                 self.assertEqual(self.select(result, "notify"), [])
+                expected = [3] if len(states) == 1 else [3, 18]
+                for service in ("mopidy", "snapserver"):
+                    self.assertEqual([event["time"] for event in self.select(result, service)], expected)
         with self.subTest(mopidy="playing", snapserver="idle"):
             result = self.run_watchdog(initial=["playing"], snapserver="idle")
             self.assertEqual(result["code"], 0, result["output"])
@@ -218,6 +246,7 @@ class WatchdogTests(unittest.TestCase):
                 self.assertEqual(result["code"], 0, "delayed recovery must succeed: " + result["output"])
                 self.assertEqual({event["method"] for event in self.select(result, "mopidy")},
                                  {"core.playback.get_state"})
+                self.assert_rpc_requests(result)
                 self.assert_restarts(result)
                 self.assert_notifications(result, "low")
                 self.assert_polling(result, attempts, latency=5)
@@ -235,13 +264,21 @@ class WatchdogTests(unittest.TestCase):
                                  set(endpoints.values()))
                 self.assertEqual({event["method"] for event in self.select(result, "snapserver")},
                                  {"Server.GetStatus"})
+                for request in self.select(result, "request"):
+                    if request["url"] == endpoints["snapserver"]:
+                        self.assertEqual(request["timeout"], "8")
                 self.assert_restarts(result)
                 self.assert_notifications(result, "low")
+                body = self.select(result, "notify")[-1]["body"].lower()
+                self.assertIn("playing", body)
+                self.assertIn(snapserver, body)
+                self.assertRegex(body, r"recover(?:ed|y.*success)|resum(?:ed|ing)|restored")
+                self.assertNotRegex(body, r"not\s+recover|recovery\s+fail|\bstopped\b")
                 self.assert_polling(result, 1)
                 self.assert_summary(result, "recovered", "playing", snapserver, 1)

     def test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe(self):
-        for state in ("stopped", "unreachable", "paused"):
+        for state in ("stopped", "unreachable", "paused", "buffering"):
             with self.subTest(state=state):
                 result = self.run_watchdog(recovery=[state], latency=5)
                 self.assertEqual(result["code"], 1, result["output"])
@@ -260,6 +297,19 @@ class WatchdogTests(unittest.TestCase):
         self.assertEqual(result["end"] - result["start"], 120)
         self.assert_summary(result, "failed", "stopped", "playing", 2)

+    def test_playing_observed_after_deadline_retains_failure_evidence(self):
+        # A forward clock jump crosses the deadline during the first recovery probe.
+        result = self.run_watchdog(recovery=["playing"], latency=121)
+        self.assertEqual(result["code"], 1, result["output"])
+        self.assert_restarts(result)
+        self.assert_notifications(result, "high")
+        recovery = [event for event in self.select(result, "mopidy") if event["recovery"]]
+        self.assertEqual([event["time"] - result["start"] for event in recovery], [0])
+        self.assertEqual(result["end"] - result["start"], 121)
+        self.assertEqual([event for event in self.select(result, "sleep")
+                          if event["time"] >= result["start"] + 120], [])
+        self.assert_summary(result, "failed", "playing", "playing", 1)
+
     def test_restart_and_rollout_failures_are_kept_separate(self):
         for field in ("snapserver_restart", "snapserver_rollout", "mopidy_restart", "mopidy_rollout"):
             with self.subTest(field=field):
@@ -272,14 +322,10 @@ class WatchdogTests(unittest.TestCase):
     def test_failed_high_delivery_keeps_failure_summary(self):
         token = "different-offline-bearer-token"
         result = self.run_watchdog(recovery=["stopped"], fail_high=True, token=token)
+        self.assertFalse(result["token_leaked"], "bearer credential disclosed in output or termination summary")
         self.assertEqual(result["code"], 1, result["output"])
         self.assert_notifications(result, "high")
         notifications = self.select(result, "notify")
-        for notification in notifications:
-            self.assertEqual([header for header in notification["headers"]
-                              if header.lower().startswith("authorization:")],
-                             ["Authorization: Bearer " + token])
-            self.assertEqual(notification["timeout"], "10")
         body = notifications[-1]["body"].lower()
         self.assertIn("stopped", body)
         self.assertIn("playing", body)
```

## Recorded verification

The task's tests were run before this review. This is what they reported:

Command: bash cluster-home/tests/snapcast-watchdog.sh
exit=0
test_delayed_recovery_including_last_attempt_exits_successfully (__main__.WatchdogTests.test_delayed_recovery_including_last_attempt_exits_successfully) ... ok
test_expired_window_never_starts_another_probe (__main__.WatchdogTests.test_expired_window_never_starts_another_probe) ... ok
test_failed_high_delivery_keeps_failure_summary (__main__.WatchdogTests.test_failed_high_delivery_keeps_failure_summary) ... ok
test_immediate_recovery_uses_only_mopidy (__main__.WatchdogTests.test_immediate_recovery_uses_only_mopidy) ... ok
test_initial_health_requires_both_services (__main__.WatchdogTests.test_initial_health_requires_both_services) ... ok
test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe (__main__.WatchdogTests.test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe) ... ok
test_playing_observed_after_deadline_retains_failure_evidence (__main__.WatchdogTests.test_playing_observed_after_deadline_retains_failure_evidence) ... ok
test_restart_and_rollout_failures_are_kept_separate (__main__.WatchdogTests.test_restart_and_rollout_failures_are_kept_separate) ... ok

----------------------------------------------------------------------
Ran 8 tests in 20.813s

OK


Judge only from this prompt: the diff above, the task text, and this recorded
result. Do not read other files, run commands, or re-run the tests. What is not
in this prompt is not evidence, and a finding you cannot ground in what is here
is one you should not report.

# Simplification Mandate (step 5.7 reviewer-prompt appendix)

Append this block **verbatim** to every per-task code-reviewer prompt (see
`SKILL.md` step 5.7). It ships inside the prompt, so it must stay
self-contained.

> Beyond bugs, actively hunt for simplification in the diff under review. For
> every added or changed file, ask "what would make this simpler to read
> without changing what it does?" and flag concrete behavior-preserving
> opportunities to: reduce complexity (needless indirection, dead branches,
> single-caller abstractions, nesting deeper than 4 levels, functions over 50
> lines); eliminate redundancy (logic duplicated within the diff or against
> existing code, a helper that reimplements a stdlib or existing utility);
> improve naming (names that state intent, no opaque abbreviations); and
> remove dead code. Follow CLAUDE.md / AGENTS.md conventions and the
> surrounding code's style.
>
> Report each concrete behavior-preserving simplification as a LOW finding,
> with file:line, the current shape, and the simpler replacement. LOW findings
> are carried to the PRD-level review, never retried here.
>
> Do not over-simplify: never propose a change that trades clarity for
> brevity, drops error handling, collapses a deliberate boundary, or removes a
> documented invariant. Simpler means easier to read and maintain, not shorter
> at any cost. If a change would alter behavior, it is out of scope — do not
> flag it.


## Reporting contract

Report one finding per line, in exactly this shape:

SEVERITY | file:line | issue | fix

Severities are CRITICAL, HIGH, MEDIUM, LOW.

Severity has a fixed meaning here, and it decides what happens next. MEDIUM is
reserved for a correctness or security defect this diff introduces that its own
tests do not catch: a wrong result, an unhandled error path, data loss,
injection, secret exposure, or a missing authorization check. Style, naming,
duplication, structure and maintainability are LOW, and so is every
behavior-preserving simplification, whatever its size. A LOW is noted and
carried to the PRD-level review; it is never retried in this loop.

If the diff has no findings, emit the literal line:

NO FINDINGS

## Closure verdicts (only when the description carries a findings block)

When the Description above contains a `### Findings (verbatim)` block, this is
a rework task and each quoted finding is a claim to check. Before your findings
lines, emit one verdict per quoted finding, in this shape:

CLOSURE | resolved|unresolved | <the finding, quoted> | <one line of evidence from the diff>

Judge each finding against the diff, not against the commit message and not
against how clean the code reads. A diff that improves the file while leaving
the quoted defect reachable is `unresolved`. Quote the line that resolves it,
or say what still reaches the defect. Emit a verdict for every quoted finding,
including ones you judge already fixed elsewhere.
