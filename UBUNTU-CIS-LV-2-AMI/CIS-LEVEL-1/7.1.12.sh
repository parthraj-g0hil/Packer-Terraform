#!/bin/bash
# CIS 7.1.12 — no unowned/ungrouped files on local filesystems
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

echo "Fixing unowned / ungrouped files..."

# Snap squashfs UIDs break 7.1.12; remove snap SSM (deb agent installed by ensure-ssm.sh)
if command -v snap >/dev/null 2>&1; then
  snap remove amazon-ssm-agent 2>/dev/null || true
fi

fix_unowned() {
  local root="$1"
  [ -d "$root" ] || return 0
  find "$root" -xdev \( -nouser -o -nogroup \) -exec chown root:root {} + 2>/dev/null || true
}

fix_unowned /
for mp in /var /var/tmp /var/log /var/log/audit /home /usr /tmp /opt; do
  fix_unowned "$mp"
done

while read -r mp fstype; do
  [ -n "$mp" ] || continue
  case "$fstype" in
    ext2|ext3|ext4|xfs|btrfs) fix_unowned "$mp" ;;
  esac
done < <(findmnt -n -l -o TARGET,FSTYPE 2>/dev/null || true)

left=$(find / -xdev \( -nouser -o -nogroup \) 2>/dev/null | wc -l)
echo "Remaining unowned/ungrouped on local FS: $left"
echo "✅ CIS 7.1.12 remediation complete"
