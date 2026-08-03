#!/usr/bin/env python3
"""CIS 6.2.3.9 — perm_mod (exact CIS text; uses -F key=)."""
import re
from pathlib import Path

RULES_FILE = Path("/etc/audit/rules.d/50-perm_mod.rules")


def uid_min():
    with open("/etc/login.defs") as f:
        for line in f:
            m = re.match(r"^\s*UID_MIN\s+(\d+)", line)
            if m:
                return m.group(1)
    raise SystemExit("UID_MIN not found")


def main():
    u = uid_min()
    content = f"""-a always,exit -F arch=b64 -S chmod,fchmod,fchmodat -F auid>={u} -F auid!=unset -F key=perm_mod
-a always,exit -F arch=b64 -S chown,fchown,lchown,fchownat -F auid>={u} -F auid!=unset -F key=perm_mod
-a always,exit -F arch=b32 -S chmod,fchmod,fchmodat -F auid>={u} -F auid!=unset -F key=perm_mod
-a always,exit -F arch=b32 -S lchown,fchown,chown,fchownat -F auid>={u} -F auid!=unset -F key=perm_mod
-a always,exit -F arch=b64 -S setxattr,lsetxattr,fsetxattr,removexattr,lremovexattr,fremovexattr -F auid>={u} -F auid!=unset -F key=perm_mod
-a always,exit -F arch=b32 -S setxattr,lsetxattr,fsetxattr,removexattr,lremovexattr,fremovexattr -F auid>={u} -F auid!=unset -F key=perm_mod
"""
    RULES_FILE.write_text(content)
    RULES_FILE.chmod(0o640)
    print(f"✅ CIS 6.2.3.9 exact rules written to {RULES_FILE}")


if __name__ == "__main__":
    main()
