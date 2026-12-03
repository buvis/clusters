#!/usr/bin/env bash
set -euo pipefail

ops="$(dirname "$0")/../operations"

# WireGuard keys must come from a Secret, never sit as a literal in the pod spec.
yq --exit-status '
  .spec.values.controllers.main.containers.gluetun.env.WIREGUARD_PRIVATE_KEY.valueFrom.secretKeyRef.name == "vpn-gateway-wireguard"
' "$ops/vpn/vpn-gateway/helmrelease.yaml" >/dev/null

yq --exit-status '
  .spec.values.controllers.qbittorrent.containers.gluetun.env.WIREGUARD_PRIVATE_KEY.valueFrom.secretKeyRef.name == "qbittorrent-wireguard"
' "$ops/media/qbittorrent/helmrelease.yaml" >/dev/null
