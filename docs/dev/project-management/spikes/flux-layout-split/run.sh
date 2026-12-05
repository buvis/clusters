#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
scratch=$(mktemp -d)
name=flux-split-$(basename "$scratch" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9')
export KUBECONFIG="$scratch/kubeconfig" KIND_EXPERIMENTAL_PROVIDER=docker
unset DOCKER_CONTEXT
export DOCKER_HOST=unix:///var/run/docker.sock DOCKER_CONFIG="$scratch/docker"
mkdir "$DOCKER_CONFIG"
if command -v kind >/dev/null; then
  kind_cmd=(kind)
else
  export GOPATH="${GOPATH:-$scratch/go}"
  kind_cmd=(go run -modcacherw sigs.k8s.io/kind@v0.31.0)
fi

cleanup() {
  docker rm -f "$name-git" >/dev/null 2>&1 || true
  "${kind_cmd[@]}" delete cluster --name "$name" --kubeconfig "$KUBECONFIG"
  rm -rf "$scratch"
}
trap cleanup EXIT
"${kind_cmd[@]}" create cluster --name "$name" --kubeconfig "$KUBECONFIG" --wait 120s
test "$(kubectl config current-context)" = "kind-$name"
flux version --client | grep -E '^flux: v2\.10\.'
flux install --components=source-controller,kustomize-controller

# Expose only a temporary Git repository on the kind network. No host port.
docker run -d --name "$name-git" --network kind --user nobody --workdir /tmp \
  python:3.13 sh -ec '
    mkdir cgi-bin
    printf "%s\n" "#!/bin/sh" "export GIT_PROJECT_ROOT=/tmp GIT_HTTP_EXPORT_ALL=1" "exec git http-backend" >cgi-bin/git
    chmod +x cgi-bin/git
    git init -q --bare --initial-branch=master fixture.git
    exec python -m http.server --cgi 8080
  ' >/dev/null
address=$(docker inspect -f '{{(index .NetworkSettings.Networks "kind").IPAddress}}' "$name-git")
mkdir "$scratch/fixture"
cd "$scratch/fixture"
bash "$here/replay.sh" "$name" "http://$address:8080/cgi-bin/git/fixture.git"
