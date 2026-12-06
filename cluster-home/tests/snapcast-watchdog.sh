#!/usr/bin/env bash
# Execute the manifest shell with an isolated PATH and a simulated clock.
set -euo pipefail
repo_root=$(cd "$(dirname "$0")/../.." && pwd)
python3 - "$repo_root" <<'PYTHON'
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(sys.argv.pop())
MANIFEST = ROOT / "cluster-home/operations/radio/snapcast-watchdog/cronjob.yaml"
source = MANIFEST.read_text()
block = source.split("                - |\n", 1)[1]
lines = []
for line in block.splitlines():
    if line and not line.startswith("                  "):
        break
    lines.append(line[18:])
SCRIPT = "\n".join(lines).replace("$${", "${") + "\n"

STUB = r'''import json
import os
from pathlib import Path
import sys

root = Path(os.environ["FIXTURE"])
config = json.loads((root / "config").read_text())
args = sys.argv[1:]
name = Path(sys.argv[0]).name

def now():
    return int((root / "clock").read_text())

def advance(seconds):
    (root / "clock").write_text(str(now() + seconds))

def event(kind, **values):
    with (root / "events").open("a") as output:
        output.write(json.dumps(dict(kind=kind, time=now(), **values)) + "\n")

def count(key):
    path = root / key
    value = int(path.read_text()) if path.exists() else 0
    path.write_text(str(value + 1))
    return value

if name == "sleep":
    event("sleep", seconds=int(args[0]))
    recovery_start = root / "recovery_start"
    if recovery_start.exists() and config.get("late_wake") is not None:
        advance(max(int(args[0]), int(recovery_start.read_text()) + config["late_wake"] - now()))
    else:
        advance(int(args[0]))
elif name == "date":
    assert args == ["+%s"], args
    print(now())
elif name == "kubectl":
    assert args[:3] == ["-n", "radio", "rollout"], args
    action, deployment = args[3:5]
    deployment = deployment.removeprefix("deployment/")
    assert deployment in ("snapserver", "mopidy"), args
    assert action in ("restart", "status"), args
    if action == "status":
        assert args[5:] == ["--timeout=120s"], args
    else:
        assert len(args) == 5, args
    key = deployment + ("_restart" if action == "restart" else "_rollout")
    event("kubectl", action=action, deployment=deployment)
    if action == "status" and deployment == "mopidy":
        (root / "recovery_start").write_text(str(now()))
    sys.exit(config.get(key, 0))
elif name == "curl":
    url = args[-1]
    recovery = (root / "recovery_start").exists()
    data = next((args[i + 1] for i, value in enumerate(args)
                 if value in ("-d", "--data", "--data-raw")), "")
    headers = [args[i + 1] for i, value in enumerate(args) if value in ("-H", "--header")]
    timeout = args[args.index("--max-time") + 1] if "--max-time" in args else None
    rpc = json.loads(data) if url in (config["endpoints"]["mopidy"],
                                         config["endpoints"]["snapserver"]) else None
    event("request", url=url, headers=headers, timeout=timeout, rpc=rpc)
    if url == config["endpoints"]["mopidy"]:
        assert args[args.index("--max-time") + 1] == "5", args
        key = "recovery" if recovery else "initial"
        index = count(key + "_mopidy_count")
        states = config[key]
        state = states[min(index, len(states) - 1)]
        event("mopidy", recovery=recovery, state=state,
              method=json.loads(data).get("method"))
        if recovery:
            advance(config.get("latency", 0))
        if state == "unreachable":
            sys.exit(28)
        print(json.dumps({"result": state}))
    elif url == config["endpoints"]["snapserver"]:
        state = config.get("snapserver", "playing")
        event("snapserver", recovery=recovery, state=state,
              method=json.loads(data).get("method"))
        body = "" if state == "unreachable" else json.dumps(
            {"result": {"server": {"streams": [{"status": state}]}}})
        Path(args[args.index("-o") + 1]).write_text(body)
        print("HTTP=200 BYTES=" + str(len(body)) + " TIME=0")
        if not body:
            sys.exit(7)
    elif url == config["endpoints"]["notify"]:
        priority = next(value.split(": ", 1)[1] for value in headers
                        if value.startswith("Priority: "))
        summary = root / "termination-log"
        authenticated = [header for header in headers if header.lower().startswith("authorization:")]
        authenticated = authenticated == ["Authorization: Bearer " + config["token"]]
        event("notify", priority=priority, headers=headers, body=data, timeout=timeout,
              authenticated=authenticated,
              summary=summary.read_text() if summary.exists() else "")
        if priority == "high" and config.get("fail_high", False):
            sys.exit(22)
    else:
        raise AssertionError("Unexpected URL: " + url)
elif name == "jq":
    query = args[1]
    data = json.loads(Path(args[2]).read_text() if len(args) > 2 else sys.stdin.read())
    if query == ".result // empty":
        print(data.get("result", ""))
    elif query == ".result.server.streams[0].status // empty":
        print(data["result"]["server"]["streams"][0].get("status", ""))
    else:
        raise AssertionError(query)
else:
    raise AssertionError(name)
'''


class WatchdogTests(unittest.TestCase):
    def run_watchdog(self, **config):
        config = dict(initial=["stopped", "stopped"], recovery=["playing"],
                      endpoints=dict(mopidy="http://fixture/mopidy",
                                     snapserver="http://fixture/snapserver",
                                     notify="http://fixture/ntfy"), token="offline-fixture") | config
        with tempfile.TemporaryDirectory(prefix="snapcast-watchdog-") as temporary:
            root = Path(temporary)
            (root / "bin").mkdir()
            (root / "clock").write_text("0")
            (root / "config").write_text(json.dumps(config))
            (root / "events").write_text("")
            stub = root / "stub"
            stub.write_text("#!" + sys.executable + "\n" + STUB)
            stub.chmod(0o755)
            for name in ("curl", "kubectl", "jq", "date", "sleep"):
                (root / "bin" / name).symlink_to(stub)
            for name in ("mktemp", "rm", "tr", "wc"):
                executable = shutil.which(name)
                self.assertIsNotNone(executable, name + " is required")
                (root / "bin" / name).symlink_to(executable)
            script = root / "watchdog.sh"
            script.write_text(SCRIPT.replace("/dev/termination-log", str(root / "termination-log")))
            result = subprocess.run(
                ["/bin/sh", str(script)], text=True, errors="replace", capture_output=True, timeout=10,
                env=dict(os.environ, PATH=str(root / "bin"), FIXTURE=str(root), LC_ALL="C",
                         MOPIDY_URL=config["endpoints"]["mopidy"],
                         SNAPSERVER_URL=config["endpoints"]["snapserver"],
                         NTFY_URL=config["endpoints"]["notify"], NTFY_TOKEN=config["token"]))
            events = [json.loads(line) for line in (root / "events").read_text().splitlines()]
            summary = root / "termination-log"
            summary = summary.read_text() if summary.exists() else ""
            output = result.stdout + result.stderr
            leaked = any(config["token"] in text for text in
                         [output, summary, *(event.get("summary", "") for event in events)])
            redact = lambda text: text.replace(config["token"], "[redacted]")
            return dict(code=result.returncode, output=redact(output),
                        events=json.loads(redact(json.dumps(events))), summary=redact(summary),
                        token_leaked=leaked,
                        end=int((root / "clock").read_text()),
                        start=int((root / "recovery_start").read_text())
                        if (root / "recovery_start").exists() else None)

    def select(self, result, kind):
        return [event for event in result["events"] if event["kind"] == kind]

    def assert_restarts(self, result):
        commands = self.select(result, "kubectl")
        self.assertEqual([(event["deployment"], event["action"]) for event in commands],
                         [("snapserver", "restart"), ("snapserver", "status"),
                          ("mopidy", "restart"), ("mopidy", "status")])

    def assert_notifications(self, result, final):
        notifications = self.select(result, "notify")
        self.assertEqual([event["priority"] for event in notifications], ["default", final])
        for notification in notifications:
            self.assertTrue(notification["authenticated"], "notification bearer credential missing or wrong")
            self.assertEqual(notification["timeout"], "10")

    def assert_rpc_requests(self, result):
        for request in self.select(result, "request"):
            if request["rpc"] is None:
                continue
            headers = {key.lower(): value.strip() for header in request["headers"]
                       for key, _, value in [header.partition(":")]}
            self.assertEqual(headers.get("content-type"), "application/json")
            self.assertEqual(request["rpc"].get("jsonrpc"), "2.0")
            self.assertIn("id", request["rpc"])
            self.assertIn(type(request["rpc"]["id"]), (str, int, float, type(None)))

    def assert_summary(self, result, outcome, mopidy, snapserver, probes, **statuses):
        expected = dict(outcome=outcome, mopidy=mopidy, snapserver=snapserver, probes=str(probes),
                        snapserver_restart="0", snapserver_rollout="0",
                        mopidy_restart="0", mopidy_rollout="0")
        expected.update({key: str(value) for key, value in statuses.items()})
        self.assertTrue(result["summary"].strip(), "termination summary missing")
        fields = dict(part.split("=", 1) for part in result["summary"].split())
        self.assertEqual(fields, expected)
        self.assertIn(result["summary"].strip(), result["output"])
        final = self.select(result, "notify")[-1]
        self.assertEqual(final["summary"], result["summary"], "summary must precede final notification")

    def assert_polling(self, result, probes, latency=0):
        recovery = [event for event in self.select(result, "mopidy") if event["recovery"]]
        self.assertEqual(len(recovery), probes)
        self.assertEqual([event["time"] - result["start"] for event in recovery],
                         list(range(0, probes * 10, 10)))
        diagnostic = [event for event in self.select(result, "snapserver") if event["recovery"]]
        self.assertEqual(len(diagnostic), 3 if diagnostic[0]["state"] == "unreachable" else 1)
        self.assertGreaterEqual(diagnostic[0]["time"], recovery[-1]["time"] + latency)
        self.assertLessEqual(recovery[-1]["time"] + latency - result["start"], 120)

    def test_initial_health_requires_both_services(self):
        for states in (["playing"], ["stopped", "playing"]):
            with self.subTest(states=states):
                result = self.run_watchdog(initial=states)
                self.assertEqual(result["code"], 0, result["output"])
                self.assertEqual(self.select(result, "kubectl"), [])
                self.assertEqual(self.select(result, "notify"), [])
                expected = [3] if len(states) == 1 else [3, 18]
                for service in ("mopidy", "snapserver"):
                    self.assertEqual([event["time"] for event in self.select(result, service)], expected)
        with self.subTest(mopidy="playing", snapserver="idle"):
            result = self.run_watchdog(initial=["playing"], snapserver="idle")
            self.assertEqual(result["code"], 0, result["output"])
            self.assert_restarts(result)
            self.assert_notifications(result, "low")

    def test_delayed_recovery_including_last_attempt_exits_successfully(self):
        for attempts, snapserver in ((3, "playing"), (12, "playing"), (12, "unreachable")):
            with self.subTest(attempts=attempts, snapserver=snapserver):
                result = self.run_watchdog(recovery=["stopped"] * (attempts - 1) + ["playing"],
                                           latency=5, snapserver=snapserver)
                self.assertEqual(result["code"], 0, "delayed recovery must succeed: " + result["output"])
                self.assertEqual({event["method"] for event in self.select(result, "mopidy")},
                                 {"core.playback.get_state"})
                self.assert_rpc_requests(result)
                self.assert_restarts(result)
                self.assert_notifications(result, "low")
                self.assert_polling(result, attempts, latency=5)
                self.assert_summary(result, "recovered", "playing", snapserver, attempts)

    def test_immediate_recovery_uses_only_mopidy(self):
        endpoints = dict(mopidy="http://alternate.invalid/playback/rpc",
                         snapserver="http://alternate.invalid/audio/jsonrpc",
                         notify="http://alerts.invalid/topic")
        for snapserver in ("unreachable", "idle"):
            with self.subTest(snapserver=snapserver):
                result = self.run_watchdog(snapserver=snapserver, endpoints=endpoints)
                self.assertEqual(result["code"], 0, result["output"])
                self.assertEqual({event["url"] for event in self.select(result, "request")},
                                 set(endpoints.values()))
                self.assertEqual({event["method"] for event in self.select(result, "snapserver")},
                                 {"Server.GetStatus"})
                for request in self.select(result, "request"):
                    if request["url"] == endpoints["snapserver"]:
                        self.assertEqual(request["timeout"], "8")
                self.assert_restarts(result)
                self.assert_notifications(result, "low")
                body = self.select(result, "notify")[-1]["body"].lower()
                self.assertIn("playing", body)
                self.assertIn(snapserver, body)
                self.assertRegex(body, r"recover(?:ed|y.*success)|resum(?:ed|ing)|restored")
                self.assertNotRegex(body, r"not\s+recover|recovery\s+fail|\bstopped\b")
                self.assert_polling(result, 1)
                self.assert_summary(result, "recovered", "playing", snapserver, 1)

    def test_persistent_failure_counts_request_time_and_never_sleeps_after_last_probe(self):
        for state in ("stopped", "unreachable", "paused", "buffering"):
            with self.subTest(state=state):
                result = self.run_watchdog(recovery=[state], latency=5)
                self.assertEqual(result["code"], 1, result["output"])
                self.assert_restarts(result)
                self.assert_notifications(result, "high")
                self.assert_polling(result, 12, latency=5)
                self.assertEqual(result["end"] - result["start"], 115)
                self.assert_summary(result, "failed", state, "playing", 12)

    def test_expired_window_never_starts_another_probe(self):
        # Simulate a clock jump while a request is in flight.
        result = self.run_watchdog(recovery=["stopped"], latency=60)
        recovery = [event for event in self.select(result, "mopidy") if event["recovery"]]
        self.assertEqual(result["code"], 1, result["output"])
        self.assertEqual([event["time"] - result["start"] for event in recovery], [0, 60])
        self.assertEqual(result["end"] - result["start"], 120)
        self.assert_summary(result, "failed", "stopped", "playing", 2)

    def test_late_wake_requires_full_request_budget_before_another_probe(self):
        for late_state in ("stopped", "playing"):
            result = self.run_watchdog(recovery=["stopped", late_state], latency=5, late_wake=118)
            recovery = [event for event in self.select(result, "mopidy") if event["recovery"]]
            with self.subTest(late_state=late_state, check="request budget"):
                self.assertTrue(all(event["time"] - result["start"] + 5 <= 120
                                    for event in recovery),
                                "a recovery RPC started without its full five-second budget")
            with self.subTest(late_state=late_state, check="polling deadline"):
                self.assertLessEqual(result["end"] - result["start"], 120)
            with self.subTest(late_state=late_state, check="failure evidence"):
                self.assertEqual(result["code"], 1, result["output"])
                self.assert_restarts(result)
                self.assert_notifications(result, "high")
                self.assert_summary(result, "failed", "stopped", "playing", 1)

    def test_wake_with_exact_request_budget_accepts_playing_at_deadline(self):
        result = self.run_watchdog(recovery=["stopped", "playing"], latency=5, late_wake=115)
        recovery = [event for event in self.select(result, "mopidy") if event["recovery"]]
        self.assertEqual([event["time"] - result["start"] for event in recovery], [0, 115])
        self.assertEqual(result["end"] - result["start"], 120)
        self.assertEqual(result["code"], 0, result["output"])
        self.assert_restarts(result)
        self.assert_notifications(result, "low")
        self.assert_summary(result, "recovered", "playing", "playing", 2)

    def test_wake_with_less_than_request_budget_never_starts_another_probe(self):
        for late_state in ("stopped", "playing"):
            with self.subTest(late_state=late_state):
                result = self.run_watchdog(recovery=["stopped", late_state], latency=5, late_wake=116)
                recovery = [event for event in self.select(result, "mopidy") if event["recovery"]]
                self.assertEqual([event["time"] - result["start"] for event in recovery], [0])
                self.assertEqual(result["end"] - result["start"], 116)
                self.assertEqual(result["code"], 1, result["output"])
                self.assert_restarts(result)
                self.assert_notifications(result, "high")
                self.assert_summary(result, "failed", "stopped", "playing", 1)

    def test_playing_observed_after_deadline_retains_failure_evidence(self):
        # A forward clock jump crosses the deadline during the first recovery probe.
        result = self.run_watchdog(recovery=["playing"], latency=121)
        self.assertEqual(result["code"], 1, result["output"])
        self.assert_restarts(result)
        self.assert_notifications(result, "high")
        recovery = [event for event in self.select(result, "mopidy") if event["recovery"]]
        self.assertEqual([event["time"] - result["start"] for event in recovery], [0])
        self.assertEqual(result["end"] - result["start"], 121)
        self.assertEqual([event for event in self.select(result, "sleep")
                          if event["time"] >= result["start"] + 120], [])
        self.assert_summary(result, "failed", "playing", "playing", 1)

    def test_restart_and_rollout_failures_are_kept_separate(self):
        for field in ("snapserver_restart", "snapserver_rollout", "mopidy_restart", "mopidy_rollout"):
            with self.subTest(field=field):
                result = self.run_watchdog(**{field: 7})
                self.assertEqual(result["code"], 0, result["output"])
                self.assert_restarts(result)
                self.assert_notifications(result, "low")
                self.assert_summary(result, "recovered", "playing", "playing", 1, **{field: 7})

    def test_failed_high_delivery_keeps_failure_summary(self):
        token = "different-offline-bearer-token"
        result = self.run_watchdog(recovery=["stopped"], fail_high=True, token=token)
        self.assertFalse(result["token_leaked"], "bearer credential disclosed in output or termination summary")
        self.assertEqual(result["code"], 1, result["output"])
        self.assert_notifications(result, "high")
        notifications = self.select(result, "notify")
        body = notifications[-1]["body"].lower()
        self.assertIn("stopped", body)
        self.assertIn("playing", body)
        self.assertRegex(body, r"fail|unhealthy|not.*recover|manual.*intervention|still.*stopped")
        self.assert_summary(result, "failed", "stopped", "playing", 12)


unittest.main(verbosity=2)
PYTHON
