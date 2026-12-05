#!/usr/bin/env bash
set -euo pipefail

manifest="$(dirname "$0")/../operations/media/qbittorrent/helmrelease.yaml"

# qBittorrent must reuse the port saved by Gluetun's forwarding hook on app restart.
yq --exit-status '
  .spec.values.controllers.qbittorrent.containers.app.env as $app_env |
  (($app_env | has("QBT_WEBUI_PORT")) and ($app_env | has("QBT_TORRENTING_PORT") | not))
' "$manifest" >/dev/null

# The Service must expose only http 8080; gluetun admits only inbound 8080.
yq --exit-status '.spec.values.service.app.ports | has("bittorrent") | not' "$manifest" >/dev/null
# The http port must stay, as the only port, on 8080.
yq --exit-status '.spec.values.service.app.ports | (((keys | length) == 1) and has("http") and (.http.port == 8080) and (.http.targetPort == 8080))' "$manifest" >/dev/null
