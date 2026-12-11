#!/usr/bin/env python3
"""Fail when a tracked file holds a VPN detail or a public IP address.

This repo is public, so the rules here are generic. Your own private terms (one regex per line)
come from the PRIVATE_TERMS environment variable (a CI secret) or from the file in PRIVATE_TERMS_FILE
(default ~/.local/.config/buvis/private-terms.txt). Output names the file, line and rule only,
never the matched text, because CI logs are public.

Usage: check-private-terms.py [file ...]   (no files: every tracked file)
"""

import ipaddress
import os
import re
import subprocess
import sys
from pathlib import Path

PROVIDERS = re.compile(
    r"nordvpn|nordlynx|protonvpn|mullvad|surfshark|expressvpn|airvpn|windscribe|cyberghost|torguard"
    r"|private\s?internet\s?access",
    re.IGNORECASE,
)
# gluetun settings must be a ${SECRET_*} placeholder, never a literal value.
LITERAL = re.compile(
    r"(?:VPN_SERVICE_PROVIDER|SERVER_COUNTRIES|SERVER_CITIES|SERVER_HOSTNAMES)\s*[:=]\s*[\"']?(?!\$\{)[A-Za-z]"
)
IPV4 = re.compile(r"(?<![\d.])(?:\d{1,3}\.){3}\d{1,3}(?![\d.])")
ALLOW_FILE = Path(".github/private-terms-allow.txt")
SKIP = {ALLOW_FILE.as_posix(), ".github/scripts/check-private-terms.py"}


def private_terms() -> list[re.Pattern]:
    text = os.environ.get("PRIVATE_TERMS", "")
    path = Path(
        os.environ.get("PRIVATE_TERMS_FILE", "~/.local/.config/buvis/private-terms.txt")
    ).expanduser()
    if not text and path.is_file():
        text = path.read_text()
    return [
        re.compile(line, re.IGNORECASE)
        for line in text.splitlines()
        if line.strip() and not line.lstrip().startswith("#")
    ]


def allowed_ips() -> set[str]:
    if not ALLOW_FILE.is_file():
        return set()
    lines = (line.split("#")[0].strip() for line in ALLOW_FILE.read_text().splitlines())
    return {line for line in lines if line}


def is_public_ip(text: str) -> bool:
    try:
        return ipaddress.IPv4Address(text).is_global
    except ValueError:
        return False


def main(files: list[str]) -> int:
    if not files:
        files = subprocess.run(
            ["git", "ls-files"], capture_output=True, text=True, check=True
        ).stdout.splitlines()
    terms, allow, bad = private_terms(), allowed_ips(), 0
    for name in files:
        path = Path(name)
        if name in SKIP or not path.is_file():
            continue
        try:
            lines = path.read_text().splitlines()
        except (UnicodeDecodeError, OSError):
            continue
        for number, line in enumerate(lines, 1):
            rules = []
            if PROVIDERS.search(line):
                rules.append("vpn-provider-name")
            if LITERAL.search(line):
                rules.append("vpn-literal-setting")
            if any(t.search(line) for t in terms):
                rules.append("private-term")
            if any(is_public_ip(ip) and ip not in allow for ip in IPV4.findall(line)):
                rules.append("public-ip")
            for rule in rules:
                print(f"{name}:{number}: {rule}")
                bad += 1
    if bad:
        print(
            f"{bad} finding(s). Use a ${{SECRET_*}} placeholder or VPN-A, "
            f"or add a harmless IP to {ALLOW_FILE}."
        )
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
