#!/usr/bin/env python3
"""CIS 6.2.3.1 — sudoers scope watches (exact CIS text)."""
from pathlib import Path

# Own file — do not share with Hardening's bulk dump
RULES_FILE = Path("/etc/audit/rules.d/50-scope.rules")
CONTENT = """-w /etc/sudoers -p wa -k scope
-w /etc/sudoers.d -p wa -k scope
"""


def main():
    # Move bloated Hardening dump aside so this control owns 50-scope.rules
    legacy = Path("/etc/audit/rules.d/40-hardening-bulk.rules")
    if RULES_FILE.exists():
        text = RULES_FILE.read_text()
        if "specialfiles" in text or "unauthedfileacess" in text or len(text.splitlines()) > 10:
            if not legacy.exists():
                RULES_FILE.replace(legacy)
            else:
                RULES_FILE.unlink()

    RULES_FILE.write_text(CONTENT)
    RULES_FILE.chmod(0o640)
    print(f"✅ CIS 6.2.3.1 exact rules written to {RULES_FILE}")


if __name__ == "__main__":
    main()
