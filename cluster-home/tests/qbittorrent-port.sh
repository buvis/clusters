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
# No second Service may expose a port, so http 8080 stays the only exposed port.
yq --exit-status '([.spec.values.service[].ports[]] | length) == 1' "$manifest" >/dev/null
# The Service and its http port must stay enabled and on TCP (unset means the chart default, which is both).
yq --exit-status '.spec.values.service.app | (((.enabled == null) or (.enabled == true)) and ((.ports.http.enabled == null) or (.ports.http.enabled == true)) and ((.ports.http.protocol == null) or (.ports.http.protocol == "TCP")))' "$manifest" >/dev/null
# Gluetun must admit only inbound 8080.
yq --exit-status '.spec.values.controllers.qbittorrent.containers.gluetun.env.FIREWALL_INPUT_PORTS == "8080"' "$manifest" >/dev/null
