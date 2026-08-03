#!/usr/bin/env python3
"""CIS 6.2.3.6 — privileged commands (CIS findmnt-style partition walk)."""
import os
import re
import subprocess
import sys
from pathlib import Path

RULES_FILE = Path("/etc/audit/rules.d/50-privileged.rules")


def uid_min():
    with open("/etc/login.defs") as f:
        for line in f:
            m = re.match(r"^\s*UID_MIN\s+(\d+)", line)
            if m:
                return m.group(1)
    raise SystemExit("UID_MIN not found")


def partitions():
    """Match CIS: local mounts without noexec/nosuid."""
    # filesystems marked nodev in /proc/filesystems → build -t list for findmnt
    r = subprocess.run(
        [
            "bash",
            "-c",
            r"""
set -e
NODEV=$(awk '/nodev/ { print $2 }' /proc/filesystems | paste -sd,)
findmnt -n -l -k -it "$NODEV" 2>/dev/null | grep -Pv 'noexec|nosuid' | awk '{print $1}'
""",
        ],
        capture_output=True,
        text=True,
    )
    mounts = [m for m in r.stdout.splitlines() if m.startswith("/")]
    for p in ("/", "/usr", "/var", "/home", "/opt"):
        if p not in mounts and Path(p).is_dir():
            mounts.append(p)
    return mounts


def main():
    u = uid_min()
    bins = set()
    for mp in partitions():
        r = subprocess.run(
            ["find", mp, "-xdev", "-perm", "/6000", "-type", "f"],
            capture_output=True,
            text=True,
        )
        for line in r.stdout.splitlines():
            if line:
                bins.add(line)

    rules = sorted(
        f"-a always,exit -F path={b} -F perm=x -F auid>={u} -F auid!=unset -k privileged"
        for b in bins
    )
    RULES_FILE.write_text("\n".join(rules) + ("\n" if rules else ""))
    RULES_FILE.chmod(0o640)
    print(f"✅ CIS 6.2.3.6: {len(rules)} privileged command rules written")


if __name__ == "__main__":
    if os.geteuid() != 0:
        sys.exit(1)
    main()
