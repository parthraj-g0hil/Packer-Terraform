#!/usr/bin/env python3
"""CIS 1.1.1.6 — Ensure overlayfs kernel module is not available.

Note: Docker/container runtimes need overlayfs. This golden CIS image disables it
for Level 2 compliance. Re-enable only on non-CIS app images that run containers.
"""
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
    module = "overlay"
    # CIS names the module overlayfs; Ubuntu kernel module name is "overlay".
    conf = Path("/etc/modprobe.d/overlayfs.conf")
    conf.write_text(
        "install overlay /bin/false\n"
        "install overlayfs /bin/false\n"
        "blacklist overlay\n"
        "blacklist overlayfs\n"
    )
    run("modprobe -r overlay", ignore_errors=True)
    run("rmmod overlay", ignore_errors=True)
    run("update-initramfs -u", ignore_errors=True)
    result = subprocess.run("modprobe overlay", shell=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if result.returncode == 0:
        print("❌ Remediation failed: overlay could still be loaded.")
        sys.exit(1)
    print("✅ Remediation successful: overlay/overlayfs module is disabled.")


if __name__ == "__main__":
    main()
