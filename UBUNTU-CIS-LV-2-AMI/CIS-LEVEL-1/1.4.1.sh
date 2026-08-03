#!/bin/bash
# CIS 1.4.1: Ensure bootloader password is set
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

if ! dpkg -l | grep -q '^ii[[:space:]]*grub2-common'; then
  apt-get update -y
  apt-get install -y --no-install-recommends grub2-common
fi

GRUB_USER="admin"
GRUB_PASSWORD="Emc@123"
CUSTOM_GRUB_FILE="/etc/grub.d/40_custom"

echo "Generating GRUB password hash for user '$GRUB_USER'..."
GRUB_PWD_HASH=$(
  echo -e "${GRUB_PASSWORD}\n${GRUB_PASSWORD}" \
    | grub-mkpasswd-pbkdf2 --iteration-count=600000 --salt=64 \
    | awk '/PBKDF2 hash/{print $NF}'
)

if [ -z "$GRUB_PWD_HASH" ]; then
  echo "❌ Failed to generate GRUB PBKDF2 hash"
  exit 1
fi

# 40_custom MUST be executable or update-grub will ignore it.
# CIS audits /boot/grub/grub.cfg for password_pbkdf2 — chmod 600 broke that.
cat > "$CUSTOM_GRUB_FILE" <<EOF
#!/bin/sh
exec tail -n +3 \$0
# CIS 1.4.1 bootloader password
set superusers="$GRUB_USER"
password_pbkdf2 $GRUB_USER $GRUB_PWD_HASH
EOF
chmod 755 "$CUSTOM_GRUB_FILE"

# Allow normal menu boot without password; protect edit/CLI only
if [ -f /etc/grub.d/10_linux ]; then
  sed -i 's/CLASS="--class gnu-linux --class gnu --class os"/CLASS="--class gnu-linux --class gnu --class os --unrestricted"/' /etc/grub.d/10_linux || true
fi

update-grub

if ! grep -q 'password_pbkdf2' /boot/grub/grub.cfg 2>/dev/null \
   && ! grep -rq 'password_pbkdf2' /boot/grub/ 2>/dev/null; then
  # UEFI path on Ubuntu
  if ! grep -rq 'password_pbkdf2' /boot/efi/EFI/ubuntu/ 2>/dev/null; then
    echo "❌ password_pbkdf2 not found in generated GRUB config"
    exit 1
  fi
fi

echo "✅ Remediation complete: GRUB bootloader password is set for user '$GRUB_USER'."
