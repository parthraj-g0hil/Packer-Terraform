#!/bin/bash
# GRUB defaults only. CIS 1.4.1 (bootloader password) is handled later by CIS-LEVEL-1/1.4.1.sh
set -euo pipefail

echo "Configuring GRUB defaults (password set later by CIS 1.4.1)..."
DEFAULTS_FILE="/etc/default/grub"

grep -q "^GRUB_TIMEOUT_STYLE=" "$DEFAULTS_FILE" \
  && sed -i "s/^GRUB_TIMEOUT_STYLE=.*/GRUB_TIMEOUT_STYLE=menu/" "$DEFAULTS_FILE" \
  || echo "GRUB_TIMEOUT_STYLE=menu" >> "$DEFAULTS_FILE"

# Ensure AppArmor enabled at boot (CIS 1.3.1.2 companion)
if grep -q '^GRUB_CMDLINE_LINUX=' "$DEFAULTS_FILE"; then
  if ! grep -q 'apparmor=1' "$DEFAULTS_FILE"; then
    sed -i 's/^GRUB_CMDLINE_LINUX="/GRUB_CMDLINE_LINUX="apparmor=1 security=apparmor /' "$DEFAULTS_FILE"
  fi
else
  echo 'GRUB_CMDLINE_LINUX="apparmor=1 security=apparmor"' >> "$DEFAULTS_FILE"
fi

update-grub
echo "✅ GRUB defaults updated"
