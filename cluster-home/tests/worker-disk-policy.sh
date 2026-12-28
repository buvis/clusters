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

policy() {
  local kubelet='.[] | select(.machine) | .machine.kubelet'
  # JSON values, so a quoted "65" or "true" does not match.
  local want='{
    "imageGCHighThresholdPercent": 65,
    "imageGCLowThresholdPercent": 50,
    "imageMaximumGCAge": "72h",
    "containerLogMaxSize": "10Mi",
    "containerLogMaxFiles": 3,
    "serializeImagePulls": true
  }'
  local mount='{destination: $path, type: "bind", source: $path, options: ["bind", "rshared", "rw"]}'
  local key path

  check "worker config renders" render worker
  check "control plane config renders" render controlplane

  for key in $(jq --raw-output 'keys_unsorted[]' <<<"$want"); do
    check "worker sets $key to $(jq --compact-output --arg key "$key" '.[$key]' <<<"$want")" \
      jq --exit-status --arg key "$key" --argjson want "$want" \
      "$kubelet.extraConfig[\$key] == \$want[\$key]" "$tmp/worker.json"
  done

  for path in /var/local /var/lib/longhorn; do
    check "worker keeps the $path mount" \
      jq --exit-status --arg path "$path" \
      "$kubelet.extraMounts | map(select(. == $mount)) | length == 1" "$tmp/worker.json"
  done

  # Any depth and any document: a leak through patch-all.yaml counts too.
  for key in $(jq --raw-output 'keys_unsorted[]' <<<"$want"); do
    check "control plane does not set $key" \
      jq --exit-status --arg key "$key" \
      'length > 0 and ([.. | objects | select(has($key))] | length == 0)' "$tmp/controlplane.json"
  done
}

if [ "$section" = all ] || [ "$section" = policy ]; then
  policy
fi

exit "$failed"
