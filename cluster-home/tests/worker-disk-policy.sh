#!/usr/bin/env bash
set -euo pipefail

talos="$(dirname "$0")/../infrastructure/talos"

usage() {
  echo "usage: $0 [policy]" >&2
  exit 2
}

[ "$#" -le 1 ] || usage
section="${1-all}"
case "$section" in
  policy) ;;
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

if [ "$section" = all ] || [ "$section" = policy ]; then
  policy
fi

exit "$failed"
