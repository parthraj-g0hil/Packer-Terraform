#!/bin/bash
# CIS 6.1.4.1 — logfile access configured
set -euo pipefail

echo "Applying CIS 6.1.4.1 logfile permissions..."

# /var/log itself: group-writable 775 fails CIS — use 755 root:syslog (rsyslog opens files itself)
if [ -d /var/log ]; then
  chown root:syslog /var/log 2>/dev/null || chown root:root /var/log
  chmod 755 /var/log
fi

fix_path() {
  local file="$1"
  [ -e "$file" ] || return 0
  [ -L "$file" ] && return 0

  case "$file" in
    /var/log/btmp|/var/log/btmp*)
      chown root:utmp "$file" 2>/dev/null || true
      chmod 660 "$file" 2>/dev/null || true
      return 0
      ;;
    /var/log/wtmp|/var/log/wtmp*|/var/log/lastlog)
      chown root:utmp "$file" 2>/dev/null || true
      chmod 664 "$file" 2>/dev/null || true
      return 0
      ;;
    /var/log/sssd|/var/log/sssd/*)
      return 0
      ;;
  esac

  if [ -f "$file" ]; then
    chmod u-x,g-wx,o-rwx "$file" 2>/dev/null || chmod 640 "$file" 2>/dev/null || true
  elif [ -d "$file" ]; then
    # clear setuid/setgid/sticky where inappropriate; max ~750
    chmod a-s "$file" 2>/dev/null || true
    chmod u-s,g-wxs,o-rwxt "$file" 2>/dev/null || chmod 750 "$file" 2>/dev/null || true
  fi

  local owner group
  owner=$(stat -c '%U' "$file" 2>/dev/null || echo "")
  group=$(stat -c '%G' "$file" 2>/dev/null || echo "")

  case "$owner" in
    root|syslog) ;;
    _chrony|_aide)
      # package daemons — keep user but ensure group is adm/root
      ;;
    *)
      chown root "$file" 2>/dev/null || true
      ;;
  esac

  case "$group" in
    root|adm|syslog|systemd-journal|utmp|_chrony) ;;
    *)
      chgrp adm "$file" 2>/dev/null || chgrp root "$file" 2>/dev/null || true
      ;;
  esac
}

# All paths under /var/log (cross mount points for /var/log/audit etc.)
while IFS= read -r -d '' file; do
  fix_path "$file"
done < <(find /var/log \( -type f -o -type d \) -print0 2>/dev/null)

# Explicit high-risk dirs
if [ -d /var/log/chrony ]; then
  # chronyd must write here — root:_chrony 750
  chown root:_chrony /var/log/chrony 2>/dev/null || chown root:adm /var/log/chrony
  chmod 750 /var/log/chrony
fi
if [ -d /var/log/aide ]; then
  chown root:adm /var/log/aide 2>/dev/null || true
  chmod 750 /var/log/aide
fi
if [ -d /var/log/amazon ]; then
  chown root:adm /var/log/amazon 2>/dev/null || chown root:root /var/log/amazon
  chmod 750 /var/log/amazon
  find /var/log/amazon -type f -exec chmod 640 {} + 2>/dev/null || true
  find /var/log/amazon -type d -exec chmod 750 {} + 2>/dev/null || true
fi
if [ -d /var/log/audit ]; then
  chmod 750 /var/log/audit || true
  chown root:adm /var/log/audit 2>/dev/null || chown root:root /var/log/audit || true
  find /var/log/audit -type f -exec chmod 640 {} + 2>/dev/null || true
fi
if [ -d /var/log/journal ]; then
  # journald requires setgid systemd-journal
  chown root:systemd-journal /var/log/journal
  chmod 2750 /var/log/journal 2>/dev/null || chmod 750 /var/log/journal
fi
if [ -d /var/log/sudo-io ]; then
  chown root:root /var/log/sudo-io
  chmod 700 /var/log/sudo-io
fi
[ -f /var/log/sudo.log ] && chmod 640 /var/log/sudo.log && chown root:root /var/log/sudo.log || true

# Re-assert /var/log mode last (tools recreate with 775)
chmod 755 /var/log 2>/dev/null || true

echo "✅ CIS 6.1.4.1 complete"
ls -lad /var/log /var/log/chrony /var/log/aide /var/log/amazon /var/log/audit /var/log/journal 2>/dev/null || true
