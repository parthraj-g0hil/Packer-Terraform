#!/usr/bin/env python3
"""CIS 6.2.3.7 — unsuccessful file access (exact CIS text)."""
import re
from pathlib import Path

RULES_FILE = Path("/etc/audit/rules.d/50-access.rules")


def uid_min():
    with open("/etc/login.defs") as f:
        for line in f:
            m = re.match(r"^\s*UID_MIN\s+(\d+)", line)
            if m:
                return m.group(1)
    raise SystemExit("UID_MIN not found")


def main():
    u = uid_min()
    content = f"""-a always,exit -F arch=b64 -S creat,open,openat,truncate,ftruncate -F exit=-EACCES -F auid>={u} -F auid!=unset -k access
-a always,exit -F arch=b64 -S creat,open,openat,truncate,ftruncate -F exit=-EPERM -F auid>={u} -F auid!=unset -k access
-a always,exit -F arch=b32 -S creat,open,openat,truncate,ftruncate -F exit=-EACCES -F auid>={u} -F auid!=unset -k access
-a always,exit -F arch=b32 -S creat,open,openat,truncate,ftruncate -F exit=-EPERM -F auid>={u} -F auid!=unset -k access
"""
    RULES_FILE.write_text(content)
    RULES_FILE.chmod(0o640)
    print(f"✅ CIS 6.2.3.7 exact rules written to {RULES_FILE}")


if __name__ == "__main__":
    main()
