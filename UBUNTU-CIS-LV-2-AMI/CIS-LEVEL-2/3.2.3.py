#!/usr/bin/env python3
"""CIS 3.2.3 — Ensure rds kernel module is not available."""
import subprocess
import sys
from pathlib import Path


def run(cmd, ignore_errors=False):
    try:
        subprocess.run(cmd, shell=True, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except subprocess.CalledProcessError:
        if not ignore_errors:
            raise


def main():
    module = "rds"
    conf = Path(f"/etc/modprobe.d/{module}.conf")
    conf.write_text(f"install {module} /bin/false\nblacklist {module}\n")
    run(f"modprobe -r {module}", ignore_errors=True)
    run(f"rmmod {module}", ignore_errors=True)
    run("update-initramfs -u", ignore_errors=True)
    result = subprocess.run(f"modprobe {module}", shell=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if result.returncode == 0:
        print(f"❌ Remediation failed: {module} could still be loaded.")
        sys.exit(1)
    print(f"✅ Remediation successful: {module} module is disabled.")


if __name__ == "__main__":
    main()
