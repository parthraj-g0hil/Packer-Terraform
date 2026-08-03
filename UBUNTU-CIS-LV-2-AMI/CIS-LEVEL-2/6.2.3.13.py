#!/usr/bin/env python3
"""CIS 6.2.3.13 — delete events (exact CIS text; -F key=delete)."""
import re
from pathlib import Path

RULES_FILE = Path("/etc/audit/rules.d/50-delete.rules")


def uid_min():
    with open("/etc/login.defs") as f:
        for line in f:
            m = re.match(r"^\s*UID_MIN\s+(\d+)", line)
            if m:
                return m.group(1)
    raise SystemExit("UID_MIN not found")


def main():
    u = uid_min()
    content = f"""-a always,exit -F arch=b64 -S rename,unlink,unlinkat,renameat -F auid>={u} -F auid!=unset -F key=delete
-a always,exit -F arch=b32 -S rename,unlink,unlinkat,renameat -F auid>={u} -F auid!=unset -F key=delete
"""
    RULES_FILE.write_text(content)
    RULES_FILE.chmod(0o640)
    print(f"✅ CIS 6.2.3.13 exact rules written to {RULES_FILE}")


if __name__ == "__main__":
    main()
