#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
case ${1:-stalled} in
  healthy|stalled) ;;
  *) echo "Usage: bash demo.sh [healthy|stalled]" >&2; exit 2 ;;
esac
# Only loopback exists in this container. Both hostnames resolve via /etc/hosts.
{
  cat <<'SETUP'
set -eu
ssh-keygen -q -t ed25519 -N '' -f /tmp/demo-key
export PROBE_HOST_KEY
PROBE_HOST_KEY=$(cut -d' ' -f1,2 /tmp/demo-key.pub)
export NODE=loopback-fixture
ports=(-p 443)
if [[ $SCENARIO == healthy ]]; then
  ports+=(-p 22)
else
  # Send a banner and then stall.
  socat TCP4-LISTEN:22,bind=127.0.0.1,reuseaddr,fork SYSTEM:'echo SSH-2.0-spike; sleep 20' &
fi
/usr/sbin/sshd -h /tmp/demo-key -f /dev/null -o ListenAddress=127.0.0.1 "${ports[@]}"
for attempt in {1..50}; do
  ss -H -ltn 'sport = :22' | grep -q LISTEN && break
  sleep 0.1
done
SETUP
  cat probe.sh
} | docker run --rm -i --network none \
  -e "SCENARIO=${1:-stalled}" \
  --add-host github.com:127.0.0.1 --add-host ssh.github.com:127.0.0.1 \
  --entrypoint bash ghcr.io/nicolaka/netshoot:v0.14
