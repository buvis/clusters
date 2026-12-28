# Worker disk headroom - design

PRD: `prds/wip/00009-worker-disk-headroom-v1.md`. Evidence: `spikes/worker-disks/SPEC.md`.

## Architecture fit

Talos node config (`cluster-home/infrastructure/talos/`, not Flux) and manual manifest checks (`cluster-home/tests/`). `buvisctl/adapters/talos/talos.py:22-45` passes the worker and control-plane patches separately, so a key in `patch-worker.yaml` reaches workers only. No buvisctl change.

Read-only observation on `buvis-worker-06`, 2026-12-28: Talos v1.13.4, containerd 2.2.4, kubelet v1.35.0; `configz.kubeletconfig.evictionHard` holds `imagefs.available 15%`, `nodefs.available 10%`, both `inodesFree 5%`, `memory.available 100Mi`; `stats/summary` has `.node.nodeName`, `.node.fs` and `.node.runtime.imageFs`, each with `time` (`YYYY-MM-DDTHH:MM:SSZ`), `availableBytes`, `capacityBytes`, `inodesFree`, `inodes`.

## Module placement

| Path | Change |
|---|---|
| `cluster-home/infrastructure/talos/patch-worker.yaml` | edit: add `machine.kubelet.extraConfig` |
| `cluster-home/infrastructure/talos/check-worker-disk.sh` | new, mode 755 |
| `cluster-home/infrastructure/talos/worker-disk-rollout.md` | new |
| `cluster-home/tests/worker-disk-policy.sh` | new, mode 755 |
| `CHANGELOG.md` | edit: one line under `[Unreleased]` / `### Fixed` |

## Interfaces & contracts

### Worker patch

Under `machine.kubelet`, beside the unchanged `extraMounts`:

```yaml
extraConfig:
  imageGCHighThresholdPercent: 65
  imageGCLowThresholdPercent: 50
  imageMaximumGCAge: 72h
  containerLogMaxSize: 10Mi
  containerLogMaxFiles: 3
  serializeImagePulls: true
```

### Gate

`bash cluster-home/infrastructure/talos/check-worker-disk.sh NODE PEAK_MIB`

- Tools: bash (3.2 compatible), `kubectl`, `jq`. Environment: optional `KUBE_CONTEXT`, passed as `--context`; otherwise the current context of `KUBECONFIG`.
- Arguments: exactly two. `NODE` matches `^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$` (it is put into an API path). `PEAK_MIB` matches `^[1-9][0-9]{0,8}$`.
- Exit codes: `0` pass, `1` refusal, `2` usage.
- Only these calls, each with `--request-timeout=20s`: `kubectl get node NODE -o json`, `kubectl get --raw /api/v1/nodes/NODE/proxy/configz`, `kubectl get --raw /api/v1/nodes/NODE/proxy/stats/summary`. Stats are fetched last. `kubectl` stderr is discarded; the refusal names the failed call.
- Output: `PASS <node>` on stdout, or `REFUSE <node>: <reason>` on stderr. Once the counters are valid, both outcomes first print on stdout `imagefs: available=<bytes> required=<bytes> inodesFree=<n> inodesRequired=<n>` and the same line for `nodefs:`. Raw API bodies are never printed.
- Node checks: exactly one `Ready` condition with status `"True"`; exactly one `DiskPressure` with status `"False"`; neither label `node-role.kubernetes.io/control-plane` nor `node-role.kubernetes.io/master` present; `status.nodeInfo.osImage` starts `Talos ` and `containerRuntimeVersion` starts `containerd://`.
- Policy check: `.kubeletconfig.evictionHard` has `"imagefs.available":"15%"`, `"nodefs.available":"10%"`, `"imagefs.inodesFree":"5%"`, `"nodefs.inodesFree":"5%"`.
- Stats checks: `.node.nodeName == NODE`; for `.node.runtime.imageFs` and `.node.fs`, `time` parses with `fromdateiso8601` and its age is between 0 and 60 seconds inclusive; `availableBytes`, `capacityBytes`, `inodesFree`, `inodes` are non-negative integer numbers, `capacityBytes > 0`, `inodes > 0`, `availableBytes <= capacityBytes`, `inodesFree <= inodes`.
- Image requirement: `ceil(capacityBytes * 15 / 100) + PEAK_MIB * 1048576`. Node requirement: `ceil(capacityBytes * 10 / 100)`. Inode requirement per filesystem: `ceil(inodes * 5 / 100)`. Pass when observed `>=` required. Each filesystem uses its own counters.

### Test

`bash cluster-home/tests/worker-disk-policy.sh [policy|gate|rollout]`; no argument runs all three; any other argument exits 2. It needs `talosctl`, `yq` v4, `jq`. It prints one `ok <name>` or `FAIL <name>` line per named case and exits non-zero on any failure. Temporary files live in a `mktemp -d` removed by a trap. It never contacts a cluster.

- `policy`: `talosctl gen config probe https://127.0.0.1:6443 --talos-version v1.13.4 --kubernetes-version 1.35.0 --output-types <worker|controlplane> --output -` with `--config-patch @patch-all.yaml`, `--config-patch-control-plane @patch-controlplane.yaml`, `--config-patch-worker @patch-worker.yaml`. Generated output holds throwaway keys and is never printed. Cases: the six values with their types on the worker; both mounts retained; the control plane has none of the six keys.
- `gate`: a `kubectl` stub first on `PATH` serves synthetic fixtures, logs its arguments, and fails the run if the first non-flag word is not `get`.
- `rollout`: runs the fenced blocks of the runbook.

### Runbook blocks

The runbook marks each tested `bash` block with an HTML comment on the line before the fence. The test extracts the block by that marker and runs it, so the document and the test cannot drift.

- `<!-- block: setup -->`: run from the repository root; requires and exports `KUBECONFIG`, `TALOSCONFIG`, `KUBE_CONTEXT`, `TALOS_CONTEXT`, `NODE`, `NODE_IP`, `PEAK_MIB` with `: "${VAR:?}"`. No default context is used.
- `<!-- block: gate -->`: `KUBE_CONTEXT="${KUBE_CONTEXT:?}" bash cluster-home/infrastructure/talos/check-worker-disk.sh "$NODE" "$PEAK_MIB"`. The script passes the context as the single word `--context=NAME`. The `rollout` test asserts that the stub received it.
- `<!-- block: overlay -->`: writes `$WORK/overlay.yaml` as `machine.kubelet.extraConfig` holding exactly the six policy keys, selected by name with `pick` from `cluster-home/infrastructure/talos/patch-worker.yaml`; exits non-zero, writing no file, if any of the six is absent. Other `extraConfig` keys are never applied by the rollout.
- `<!-- block: record-applied -->`: run on the config re-read right after the apply (`$WORK/applied.yaml`). It refuses unless (a) `prior.json` equals the six-key subset recomputed from `before.yaml`, and (b) `applied.yaml` equals `before.yaml` outside the six keys, both compared in canonical form (an empty `machine.registries` is ignored). It writes `$WORK/applied.sha256`: the SHA-256 (`shasum -a 256`) of the canonical form `yq -o=json -I=0 '.' | jq -S -c .` of all documents, followed by canonical `prior.json`. The digest holds no secret; the operator keeps it with `prior.json` in the rollout record. A swapped or edited `prior.json` therefore fails the next check.
- `<!-- block: rollback -->`: one block, so nothing manual sits between the last read and the write. In order: read the running config into `$WORK/current.yaml`; refuse unless all six keys hold the values of `$WORK/overlay.yaml` (check-candidate); refuse unless the digest of `current.yaml` plus `prior.json` equals `applied.sha256` (check-unchanged); run `rollback-transform` into `$WORK/rollback.yaml`; `talosctl --context "$TALOS_CONTEXT" -n "$NODE_IP" apply-config --mode=no-reboot --file "$WORK/rollback.yaml"`. Any refusal ends the block with no write; the runbook says stop and report.
- `<!-- block: apply -->`: the forward write, its own tested block: `talosctl --context "$TALOS_CONTEXT" -n "$NODE_IP" patch machineconfig --mode=no-reboot --patch @"$WORK/overlay.yaml"`.
- Every `talosctl` call in the runbook, read or write, carries both `--context "$TALOS_CONTEXT"` and `-n "$NODE_IP"`. Each block that calls `talosctl` first runs `: "${TALOS_CONTEXT:?}" "${NODE_IP:?}" "${WORK:?}"` inside its subshell. The `rollout` test asserts that every stubbed `talosctl` call received that context and node, and that an empty variable means no call.
- Node identity: before the first read and inside `apply` and `rollback`, `kubectl --context="$KUBE_CONTEXT" get node "$NODE"` must report `InternalIP` equal to `$NODE_IP`, else no write.
- Every block except `setup` is a `( set -euo pipefail; ... )` subshell, so a failed line stops it when pasted into an interactive shell. The test runs blocks with plain `bash`, without `-e`, to prove this.
- Accepted limit: Talos `apply-config` is used without a revision precondition, so a config write by another client in the seconds between the read and the write would be overwritten. The runbook makes exclusive write access a precondition of rollout and rollback (one operator, one window, no `buvisctl update`, no other `talosctl` writer). A solo maintainer runs this; no lock is built.
- `<!-- block: record-prior -->`: reads `$WORK/before.yaml`, writes `$WORK/prior.json`: the subset of the six keys present in the machine document's `.machine.kubelet.extraConfig` (`{}` if none).
- `rollback-transform` (a step inside the `rollback` block): reads `$WORK/current.yaml` and `$WORK/prior.json`, writes `$WORK/rollback.yaml`: in the document that has `.machine`, delete the six keys, merge `prior.json`, delete `extraConfig` if it is then empty. Every other field and document is unchanged.

Fail-closed input rule: `record-prior`, `record-applied` and `rollback` exit non-zero, writing no output file, unless their config input holds exactly one document with `.machine`. `rollback-transform` also exits non-zero unless `prior.json` is one JSON object whose keys are a subset of the six. Presence is kept with `pick`/`has`, never `//`, so a prior `false` survives. The `rollout` cases cover an empty `before.yaml`, an empty `current.yaml`, an empty `prior.json` and a prior `serializeImagePulls: false`.

Raw machine config is read with `talosctl --context "$TALOS_CONTEXT" -n "$NODE_IP" get machineconfig v1alpha1 -o jsonpath='{.spec}'`. `$WORK` is `mktemp -d` under `umask 077`, outside the repository, removed at the end (the config holds secrets).

## Data flow

Policy: `patch-worker.yaml` -> `talosctl gen config` (new nodes) or the overlay block -> `talosctl patch machineconfig --mode=no-reboot` (existing nodes) -> kubelet restart -> `configz`.

Gate: node object + configz + summary -> `jq` checks -> exit code. No write.

Rollout and rollback: running config -> `record-prior` -> apply -> re-read -> `record-applied` -> (on failure) `rollback` block (read -> check-candidate -> check-unchanged -> transform -> `apply-config --mode=no-reboot`).

## Reuse inventory

- `spikes/worker-disks/worker-gc.yaml`: the exact kubelet keys and values; copy into the patch.
- `spikes/worker-disks/demo.sh:10-20`: offline `talosctl gen config` with the repo patches; same pattern for the policy test.
- `cluster-home/tests/acme-dns01.sh`: test style (`set -euo pipefail`, path from `$0`, `yq --exit-status`).
- `buvisctl/adapters/kubernetes/kubernetes.py:352-397`: Longhorn health means no degraded volume, detached volumes ignored; the runbook states the same rule with `kubectl -n storage get volumes.longhorn.io`.
- A disk or kubelet-stats helper: nothing found, greps tried: `imageGC|extraConfig|DiskPressure|stats/summary|configz|evictionHard|nodefs|imagefs`.

## Alternatives considered

1. Smallest diff: patch only, with a note to look at `df` before updates. Rejected: the PRD requires a gate that refuses.
2. A `buvisctl` subcommand in Python. Rejected: the PRD fixes a shell command, and it would need packaging and a config file for three GETs.
3. Chosen: one bash and jq script plus a runbook whose blocks the test runs. The rollback transform stays in the runbook rather than in a fifth file, because the PRD lists the files.

## Risks & edge cases

- Operator clock behind the node clock makes a fresh sample look future-dated; the gate refuses, as the PRD asks. The runbook says to check NTP.
- A passing gate is a snapshot: a later pull or log growth can consume the space. The runbook runs it immediately before each batch.
- `imageMaximumGCAge` age tracking restarts with kubelet.
- Lab measurements used Kubernetes v1.36.1; the cluster runs v1.35.0. The runbook's canary confirms effective settings through `configz`.
- Likely next changes: gating all workers in one call (a shell loop suffices), a buvisctl wrapper around the script (exit codes are stable), separate imagefs disks (counters are already independent).

## Test strategy outline

- `policy`: see Test above.
- `gate` cases: pass at the exact image boundary; refuse one byte below; refuse one byte below the node requirement; inode shortage on each filesystem; separate filesystems judged independently; not Ready; DiskPressure True; control-plane label; master label; non-containerd runtime; stale sample; future sample; missing property; non-numeric property; wrong node name; unsupported eviction threshold; malformed JSON; each of the three API calls failing; bad `NODE` and `PEAK_MIB` exit 2 with no kubectl call; no case issues a write.
- `rollout` cases: the gate block passes and refuses with stubbed observations; the overlay block yields only the kubelet map; on a two-document fixture with some keys pre-existing and others absent, record-prior + apply + rollback-transform restores each value and presence and keeps unrelated fields and the second document; with a `talosctl` stub that logs writes, `rollback` applies once on the applied config, and makes no write when a candidate value changed, an unrelated field changed, or `prior.json` was replaced with `{}` or another valid subset; `record-applied` refuses a `prior.json` that does not match `before.yaml`; the overlay omits an unrelated `extraConfig` key and fails when a policy key is missing.

## Review log

- non-blocker N1: each refusal case asserts exit code and the exact reason text, and is one mutation of the passing fixture.
- non-blocker N2: check the kubectl stub's argument log after each case; include a case with `KUBE_CONTEXT` set.
- non-blocker N3: `talosctl machineconfig patch` drops an empty `machine.registries`; compare rollback with `current.yaml` outside the six keys and with `before.yaml` for the six.
- non-blocker N4: `configz` shows `imageMaximumGCAge` `72h` as `72h0m0s`; the runbook states the expected form.
- non-blocker N5: a prior `false` must survive (covered by the fail-closed rule).
- non-blocker N6: keep `prior.json` in the rollout record after the canary; delete only raw configs.
- non-blocker N7: the Longhorn check stops on `degraded` or `faulted`.
- question Q1: compare `NODE_IP` with the node's `InternalIP` before the first read.
- question Q2: the PRD's canary and batch-rule lists are the runbook's required content (boot ID, new evictions, abort conditions, serial-mode check, 6479/5905 MiB figures).
dispatch 1 (claude): cardinal-sin 0, blocker 2, non-blocker 7, question 2
- non-blocker C1: the rollout record names the node, context and node UID; rollback verifies them first, with a mismatched-record refusal case.
- non-blocker C2: the gate requires the node object's `metadata.name == NODE`, with missing and mismatched name cases.
dispatch 2 (codex): cardinal-sin 0, blocker 2, non-blocker 2, question 0
dispatch 3 (codex): cardinal-sin 0, blocker 2, non-blocker 0, question 0
pass 1 result: failed; both blockers fixed (incomplete prior record; write after check). Pass 2 (one re-invocation) follows.
- non-blocker D1: in the `record-applied` comparison an `extraConfig` left empty after removing the six keys counts as absent on both sides; fixture with no prior `extraConfig`.
- non-blocker D2: every talosctl block guards its variables against empty (now in Runbook blocks).
- non-blocker D3: runbook blocks run in zsh too: no comments inside fences, `=` not `==` in `[ ]`.
- non-blocker D4: `setup` creates and exports `WORK`; keep `overlay.yaml` with `prior.json` and `applied.sha256` in the rollout record, and say how to restore them into a new `WORK`.
- non-blocker D5: "writing no output file" needs a temporary file and `mv`.
dispatch 1 (claude): cardinal-sin 0, blocker 1, non-blocker 4, question 0
- non-blocker E1: `record-applied` also requires the six applied values to equal the overlay; test a missing and a wrong value.
- non-blocker E2: the gate requires exactly one condition of each type, then checks its status; conflicting-condition fixtures.
- non-blocker E3: `apply` requires a valid `before.yaml` and a `prior.json` matching it, else no write; test it.
dispatch 2 (codex): cardinal-sin 0, blocker 0, non-blocker 3, question 0
pass 2 result: ok
