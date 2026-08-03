#!/usr/bin/env python3
"""
Remediate CIS 6.2.3.15:
Ensure successful and unsuccessful attempts to use the chcon command are collected.
"""

import sys
import os
from pathlib import Path

RULES_FILE = Path("/etc/audit/rules.d/50-perm_chng.rules")
CMD_PATH = "/usr/bin/chcon"

def get_uid_min():
    try:
        with open("/etc/login.defs") as f:
            for line in f:
                if line.strip().startswith("UID_MIN"):
                    return line.split()[1]
    except Exception:
        return None
    return None

def main():
    if os.geteuid() != 0:
        print("Failed: must be run as root")
        sys.exit(1)

    uid_min = get_uid_min()
    if not uid_min:
        print("Failed: UID_MIN not found")
        sys.exit(1)

    rule = f"-a always,exit -F path={CMD_PATH} -F perm=x -F auid>={uid_min} -F auid!=unset -k perm_chng"

    try:
        RULES_FILE.parent.mkdir(parents=True, exist_ok=True)
        existing = []
        if RULES_FILE.exists():
            existing = [line.strip() for line in RULES_FILE.read_text().splitlines() if line.strip()]
        if rule not in existing:
            existing.append(rule)
            RULES_FILE.write_text("\n".join(existing) + "\n")
            print(f"✅ CIS 6.2.3.15 remediation done (rule added to {RULES_FILE})")
        else:
            print(f"ℹ️ CIS 6.2.3.15 rule already present in {RULES_FILE}")
    except Exception as e:
        print(f"Failed: Could not write rules file ({e})")
        sys.exit(1)

if __name__ == "__main__":
    main()
