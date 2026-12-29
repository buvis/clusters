# shellcheck shell=bash
# The cases for the runbook's checks and record blocks, part of the rollout section.
# worker-disk-policy.sh sources this file. Not a script of its own.

# versions_case CLIENT OS_IMAGE: CLIENT is the whole talosctl output.
versions_case() {
  serve_node && put api/version '{"clientVersion":{"gitVersion":"v1.35.0"},"serverVersion":{"gitVersion":"v1.35.0"}}' &&
    put api/talos-version "$1" && edit_json api/node ".status.nodeInfo.osImage = \"$2\""
}

client() { printf 'Client:\n\tTalos %s\n\tSHA: 0000000' "$1"; }

versions_passes() {
  local kube="context=$KUBE_CONTEXT kubeconfig=$KUBECONFIG timeout="
  versions_case "$(client "$1")" "Talos ($1)" && step versions &&
    [ "$(<"$tmp/talos.log")" = "version --client --short" ] &&
    grep -Fqx -e "${kube}20s version -o json" "$tmp/log" &&
    grep -Fqx -e "${kube}20s get node $NODE -o json" "$tmp/log"
}

versions_refuses() { versions_case "$1" "$2" && fails versions; }

# versions_read_fails FILE CALL: the versions match, so only the failed call can refuse.
versions_read_fails() {
  versions_case "$(client v1.13.4)" "Talos (v1.13.4)" && put "api/$1" "$2" && fails versions
}

check_skew() {
  versions_case "$(client v1.13.4)" "Talos (v1.13.4)" && edit_json api/version "$1" && "$2" versions
}

rollout_versions() {
  check "versions accepts kubectl one minor older" check_skew '.clientVersion.gitVersion = "v1.34.8"' step
  check "versions accepts kubectl one minor newer" check_skew '.clientVersion.gitVersion = "v1.36.2"' step
  check "versions refuses kubectl 1.38 against 1.35" check_skew '.clientVersion.gitVersion = "v1.38.0"' fails
  check "versions refuses a client two minors older" check_skew '.serverVersion.gitVersion = "v1.37.1"' fails
  check "versions refuses a different major" check_skew '.clientVersion.gitVersion = "v2.35.0"' fails
  check "versions refuses a missing server version" check_skew 'del(.serverVersion)' fails
  check "versions refuses an invalid client version" check_skew '.clientVersion.gitVersion = "unknown"' fails
  local talos_version node_version
  check "versions passes a matching talosctl client" versions_passes v1.13.4
  NODE=w2.lab-b KUBE_CONTEXT=kube-two check "versions passes another version, node and context" \
    versions_passes v1.12.7
  while read -r talos_version node_version; do
    check "versions refuses talosctl $talos_version on a $node_version node" \
      versions_refuses "$(client "$talos_version")" "Talos ($node_version)"
  done <<<$'v1.13.5 v1.13.4\nv1.13.40 v1.13.4\nv1.13.4 v1.13.40\nv1.13.4 v11.13.4'
  check "versions refuses empty talosctl output" versions_refuses "" "Talos (v1.13.4)"
  check "versions refuses talosctl output without a Talos line" \
    versions_refuses "Client v1.13.4" "Talos (v1.13.4)"
  check "versions refuses a node without a Talos version" versions_refuses "$(client v1.13.4)" "Talos"
  check "versions refuses a failed talosctl call" versions_read_fails talos-fail version
  check "versions refuses a failed node read" versions_read_fails fail node
  check "versions refuses a failed kubectl version" versions_read_fails fail version
}

# serve_observe N EVENTS VOLUMES: the bodies of the observation reads, with values from N.
serve_observe() {
  serve_node && jq -n --argjson n "$1" '{kubeletconfig: {imageGCHighThresholdPercent: $n,
      imageGCLowThresholdPercent: ($n - 1), imageMaximumGCAge: "\($n)h0m0s", containerLogMaxSize: "\($n)Mi",
      containerLogMaxFiles: ($n - 2), serializeImagePulls: ($n > 50), maxPods: 110}}' >"$tmp/api/configz" &&
    jq -n --argjson n "$1" '{node: {fs: {availableBytes: $n},
      runtime: {imageFs: {availableBytes: ($n + 1)}}}}' >"$tmp/api/stats" &&
    jq -n --arg node "$NODE" "{items: $2}" >"$tmp/api/events" &&
    jq -n "{items: $3}" >"$tmp/api/volumes" && rm -rf "$tmp/record" && mkdir "$tmp/record"
}

events='[["Pulled", "pod-a", $node], ["Pulled", "pod-x", $node + "0"], ["Pulling", "pod-y", $node],
  ["Evicted", "pod-c", $node], ["Pulled", "pod-b", $node], ["EvictionThresholdMet", $node, null]]
  | map({reason: .[0], involvedObject: {name: .[1], namespace: "batch-lab"}, source: {host: .[2]},
    message: "synthetic", lastTimestamp: "2026-01-01T00:00:00Z"})'
volumes='[["vol-ok", "healthy"], ["vol-degraded", "degraded"], ["vol-off", "unknown"],
  ["vol-faulted", "faulted"]] | map({metadata: {name: .[0]}, status: {robustness: .[1]}})'

# observes N PULLS EVICTIONS VOLUMES: the saved file holds what the stubs served.
observes() {
  step observe && jq -e --arg node "$NODE" --argjson n "$1" ".node == {name: \$node, uid: \"uid-\\(\$node)\",
      ready: \"True\", diskPressure: \"False\", bootID: \"boot-\\(\$node)\", osImage: \"Talos (v1.13.4)\",
      kubeletVersion: \"v1.35.0\", containerRuntimeVersion: \"containerd://2.1.4\"}
    and .kubelet == {imageGCHighThresholdPercent: \$n, imageGCLowThresholdPercent: (\$n - 1),
      imageMaximumGCAge: \"\\(\$n)h0m0s\", containerLogMaxSize: \"\\(\$n)Mi\", containerLogMaxFiles: (\$n - 2),
      serializeImagePulls: (\$n > 50)}
    and .filesystems == {nodefs: {availableBytes: \$n}, imagefs: {availableBytes: (\$n + 1)}}
    and (.pulls | map(.object)) == $2 and (.evictions | map(.object)) == $3
    and .unhealthyVolumes == $4" "$tmp/record/$LABEL.json"
}

observes_full() {
  serve_observe 65 "$events" "$volumes" &&
    observes 65 '["pod-a", "pod-b"]' "[\"pod-c\", \"$NODE\"]" '["vol-degraded", "vol-faulted"]' &&
    jq -e 'all(.pulls[]; .namespace == "batch-lab")' "$tmp/record/$LABEL.json"
}

observes_empty() { serve_observe 40 '[]' '[]' && observes 40 '[]' '[]' '[]'; }

observe_keeps_label() {
  serve_observe 65 '[]' '[]' && put "record/$LABEL.json" kept && fails observe &&
    [ "$(<"$tmp/record/$LABEL.json")" = kept ]
}

observe_read_fails() {
  serve_observe 65 "$events" "$volumes" && put api/fail "$1" && fails observe &&
    [ ! -e "$tmp/record/$LABEL.json" ]
}

# health_ready: a baseline without evictions, then two observations that saw one.
health_ready() {
  local old='{object: "pod-old", reason: "Evicted"}'
  rm -rf "$tmp/record" && mkdir "$tmp/record" &&
    jq -n "{node: {uid: \"uid-a\", bootID: \"boot-a\", osImage: \"Talos (v1.13.4)\", kubeletVersion: \"v1.35.0\",
      ready: \"True\", diskPressure: \"False\"}, evictions: [$old], unhealthyVolumes: []}" \
      >"$tmp/record/mid.json" &&
    cp "$tmp/record/mid.json" "$tmp/record/applied.json" &&
    jq '.evictions = []' "$tmp/record/mid.json" >"$tmp/record/baseline.json"
}

health_refuses() {
  health_ready && edit_json record/applied.json "$1" && rm -rf "$tmp/kept" &&
    cp -R "$tmp/record" "$tmp/kept" && fails health && diff -r "$tmp/kept" "$tmp/record"
}

health_passes() { health_ready && step health; }

rollout_health() {
  local label change
  check "health passes an unchanged node with an eviction seen at SINCE" health_passes
  while IFS='|' read -r label change; do
    check "health refuses $label" health_refuses "$change"
  done <<'EOF'
a changed uid|.node.uid += "0"
a changed boot ID|.node.bootID += "0"
a node that is not Ready|.node.ready = "False"
a node with unknown readiness|.node.ready = "Unknown"
disk pressure|.node.diskPressure = "True"
a new eviction listed last|.evictions += [{object: "pod-new", reason: "Evicted"}]
a new eviction listed first|.evictions |= [{object: "pod-new", reason: "Evicted"}] + .
an unhealthy volume|.unhealthyVolumes = ["vol-a", "vol-b"]
EOF
  SINCE=baseline check "health refuses an eviction that is new since another SINCE" health_refuses .
}

# read_ready: no before.yaml, and a config to read.
read_ready() {
  rm -rf "$tmp/work" && mkdir "$tmp/work" && serve_node && cp "$tmp/ready/before.yaml" "$tmp/api/machineconfig"
}

reads_before() {
  read_ready && step read-before && cmp "$tmp/api/machineconfig" "$tmp/work/before.yaml" &&
    [ "$(<"$tmp/talos.log")" = \
      "--context $TALOS_CONTEXT -n $NODE_IP get machineconfig v1alpha1 -o jsonpath={.spec}" ]
}

read_keeps_before() {
  read_ready && put work/before.yaml kept && fails read-before && [ "$(<"$tmp/work/before.yaml")" = kept ]
}

read_refuses_address() {
  read_ready && edit_json api/node "$1" && fails read-before && [ ! -s "$tmp/talos.log" ] &&
    [ ! -e "$tmp/work/before.yaml" ]
}

read_fails() { read_ready && put api/talos-fail get && fails read-before && [ ! -e "$tmp/work/before.yaml" ]; }

rollout_read() {
  check "read-before saves the running config with one read" reads_before
  NODE=w2.lab-b NODE_IP=198.51.100.20 KUBE_CONTEXT=kube-two TALOS_CONTEXT=talos-two \
    check "read-before reads another node" reads_before
  check "read-before keeps an existing before.yaml" read_keeps_before
  check "read-before refuses a longer InternalIP" read_refuses_address "$longer_ip"
  check "read-before refuses a node without addresses" read_refuses_address '.status.addresses = []'
  check "read-before leaves no before.yaml after a failed read" read_fails
}

rollout_baseline() {
  check "record-prior refuses a node recreated after the baseline" \
    halts record-prior edit_json api/node "$new_uid"
  check "record-prior refuses a baseline with a longer uid" \
    halts record-prior edit_json record/baseline.json '.node.uid += "0"'
  check "record-prior refuses a missing baseline.json" halts record-prior drop record/baseline.json
  check "record-prior refuses a baseline without a uid" \
    halts record-prior edit_json record/baseline.json 'del(.node.uid)'
  RECORD='' check "record-prior refuses an empty RECORD" halts record-prior true
}

# canary_ready: two ready Pods, each with a new pull, beside pulls that do not count.
canary_ready() {
  serve_node && rm -rf "$tmp/record" && mkdir "$tmp/record" &&
    jq -n '{items: ["job-a", "job-b"] | map({metadata: {name: ., creationTimestamp: "2026-01-01T10:00:00Z"},
      status: {conditions: [{type: "Initialized", status: "True"}, {type: "Ready", status: "True"}]}})}' \
      >"$tmp/api/pods" &&
    jq -n 'def pulled(image): "Successfully pulled image \"example.com/\(image)\" in 2s. Image size: 1 bytes.";
      {pulls: [["job-a0", pulled("other:1")], ["job-a", pulled("a:1")],
      ["job-b", "Container image \"example.com/present:1\" already present on machine"],
      ["job-b", pulled("a:1")], ["job-a", pulled("sidecar:1")], ["job-b", pulled("b:2")],
      ["job-a", "Container image \"example.com/a:1\" already present on machine"]]
      | map({time: "2026-01-01T10:00:05Z", reason: "Pulled", object: .[0], namespace: $namespace,
        message: .[1]})}' --arg namespace "$BATCH_NAMESPACE" >"$tmp/record/$LABEL.json"
}

# canary_passes CHANGE PRINTED...: the block prints these pulls and no other.
canary_passes() {
  local image
  canary_ready && edit_json "record/$LABEL.json" "$1" && step canary &&
    [ "$(<"$tmp/log")" = "$(pods_call)" ] || return 1
  shift
  for image in "$@"; do grep -Fq "$image" "$tmp/out" || return 1; done
  ! grep -Eq 'other:1|present|sidecar:1' "$tmp/out"
}

canary_refuses() {
  canary_ready && edit_json "$1" "$2" && rm -rf "$tmp/kept" && cp -R "$tmp/record" "$tmp/kept" &&
    fails canary && diff -r "$tmp/kept" "$tmp/record"
}

canary_read_fails() { canary_ready && put api/fail pods && fails canary; }

rollout_canary() {
  local label file change
  local -x BATCH_IMAGE=example.com/a:1
  check "canary prints the new pulls of the batch image" canary_passes . example.com/a:1
  NODE=w2.lab-b KUBE_CONTEXT=kube-two BATCH_NAMESPACE=batch-two BATCH_SELECTOR=tier=two LABEL=canary-2 \
    BATCH_IMAGE=example.com/b:2 check "canary passes another batch and image with a pull by the last Pod only" \
    canary_passes . example.com/b:2
  BATCH_IMAGE='' check "canary refuses an empty BATCH_IMAGE" canary_refuses api/pods .
  while IFS='|' read -r label file change; do
    check "canary refuses $label" canary_refuses "$file" "$change"
  done <<'EOF'
no Pod on the worker|api/pods|.items = []
a first Pod that is not Ready|api/pods|.items[0].status.conditions[1].status = "False"
a last Pod with unknown readiness|api/pods|.items[1].status.conditions[1].status = "Unknown"
a Pod without a Ready condition|api/pods|del(.items[1].status.conditions[1])
pulls only for other Pods|record/canary.json|.pulls[].object += "0"
only images that were already present|record/canary.json|.pulls |= map(select(.message | startswith("Container")))
a pull message that only contains the words|record/canary.json|.pulls[].message |= "Not " + .
an observation without pulls|record/canary.json|.pulls = []
only a sidecar pull, with the batch image cached|record/canary.json|.pulls |= map(select(.message | startswith("Successfully pulled image \"example.com/a:1") | not))
a pull of a longer tag|record/canary.json|.pulls[].message |= sub("a:1"; "a:10")
a pull without a duration|record/canary.json|.pulls[].message |= sub(" in .*"; "")
only Pods from an earlier batch|api/pods|.items[].metadata.creationTimestamp = "2026-01-01T08:59:59Z"
pulls from another namespace|record/canary.json|.pulls[].namespace += "0"
pulls older than their Pod|record/canary.json|.pulls[].time = "2026-01-01T09:59:59Z"
EOF
  for change in '' 'yesterday' '2026-01-01 09:00:00'; do
    BATCH_START="$change" check "canary refuses the BATCH_START '$change'" canary_refuses api/pods .
  done
  check "canary refuses a failed Pod read" canary_read_fails
}

# verify_ready: the config before the rollback in current.yaml, the restored one on the node.
verify_ready() {
  rm -rf "$tmp/work" && cp -R "$tmp/ready" "$tmp/work" && rm -f "$tmp/work/restored.yaml" && serve_node &&
    emit "$partial | $applied" work/current.yaml && emit "$partial | $restored" api/machineconfig
}

verify_passes() { verify_ready && step verify-restored; }

verify_refuses() { verify_ready && edit api/machineconfig "$1" && refuse_block verify-restored; }

rollout_verify() {
  local label change
  local kubelet='on_machine(.machine.kubelet.extraConfig'
  check "verify-restored passes the restored config" verify_passes
  while IFS='|' read -r label change; do
    check "verify-restored refuses $label" verify_refuses "$change"
  done <<EOF
another prior value|$kubelet.imageGCHighThresholdPercent = 86)
a lost false value|$kubelet |= del(.serializeImagePulls))
a candidate key that was absent before|$kubelet.imageMaximumGCAge = "72h")
a changed unrelated kubelet key|$kubelet.imageMinimumGCAge = "3m")
a changed machine field|on_machine(.machine.sysctls = {})
a change in another document|(.[] | select(.hostname).hostname) = "synthetic-host2"
EOF
}

record_names='overlay.yaml prior.json record.json applied.sha256'

save_ready() {
  rm -rf "$tmp/work" "$tmp/record" && cp -R "$tmp/ready" "$tmp/work" && mkdir "$tmp/record"
}

# saved NAME...: the record holds exactly these files, equal to the ones in WORK.
saved() {
  local name
  [ "$(ls -A "$tmp/record")" = "$(printf '%s\n' "$@" | sort)" ] || return 1
  for name in "$@"; do cmp "$tmp/work/$name" "$tmp/record/$name" || return 1; done
}

saves_all() { save_ready && step save-record && saved $record_names; }

saves_existing() {
  save_ready && rm "$tmp/work/overlay.yaml" "$tmp/work/applied.sha256" && step save-record &&
    saved prior.json record.json
}

saves_again() {
  local name
  save_ready || return 1
  for name in $record_names; do cp "$tmp/work/$name" "$tmp/record/" || return 1; done
  step save-record && saved $record_names
}

# save_refuses NAME: the record holds another NAME, so nothing in it may change or appear.
save_refuses() {
  save_ready && put "record/$1" older && rm -rf "$tmp/kept" && cp -R "$tmp/record" "$tmp/kept" &&
    fails save-record && diff -r "$tmp/kept" "$tmp/record"
}

rollout_save() {
  local name
  check "save-record saves the four record files and no config" saves_all
  check "save-record saves only the files that exist" saves_existing
  check "save-record accepts an identical record" saves_again
  for name in $record_names; do
    check "save-record refuses a different $name and copies nothing" save_refuses "$name"
  done
}

rollout_observe() {
  local body
  check "observe saves the node, kubelet, filesystems, pulls, evictions and volumes" observes_full
  NODE=w2.lab-b KUBE_CONTEXT=kube-two LABEL=canary \
    check "observe saves another node with no events or volumes" observes_empty
  check "observe keeps an existing label" observe_keeps_label
  for body in node configz stats events volumes; do
    check "observe leaves no file after a failed $body read" observe_read_fails "$body"
  done
}

# Model a successful write that returned an error, then resume with only the saved record.
recovers_lost_reply() {
  reports_failure apply patch &&
    emit "$partial | $applied" api/machineconfig &&
    rm -rf "$WORK" && mkdir "$WORK" &&
    cp "$RECORD"/{record.json,prior.json,overlay.yaml,applied.sha256} "$WORK/" &&
    put api/talos-fail "" || return 1
  if [ "${1-}" = drift ]; then
    edit api/machineconfig 'on_machine(.machine.sysctls = {})' && fails rollback && [ ! -e "$tmp/sent" ]
  else
    restores "$partial" && verifies
  fi
}

check_target() {
  local -x CANARY_MANIFEST="$tmp/canary.yaml"
  serve_node && jq -n --arg name "$NODE" '{items:[{metadata:{name:$name}}]}' >"$tmp/api/targets" &&
    jq -n --arg name "$NODE" '{kind:"Deployment", spec:{template:{spec:{
      nodeSelector:{"kubernetes.io/hostname":$name}}}}}' >"$CANARY_MANIFEST" &&
    edit_json "$1" "$2" && "$3" target
}

keeps_workers_schedulable() {
  ! grep -Ew "(un)?cordon" "$talos/worker-disk-rollout.md"
}

rollout_target() {
  check "runbook never cordons other workers" keeps_workers_schedulable
  check "target accepts a Deployment pinned to the unique worker" check_target canary.yaml . step
  check "target refuses an unrestricted batch" check_target canary.yaml 'del(.spec.template.spec.nodeSelector)' fails
  check "target refuses a different worker" check_target canary.yaml '.spec.template.spec.nodeSelector["kubernetes.io/hostname"] += "0"' fails
  check "target refuses a direct node assignment" check_target canary.yaml '.spec.template.spec.nodeName = "other"' fails
  check "target refuses a second manifest" check_target canary.yaml '., .' fails
  check "target refuses a shared label" check_target api/targets '.items += .items' fails
  check "target refuses a label on another worker" check_target api/targets '.items[0].metadata.name += "0"' fails
}
