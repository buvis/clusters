#!/usr/bin/env bash
# Read-only check that a worker has room to pull images of PEAK_MIB without disk pressure.
# Exit codes: 0 pass, 1 refusal, 2 usage. KUBE_CONTEXT selects a kubeconfig context.
set -euo pipefail
# Keep [a-z] to ASCII lowercase in every locale.
export LC_ALL=C

usage() {
  echo "usage: $0 NODE PEAK_MIB" >&2
  exit 2
}

[ "$#" -eq 2 ] || usage
node="$1"
peak_mib="$2"
node_pattern='^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$'
peak_pattern='^[1-9][0-9]{0,8}$'
[[ "$node" =~ $node_pattern ]] || usage
[[ "$peak_mib" =~ $peak_pattern ]] || usage

refuse() {
  echo "REFUSE $node: $1" >&2
  exit 1
}

# kube_get ARG...: stderr is dropped, the caller names the failed call.
kube_get() {
  kubectl ${KUBE_CONTEXT:+"--context=$KUBE_CONTEXT"} --request-timeout=20s get "$@" 2>/dev/null
}

# require REASON JSON FILTER: refuse unless FILTER is true. A jq error also refuses.
require() {
  jq --exit-status --arg node "$node" "$3" <<<"$2" >/dev/null 2>&1 || refuse "$1"
}

# require_object LABEL TEXT: refuse unless TEXT is one JSON object.
require_object() {
  jq --exit-status --slurp 'length == 1 and (.[0] | type == "object")' <<<"$2" >/dev/null 2>&1 ||
    refuse "$1 response is not valid JSON"
}

node_json="$(kube_get node "$node" -o json)" || refuse "kubectl get node failed"
require_object node "$node_json"
require "node name does not match" "$node_json" '.metadata.name == $node'
require "node conditions are not a list" "$node_json" '.status.conditions | type == "array"'
require "node labels are missing" "$node_json" '.metadata.labels | type == "object"'
while read -r type status; do
  require "expected exactly one $type condition" "$node_json" \
    "[.status.conditions[] | select(.type == \"$type\")] | length == 1"
  require "$type is not $status" "$node_json" \
    ".status.conditions[] | select(.type == \"$type\") | .status == \"$status\""
done <<<$'Ready True\nDiskPressure False'
require "node is a control plane" "$node_json" '.metadata.labels
  | (has("node-role.kubernetes.io/control-plane") or has("node-role.kubernetes.io/master")) | not'
require "node does not run Talos" "$node_json" '.status.nodeInfo.osImage | startswith("Talos ")'
require "container runtime is not containerd" "$node_json" \
  '.status.nodeInfo.containerRuntimeVersion | startswith("containerd://")'

configz="$(kube_get --raw "/api/v1/nodes/$node/proxy/configz")" || refuse "kubectl get configz failed"
require_object configz "$configz"
# The requirements below assume these thresholds.
while read -r key value; do
  require "unsupported eviction threshold $key" "$configz" \
    ".kubeletconfig.evictionHard[\"$key\"] == \"$value\""
done <<<$'imagefs.available 15%\nnodefs.available 10%\nimagefs.inodesFree 5%\nnodefs.inodesFree 5%'

# Stats come last, so the samples are as fresh as possible.
stats="$(kube_get --raw "/api/v1/nodes/$node/proxy/stats/summary")" || refuse "kubectl get stats/summary failed"
require_object stats/summary "$stats"
require "stats node name does not match" "$stats" '.node.nodeName == $node'
while read -r fs path; do
  require "$fs sample time is invalid" "$stats" "$path.time | fromdateiso8601 | true"
  require "$fs sample is in the future" "$stats" "now - ($path.time | fromdateiso8601) >= 0"
  require "$fs sample is stale" "$stats" "now - ($path.time | fromdateiso8601) <= 60"
  require "$fs counters are invalid" "$stats" "$path
    | ([.availableBytes, .capacityBytes, .inodesFree, .inodes]
        | all(type == \"number\" and . >= 0 and . == floor))
      and .capacityBytes > 0 and .inodes > 0
      and .availableBytes <= .capacityBytes and .inodesFree <= .inodes"
done <<<$'imagefs .node.runtime.imageFs\nnodefs .node.fs'

# One line per filesystem: name, available bytes, required bytes, free inodes, required inodes.
counters="$(jq --raw-output --argjson peak_mib "$peak_mib" '
  def percent($n): . * $n / 100 | ceil;
  (.node.runtime.imageFs | ["imagefs", .availableBytes, (.capacityBytes | percent(15)) + $peak_mib * 1048576,
    .inodesFree, (.inodes | percent(5))]),
  (.node.fs | ["nodefs", .availableBytes, (.capacityBytes | percent(10)), .inodesFree, (.inodes | percent(5))])
  | @tsv' <<<"$stats")"

while read -r fs available required inodes_free inodes_required; do
  echo "$fs: available=$available required=$required inodesFree=$inodes_free inodesRequired=$inodes_required"
done <<<"$counters"
while read -r fs available required inodes_free inodes_required; do
  [ "$available" -ge "$required" ] || refuse "$fs available bytes below required"
  [ "$inodes_free" -ge "$inodes_required" ] || refuse "$fs free inodes below required"
done <<<"$counters"

echo "PASS $node"
