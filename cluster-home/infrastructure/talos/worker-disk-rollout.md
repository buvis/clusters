# Worker disk policy: rollout and rollback

This runbook applies the kubelet disk policy of `patch-worker.yaml` to one worker, observes it, and restores the
previous state if necessary. The policy is six keys in `machine.kubelet.extraConfig`:
`imageGCHighThresholdPercent`, `imageGCLowThresholdPercent`, `imageMaximumGCAge`, `containerLogMaxSize`,
`containerLogMaxFiles` and `serializeImagePulls`. The rollout applies no other setting.

`bash cluster-home/tests/worker-disk-policy.sh rollout` runs the blocks that have a `block:` marker with stubs.
Run it after each change to this file.

## Rules

- Change one worker at a time, in a quiet maintenance window.
- Have exclusive write access to the machine configs: one operator, one window, no `buvisctl update`, and no other
  client that writes a Talos config. The write has no revision precondition. A config that another client writes
  between the last read and the write is lost.
- Paste each block as a whole, from the repository root, into the same shell (bash or zsh).
- A block that succeeds ends with an `OK` line. The gate ends with a `PASS` line. If the line is missing, the block
  refused or failed. Stop and report the exact message, unless the step tells you to continue or to do the rollback.
  Do not edit a file to make a check pass.
- The raw machine config holds secrets. Keep it in `$WORK` only. Do not print it or attach it to a report.
- This repository is public. Keep the rollout record outside it. Do not commit node addresses.

### Abort conditions

Stop when one of these is true:

- A check before the write fails: identity, version, Ready, disk pressure, Longhorn or the gate.
- The config, the boot ID, the node UID or an effective value changes unexpectedly.
- The worker is not Ready, or reports disk pressure.
- There is a new eviction on the worker.
- A Longhorn volume is `degraded` or `faulted`.
- A workload of the batch does not become ready.
- The observation block fails, and fails again when you repeat it once.
- You lose access: `get node` or the Talos read of the config fails.

Before the patch command, change nothing and report. After the patch, do the [rollback](#rollback), also when the worker
is not Ready or its kubelet does not answer. If the config changed unexpectedly or access is lost, do not write again.
Stop and report the exact failure. A failed `configz` or stats read alone is not loss of access.

## 1. Set the inputs

Replace each placeholder. `RECORD` is a new private directory outside the repository, one for each worker and
rollout. Its parent directory must exist. For `PEAK_MIB`, see [Batch rules](#batch-rules).

```bash
KUBECONFIG='<path to the kubeconfig>'
TALOSCONFIG='<path to the Talos client config>'
KUBE_CONTEXT='<Kubernetes context>'
TALOS_CONTEXT='<Talos context>'
NODE='<worker name>'
NODE_IP='<worker InternalIP>'
PEAK_MIB='<measured peak of the next batch in MiB>'
export CANARY_MANIFEST='<path to the single rendered canary Deployment>'
RECORD='<private directory>/<worker name>-<date>'
```

<!-- block: setup -->
```bash
: "${KUBECONFIG:?}" "${TALOSCONFIG:?}" "${KUBE_CONTEXT:?}" "${TALOS_CONTEXT:?}" "${NODE:?}" "${NODE_IP:?}" \
  "${PEAK_MIB:?}" &&
  export KUBECONFIG TALOSCONFIG KUBE_CONTEXT TALOS_CONTEXT NODE NODE_IP PEAK_MIB &&
  WORK="$(umask 077 && mktemp -d)" && export WORK && echo "OK setup: WORK is $WORK"
```

Write down the `WORK` path. The directory stays on disk if the shell ends.

Create the rollout record. The command fails if the directory exists, so it cannot replace an older record.

```bash
(umask 077 && mkdir "${RECORD:?}") && export RECORD && echo "OK record directory"
```

Use a Talos client that matches the worker. Use kubectl within [one minor version of the API server](https://kubernetes.io/releases/version-skew-policy/#kubectl).
For Kubernetes 1.35.0, start a shell with `mise exec kubectl@1.35.12 -- bash` before setting the inputs
if your default client is too new. This leaves the global version unchanged.
The block checks the actual server version and refuses unsupported clients.

<!-- block: versions -->
```bash
(
  set -euo pipefail
  : "${KUBE_CONTEXT:?}" "${NODE:?}"
  kubectl --context="$KUBE_CONTEXT" --request-timeout=20s version -o json | jq -er '
    def version: .gitVersion | capture("^v(?<major>[0-9]+)\\.(?<minor>[0-9]+)\\.[0-9]+([-+].*)?$");
    (.clientVersion | version) as $c | (.serverVersion | version) as $s
    | "kubectl \(.clientVersion.gitVersion), API server \(.serverVersion.gitVersion)",
      (if $c.major == $s.major and ((($c.minor | tonumber) - ($s.minor | tonumber)) | fabs) <= 1
       then empty else error("kubectl must be within one minor version of the API server") end)'
  client="$(talosctl version --client --short)"
  printf '%s\n' "$client"
  have="$(printf '%s\n' "$client" | sed -n 's/^[[:space:]]*Talos \(v[^[:space:]]*\)$/\1/p')"
  want="$(kubectl --context="$KUBE_CONTEXT" --request-timeout=20s get node "$NODE" -o json |
    jq -er '.status.nodeInfo.osImage | capture("^Talos \\((?<v>v[^)]+)\\)$").v')"
  [ "$have" = "$want" ] ||
    { echo "REFUSE: the Talos client version does not equal the node version $want" >&2; exit 1; }
  echo "OK versions"
)
```

### Check the canary placement

Select one Deployment whose rendered manifest sets
`spec.template.spec.nodeSelector["kubernetes.io/hostname"]` to the worker name.
If no planned release qualifies, prepare a separate, one-replica test Deployment in a test namespace.
Use a small, uncached image with a measured peak. Give the Pod no volumes or service account token.
Use a non-root process, the runtime default seccomp profile, no added privileges and drop all capabilities.
Remove only that test Deployment after the check, including on failure. A test pull proves nothing about
the space needed by a different batch. Defer the rollout if no measured canary is available.
Keep all other workers available for scheduling. Do not change their scheduling state.

<!-- block: target -->
```bash
(
  set -euo pipefail
  : "${KUBE_CONTEXT:?}" "${NODE:?}" "${CANARY_MANIFEST:?}"
  yq eval-all -o=json '[.]' "$CANARY_MANIFEST" | jq -e --arg node "$NODE" '
    if length == 1 and .[0].kind == "Deployment" and
      (.[0].spec.template.spec | .nodeSelector["kubernetes.io/hostname"] == $node and .nodeName == null)
    then true else error("expected one Deployment restricted to the canary worker") end' >/dev/null
  kubectl --context="$KUBE_CONTEXT" --request-timeout=20s get nodes -l "kubernetes.io/hostname=$NODE" -o json |
    jq -e --arg node "$NODE" 'if [.items[].metadata.name] == [$node] then true
      else error("the hostname label must select only the canary worker") end' >/dev/null
  echo "OK target"
)
```

## 2. Observe the baseline

The observation block saves one JSON file in the rollout record: timestamp, node name, UID, boot ID, versions,
Ready, disk pressure, the six effective values from `configz`, filesystem counters, pull timings, eviction events
and unhealthy Longhorn volumes. Later steps run it again with a new `LABEL`.

```bash
export LABEL=baseline
```

### Observation block

<!-- block: observe -->
```bash
(
  set -euo pipefail
  : "${KUBE_CONTEXT:?}" "${NODE:?}" "${RECORD:?}" "${LABEL:?}"
  [ ! -e "$RECORD/$LABEL.json" ] || { echo "REFUSE: $LABEL.json exists, use a new LABEL" >&2; exit 1; }
  read_kube() { kubectl --context="$KUBE_CONTEXT" --request-timeout=20s "$@"; }
  node="$(read_kube get node "$NODE" -o json | jq -ce '
    def state($type): .status.conditions[] | select(.type == $type).status;
    {name: .metadata.name, uid: .metadata.uid, ready: state("Ready"), diskPressure: state("DiskPressure")}
    + (.status.nodeInfo | {bootID, osImage, kubeletVersion, containerRuntimeVersion})')"
  kubelet="$(read_kube get --raw "/api/v1/nodes/$NODE/proxy/configz" | jq -ce '.kubeletconfig
    | {imageGCHighThresholdPercent, imageGCLowThresholdPercent, imageMaximumGCAge,
      containerLogMaxSize, containerLogMaxFiles, serializeImagePulls}')"
  filesystems="$(read_kube get --raw "/api/v1/nodes/$NODE/proxy/stats/summary" |
    jq -ce '{nodefs: .node.fs, imagefs: .node.runtime.imageFs}')"
  events="$(read_kube get events --all-namespaces -o json | jq -ce --arg node "$NODE" '
    [.items[] | select(.source.host == $node or .involvedObject.name == $node)
      | {time: (.lastTimestamp // .eventTime), reason, object: .involvedObject.name,
        namespace: .involvedObject.namespace, message}]
    | {pulls: map(select(.reason == "Pulled")),
      evictions: map(select(.reason | IN("Evicted", "EvictionThresholdMet")))}')"
  volumes="$(read_kube -n storage get volumes.longhorn.io -o json | jq -ce '
    [.items[] | select(.status.robustness | IN("degraded", "faulted")) | .metadata.name]')"
  jq -n --argjson node "$node" --argjson kubelet "$kubelet" --argjson filesystems "$filesystems" \
    --argjson events "$events" --argjson volumes "$volumes" \
    '{time: (now | todate), node: $node, kubelet: $kubelet, filesystems: $filesystems,
      unhealthyVolumes: $volumes} + $events' >"$RECORD/$LABEL.json.tmp"
  mv "$RECORD/$LABEL.json.tmp" "$RECORD/$LABEL.json"
  echo "OK observed $LABEL"
)
```

### Health check block

This block compares the observation with the baseline. `SINCE` names the observation after which an eviction is new.
A detached Longhorn volume has the robustness `unknown`. That is not a fault.

```bash
export SINCE=baseline
```

<!-- block: health -->
```bash
(
  set -euo pipefail
  : "${RECORD:?}" "${LABEL:?}" "${SINCE:?}"
  jq -en --slurpfile old "$RECORD/baseline.json" --slurpfile since "$RECORD/$SINCE.json" \
    --slurpfile new "$RECORD/$LABEL.json" '
    def need($ok; $why): if $ok then . else error($why) end;
    $old[0] as $old | $new[0] as $new
    | need($new.node.uid == $old.node.uid; "the node UID changed")
    | need($new.node.bootID == $old.node.bootID; "the boot ID changed")
    | need($new.node.osImage == $old.node.osImage; "the Talos version changed")
    | need($new.node.kubeletVersion == $old.node.kubeletVersion; "the kubelet version changed")
    | need($new.node.ready == "True"; "the node is not Ready")
    | need($new.node.diskPressure == "False"; "the node reports disk pressure")
    | need($new.evictions - $since[0].evictions == []; "there is a new eviction")
    | need($new.unhealthyVolumes == []; "a Longhorn volume is degraded or faulted")
    | true' >/dev/null
  echo "OK healthy $LABEL"
)
```

Read the baseline file. Make sure that:

- `node.name` is the worker that you want to change.
- `osImage` and `kubeletVersion` are the versions that you expect, and the same as on the other workers.
- `evictions` holds no recent event that you cannot explain.

```bash
jq . "$RECORD/baseline.json"
```

Follow the order of the existing infrastructure update: complete one worker, wait for healthy Longhorn volumes, then
start the next worker.

## 3. Run the gate

<!-- block: gate -->
```bash
(
  set -euo pipefail
  KUBE_CONTEXT="${KUBE_CONTEXT:?}" bash cluster-home/infrastructure/talos/check-worker-disk.sh "$NODE" "$PEAK_MIB"
)
```

Continue only after `PASS`. For a `REFUSE`, see [Batch rules](#batch-rules). If a sample is stale or in the future,
check the clock synchronization (NTP) of the worker and of your computer.

## 4. Prepare the overlay and the record

Write the six policy keys, and no other key, to `overlay.yaml`.

<!-- block: overlay -->
```bash
(
  set -euo pipefail
  : "${WORK:?}"
  keys='["imageGCHighThresholdPercent", "imageGCLowThresholdPercent", "imageMaximumGCAge",
    "containerLogMaxSize", "containerLogMaxFiles", "serializeImagePulls"]'
  yq -o=json ".machine.kubelet.extraConfig | pick($keys)" cluster-home/infrastructure/talos/patch-worker.yaml |
    jq -e 'if length == 6 then {machine: {kubelet: {extraConfig: .}}}
      else error("patch-worker.yaml does not hold all six policy keys") end' |
    yq -P '.' >"$WORK/overlay.yaml.tmp"
  mv "$WORK/overlay.yaml.tmp" "$WORK/overlay.yaml"
  echo "OK overlay"
)
```

Read the running config. The block first compares `NODE_IP` with the `InternalIP` of the worker. It refuses if
`before.yaml` exists, because a second read after the write would lose the prior values.

<!-- block: read-before -->
```bash
(
  set -euo pipefail
  : "${KUBE_CONTEXT:?}" "${TALOS_CONTEXT:?}" "${NODE:?}" "${NODE_IP:?}" "${WORK:?}"
  [ ! -e "$WORK/before.yaml" ] || { echo "REFUSE: before.yaml exists" >&2; exit 1; }
  kubectl --context="$KUBE_CONTEXT" --request-timeout=20s get node "$NODE" -o json |
    jq -e --arg ip "$NODE_IP" 'if any(.status.addresses[]; .type == "InternalIP" and .address == $ip)
      then true else error("NODE_IP is not the InternalIP of the node") end' >/dev/null
  talosctl --context "$TALOS_CONTEXT" -n "$NODE_IP" get machineconfig v1alpha1 -o jsonpath='{.spec}' \
    >"$WORK/before.yaml.tmp"
  mv "$WORK/before.yaml.tmp" "$WORK/before.yaml"
  echo "OK read before.yaml"
)
```

Record which of the six keys were present, with their values, in `prior.json` (`{}` if none). `record.json` names the
node, the Kubernetes context and the node UID. The block refuses if the node UID differs from `baseline.json`.

<!-- block: record-prior -->
```bash
(
  set -euo pipefail
  : "${KUBE_CONTEXT:?}" "${NODE:?}" "${NODE_IP:?}" "${WORK:?}" "${RECORD:?}"
  keys='["imageGCHighThresholdPercent", "imageGCLowThresholdPercent", "imageMaximumGCAge",
    "containerLogMaxSize", "containerLogMaxFiles", "serializeImagePulls"]'
  uid="$(kubectl --context="$KUBE_CONTEXT" --request-timeout=20s get node "$NODE" -o json |
    jq -er --arg ip "$NODE_IP" 'if any(.status.addresses[]; .type == "InternalIP" and .address == $ip)
      then .metadata.uid else error("NODE_IP is not the InternalIP of the node") end')"
  jq -es --arg uid "$uid" 'if length == 1 and .[0].node.uid == $uid then true
    else error("baseline.json names another node UID") end' "$RECORD/baseline.json" >/dev/null
  yq eval-all -o=json '[.]' "$WORK/before.yaml" | jq -e --argjson keys "$keys" '
    map(select(.machine)) | if length == 1 then .[0] else error("before.yaml needs one machine document") end
    | .machine.kubelet.extraConfig // {} | with_entries(select(.key | IN($keys[])))' >"$WORK/prior.json.tmp"
  jq -n --arg node "$NODE" --arg context "$KUBE_CONTEXT" --arg uid "$uid" \
    '{node: $node, kubeContext: $context, uid: $uid}' >"$WORK/record.json.tmp"
  mv "$WORK/prior.json.tmp" "$WORK/prior.json"
  mv "$WORK/record.json.tmp" "$WORK/record.json"
  echo "OK record-prior"
)
```

## 5. Apply the policy

Repeat the gate and check worker and Longhorn health immediately before the write.
The block saves the recovery files and the expected post-patch checksum **before** it sends the patch.
Talos 1.13.4 omits empty maps for `machine.registries`, `machine.env`, `machine.sysctls` and `machine.nodeTaints`.
It also omits an empty `machine.files` list. The checksum accounts for these omissions.
The kubelet restarts without a node reboot.
Never use `buvisctl update talos` for this change. That command upgrades the operating system.

<!-- block: apply -->
```bash
(
  set -euo pipefail
  : "${KUBE_CONTEXT:?}" "${TALOS_CONTEXT:?}" "${NODE:?}" "${NODE_IP:?}" "${WORK:?}" "${RECORD:?}"
  keys='["imageGCHighThresholdPercent", "imageGCLowThresholdPercent", "imageMaximumGCAge",
    "containerLogMaxSize", "containerLogMaxFiles", "serializeImagePulls"]'
  uid="$(kubectl --context="$KUBE_CONTEXT" --request-timeout=20s get node "$NODE" -o json |
    jq -er --arg ip "$NODE_IP" 'if any(.status.addresses[]; .type == "InternalIP" and .address == $ip)
      then .metadata.uid else error("NODE_IP is not the InternalIP of the node") end')"
  jq -es --arg node "$NODE" --arg context "$KUBE_CONTEXT" --arg uid "$uid" '
    if . == [{node: $node, kubeContext: $context, uid: $uid}] then true
    else error("record.json names another node, context or UID") end' "$WORK/record.json" >/dev/null
  policy="$(yq -o=json ".machine.kubelet.extraConfig | pick($keys)" \
    cluster-home/infrastructure/talos/patch-worker.yaml)"
  yq eval-all -o=json '[.]' "$WORK/overlay.yaml" | jq -e --argjson policy "$policy" '
    if ($policy | length) == 6 and . == [{machine: {kubelet: {extraConfig: $policy}}}] then true
    else error("overlay.yaml is not the six-key policy of patch-worker.yaml") end' >/dev/null
  yq eval-all -o=json '[.]' "$WORK/before.yaml" |
    jq -e --argjson keys "$keys" --slurpfile prior "$WORK/prior.json" '
      def need($ok; $why): if $ok then . else error($why) end;
      map(select(.machine)) | need(length == 1; "before.yaml needs one machine document")
      | .[0].machine | need(.type == "worker"; "before.yaml is not a worker config")
      | need($prior == [.kubelet.extraConfig // {} | with_entries(select(.key | IN($keys[])))];
        "prior.json does not match before.yaml")
      | true' >/dev/null
  sum="$({
    yq eval-all -o=json '[.]' "$WORK/before.yaml" | jq -S -c --argjson policy "$policy" '
      .[] | if .machine then
        .machine.kubelet.extraConfig += $policy
        | .machine |= (del((.registries, .env, .sysctls, .nodeTaints) | select(. == {}))
            | del(.files | select(. == [])))
      else . end' && jq -S -c . "$WORK/prior.json"
  } | shasum -a 256)"
  set -C
  for name in overlay.yaml prior.json record.json; do
    cat "$WORK/$name" >"$RECORD/$name"
    cmp "$WORK/$name" "$RECORD/$name"
  done
  printf '%s\n' "${sum%% *}" >"$RECORD/applied.sha256"
  talosctl --context "$TALOS_CONTEXT" -n "$NODE_IP" patch machineconfig --mode=no-reboot --patch @"$WORK/overlay.yaml"
  echo "OK apply"
)
```

If preparation fails, stop before the patch. If the patch command fails, its result is unknown. Never repeat the write.
If the reply is lost, the shell exits or verification fails, use the saved [rollback record](#rollback).
Restore the record into a fresh `WORK` even if the old directory still exists. The rollback reads the worker first.
It refuses to write unless the entire config matches the expected result. If it refuses, stop and report.
On loss of access, wait for access to return before checking the worker.

Read the config again immediately.

```bash
(
  set -euo pipefail
  : "${TALOS_CONTEXT:?}" "${NODE_IP:?}" "${WORK:?}"
  talosctl --context "$TALOS_CONTEXT" -n "$NODE_IP" get machineconfig v1alpha1 -o jsonpath='{.spec}' \
    >"$WORK/applied.yaml.tmp"
  mv "$WORK/applied.yaml.tmp" "$WORK/applied.yaml"
  echo "OK read applied.yaml"
)
```

Prove that only the six keys changed and verify the saved digest.
The comparison allows the five empty fields listed in step 5 to disappear. An `extraConfig` that is empty
without the six keys counts as absent.

<!-- block: record-applied -->
```bash
(
  set -euo pipefail
  : "${WORK:?}" "${RECORD:?}"
  keys='["imageGCHighThresholdPercent", "imageGCLowThresholdPercent", "imageMaximumGCAge",
    "containerLogMaxSize", "containerLogMaxFiles", "serializeImagePulls"]'
  for name in before overlay applied; do yq eval-all -o=json '[.]' "$WORK/$name.yaml"; done |
    jq -es --argjson keys "$keys" --slurpfile prior "$WORK/prior.json" '
      def need($ok; $why): if $ok then . else error($why) end;
      def machines: map(select(.machine));
      def six: machines | .[0].machine.kubelet.extraConfig // {} | with_entries(select(.key | IN($keys[])));
      def outside: map(if .machine then
          .machine.kubelet.extraConfig |= (. // {} | with_entries(select(.key | IN($keys[]) | not)))
          | if .machine.kubelet.extraConfig == {} then del(.machine.kubelet.extraConfig) else . end
          | .machine |= (del((.registries, .env, .sysctls, .nodeTaints) | select(. == {}))
            | del(.files | select(. == [])))
        else . end);
      need(length == 3; "an input file is empty")
      | . as [$before, $overlay, $applied]
      | need(($before | machines | length) == 1; "before.yaml needs one machine document")
      | need(($applied | machines | length) == 1; "applied.yaml needs one machine document")
      | need($prior == [$before | six]; "prior.json does not match before.yaml")
      | need(($applied | six | length) == 6 and $overlay == [{machine: {kubelet: {extraConfig: ($applied | six)}}}];
        "the applied values are not the values of overlay.yaml")
      | need(($applied | outside) == ($before | outside); "the config changed outside the six keys")
      | true' >/dev/null
  sum="$({ yq -o=json -I=0 '.' "$WORK/applied.yaml" | jq -S -c . && jq -S -c . "$WORK/prior.json"; } |
    shasum -a 256)"
  [ "${sum%% *}" = "$(<"$RECORD/applied.sha256")" ] ||
    { echo "REFUSE: the applied config differs from the expected result" >&2; exit 1; }
  printf '%s\n' "${sum%% *}" >"$WORK/applied.sha256.tmp"
  mv "$WORK/applied.sha256.tmp" "$WORK/applied.sha256"
  echo "OK record-applied"
)
```

If verification fails, stop the canary. Follow the recovery instructions in step 5.
Keep the four recovery files in `RECORD` for any later rollback.

## 6. Verify the worker

Wait two minutes for the kubelet restart. Set the label. Run the [observation block](#observation-block) and the
[health check block](#health-check-block) again.

```bash
export LABEL=applied
```

Compare the effective values with the policy. `configz` shows the `72h` of `imageMaximumGCAge` as `72h0m0s`.

```bash
jq -e '.kubelet == {imageGCHighThresholdPercent: 65, imageGCLowThresholdPercent: 50, imageMaximumGCAge: "72h0m0s",
  containerLogMaxSize: "10Mi", containerLogMaxFiles: 3, serializeImagePulls: true}' "$RECORD/$LABEL.json"
```

The result must be `true`. If the kubelet was still in its restart, repeat this step once with `LABEL=applied-2`. If it
fails again, do the [rollback](#rollback).

## 7. Run one canary batch

Record the batch start time before you release the batch.

```bash
export BATCH_START="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
```

Repeat the [placement check](#check-the-canary-placement) and the [batch rules](#batch-rules) immediately before
release. Release only the checked Deployment. Wait for it to become ready. On timeout or failure, stop the batch
and follow the [rollback](#rollback) procedure. Rolling back the kubelet does not undo a workload release.

```bash
kubectl --context="$KUBE_CONTEXT" -n '<namespace>' rollout status '<deployment/name>' --timeout=15m
```

Set the label. Run the [observation block](#observation-block) and the [health check block](#health-check-block)
again.

```bash
export LABEL=canary
```

Read the pull timings. Events expire, so run the observation soon after the batch.

```bash
jq '{time, filesystems, pulls, evictions}' "$RECORD/$LABEL.json"
```

Name the namespace and the label selector of the batch Pods, and one image that the batch updates. Write the image
exactly as the Pod spec does, with its tag or digest.

```bash
export BATCH_NAMESPACE='<namespace>' BATCH_SELECTOR='<label selector>' BATCH_IMAGE='<image>'
```

The block refuses unless all batch Pods on the worker are Ready. It also needs one Pod that was created after
`BATCH_START`, with a timed pull of `BATCH_IMAGE` in the observation. A pull of another image, such as a sidecar, does
not count. It prints the matching pull entries. If your computer clock is wrong, check the clock synchronization (NTP).

<!-- block: canary -->
```bash
(
  set -euo pipefail
  : "${KUBE_CONTEXT:?}" "${NODE:?}" "${RECORD:?}" "${LABEL:?}" "${BATCH_NAMESPACE:?}" "${BATCH_SELECTOR:?}" "${BATCH_START:?}" "${BATCH_IMAGE:?}"
  jq -en --arg start "$BATCH_START" \
    '$start | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$")' >/dev/null
  pods="$(kubectl --context="$KUBE_CONTEXT" --request-timeout=20s -n "$BATCH_NAMESPACE" get pods \
    -l "$BATCH_SELECTOR" --field-selector "spec.nodeName=$NODE" -o json |
    jq -ce 'if (.items | length) > 0
        and all(.items[]; any(.status.conditions[]; .type == "Ready" and .status == "True"))
      then [.items[].metadata | {name, created: .creationTimestamp}]
      else error("the worker has no batch Pod, or a batch Pod is not Ready") end')"
  jq -e --argjson pods "$pods" --arg namespace "$BATCH_NAMESPACE" --arg start "$BATCH_START" --arg image "$BATCH_IMAGE" '
    [.pulls[] | . as $pull
      | select($pull.namespace == $namespace and ($pull.message | startswith("Successfully pulled image \"\($image)\" in "))
        and any($pods[]; .name == $pull.object and .created >= $start and $pull.time[0:19] >= .created[0:19]))]
    | if length > 0 then . else error("no new image pull for a Pod of this batch") end' "$RECORD/$LABEL.json"
  echo "OK canary"
)
```

Record the pull timings before you continue.

Continue with the next batch only when the worker is Ready, there is no disk pressure, there is no new eviction, and
each workload is ready. Go to the next worker only when the health check passes, which includes healthy Longhorn
volumes. Then [clean up](#clean-up) and start at step 1 with a new `RECORD`.

## Batch rules

1. Run the gate immediately before each batch, for all workers that can receive new Pods. These are all schedulable
   workers that the node selectors, affinities and tolerations of the batch permit, not only the changed worker.
   One `REFUSE` refuses the batch.

   ```bash
   (
     set -euo pipefail
     for worker in '<worker-a>' '<worker-b>'; do
       KUBE_CONTEXT="${KUBE_CONTEXT:?}" \
         bash cluster-home/infrastructure/talos/check-worker-disk.sh "$worker" "${PEAK_MIB:?}"
     done
   )
   ```

2. After a refusal, wait for the image garbage collection of the kubelet. Measure the free space again before you
   retry. The gate prints the available and the required bytes.
3. If the measured budget cannot fit, split the batch or defer it. Do not lower `PEAK_MIB` to get a `PASS`.
4. Get a fresh peak measurement for changed images or for a different batch.
5. For the tested Tdarr pair only, use these values. The free space includes the 15% reserve on the 22.79 GiB lab disk.

   | Pull mode | `PEAK_MIB` | Free space |
   | --- | --- | --- |
   | Parallel or unknown | 6479 | about 9.74 GiB |
   | Serial, confirmed | 5905 | about 9.18 GiB |

6. Use the serial value only after this check prints `true` for each worker that can receive the Pods. The value in the
   repository is not a proof. A worker without the policy can pull in parallel.

   ```bash
   kubectl --context="$KUBE_CONTEXT" --request-timeout=20s get --raw '/api/v1/nodes/<worker>/proxy/configz' |
     jq '.kubeletconfig.serializeImagePulls == true'
   ```

## Rollback

The rules at the start of this file apply, also exclusive write access.

If verification did not finish or the shell or `$WORK` is gone, set the inputs of step 1 again.
Set `RECORD` to the existing record directory of this worker. Keep the old `WORK` path for cleanup.
Run the `setup` block, but do not create the record directory. Run the `versions` block.
Then restore the record into the new `WORK`.

```bash
export RECORD
cp "${RECORD:?}/overlay.yaml" "$RECORD/prior.json" "$RECORD/record.json" "$RECORD/applied.sha256" "${WORK:?}/" &&
  echo "OK record restored"
```

Try to record the state that causes the rollback. Set the label and run the [observation block](#observation-block)
once. Do not run the health check here. The observation needs a working kubelet, and a broken kubelet is a reason for
the rollback. If the block fails, write down the message and continue. There is then no `failed.json`. The rollback
block does not need the kubelet, and it refuses by itself if access is lost.

```bash
export LABEL=failed
```

The block verifies the node, the context and the node UID against the record. Then it reads the config and refuses
unless the six candidate values are present and the config matches the checksum saved before the patch. It restores the prior
values, removes the keys that were absent before, and applies the full config in no-reboot mode.

<!-- block: rollback -->
```bash
(
  set -euo pipefail
  : "${KUBE_CONTEXT:?}" "${TALOS_CONTEXT:?}" "${NODE:?}" "${NODE_IP:?}" "${WORK:?}"
  keys='["imageGCHighThresholdPercent", "imageGCLowThresholdPercent", "imageMaximumGCAge",
    "containerLogMaxSize", "containerLogMaxFiles", "serializeImagePulls"]'
  uid="$(kubectl --context="$KUBE_CONTEXT" --request-timeout=20s get node "$NODE" -o json |
    jq -er --arg ip "$NODE_IP" 'if any(.status.addresses[]; .type == "InternalIP" and .address == $ip)
      then .metadata.uid else error("NODE_IP is not the InternalIP of the node") end')"
  jq -es --arg node "$NODE" --arg context "$KUBE_CONTEXT" --arg uid "$uid" '
    if . == [{node: $node, kubeContext: $context, uid: $uid}] then true
    else error("record.json names another node, context or UID") end' "$WORK/record.json" >/dev/null
  overlay="$(yq eval-all -o=json '[.]' "$WORK/overlay.yaml")"
  talosctl --context "$TALOS_CONTEXT" -n "$NODE_IP" get machineconfig v1alpha1 -o jsonpath='{.spec}' \
    >"$WORK/current.yaml.tmp"
  yq eval-all -o=json '[.]' "$WORK/current.yaml.tmp" | jq -e --argjson keys "$keys" --argjson overlay "$overlay" '
    def need($ok; $why): if $ok then . else error($why) end;
    map(select(.machine)) | need(length == 1; "the running config needs one machine document")
    | .[0].machine.kubelet.extraConfig // {} | with_entries(select(.key | IN($keys[])))
    | need(length == 6 and $overlay == [{machine: {kubelet: {extraConfig: .}}}];
      "the running config does not hold the six candidate values")
    | true' >/dev/null
  sum="$({ yq -o=json -I=0 '.' "$WORK/current.yaml.tmp" | jq -S -c . && jq -S -c . "$WORK/prior.json"; } |
    shasum -a 256)"
  [ "${sum%% *}" = "$(<"$WORK/applied.sha256")" ] ||
    { echo "REFUSE: the running config or prior.json differs from the saved patch result" >&2; exit 1; }
  yq eval-all -o=json '[.]' "$WORK/current.yaml.tmp" |
    jq -er --argjson keys "$keys" --slurpfile prior "$WORK/prior.json" '
      def need($ok; $why): if $ok then . else error($why) end;
      need(($prior | length) == 1 and ($prior[0] | type) == "object" and ($prior[0] | keys) - $keys == [];
        "prior.json is not one object with only policy keys")
      | .[] | if .machine then
          .machine.kubelet.extraConfig |= (with_entries(select(.key | IN($keys[]) | not)) + $prior[0])
          | if .machine.kubelet.extraConfig == {} then del(.machine.kubelet.extraConfig) else . end
        else . end
      | "---", .' >"$WORK/rollback.yaml.tmp"
  mv "$WORK/current.yaml.tmp" "$WORK/current.yaml"
  mv "$WORK/rollback.yaml.tmp" "$WORK/rollback.yaml"
  talosctl --context "$TALOS_CONTEXT" -n "$NODE_IP" apply-config --mode=no-reboot --file "$WORK/rollback.yaml"
  echo "OK rollback"
)
```

If the block refuses or fails, stop and report the exact message. Do not write the config by hand. If the last command
failed, the result is unknown.

Verify the restored config. The six keys must equal `prior.json`, which holds their state in `before.yaml`. All other
fields must equal `current.yaml`, with the same exceptions for empty fields as in step 5.

<!-- block: verify-restored -->
```bash
(
  set -euo pipefail
  : "${TALOS_CONTEXT:?}" "${NODE_IP:?}" "${WORK:?}"
  keys='["imageGCHighThresholdPercent", "imageGCLowThresholdPercent", "imageMaximumGCAge",
    "containerLogMaxSize", "containerLogMaxFiles", "serializeImagePulls"]'
  talosctl --context "$TALOS_CONTEXT" -n "$NODE_IP" get machineconfig v1alpha1 -o jsonpath='{.spec}' \
    >"$WORK/restored.yaml"
  for name in current restored; do yq eval-all -o=json '[.]' "$WORK/$name.yaml"; done |
    jq -es --argjson keys "$keys" --slurpfile prior "$WORK/prior.json" '
      def need($ok; $why): if $ok then . else error($why) end;
      def six: map(select(.machine)) | .[0].machine.kubelet.extraConfig // {}
        | with_entries(select(.key | IN($keys[])));
      def outside: map(if .machine then
          .machine.kubelet.extraConfig |= (. // {} | with_entries(select(.key | IN($keys[]) | not)))
          | if .machine.kubelet.extraConfig == {} then del(.machine.kubelet.extraConfig) else . end
          | .machine |= (del((.registries, .env, .sysctls, .nodeTaints) | select(. == {}))
            | del(.files | select(. == [])))
        else . end);
      need(length == 2; "an input file is empty")
      | . as [$current, $restored]
      | need([$restored | six] == $prior; "the prior values are not restored")
      | need(($restored | outside) == ($current | outside); "the config changed outside the six keys")
      | true' >/dev/null
  echo "OK restored config"
)
```

Wait two minutes for the kubelet restart. Set the label. If there is no `failed.json`, replace `failed` with the label
of the newest observation in `RECORD`, for example `canary`, `applied` or `baseline`.

```bash
export LABEL=restored SINCE=failed
```

Run the [observation block](#observation-block) and the [health check block](#health-check-block) again. They verify
the boot ID, Ready, disk pressure, evictions after `SINCE`, and Longhorn. If only the Longhorn check fails, wait and
repeat both blocks with a new `LABEL`.

Without `failed.json`, the health check can report an eviction from before the rollback as new. In that case only,
compare the times.

```bash
date -u -r "${WORK:?}/rollback.yaml" '+rollback %Y-%m-%dT%H:%M:%SZ' && jq .evictions "$RECORD/$LABEL.json"
```

If an eviction is later than the rollback, stop and report. If all are earlier, set these values and run both blocks
again.

```bash
export LABEL=restored-2 SINCE=restored
```

The effective values must equal the baseline. The result must be `true`.

```bash
jq -es '.[0].kubelet == .[1].kubelet' "$RECORD/baseline.json" "$RECORD/$LABEL.json"
```

Do not touch another worker until all Longhorn volumes are healthy. Report the cause of the rollback.

## Clean up

Do this after a successful canary or a verified rollback. Do it also after any other stop, when you have reported the
stop and no rollback needs `$WORK`. Do not leave `$WORK` on disk, because it holds raw configs with secrets.

Clean up both private work directories if recovery needed a fresh one. Keep the rollout record.
Save the record files that exist. The block compares all files before it copies one. If a
file differs from the record, it changes nothing. Then stop, report, and keep `$WORK`.

<!-- block: save-record -->
```bash
(
  set -euo pipefail
  : "${RECORD:?}" "${WORK:?}"
  for name in overlay.yaml prior.json record.json applied.sha256; do
    [ ! -e "$WORK/$name" ] || [ ! -e "$RECORD/$name" ] || cmp "$WORK/$name" "$RECORD/$name" ||
      { echo "REFUSE: $name differs from the rollout record" >&2; exit 1; }
  done
  for name in overlay.yaml prior.json record.json applied.sha256; do
    [ ! -e "$WORK/$name" ] || [ -e "$RECORD/$name" ] || cp "$WORK/$name" "$RECORD/"
  done
  ls "$RECORD"
  echo "OK save-record"
)
```

After a successful canary or a verified rollback, the list must show all four files. After an earlier stop, a file that
no block wrote is absent. Then delete `$WORK`.

```bash
rm -rf "${WORK:?}"
```
