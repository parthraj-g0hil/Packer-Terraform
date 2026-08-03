#!/bin/bash
# CIS 4.2.1 — guarantee ufw package is installed; keep SSM/IMDS egress open
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

apt-mark unhold ufw 2>/dev/null || true
apt-get install -y ufw || true

status=$(dpkg-query -W -f='${Status}' ufw 2>/dev/null || true)
if [[ "$status" != *'ok installed'* ]]; then
  echo "❌ ufw is not installed (status=${status:-unknown})"
  exit 1
fi

if apt-mark showhold 2>/dev/null | grep -qx ufw; then
  apt-mark unhold ufw
fi

systemctl unmask ufw.service 2>/dev/null || true
systemctl enable ufw.service 2>/dev/null || true

# Critical egress for SSM / Inspector (default deny outgoing otherwise breaks agent)
ufw allow out 53/udp comment 'DNS UDP' >/dev/null 2>&1 || true
ufw allow out 53/tcp comment 'DNS TCP' >/dev/null 2>&1 || true
ufw allow out 443/tcp comment 'HTTPS SSM' >/dev/null 2>&1 || true
ufw allow out 80/tcp comment 'HTTP' >/dev/null 2>&1 || true
ufw allow out 123/udp comment 'NTP' >/dev/null 2>&1 || true
ufw allow out to 169.254.169.254 comment 'AWS IMDS' >/dev/null 2>&1 || true
ufw allow out to 169.254.0.0/16 comment 'AWS link-local' >/dev/null 2>&1 || true

ufw --force enable || true
ufw reload || true
ufw status verbose || true

dpkg -l ufw | awk '/^ii/ {found=1} END{exit !found}' || {
  echo "❌ ufw not in 'ii' state"
  exit 1
}

echo "✅ CIS 4.2.1: ufw installed with SSM/IMDS egress allowed"
