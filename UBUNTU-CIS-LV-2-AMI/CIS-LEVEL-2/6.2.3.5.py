#!/usr/bin/env python3
"""CIS 6.2.3.5 — system-locale (exact CIS text)."""
from pathlib import Path

RULES_FILE = Path("/etc/audit/rules.d/50-system_locale.rules")
CONTENT = """-a always,exit -F arch=b64 -S sethostname,setdomainname -k system-locale
-a always,exit -F arch=b32 -S sethostname,setdomainname -k system-locale
-w /etc/issue -p wa -k system-locale
-w /etc/issue.net -p wa -k system-locale
-w /etc/hosts -p wa -k system-locale
-w /etc/networks -p wa -k system-locale
-w /etc/network/ -p wa -k system-locale
-w /etc/netplan/ -p wa -k system-locale
"""


def main():
    # Watched paths must exist for some auditors
    Path("/etc/networks").touch(exist_ok=True)
    Path("/etc/network").mkdir(exist_ok=True)
    Path("/etc/netplan").mkdir(exist_ok=True)

    RULES_FILE.write_text(CONTENT)
    RULES_FILE.chmod(0o640)
    print(f"✅ CIS 6.2.3.5 exact rules written to {RULES_FILE}")


if __name__ == "__main__":
    main()
