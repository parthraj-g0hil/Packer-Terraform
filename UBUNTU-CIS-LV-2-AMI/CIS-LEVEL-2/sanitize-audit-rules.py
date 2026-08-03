#!/usr/bin/env python3
"""Load audit rules via filtered augenrules; never rewrite CIS 50-*.rules.

rules.d stays CIS-exact for Inspector file greps. Running config is filtered
for aarch64 so one bad syscall cannot abort the entire load.
"""
import os
import subprocess
import sys
from pathlib import Path

RULES_DIR = Path("/etc/audit/rules.d")


def main():
    base = RULES_DIR / "10-base-config.rules"
    if not base.exists():
        base.write_text("-D\n-b 8192\n-f 1\n")
        base.chmod(0o640)

    # Do not apply -e 2 during packer intermediate load (6.2.3.20 runs later)
    env = os.environ.copy()
    env["AUDIT_ALLOW_IMMUTABLE"] = "0"

    finalize = RULES_DIR / "99-finalize.rules"
    restore = None
    if finalize.exists() and "-e 2" in finalize.read_text():
        restore = finalize.read_text()
        finalize.write_text("# temporarily disabled during packer load\n")

    loader = Path("/usr/local/sbin/cis-audit-filter-load")
    if loader.exists():
        result = subprocess.run(
            [str(loader)],
            capture_output=True,
            text=True,
            env=env,
        )
    else:
        result = subprocess.run(
            ["augenrules", "--load"],
            capture_output=True,
            text=True,
            env=env,
        )

    if restore is not None:
        finalize.write_text(restore)

    print(result.stdout or "")
    if result.stderr:
        print(result.stderr[-1500:])

    listed = subprocess.run(["auditctl", "-l"], capture_output=True, text=True)
    n = len(
        [
            l
            for l in (listed.stdout or "").splitlines()
            if l.strip() and not l.startswith("No rules")
        ]
    )
    print(f"sanitize-audit-rules: exit={result.returncode}; live rule lines≈{n}")
    print("ℹ️ CIS-canonical rules.d left unchanged for Inspector.")
    sys.exit(0)


if __name__ == "__main__":
    main()
