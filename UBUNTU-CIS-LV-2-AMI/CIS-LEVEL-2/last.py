#!/usr/bin/env python3
"""Final sysctl reinforcement — chrony owns time sync; log_martians on all ifaces."""
import glob
import subprocess
import sys
from pathlib import Path


def run(cmd):
    return subprocess.run(cmd, capture_output=True, text=True)


def apply_martians():
    run(["sysctl", "-w", "net.ipv4.conf.all.log_martians=1"])
    run(["sysctl", "-w", "net.ipv4.conf.default.log_martians=1"])
    for path in Path("/proc/sys/net/ipv4/conf").glob("*/log_martians"):
        try:
            path.write_text("1\n")
        except OSError:
            pass
    run(["sysctl", "-w", "net.ipv4.route.flush=1"])


def main():
    # Ensure late drop-in exists (3.3.9.sh should have created it)
    late = Path("/etc/sysctl.d/99-cis-log-martians.conf")
    late.write_text(
        "net.ipv4.conf.all.log_martians = 1\n"
        "net.ipv4.conf.default.log_martians = 1\n"
    )
    late.chmod(0o644)

    cis = Path("/etc/sysctl.d/60-netipv4_sysctl.conf")
    cis.write_text(
        "net.ipv4.conf.all.log_martians = 1\n"
        "net.ipv4.conf.default.log_martians = 1\n"
    )
    cis.chmod(0o644)

    run(["sysctl", "--system"])
    apply_martians()

    # Ensure oneshot is enabled
    run(["systemctl", "enable", "--now", "cis-log-martians.service"])

    run(["systemctl", "mask", "systemd-timesyncd.service"])
    chrony = run(["systemctl", "is-active", "chrony.service"]).stdout.strip()
    all_m = run(["sysctl", "-n", "net.ipv4.conf.all.log_martians"]).stdout.strip()
    def_m = run(["sysctl", "-n", "net.ipv4.conf.default.log_martians"]).stdout.strip()
    lo_m = run(["sysctl", "-n", "net.ipv4.conf.lo.log_martians"]).stdout.strip()
    print(f"log_martians all={all_m} default={def_m} lo={lo_m} chrony={chrony}")
    print(run(["bash", "-c", "sysctl -a 2>/dev/null | grep log_martians"]).stdout)
    if all_m != "1" or def_m != "1":
        print("⚠️ log_martians all/default not 1")
        sys.exit(1)


if __name__ == "__main__":
    if not sys.platform.startswith("linux"):
        sys.exit(1)
    main()
