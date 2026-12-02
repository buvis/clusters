# Decision Audit Log: 00001-vpn-pod-gateway-v1

PRD: `00001-vpn-pod-gateway-v1.md`
Started: 2026-12-02T19:20:41Z
Completed: 2026-12-02T19:20:41Z
Autonomous: 2  |  Deferred: 0  |  Doubts: 0

### [autonomous] 2026-12-02T19:20:41Z

**Decision**: NordVPN account lockout 2026-11-29 ~21:00 during task 2

**Choice**: restart gateway alone after the wait, then route apps via tasks 3-5; resume each app HelmRelease only after its routing commit

**Rationale**: user chose gateway-first over sidecars-first

### [autonomous] 2026-12-02T19:20:41Z

**Decision**: Helm upgrade leaves the Kyverno-injected gluetun container in the live Deployment/StatefulSet after the annotation is removed (Helm never owned it)

**Choice**: after each routing commit + HR resume, remove the gluetun container from the live controller with a JSON patch that first tests the container name; verify the pod has no gluetun

**Rationale**: a leftover gluetun sidecar would open a NordVPN OpenVPN session and defeat the one-session goal; deleting the policy in task 6 does not remove already-injected containers
