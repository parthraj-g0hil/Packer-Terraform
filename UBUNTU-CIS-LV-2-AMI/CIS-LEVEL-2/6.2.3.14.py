#!/usr/bin/env python3
"""CIS 6.2.3.14 — Ensure events that modify MAC policy are collected."""
from pathlib import Path

RULES_FILE = Path("/etc/audit/rules.d/50-MAC-policy.rules")

RULES = [
    "-w /etc/apparmor/ -p wa -k MAC-policy",
    "-w /etc/apparmor.d/ -p wa -k MAC-policy",
]


def main():
    RULES_FILE.parent.mkdir(parents=True, exist_ok=True)
    RULES_FILE.write_text("\n".join(RULES) + "\n")
    RULES_FILE.chmod(0o640)
    print(f"✅ CIS 6.2.3.14 rules written to {RULES_FILE}")


if __name__ == "__main__":
    main()
