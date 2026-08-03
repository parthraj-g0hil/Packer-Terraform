#!/bin/bash
# CIS 6.3.2 — filesystem integrity regularly checked (dailyaidecheck.timer)
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

if ! dpkg-query -W -f='${Status}' aide 2>/dev/null | grep -q 'ok installed'; then
  echo "Error: AIDE is not installed"
  exit 1
fi

# Prefer distro unit from aide-common (exact CIS remediation)
apt-get install -y --no-install-recommends aide-common || true

TIMER="dailyaidecheck.timer"
SERVICE="dailyaidecheck.service"

if ! systemctl list-unit-files "$TIMER" 2>/dev/null | grep -q "$TIMER"; then
  echo "⚠️ $TIMER not shipped; creating CIS-compatible timer"
  cat > /etc/systemd/system/dailyaidecheck.service <<'EOF'
[Unit]
Description=AIDE check (CIS 6.3.2)
After=network.target

[Service]
Type=oneshot
ExecStart=/usr/bin/aide.wrapper --check
Nice=19
IOSchedulingClass=idle
EOF
  # aide.wrapper may not exist on all builds
  if [ ! -x /usr/bin/aide.wrapper ]; then
    sed -i 's|/usr/bin/aide.wrapper --check|/usr/bin/aide --check|' /etc/systemd/system/dailyaidecheck.service
  fi
  cat > /etc/systemd/system/dailyaidecheck.timer <<'EOF'
[Unit]
Description=Daily AIDE check (CIS 6.3.2)

[Timer]
OnCalendar=daily
Persistent=true
RandomizedDelaySec=1h

[Install]
WantedBy=timers.target
EOF
  systemctl daemon-reload
fi

systemctl unmask "$TIMER" "$SERVICE" 2>/dev/null || true
systemctl enable "$TIMER"
systemctl start "$TIMER" 2>/dev/null || true
systemctl --now enable "$TIMER" 2>/dev/null || true

systemctl is-enabled "$TIMER"
systemctl is-active "$TIMER" || true
systemctl status "$TIMER" --no-pager || true

if ! systemctl is-enabled "$TIMER" | grep -Eq 'enabled|static'; then
  echo "❌ $TIMER is not enabled"
  exit 1
fi

echo "✅ CIS 6.3.2: $TIMER enabled"
