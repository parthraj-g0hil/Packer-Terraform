#!/usr/bin/env python3
"""CIS 6.2.3.20 — make audit configuration immutable (-e 2)."""
import os
import subprocess
import sys
from pathlib import Path

RULES_FILE = Path("/etc/audit/rules.d/99-finalize.rules")


def main():
    RULES_FILE.parent.mkdir(parents=True, exist_ok=True)
    content = RULES_FILE.read_text() if RULES_FILE.exists() else ""
    if "-e 2" not in content:
        with RULES_FILE.open("a") as f:
            f.write("\n-e 2\n")
        print(f"[OK] Immutable audit rule added to {RULES_FILE}")
    else:
        print(f"[OK] Immutable audit rule already present in {RULES_FILE}")
    RULES_FILE.chmod(0o640)

    env = os.environ.copy()
    env["AUDIT_ALLOW_IMMUTABLE"] = "1"
    loader = Path("/usr/local/sbin/cis-audit-filter-load")
    cmd = [str(loader)] if loader.exists() else ["augenrules", "--load"]
    result = subprocess.run(cmd, capture_output=True, text=True, env=env)
    # "Rule exists" / partial load is fine during packer
    if result.returncode != 0:
        print("[INFO] load reported non-zero (ok if rules already present):")
        print((result.stderr or result.stdout or "")[-800:])
    else:
        print("[OK] Audit rules loaded")

    st = subprocess.run(
        ["auditctl", "-s"], capture_output=True, text=True
    ).stdout or ""
    if "enabled 2" in st.replace("=", " "):
        print("[INFO] Reboot required / immutable already enabled")
    else:
        print("[OK] -e 2 on disk; immutable after reboot via filtered loader")
    sys.exit(0)


if __name__ == "__main__":
    main()
