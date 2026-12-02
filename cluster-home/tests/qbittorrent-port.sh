#!/usr/bin/env bash
set -euo pipefail

manifest="$(dirname "$0")/../operations/media/qbittorrent/helmrelease.yaml"

# qBittorrent must reuse the port saved by Gluetun's forwarding hook on app restart.
yq --exit-status '
  .spec.values.controllers.qbittorrent.containers.app.env |
  has("QBT_TORRENTING_PORT") | not
' "$manifest" >/dev/null
