#!/usr/bin/env bash
set -eu
export LC_ALL=C
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT

# Public ED25519 key from https://api.github.com/meta. The demo supplies its own key.
printf 'github.com,[ssh.github.com]:443 %s\n' \
  "${PROBE_HOST_KEY:-ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl}" > "$scratch/hosts"

probe() {
  local host=$1 port=$2 log="$scratch/$2.log" rc=0
  timeout 14 ssh -4 -v -T -N -F /dev/null -p "$port" \
    -o BatchMode=yes -o ConnectTimeout=10 -o ConnectionAttempts=1 \
    -o PreferredAuthentications=none -o IdentityAgent=none -o IdentityFile=none \
    -o HostKeyAlgorithms=ssh-ed25519 -o StrictHostKeyChecking=yes \
    -o UserKnownHostsFile="$scratch/hosts" -o GlobalKnownHostsFile=/dev/null \
    "git@$host" </dev/null > "$log" 2>&1 || rc=$?

  awk -v node="$NODE" -v endpoint="$host:$port" -v rc="$rc" '
    BEGIN { step="start"; result="incomplete"; ip="unknown" }
    /Connecting to .* \[/ { step="address"; split($0, parts, /[][]/); ip=parts[2] }
    /Connection established/ { step="tcp" }
    /Remote protocol version/ { step="server-banner" }
    /SSH2_MSG_KEXINIT sent/ { step="kexinit-sent" }
    /SSH2_MSG_KEXINIT received/ { step="kexinit-received" }
    /expecting SSH2_MSG_KEX.*REPLY/ { step="waiting-for-kex-reply" }
    /SSH2_MSG_NEWKEYS received/ { step="newkeys-received"; result="complete" }
    /Authentications that can continue:|Permission denied \(/ { step="user-auth" }
    END { printf "%s %s ip=%s handshake=%s last=%s ssh_exit=%s\n", node,endpoint,ip,result,step,rc }
  ' "$log"
  tail -n 1 "$log"
}

probe github.com 22
probe ssh.github.com 443

if ! grep -Fq 'SSH2_MSG_NEWKEYS received' "$scratch/22.log"; then
  ip=$(sed -n 's/^debug1: Connecting to github\.com \[\([0-9.]*\)\].*/\1/p' "$scratch/22.log" | head -n 1)
  if [[ -z "$ip" ]]; then
    echo "Path checks unavailable: SSH recorded no IPv4 address."
    exit 0
  fi
  echo "UDP tracepath to $ip (initial destination port 22)"
  timeout 15 tracepath -4 -n -m 15 -p 22 "$ip" || echo "tracepath exit=$?"
  dev=$(ip -4 route get "$ip" | awk '{for (i=1;i<NF;i++) if ($i=="dev") {print $(i+1); exit}}')
  mtu=$(cat "/sys/class/net/$dev/mtu")
  # Include the 20-byte IPv4 and 8-byte ICMP headers in the packet budget.
  for size in 56 "$(( (mtu < 1500 ? mtu : 1500) - 28 ))"; do
    echo "IPv4 DF ping to $ip payload=$size interface=$dev mtu=$mtu"
    ping -4 -n -M 'do' -s "$size" -c 2 -W 1 "$ip" || echo "ping exit=$?"
  done
fi
