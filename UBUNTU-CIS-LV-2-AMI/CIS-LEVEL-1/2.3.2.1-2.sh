#!/bin/bash
# Use Amazon Time Sync via chrony (recommended on AWS).
# 2.3.2.2: mask timesyncd (OR path when another daemon is used)
# 2.3.3.1: chrony configured with authorized timeserver
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

echo "Configuring chrony as the sole time synchronization daemon..."

systemctl stop systemd-timesyncd.service 2>/dev/null || true
systemctl disable systemd-timesyncd.service 2>/dev/null || true
systemctl mask systemd-timesyncd.service 2>/dev/null || true

apt-get update -y
apt-get install -y chrony

mkdir -p /etc/chrony/sources.d
cat > /etc/chrony/sources.d/60-sources.sources <<'EOF'
# CIS 2.3.3.1 — authorized timeserver (AWS Amazon Time Sync)
server 169.254.169.123 prefer iburst minpoll 4 maxpoll 4
EOF

if [ -f /etc/chrony/chrony.conf ]; then
  if ! grep -qE '^\s*sourcedir\s+/etc/chrony/sources\.d' /etc/chrony/chrony.conf; then
    echo 'sourcedir /etc/chrony/sources.d' >> /etc/chrony/chrony.conf
  fi
  if ! grep -qE '^\s*(server|pool)\s+169\.254\.169\.123' /etc/chrony/chrony.conf \
     && ! grep -qE '^\s*(server|pool)\s+169\.254\.169\.123' /etc/chrony/sources.d/* 2>/dev/null; then
    echo 'server 169.254.169.123 prefer iburst' >> /etc/chrony/chrony.conf
  fi
fi

systemctl enable chrony.service
systemctl restart chrony.service
systemctl is-active --quiet chrony.service

systemctl is-enabled systemd-timesyncd.service 2>/dev/null | grep -qi masked \
  || systemctl mask systemd-timesyncd.service

chronyc sources -v || true
echo "✅ chrony active with 169.254.169.123; systemd-timesyncd masked"
