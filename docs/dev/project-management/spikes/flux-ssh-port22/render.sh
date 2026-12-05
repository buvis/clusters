#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
cat <<'YAML'
apiVersion: v1
kind: Namespace
metadata:
  name: spike-ssh
YAML
for id in 01 02 03 04 05 06 07; do
  cat <<YAML
---
apiVersion: v1
kind: Pod
metadata:
  name: probe-$id
  namespace: spike-ssh
spec:
  nodeName: buvis-worker-$id
  restartPolicy: Never
  activeDeadlineSeconds: 90
  automountServiceAccountToken: false
  containers:
    - name: probe
      image: ghcr.io/nicolaka/netshoot:v0.14
      command: ["/bin/bash", "-c"]
      env:
        - name: NODE
          value: buvis-worker-$id
      args:
        - |
YAML
  sed 's/^/            /' probe.sh
done
