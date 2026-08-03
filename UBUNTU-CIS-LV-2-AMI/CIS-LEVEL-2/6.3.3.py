#!/usr/bin/env python3
"""CIS 6.3.3 — Protect integrity of audit tools with AIDE."""
import subprocess
import sys
from pathlib import Path


AIDE_CONF = Path("/etc/aide/aide.conf")
TOOLS = [
    "/sbin/auditctl",
    "/sbin/aureport",
    "/sbin/ausearch",
    "/sbin/autrace",
    "/sbin/auditd",
    "/sbin/augenrules",
]


def main():
    if not AIDE_CONF.exists():
        print("❌ AIDE config missing — run 6.3.1 first")
        sys.exit(1)

    # Resolve real paths (Ubuntu often uses /usr/sbin)
    resolved = []
    for tool in TOOLS:
        real = Path(tool)
        if not real.exists():
            alt = Path("/usr") / tool.lstrip("/")
            real = alt if alt.exists() else real
        if real.exists():
            resolved.append(str(real.resolve()))

    content = AIDE_CONF.read_text()
    block_lines = ["", "# CIS 6.3.3 — audit tools"]
    for path in resolved:
        line = f"{path} p+i+n+u+g+s+b+acl+xattrs+sha512"
        if line not in content:
            block_lines.append(line)

    if len(block_lines) > 2:
        with AIDE_CONF.open("a") as f:
            f.write("\n".join(block_lines) + "\n")
        print(f"✅ Added {len(block_lines)-2} audit tool entries to AIDE config")
        # Rebuild DB so the new entries are tracked (non-fatal if slow/fails)
        subprocess.run(
            ["aideinit", "--force", "--yes"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
        db_new = Path("/var/lib/aide/aide.db.new")
        db = Path("/var/lib/aide/aide.db")
        if db_new.exists():
            db_new.replace(db)
    else:
        print("ℹ️ AIDE already monitors audit tools")


if __name__ == "__main__":
    main()
