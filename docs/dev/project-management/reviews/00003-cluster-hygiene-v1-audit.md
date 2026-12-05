# Decision Audit Log: 00003-cluster-hygiene-v1

PRD: `00003-cluster-hygiene-v1.md`
Started: 2026-12-05T21:34:39Z
Completed: 2026-12-05T21:34:39Z
Autonomous: 3  |  Deferred: 0  |  Doubts: 0

### [autonomous] 2026-12-05T21:34:39Z

**Decision**: R2 (Carl, high): the dirty windmill file skips the staged test gate

**Choice**: discarded

**Rationale**: cycle 1: verified false positive. The windmill edit is an uncommitted user change from before the session, outside the PRD 00003 range. Both test scripts ran by hand at HEAD and exit 0.

### [autonomous] 2026-12-05T21:34:39Z

**Decision**: R12 (Bob, low): check Flux readiness after the push

**Choice**: routed to verification

**Rationale**: cycle 1: queued in checks-1.json as two kubectl wait commands, for Flux Kustomizations and media HelmReleases

### [autonomous] 2026-12-05T21:34:39Z

**Decision**: The test script has four checks beyond the one the PRD contract asks for (lines 14-21), and most are redundant or hedged. Line 15 (`keys | length == 1` plus `has("http")`) already covers line 13 (`has("bittorrent") | not`). Line 19 uses `== null or == true` and `== null or == "TCP"` hedges, so it cannot fail on an omitted or unset value. Line 21 repeats the task's premise (`FIREWALL_INPUT_PORTS == "8080"`) and is unrelated to the Service port. Line 17 (`[.spec.values.service[].ports[]] | length == 1`) will fail if anyone adds a second, legitimate Service block. Simpler shape: keep the contract check on line 13 and the line 15 port-shape check, and drop lines 17, 19 and 21.

**Choice**: auto-fixed

**Rationale**: fixed by review-close
