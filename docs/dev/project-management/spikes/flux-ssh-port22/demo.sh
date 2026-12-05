#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
# Only loopback exists in this container. Both hostnames resolve via /etc/hosts.
{
  cat <<'SETUP'
set -eu
ssh-keygen -q -t ed25519 -N '' -f /tmp/demo-key
export PROBE_HOST_KEY
PROBE_HOST_KEY=$(cut -d' ' -f1,2 /tmp/demo-key.pub)
export NODE=loopback-fixture
/usr/sbin/sshd -h /tmp/demo-key -f /dev/null -o ListenAddress=127.0.0.1 -p 443
# Accept TCP and send an SSH banner. Never reply to the key exchange.
socat TCP4-LISTEN:22,bind=127.0.0.1,reuseaddr,fork SYSTEM:'echo SSH-2.0-spike; sleep 20' &
for attempt in {1..50}; do
  ss -H -ltn 'sport = :22' | grep -q LISTEN && break
  sleep 0.1
done
SETUP
  cat probe.sh
} | docker run --rm -i --network none \
  --add-host github.com:127.0.0.1 --add-host ssh.github.com:127.0.0.1 \
  --entrypoint bash ghcr.io/nicolaka/netshoot:v0.14
