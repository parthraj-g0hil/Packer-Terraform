#!/bin/bash
# CIS 5.2.4 — remove NOPASSWD (password required for sudo)
# Sets ubuntu password so operators can elevate after key/SSM login.
set -euo pipefail

echo "Removing NOPASSWD from sudoers (CIS 5.2.4)..."

shopt -s nullglob
for f in /etc/sudoers /etc/sudoers.d/*; do
  [ -f "$f" ] || continue
  [[ "$(basename "$f")" == README ]] && continue
  if grep -q 'NOPASSWD' "$f" 2>/dev/null; then
    sed -i -E 's/[[:space:]]*NOPASSWD:[[:space:]]*/ /g' "$f"
    echo "  sanitized: $f"
  fi
done

cat > /etc/sudoers.d/90-cis-ubuntu <<'EOF'
# CIS 5.2.4 — password required for privilege escalation
ubuntu ALL=(ALL:ALL) ALL
EOF
chmod 440 /etc/sudoers.d/90-cis-ubuntu

mkdir -p /etc/cloud/cloud.cfg.d
cat > /etc/cloud/cloud.cfg.d/99-cis-no-nopasswd.cfg <<'EOF'
# CIS 5.2.4 — do not grant NOPASSWD to the default user
system_info:
  default_user:
    sudo: ALL=(ALL) ALL
EOF

if [ -f /etc/cloud/cloud.cfg ]; then
  sed -i 's/ALL=(ALL) NOPASSWD:ALL/ALL=(ALL) ALL/g' /etc/cloud/cloud.cfg
  sed -i 's/ALL=(ALL:ALL) NOPASSWD:ALL/ALL=(ALL:ALL) ALL/g' /etc/cloud/cloud.cfg
fi

# Password for sudo — set via hash to avoid pam_pwquality rejecting build passwords
# Override: packer -var 'ubuntu_sudo_password=...'
UBUNTU_PASSWORD="${UBUNTU_SUDO_PASSWORD:-CisBreakGlass-2026!xK9}"

# Reject passwords that embed the username (same rule pam would enforce)
if echo "$UBUNTU_PASSWORD" | grep -qi 'ubuntu'; then
  echo "❌ UBUNTU_SUDO_PASSWORD must not contain 'ubuntu' (pam_pwquality)"
  exit 1
fi

HASH=$(openssl passwd -6 -- "$UBUNTU_PASSWORD")
usermod -p "$HASH" ubuntu
passwd -u ubuntu 2>/dev/null || true

if id ssm-user &>/dev/null; then
  usermod -p "$HASH" ssm-user
  cat > /etc/sudoers.d/91-cis-ssm-user <<'EOF'
ssm-user ALL=(ALL:ALL) ALL
EOF
  chmod 440 /etc/sudoers.d/91-cis-ssm-user
fi

visudo -c
echo "✅ CIS 5.2.4: NOPASSWD removed; ubuntu password set via usermod hash"
echo "   Rotate the sudo password after first login."
