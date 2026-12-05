#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

# Run kubectl only inside a new local k3s container. Publish no host ports.
docker_local() { docker --host unix:///var/run/docker.sock "$@"; }
node=$(docker_local run -d --privileged rancher/k3s:v1.37.3-k3s1 server \
  --disable=traefik,servicelb,metrics-server,local-storage)
k() { docker_local exec -i "$node" kubectl -n spike-qui "$@"; }
cleanup() {
  if [[ $1 != 0 ]]; then
    k get pods -o wide || true
    k get events --sort-by=.lastTimestamp | tail -15 || true
    for actor in qbrr qui; do k logs "$actor" -c "$actor" --tail=10 || true; done
  fi
  docker_local rm -fv "$node" >/dev/null
}
trap 'cleanup $?' EXIT
for ((i=0; i<90; i++)); do
  if k get nodes --no-headers 2>/dev/null | grep -q ' Ready '; then break; fi
  sleep 1
done
k create namespace spike-qui
k wait --for=create serviceaccount/default --timeout=90s
k apply -f - <<'YAML'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: loopback-only}
spec:
  podSelector: {}
  policyTypes: [Ingress, Egress]
YAML
k create secret generic fixture-login --from-literal=username=scratch --from-literal=password=scratch-login-only
k create configmap fixture --from-file=fixture.py=/dev/stdin < fixture.py
for actor in qbrr qui; do
  ACTOR=$actor yq 'explode(.) | .metadata.name = strenv(ACTOR) |
    del(.spec.containers[] | select((.name == "qbrr" or .name == "qui") and .name != strenv(ACTOR)))' \
    pod.yaml | k create -f -
done
for actor in qbrr qui; do
  k wait --for=condition=Ready "pod/$actor" --timeout=240s
  k exec "$actor" -c fixture -- python /lab/fixture.py "$actor"
done
k logs qbrr -c qbrr | grep 'Reannounced successfully'
