#!/usr/bin/env bash
set -euo pipefail

talos="$(dirname "$0")/../infrastructure/talos"
repo="$(cd "$(dirname "$0")/../.." && pwd)"

usage() {
  echo "usage: $0 [policy|gate|rollout]" >&2
  exit 2
}

[ "$#" -le 1 ] || usage
section="${1-all}"
case "$section" in
  policy | gate | rollout) ;;
  all) [ "$#" -eq 0 ] || usage ;;
  *) usage ;;
esac

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
failed=0

# check NAME COMMAND...: one result line per case. Command output stays hidden,
# because the generated configs hold throwaway keys.
check() {
  local name="$1"
  shift
  if "$@" >/dev/null 2>&1; then
    echo "ok $name"
  else
    echo "FAIL $name"
    failed=1
  fi
}

# render TYPE: generate the machine config offline, as a JSON array of its documents.
render() {
  talosctl gen config probe https://127.0.0.1:6443 \
    --talos-version v1.13.4 --kubernetes-version 1.35.0 \
    --output-types "$1" --output - \
    --config-patch "@$talos/patch-all.yaml" \
    --config-patch-control-plane "@$talos/patch-controlplane.yaml" \
    --config-patch-worker "@$talos/patch-worker.yaml" >"$tmp/$1.yaml" &&
    yq eval-all --output-format=json '[.]' "$tmp/$1.yaml" >"$tmp/$1.json" &&
    jq --exit-status --arg type "$1" 'map(select(.machine.type == $type)) | length == 1' "$tmp/$1.json"
}

# The machine document of a rendered config.
machine='.[] | select(.machine)'

# The kubelet policy. JSON values, so a quoted "65" or "true" does not match.
want='{
  "imageGCHighThresholdPercent": 65,
  "imageGCLowThresholdPercent": 50,
  "imageMaximumGCAge": "72h",
  "containerLogMaxSize": "10Mi",
  "containerLogMaxFiles": 3,
  "serializeImagePulls": true
}'

mounts='["/var/local", "/var/lib/longhorn"]
  | map({destination: ., type: "bind", source: ., options: ["bind", "rshared", "rw"]})'

# Everything in patch-worker.yaml except the kubelet policy.
worker_rest="{machine: {
  disks: [{device: \"/dev/sdb\", partitions: [{mountpoint: \"/var/lib/longhorn\"}]}],
  kernel: {modules: [{name: \"nvme_tcp\"}, {name: \"vfio_pci\"}]},
  kubelet: {extraMounts: ($mounts)},
  nodeLabels: {\"node.longhorn.io/create-default-disk\": \"true\"},
  sysctls: {\"vm.nr_hugepages\": \"1024\"}
}}"

worker_policy() {
  local key

  for key in $(jq --raw-output 'keys_unsorted[]' <<<"$want"); do
    check "worker sets $key to $(jq --compact-output --arg key "$key" '.[$key]' <<<"$want")" \
      jq --exit-status --arg key "$key" --argjson want "$want" \
      "$machine | .machine.kubelet.extraConfig[\$key] == \$want[\$key]" "$tmp/worker.json"
  done
  check "worker kubelet config holds only the six policy keys" \
    jq --exit-status --argjson want "$want" \
    "$machine | .machine.kubelet.extraConfig == \$want" "$tmp/worker.json"
  # A kubelet flag overrides the same setting in the config file.
  check "worker passes no kubelet flags" \
    jq --exit-status "$machine | (.machine.kubelet.extraArgs // {}) == {}" "$tmp/worker.json"
  check "worker mounts exactly /var/local and /var/lib/longhorn" \
    jq --exit-status "$machine | .machine.kubelet.extraMounts == ($mounts)" "$tmp/worker.json"
  # /dev/sda is the generator's default, not the Longhorn disk (/dev/sdb).
  check "worker installs only to the disk below 100 GB" \
    jq --exit-status "$machine | .machine.install
      | .diskSelector == {size: \"<100GB\"} and .disk == \"/dev/sda\"" "$tmp/worker.json"

  yq eval-all --output-format=json '[.]' "$talos/patch-worker.yaml" >"$tmp/patch-worker.json" || true
  check "worker patch is a single document" \
    jq --exit-status 'length == 1' "$tmp/patch-worker.json"
  check "worker patch keeps every setting outside the kubelet policy" \
    jq --exit-status ".[0] | del(.machine.kubelet.extraConfig) == $worker_rest" "$tmp/patch-worker.json"
}

control_plane_policy() {
  local key
  local flags='["image-gc-high-threshold", "image-gc-low-threshold", "image-maximum-gc-age",
    "container-log-max-size", "container-log-max-files", "serialize-image-pulls"]'

  # Any depth and any document: a leak through patch-all.yaml counts too.
  for key in $(jq --raw-output 'keys_unsorted[]' <<<"$want"); do
    check "control plane does not set $key" \
      jq --exit-status --arg key "$key" \
      'length > 0 and ([.. | objects | select(has($key))] | length == 0)' "$tmp/controlplane.json"
  done
  check "control plane passes no policy setting as a kubelet flag" \
    jq --exit-status --argjson flags "$flags" \
    "$machine | (.machine.kubelet.extraArgs // {}) | keys - \$flags == keys" "$tmp/controlplane.json"

  check "control plane keeps the PodSecurity defaults and storage exemption" \
    jq --exit-status "$machine | .cluster.apiServer.admissionControl
      | map(select(.name == \"PodSecurity\").configuration) | length == 1 and (.[0]
      | (.defaults | [.enforce, .audit, .warn] == [\"privileged\", \"privileged\", \"privileged\"])
      and (.exemptions.namespaces | index(\"storage\") != null))" "$tmp/controlplane.json"
  check "control plane keeps the cilium manifest" \
    jq --exit-status "$machine | .cluster.inlineManifests | map(select(.name == \"cilium\").contents)
      | length == 1 and (.[0] | contains(\"kind: DaemonSet\") and contains(\"kind: Deployment\"))" \
    "$tmp/controlplane.json"
  # The image version is left out: Renovate changes it.
  check "control plane keeps the shared network, install and time settings" \
    jq --exit-status "$machine | (.cluster | .network.cni.name == \"none\" and .proxy.disabled == true
        and .network.podSubnets == [\"172.22.0.0/16\"] and .network.serviceSubnets == [\"172.24.0.0/16\"])
      and (.machine.install | .wipe == true and .diskSelector == {size: \"<100GB\"}
        and .extraKernelArgs == [\"amd_pstate=active\"]
        and (.image | startswith(\"factory.talos.dev/metal-installer/\")))
      and .machine.time.servers == [\"time.cloudflare.com\", \"time.google.com\", \"pool.ntp.org\"]
      and .machine.network.searchDomains == [\"svc.cluster.local\", \"cluster.local\"]" \
    "$tmp/controlplane.json"
}

policy() {
  check "worker config renders" render worker
  check "control plane config renders" render controlplane
  worker_policy
  control_plane_policy
}

# Synthetic API bodies for the gate, as jq definitions. at(N) is the time N seconds from now.
bodies='
  def at($seconds): now + $seconds | floor | todateiso8601;
  def fs($age; $available; $capacity; $free; $inodes): {time: at(-$age), availableBytes: $available,
    capacityBytes: $capacity, usedBytes: 1, inodesFree: $free, inodes: $inodes, inodesUsed: 1};
  def condition($type; $status): {type: $type, status: $status, reason: "Synthetic"};
  def worker($name; $image; $node): {
    node: {
      metadata: {name: $name, labels: {"kubernetes.io/hostname": $name, "node-role.kubernetes.io/worker": "",
        "example.com/near-control-plane": ""}},
      status: {
        conditions: [condition("KernelReady"; "False"), condition("MemoryPressure"; "True"),
          condition("DiskPressure"; "False"), condition("Ready"; "True"), condition("PIDPressure"; "True")],
        nodeInfo: {osImage: "Talos (v1.13.4)", containerRuntimeVersion: "containerd://2.1.4"}
      }
    },
    configz: {kubeletconfig: {evictionHard: {"imagefs.available": "15%", "imagefs.inodesFree": "5%",
      "memory.available": "100Mi", "nodefs.available": "10%", "nodefs.inodesFree": "5%"}}},
    stats: {node: {nodeName: $name, fs: $node, runtime: {imageFs: $image}}, pods: []}
  };'

# Exactly on all four requirements for a 2048 MiB peak. Every percentage needs rounding up.
exact='worker("worker-07"; fs(0; 5819649229; 24481103873; 75001; 1500001);
  fs(0; 2000000001; 20000000001; 60001; 1200003))'

# Ample room for a 1 MiB peak, on other Talos and containerd versions. No percentage needs rounding.
ample='worker("w2.lab-b"; fs(40; 107374182400; 107374182400; 6000000; 6553600);
  fs(20; 21474836480; 53687091200; 3276800; 3276800)) | .node.status.conditions |= reverse
  | .node.status.nodeInfo = {osImage: "Talos (v2.0.1)", containerRuntimeVersion: "containerd://1.7.28"}'

# exact_lines IMAGE_BYTES IMAGE_INODES NODE_BYTES NODE_INODES: the counter lines of the exact fixture.
exact_lines() {
  printf 'imagefs: available=%s required=5819649229 inodesFree=%s inodesRequired=75001\n' "$1" "$2"
  printf 'nodefs: available=%s required=2000000001 inodesFree=%s inodesRequired=60001\n' "$3" "$4"
}

# ample_lines IMAGE_BYTES NODE_BYTES: the counter lines of the ample fixture.
ample_lines() {
  printf 'imagefs: available=%s required=16107175936 inodesFree=6000000 inodesRequired=327680\n' "$1"
  printf 'nodefs: available=%s required=5368709120 inodesFree=3276800 inodesRequired=163840\n' "$2"
}

# A kubectl that serves the files in api/, logs each call and records any verb but get.
# The call named in api/fail exits 1 after a complete body, so an ignored exit code shows.
write_kubectl_stub() {
  mkdir -p "$tmp/bin" "$tmp/api"
  cat >"$tmp/bin/kubectl" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
root="$(dirname "$0")/.."
context=- timeout=- verb='' words=''
while [ "$#" -gt 0 ]; do
  case "$1" in
    --context) context="$2"; shift ;;
    --context=*) context="${1#*=}" ;;
    --request-timeout=*) timeout="${1#*=}" ;;
    -n) words="$words -n $2"; shift ;;
    -*) words="$words $1" ;;
    *) words="$words $1"; verb="${verb:-$1}" ;;
  esac
  shift
done
echo "context=$context kubeconfig=${KUBECONFIG-} timeout=$timeout$words" >>"$root/log"
echo "synthetic kubectl stderr" >&2
if [ "$words" = " version --client" ]; then
  echo "Client Version: v1.35.0"
  [ "$(<"$root/api/fail")" != version ]
  exit
fi
if [ "$verb" != get ]; then
  : >"$root/write"
  exit 1
fi
case "$words" in
  " get node "*) body=node ;;
  *"/proxy/configz") body=configz ;;
  *"/proxy/stats/summary") body=stats ;;
  " get events --all-namespaces -o json") body=events ;;
  " -n storage get volumes.longhorn.io -o json") body=volumes ;;
  " -n "*" get pods "*) body=pods ;;
  *) exit 1 ;;
esac
cat "$root/api/$body"
[ "$body" != "$(<"$root/api/fail")" ]
EOF
  chmod +x "$tmp/bin/kubectl"
}

# serve FIXTURE: write the three API bodies. All calls succeed.
serve() {
  local body

  : >"$tmp/api/fail"
  jq --null-input "$bodies $1" >"$tmp/api/all" || return 1
  for body in node configz stats; do
    jq --exit-status ".$body" "$tmp/api/all" >"$tmp/api/$body" || return 1
  done
}

# run_gate ARG...: run the gate against the stub. Leaves status, out, err and log.
run_gate() {
  status=0
  : >"$tmp/log"
  PATH="$tmp/bin:$PATH" bash "$talos/check-worker-disk.sh" "$@" >"$tmp/out" 2>"$tmp/err" || status=$?
  cat "$tmp/log" >>"$tmp/all.log"
}

# reads_only NODE: the log holds only the allowed reads, each at most once, stats last.
reads_only() {
  local nl=$'\n'
  local call="context=${KUBE_CONTEXT:--} kubeconfig=$KUBECONFIG timeout=20s get"
  local node="$call node $1 -o json"
  local configz="$call --raw /api/v1/nodes/$1/proxy/configz"
  local stats="$call --raw /api/v1/nodes/$1/proxy/stats/summary"

  case "$(<"$tmp/log")" in
    "$node" | "$configz" | "$node$nl$configz" | "$configz$nl$node") ;;
    "$node$nl$configz$nl$stats" | "$configz$nl$node$nl$stats") ;;
    *) return 1 ;;
  esac
}

# passes NODE PEAK_MIB LINES FIXTURE
passes() {
  serve "$4" && run_gate "$1" "$2" &&
    [ "$status" -eq 0 ] && [ "$(<"$tmp/out")" = "$3"$'\n'"PASS $1" ] && [ ! -s "$tmp/err" ] &&
    reads_only "$1"
}

# refused NODE PEAK_MIB REASON LINES: run the gate on the bodies already served.
refused() {
  run_gate "$1" "$2" &&
    [ "$status" -eq 1 ] && [ "$(<"$tmp/out")" = "$4" ] && [ "$(<"$tmp/err")" = "REFUSE $1: $3" ] &&
    reads_only "$1"
}

# refuses REASON MUTATION [LINES]: refuse the exact fixture after one jq mutation.
refuses() {
  serve "$exact | $2" && refused worker-07 2048 "$1" "${3-}"
}

# refuses_any MUTATION LINES REASON...: as refuses, where the contract allows several reasons.
refuses_any() {
  local mutation="$1" lines="$2" reason
  shift 2
  serve "$exact | $mutation" || return 1
  for reason in "$@"; do
    if refused worker-07 2048 "$reason" "$lines"; then return 0; fi
  done
  return 1
}

# refuses_body REASON BODY TEXT: refuse when one response is TEXT.
refuses_body() {
  serve "$exact" && printf '%s' "$3" >"$tmp/api/$2" && refused worker-07 2048 "$1" ""
}

# refuses_failed_call REASON BODY: refuse when one call fails.
refuses_failed_call() {
  serve "$exact" && echo "$2" >"$tmp/api/fail" && refused worker-07 2048 "$1" ""
}

# usage_error ARG...: exit 2 with no kubectl call.
usage_error() {
  run_gate "$@" && [ "$status" -eq 2 ] && [ ! -s "$tmp/out" ] && [ ! -s "$tmp/log" ]
}

gate_requirements() {
  local at_limit max_peak
  at_limit="$(exact_lines 5819649229 75001 2000000001 60001)"
  max_peak="${at_limit/required=5819649229/required=1048579671117005}"

  check "gate passes exactly on every requirement" passes worker-07 2048 "$at_limit" "$exact"
  check "gate passes another node, peak and disk size" \
    passes w2.lab-b 1 "$(ample_lines 107374182400 21474836480)" "$ample"
  KUBE_CONTEXT=lab-context check "gate passes KUBE_CONTEXT to every call" \
    passes worker-07 2048 "$at_limit" "$exact"

  check "gate refuses one byte below the image requirement" \
    refuses "imagefs available bytes below required" '.stats.node.runtime.imageFs.availableBytes -= 1' \
    "$(exact_lines 5819649228 75001 2000000001 60001)"
  check "gate refuses one byte below the node requirement" \
    refuses "nodefs available bytes below required" '.stats.node.fs.availableBytes -= 1' \
    "$(exact_lines 5819649229 75001 2000000000 60001)"
  check "gate refuses one inode below the imagefs requirement" \
    refuses "imagefs free inodes below required" '.stats.node.runtime.imageFs.inodesFree -= 1' \
    "$(exact_lines 5819649229 75000 2000000001 60001)"
  check "gate refuses one inode below the nodefs requirement" \
    refuses "nodefs free inodes below required" '.stats.node.fs.inodesFree -= 1' \
    "$(exact_lines 5819649229 75001 2000000001 60000)"
  check "gate refuses bytes short on both filesystems" \
    refuses_any '(.stats.node.runtime.imageFs, .stats.node.fs).availableBytes -= 1' \
    "$(exact_lines 5819649228 75001 2000000000 60001)" \
    "imagefs available bytes below required" "nodefs available bytes below required"
  check "gate refuses inodes short on both filesystems" \
    refuses_any '(.stats.node.runtime.imageFs, .stats.node.fs).inodesFree -= 1' \
    "$(exact_lines 5819649229 75000 2000000001 60000)" \
    "imagefs free inodes below required" "nodefs free inodes below required"

  serve "$ample | .stats.node.runtime.imageFs.availableBytes = 16107175935"
  check "gate refuses a short imagefs beside an ample nodefs" \
    refused w2.lab-b 1 "imagefs available bytes below required" "$(ample_lines 16107175935 21474836480)"
  serve "$ample | .stats.node.fs.availableBytes = 5368709119"
  check "gate refuses a short nodefs beside an ample imagefs" \
    refused w2.lab-b 1 "nodefs available bytes below required" "$(ample_lines 107374182400 5368709119)"
  serve "$exact"
  check "gate accepts a nine-digit peak and adds it to the image requirement" \
    refused worker-07 999999999 "imagefs available bytes below required" "$max_peak"
}

gate_node() {
  local type good bad role value

  check "gate refuses a missing node name" refuses "node name does not match" 'del(.node.metadata.name)'
  check "gate refuses a longer node name" \
    refuses "node name does not match" '.node.metadata.name = "worker-070"'

  while read -r type good bad; do
    check "gate refuses a missing $type condition" \
      refuses "expected exactly one $type condition" "del(.node.status.conditions[] | select(.type == \"$type\"))"
    check "gate refuses a conflicting $type condition listed last" \
      refuses "expected exactly one $type condition" ".node.status.conditions += [condition(\"$type\"; \"$bad\")]"
    check "gate refuses a conflicting $type condition listed first" \
      refuses "expected exactly one $type condition" \
      ".node.status.conditions |= [condition(\"$type\"; \"$bad\")] + ."
    for value in "$bad" Unknown; do
      check "gate refuses $type $value" refuses "$type is not $good" \
        "(.node.status.conditions[] | select(.type == \"$type\")).status = \"$value\""
    done
    check "gate refuses a $type condition without a status" refuses "$type is not $good" \
      "del((.node.status.conditions[] | select(.type == \"$type\")).status)"
  done <<<$'Ready True False\nDiskPressure False True'

  check "gate refuses conditions that are not a list" refuses "node conditions are not a list" \
    '.node.status.conditions |= (map({(.type): .}) | add)'
  check "gate refuses a node without labels" refuses "node labels are missing" 'del(.node.metadata.labels)'

  for role in control-plane master; do
    for value in "" true; do
      check "gate refuses the $role label with value \"$value\"" refuses "node is a control plane" \
        ".node.metadata.labels[\"node-role.kubernetes.io/$role\"] = \"$value\""
    done
  done
  check "gate refuses a missing OS image" \
    refuses "node does not run Talos" 'del(.node.status.nodeInfo.osImage)'
  check "gate refuses a missing runtime version" \
    refuses "container runtime is not containerd" 'del(.node.status.nodeInfo.containerRuntimeVersion)'
  for value in "Ubuntu 24.04" "Talos-like (v1.13.4)" "Not Talos (v1.13.4)"; do
    check "gate refuses the OS image $value" refuses "node does not run Talos" \
      ".node.status.nodeInfo.osImage = \"$value\""
  done
  for value in cri-o://1.35.0 containerd-like://2.1.4 not-containerd://2.1.4; do
    check "gate refuses the runtime $value" refuses "container runtime is not containerd" \
      ".node.status.nodeInfo.containerRuntimeVersion = \"$value\""
  done
}

gate_eviction_policy() {
  local key other value
  local reasons=()

  while read -r key other; do
    reasons+=("unsupported eviction threshold $key")
    check "gate refuses a missing $key threshold" refuses "unsupported eviction threshold $key" \
      "del(.configz.kubeletconfig.evictionHard[\"$key\"])"
    # "115%" for "15%": the supported value is a substring.
    check "gate refuses a different $key threshold" refuses "unsupported eviction threshold $key" \
      ".configz.kubeletconfig.evictionHard[\"$key\"] |= (\"1\" + .)"
    for value in "$other" 1Gi; do
      check "gate refuses the $key threshold $value" refuses "unsupported eviction threshold $key" \
        ".configz.kubeletconfig.evictionHard[\"$key\"] = \"$value\""
    done
  done <<<$'imagefs.available 25%\nnodefs.available 20%\nimagefs.inodesFree 9%\nnodefs.inodesFree 9%'

  check "gate refuses a kubelet config without evictionHard" \
    refuses_any 'del(.configz.kubeletconfig.evictionHard)' "" "${reasons[@]}"
  check "gate refuses an empty configz object" refuses_any '.configz = {}' "" "${reasons[@]}"
}

gate_samples() {
  local fs path counter

  check "gate refuses missing stats node name" \
    refuses "stats node name does not match" 'del(.stats.node.nodeName)'
  check "gate refuses stats of a node with a longer name" \
    refuses "stats node name does not match" '.stats.node.nodeName = "worker-070"'
  for path in .node.runtime.imageFs .node.runtime; do
    check "gate refuses stats without $path" refuses_any "del(.stats$path)" "" \
      "imagefs sample time is invalid" "imagefs counters are invalid"
  done
  # Five seconds of margin on each side of the limits, so a slow run does not change the result.
  check "gate passes 55 second old samples" \
    passes worker-07 2048 "$(exact_lines 5819649229 75001 2000000001 60001)" \
    "$exact | .stats.node.runtime.imageFs.time = at(-55) | .stats.node.fs.time = at(-55)"

  while read -r fs path; do
    check "gate refuses a 61 second old $fs sample" refuses "$fs sample is stale" "$path.time = at(-61)"
    check "gate refuses a future $fs sample" refuses "$fs sample is in the future" "$path.time = at(5)"
    check "gate refuses a missing $fs time" refuses "$fs sample time is invalid" "del($path.time)"
    check "gate refuses an unparseable $fs time" \
      refuses "$fs sample time is invalid" "$path.time = \"yesterday\""

    for counter in availableBytes capacityBytes inodesFree inodes; do
      check "gate refuses a missing $fs $counter" refuses "$fs counters are invalid" "del($path.$counter)"
      check "gate refuses a string $fs $counter" \
        refuses "$fs counters are invalid" "$path.$counter |= tostring"
      check "gate refuses a fractional $fs $counter" \
        refuses "$fs counters are invalid" "$path.$counter += 0.5"
      check "gate refuses a negative $fs $counter" refuses "$fs counters are invalid" "$path.$counter = -1"
    done
    check "gate refuses more available than capacity bytes on $fs" \
      refuses "$fs counters are invalid" "$path |= (.availableBytes = .capacityBytes + 1)"
    check "gate refuses more free than total inodes on $fs" \
      refuses "$fs counters are invalid" "$path |= (.inodesFree = .inodes + 1)"
    check "gate refuses zero capacity on $fs" \
      refuses "$fs counters are invalid" "$path |= (.availableBytes = 0 | .capacityBytes = 0)"
    check "gate refuses zero inodes on $fs" \
      refuses "$fs counters are invalid" "$path |= (.inodesFree = 0 | .inodes = 0)"
  done <<<$'imagefs .stats.node.runtime.imageFs\nnodefs .stats.node.fs'
}

gate_responses() {
  local body label

  while read -r body label; do
    check "gate refuses a failed $label call" refuses_failed_call "kubectl get $label failed" "$body"
    check "gate refuses a truncated $label response" \
      refuses_body "$label response is not valid JSON" "$body" '{"synthetic": {'
    check "gate refuses an empty $label response" \
      refuses_body "$label response is not valid JSON" "$body" ""
  done <<<$'node node\nconfigz configz\nstats stats/summary'
}

gate_usage() {
  local value

  check "gate rejects no arguments" usage_error
  check "gate rejects a missing peak" usage_error worker-07
  check "gate rejects a third argument" usage_error worker-07 2048 extra
  for value in "" Worker-07 -worker worker- .worker worker_07 "worker 07" worker/07 "worker?x" $'worker-07\nx' \
    worker%2F07 "worker#x" "worker;x"; do
    check "gate rejects the node $(printf '%q' "$value")" usage_error "$value" 2048
  done
  for value in "" 0 02048 -1 +1 1.5 2048Mi 1000000000 $'2048\n1' \
    abc 1e3 0x10 "2048 " "a[0]"; do
    check "gate rejects the peak $(printf '%q' "$value")" usage_error worker-07 "$value"
  done
}

# Fails when the stub saw no call at all, so a gate that never ran does not count.
no_write() {
  [ -s "$tmp/all.log" ] && [ ! -e "$tmp/write" ]
}

gate() {
  # No such file: a call that misses the stub cannot reach a cluster.
  local -x KUBECONFIG="$tmp/no-kubeconfig"
  local status
  unset KUBE_CONTEXT

  write_kubectl_stub
  gate_requirements
  gate_node
  gate_eviction_policy
  gate_samples
  gate_responses
  gate_usage
  check "gate issues no write in any case" no_write
}

# shellcheck source=worker-disk-policy-rollout.sh
. "$(dirname "$0")/worker-disk-policy-rollout.sh"
# shellcheck source=worker-disk-policy-rollout-checks.sh
. "$(dirname "$0")/worker-disk-policy-rollout-checks.sh"

if [ "$section" = all ] || [ "$section" = policy ]; then
  policy
fi
if [ "$section" = all ] || [ "$section" = gate ]; then
  gate
fi
if [ "$section" = all ] || [ "$section" = rollout ]; then
  rollout
fi

exit "$failed"
