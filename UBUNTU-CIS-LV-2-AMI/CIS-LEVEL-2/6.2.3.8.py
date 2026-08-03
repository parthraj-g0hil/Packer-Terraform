#!/usr/bin/env python3
"""CIS 6.2.3.8 — identity file watches (exact CIS Ubuntu 24.04 text)."""
from pathlib import Path

RULES_FILE = Path("/etc/audit/rules.d/50-identity.rules")
CONTENT = """-w /etc/group -p wa -k identity
-w /etc/passwd -p wa -k identity
-w /etc/gshadow -p wa -k identity
-w /etc/shadow -p wa -k identity
-w /etc/security/opasswd -p wa -k identity
-w /etc/nsswitch.conf -p wa -k identity
-w /etc/pam.conf -p wa -k identity
-w /etc/pam.d -p wa -k identity
"""


def main():
    Path("/etc/security").mkdir(parents=True, exist_ok=True)
    Path("/etc/security/opasswd").touch(exist_ok=True)
    Path("/etc/pam.conf").touch(exist_ok=True)

    RULES_FILE.write_text(CONTENT)
    RULES_FILE.chmod(0o640)
    print(f"✅ CIS 6.2.3.8 exact rules written to {RULES_FILE}")


if __name__ == "__main__":
    main()
