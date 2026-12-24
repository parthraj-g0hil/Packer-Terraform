#!/bin/bash
# Restore passwordless sudo for the ubuntu user (Ubuntu cloud-image default).
set -euo pipefail

echo "Enabling passwordless sudo for ubuntu..."

# Drop CIS files that required a sudo password
rm -f /etc/sudoers.d/90-cis-ubuntu
rm -f /etc/sudoers.d/91-cis-ssm-user
rm -f /etc/cloud/cloud.cfg.d/99-cis-no-nopasswd.cfg

mkdir -p /etc/cloud/cloud.cfg.d
cat > /etc/cloud/cloud.cfg.d/99-ubuntu-nopasswd.cfg <<'EOF'
# Keep passwordless sudo for the default cloud user
system_info:
  default_user:
    sudo: ALL=(ALL) NOPASSWD:ALL
EOF

if [ -f /etc/cloud/cloud.cfg ]; then
  sed -i 's/sudo: ALL=(ALL) ALL/sudo: ALL=(ALL) NOPASSWD:ALL/g' /etc/cloud/cloud.cfg
  sed -i 's/sudo: ALL=(ALL:ALL) ALL/sudo: ALL=(ALL:ALL) NOPASSWD:ALL/g' /etc/cloud/cloud.cfg
fi

cat > /etc/sudoers.d/90-cloud-init-users <<'EOF'
# ubuntu ALL=(ALL) NOPASSWD:ALL
ubuntu ALL=(ALL) NOPASSWD:ALL
EOF
chmod 440 /etc/sudoers.d/90-cloud-init-users

if id ssm-user &>/dev/null; then
  cat > /etc/sudoers.d/90-ssm-user <<'EOF'
ssm-user ALL=(ALL) NOPASSWD:ALL
EOF
  chmod 440 /etc/sudoers.d/90-ssm-user
  passwd -l ssm-user >/dev/null || true
fi

# No login password on ubuntu — SSH key login only
passwd -l ubuntu >/dev/null || true

visudo -c
echo "✅ ubuntu has passwordless sudo; ubuntu password is locked"
