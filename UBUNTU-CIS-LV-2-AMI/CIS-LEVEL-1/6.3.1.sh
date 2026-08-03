#!/bin/bash
# CIS 6.3.1 — Ensure AIDE is installed and initialized
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

echo "postfix postfix/main_mailer_type select No configuration" | debconf-set-selections

apt-get update -y
apt-get install -y --no-install-recommends aide aide-common

mkdir -p /var/lib/aide /var/log/aide
chmod 700 /var/lib/aide
chmod 755 /var/log/aide

# Use distro config; do not overwrite with a broken custom one
if [ ! -f /etc/aide/aide.conf ]; then
  echo "❌ /etc/aide/aide.conf missing after package install"
  exit 1
fi

echo "Initializing AIDE database (may take several minutes)..."
# aideinit may return non-zero on warnings; still produce the DB
aideinit --yes --force || true

if [ -f /var/lib/aide/aide.db.new ]; then
  mv -f /var/lib/aide/aide.db.new /var/lib/aide/aide.db
elif [ -f /var/lib/aide/aide.db ]; then
  echo "ℹ️ aide.db already present"
else
  # Fallback direct init
  aide --init || true
  if [ -f /var/lib/aide/aide.db.new ]; then
    mv -f /var/lib/aide/aide.db.new /var/lib/aide/aide.db
  fi
fi

if [ ! -f /var/lib/aide/aide.db ]; then
  echo "❌ AIDE database was not created"
  exit 1
fi

dpkg -l aide | grep -q '^ii'
echo "✅ CIS 6.3.1: AIDE installed and database initialized"
