#!/usr/bin/env bash
set -euo pipefail

spike_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(git -C "$spike_dir" rev-parse --show-toplevel)"
talos_dir="$repo_root/cluster-home/infrastructure/talos"

# The v1.13.4 CLI defaults to the UKI command line, which conflicts with
# patch-all.yaml's extra kernel arguments. This override only affects the demo.
worker_config="$(talosctl gen config worker-disks-spike https://127.0.0.1:6443 \
  --output-types worker --output - --with-docs=false --with-examples=false \
  --kubernetes-version 1.36.1 \
  --config-patch "@$talos_dir/patch-all.yaml" \
  --config-patch '{"machine":{"install":{"grubUseUKICmdline":false}}}' \
  --config-patch-worker "@$talos_dir/patch-worker.yaml" \
  --config-patch-worker "@$spike_dir/worker-gc.yaml")"

printf '%s\n' "$worker_config" |
  talosctl validate --mode metal --strict --config /dev/stdin
printf '%s\n' "Offline Talos worker config validation passed."

printf '%s\n' "$worker_config" |
  yq -o=json 'select(.machine != null) | .machine.kubelet.extraConfig' |
  python3 "$spike_dir/model.py" "$@"
