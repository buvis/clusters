#!/usr/bin/env bash
# Run from the repository with: uv run --locked bash cluster-home/tests/flux-ssh-port.sh
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
url=$(kubectl kustomize "$root/cluster-home/operations/flux-system" |
  yq ea -r 'select(.kind == "GitRepository" and .metadata.name == "flux-system") | .spec.url' -)
[[ "$url" == ssh://git@ssh.github.com:443/buvis/clusters ]]

scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
for cluster in home office; do
  mkdir "$scratch/cluster-$cluster"
  cd "$scratch/cluster-$cluster"
  printf 'flux: {repository: {owner: buvis, name: clusters, branch: master, dir_manifests: cluster-%s/operations}}\ntalos: {}\n' "$cluster" > buvisctl.conf.yaml
  PYTHONPATH="$root/buvisctl" python - "$cluster" <<'PY'
import sys
from unittest.mock import patch

from adapters.flux.flux import FluxAdapter

with patch("adapters.flux.flux.KubernetesAdapter"), patch("adapters.flux.flux.subprocess.run") as run:
    run.return_value.returncode = 0
    assert FluxAdapter().bootstrap().is_ok()
    command, = run.call_args.args
    hosts = [arg for arg in command if arg.startswith("--ssh-hostname")]
    expected = ["--ssh-hostname=ssh.github.com:443"] if sys.argv[1] == "home" else []
    assert hosts == expected, (sys.argv[1], hosts, expected)
PY
done
