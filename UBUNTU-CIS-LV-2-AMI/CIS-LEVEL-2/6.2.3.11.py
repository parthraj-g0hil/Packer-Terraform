#!/usr/bin/env python3
"""CIS 6.2.3.11 — Ensure session initiation information is collected."""
from pathlib import Path

RULES_FILE = Path("/etc/audit/rules.d/50-session.rules")

RULES = [
    "-w /var/run/utmp -p wa -k session",
    "-w /var/log/wtmp -p wa -k session",
    "-w /var/log/btmp -p wa -k session",
]


def main():
    RULES_FILE.parent.mkdir(parents=True, exist_ok=True)
    RULES_FILE.write_text("\n".join(RULES) + "\n")
    RULES_FILE.chmod(0o640)
    print(f"✅ CIS 6.2.3.11 rules written to {RULES_FILE}")


if __name__ == "__main__":
    main()
