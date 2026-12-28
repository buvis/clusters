# PRD 00009 assumptions

## 1: Add the worker kubelet policy and its policy checks

- `gate` and `rollout` sections of the test exit 2 until their tasks add them.
- "Both mounts retained" means exactly the two current mounts, with no additional mount.
- "Control plane has none of the six keys" covers every generated control-plane document.

## 2: Add the read-only worker disk gate and its cases

- An empty response body counts as invalid JSON; a failed call is not retried.
- The imagefs counter line comes before nodefs, `PASS` last; refusal reasons have no order, except count before status.

## 3: Write the worker disk rollout runbook and its rollout checks

- The node identity check passes if any `InternalIP` of the node equals `NODE_IP`.
- The effective-version check after apply is manual; no expected version is hard-coded.
- "New eviction" means an `Evicted` or `EvictionThresholdMet` event that the reference observation lacks.
- The two-minute restart wait and 15-minute workload timeout are chosen values, not measured.
- The real output of the Talos `patch` and `apply-config` calls is unchecked (stubs only).
