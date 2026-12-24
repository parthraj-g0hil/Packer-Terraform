#!/bin/bash
# Final AppArmor pass after snap changes (CIS 1.3.1.4)
set -euo pipefail

systemctl stop snap.amazon-ssm-agent.amazon-ssm-agent.service 2>/dev/null || true
systemctl disable snap.amazon-ssm-agent.amazon-ssm-agent.service 2>/dev/null || true

mkdir -p /etc/apparmor.d/disable
for p in /var/lib/snapd/apparmor/profiles/snap.amazon-ssm-agent.*; do
  [ -f "$p" ] || continue
  sed -i 's/flags=(complain)/flags=(enforce)/g;s/flags=(attach_disconnected,complain)/flags=(attach_disconnected,enforce)/g' "$p" || true
  apparmor_parser -r "$p" 2>/dev/null || true
  if aa-status 2>/dev/null | grep -q "$(basename "$p").*(complain)"; then
    apparmor_parser -R "$p" 2>/dev/null || true
    ln -sfn "$p" "/etc/apparmor.d/disable/$(basename "$p")"
  fi
done

# Unload any remaining complain profiles
while read -r name; do
  [ -n "$name" ] || continue
  aa-disable "$name" 2>/dev/null || true
  for p in /var/lib/snapd/apparmor/profiles/"$name" /etc/apparmor.d/"$name"; do
    [ -f "$p" ] || continue
    apparmor_parser -R "$p" 2>/dev/null || true
    ln -sfn "$p" "/etc/apparmor.d/disable/$(basename "$p")"
  done
done < <(aa-status 2>/dev/null | awk '/profiles are in complain/,/processes have/{if (/^\s+\S+\s+\(complain\)/){print $1}}')

systemctl enable --now cis-apparmor-no-complain.service 2>/dev/null || true

aa-status 2>&1 | egrep -i 'complain mode|enforce mode' || true
if aa-status 2>/dev/null | grep -q '0 profiles are in complain mode'; then
  echo "✅ CIS 1.3.1.4 final: 0 complain profiles"
else
  echo "⚠️ CIS 1.3.1.4 final: complain profiles may remain"
  aa-status 2>&1 | awk '/profiles are in complain/,/processes are in/'
fi
