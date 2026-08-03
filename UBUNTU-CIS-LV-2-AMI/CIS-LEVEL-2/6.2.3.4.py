#!/usr/bin/env python3
"""CIS 6.2.3.4 — time-change (exact CIS Ubuntu 24.04 remediation text)."""
from pathlib import Path

RULES_FILE = Path("/etc/audit/rules.d/50-time-change.rules")
CONTENT = """-a always,exit -F arch=b64 -S adjtimex,settimeofday -k time-change
-a always,exit -F arch=b32 -S adjtimex,settimeofday -k time-change
-a always,exit -F arch=b64 -S clock_settime -F a0=0x0 -k time-change
-a always,exit -F arch=b32 -S clock_settime -F a0=0x0 -k time-change
-w /etc/localtime -p wa -k time-change
"""


def main():
    RULES_FILE.write_text(CONTENT)
    RULES_FILE.chmod(0o640)
    print(f"✅ CIS 6.2.3.4 exact rules written to {RULES_FILE}")


if __name__ == "__main__":
    main()
