#!/bin/bash
# 3.3.7 Ensure reverse path filtering is enabled

set -euo pipefail

echo "========================================"
echo "Vulnerability: 3.3.7 Ensure reverse path filtering is enabled"
echo "========================================"

SYSCTL_CONF="/etc/sysctl.d/60-netipv4-rpfilter.conf"

# Step 1: Apply active settings
echo "[*] Applying runtime rp_filter settings..."
sysctl -w net.ipv4.conf.all.rp_filter=1
sysctl -w net.ipv4.conf.default.rp_filter=1

# Apply to every interface present right now. Interface names are not persisted
# below: a baked AMI can boot on an instance type where the NIC is named
# differently, and sysctl --system would then fail on a missing key.
for iface_path in /proc/sys/net/ipv4/conf/*; do
    iface=$(basename "$iface_path")
    sysctl -w "net.ipv4.conf.$iface.rp_filter=1" >/dev/null 2>&1 || true
done

sysctl -w net.ipv4.route.flush=1 >/dev/null

# Step 2: Persist in sysctl.d (all + default is what CIS audits)
echo "[*] Writing persistent configuration..."
tee "$SYSCTL_CONF" >/dev/null <<EOF
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1
EOF

# Step 3: Reload sysctl settings
sysctl --system >/dev/null 2>&1 || true

# Step 4: Verify
echo "[*] Verifying rp_filter settings..."
sysctl net.ipv4.conf.all.rp_filter
sysctl net.ipv4.conf.default.rp_filter

echo "========================================"
echo "Reverse path filtering enabled successfully."
echo
