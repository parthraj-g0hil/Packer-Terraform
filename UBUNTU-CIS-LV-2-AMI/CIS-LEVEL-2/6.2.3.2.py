#!/usr/bin/env python3
"""CIS 6.2.3.2 — user_emulation (exact CIS text including b32)."""
from pathlib import Path

RULES_FILE = Path("/etc/audit/rules.d/50-user_emulation.rules")
CONTENT = """-a always,exit -F arch=b64 -C euid!=uid -F auid!=unset -S execve -k user_emulation
-a always,exit -F arch=b32 -C euid!=uid -F auid!=unset -S execve -k user_emulation
"""


def main():
    RULES_FILE.parent.mkdir(parents=True, exist_ok=True)
    RULES_FILE.write_text(CONTENT)
    RULES_FILE.chmod(0o640)
    print(f"✅ CIS 6.2.3.2 exact rules written to {RULES_FILE}")


if __name__ == "__main__":
    main()
