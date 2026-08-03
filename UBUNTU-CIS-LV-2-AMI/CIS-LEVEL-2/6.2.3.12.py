#!/usr/bin/env python3
"""CIS 6.2.3.12 — login/logout watches (exact CIS paths)."""
from pathlib import Path

RULES_FILE = Path("/etc/audit/rules.d/50-login.rules")


def main():
    Path("/run/faillock").mkdir(parents=True, exist_ok=True)
    Path("/var/run/faillock").mkdir(parents=True, exist_ok=True)
    lastlog = Path("/var/log/lastlog")
    if not lastlog.exists():
        lastlog.touch()

    # Exact CIS example paths
    content = (
        "-w /var/log/lastlog -p wa -k logins\n"
        "-w /var/run/faillock -p wa -k logins\n"
    )
    RULES_FILE.write_text(content)
    RULES_FILE.chmod(0o640)
    print(f"✅ CIS 6.2.3.12 rules written to {RULES_FILE}")


if __name__ == "__main__":
    main()
