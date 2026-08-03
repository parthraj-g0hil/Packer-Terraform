#!/bin/bash
# CIS 3.3.9 — log martians (persist + apply on every interface incl lo)
set -euo pipefail

# Do NOT sed-delete comment lines broadly; only remove active assignments elsewhere
rm -f /etc/sysctl.d/99-netipv4_logmartians.conf

strip_active_martians() {
  local f="$1"
  [ -f "$f" ] || return 0
  # Remove only uncommented assignments (keep docs/comments)
  sed -i -E '/^[[:space:]]*net\.ipv4\.conf\.(all|default)\.log_martians[[:space:]]*=/d' "$f"
}

strip_active_martians /etc/sysctl.conf
shopt -s nullglob
for f in /etc/sysctl.d/*.conf; do
  case "$f" in
    */99-cis-log-martians.conf|*/60-netipv4_sysctl.conf) continue ;;
  esac
  strip_active_martians "$f"
done

# CIS example name + late file so nothing overrides
cat > /etc/sysctl.d/60-netipv4_sysctl.conf <<'EOF'
net.ipv4.conf.all.log_martians = 1
net.ipv4.conf.default.log_martians = 1
EOF
chmod 644 /etc/sysctl.d/60-netipv4_sysctl.conf

cat > /etc/sysctl.d/99-cis-log-martians.conf <<'EOF'
# CIS 3.3.9 — must sort last; re-assert after other 60-* drop-ins
net.ipv4.conf.all.log_martians = 1
net.ipv4.conf.default.log_martians = 1
EOF
chmod 644 /etc/sysctl.d/99-cis-log-martians.conf

# Also pin in sysctl.conf (some auditors only read this)
if ! grep -qE '^[[:space:]]*net\.ipv4\.conf\.all\.log_martians' /etc/sysctl.conf 2>/dev/null; then
  printf '\n# CIS 3.3.9\nnet.ipv4.conf.all.log_martians = 1\nnet.ipv4.conf.default.log_martians = 1\n' >> /etc/sysctl.conf
fi

apply_martians() {
  sysctl -w net.ipv4.conf.all.log_martians=1
  sysctl -w net.ipv4.conf.default.log_martians=1
  for iface in /proc/sys/net/ipv4/conf/*/log_martians; do
    echo 1 > "$iface" 2>/dev/null || true
  done
  sysctl -w net.ipv4.route.flush=1 2>/dev/null || true
}

sysctl --system >/dev/null 2>&1 || true
apply_martians

# Re-apply after network is online (lo/ens5 often still 0 after early systemd-sysctl)
cat > /usr/local/sbin/cis-log-martians.sh <<'EOF'
#!/bin/bash
sysctl -w net.ipv4.conf.all.log_martians=1 >/dev/null
sysctl -w net.ipv4.conf.default.log_martians=1 >/dev/null
for iface in /proc/sys/net/ipv4/conf/*/log_martians; do
  echo 1 > "$iface" 2>/dev/null || true
done
EOF
chmod 755 /usr/local/sbin/cis-log-martians.sh

cat > /etc/systemd/system/cis-log-martians.service <<'EOF'
[Unit]
Description=CIS 3.3.9 log_martians on all interfaces
After=network-online.target systemd-sysctl.service
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/cis-log-martians.sh
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now cis-log-martians.service

apply_martians

echo "✅ CIS 3.3.9 values:"
sysctl -a 2>/dev/null | grep log_martians || true
test "$(sysctl -n net.ipv4.conf.all.log_martians)" = "1"
test "$(sysctl -n net.ipv4.conf.default.log_martians)" = "1"
echo "✅ CIS 3.3.9 applied"
