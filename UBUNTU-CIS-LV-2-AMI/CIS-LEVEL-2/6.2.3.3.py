#!/usr/bin/env python3
"""CIS 6.2.3.3 — audit sudo logfile (exact CIS style)."""
import re
import subprocess
from pathlib import Path

RULES_FILE = Path("/etc/audit/rules.d/50-sudo.rules")


def main():
    # Ensure sudo logfile exists and is configured
    sudoers = Path("/etc/sudoers.d/01_base")
    if not sudoers.exists() or "logfile" not in sudoers.read_text():
        sudoers.write_text(
            "Defaults logfile=/var/log/sudo.log\n"
            "Defaults log_input,log_output\n"
            "Defaults use_pty\n"
            "Defaults env_reset, timestamp_timeout=15\n"
        )
        sudoers.chmod(0o440)

    Path("/var/log/sudo.log").touch(exist_ok=True)
    Path("/var/log/sudo.log").chmod(0o600)

    log = "/var/log/sudo.log"
    # Prefer parsing sudoers
    try:
        out = subprocess.check_output(
            "grep -rh 'logfile=' /etc/sudoers /etc/sudoers.d 2>/dev/null || true",
            shell=True,
            text=True,
        )
        for line in out.splitlines():
            m = re.search(r"logfile=([^\s,]+)", line)
            if m:
                log = m.group(1).strip().strip('"')
                break
    except Exception:
        pass

    RULES_FILE.write_text(f"-w {log} -p wa -k sudo_log_file\n")
    RULES_FILE.chmod(0o640)
    print(f"✅ CIS 6.2.3.3 rule for {log}")


if __name__ == "__main__":
    main()
