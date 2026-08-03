#!/usr/bin/env python3
"""CIS 6.2.3.18 — usermod execution (exact CIS style)."""
import re
from pathlib import Path

RULES_FILE = Path("/etc/audit/rules.d/50-usermod.rules")


def uid_min():
    with open("/etc/login.defs") as f:
        for line in f:
            m = re.match(r"^\s*UID_MIN\s+(\d+)", line)
            if m:
                return m.group(1)
    raise SystemExit("UID_MIN not found")


def main():
    u = uid_min()
    # Prefer real path
    path = "/usr/sbin/usermod"
    if not Path(path).exists() and Path("/sbin/usermod").exists():
        path = "/sbin/usermod"
    content = (
        f"-a always,exit -F path={path} -F perm=x "
        f"-F auid>={u} -F auid!=unset -k usermod\n"
    )
    RULES_FILE.write_text(content)
    RULES_FILE.chmod(0o640)
    print(f"✅ CIS 6.2.3.18 rule for {path}")


if __name__ == "__main__":
    main()
