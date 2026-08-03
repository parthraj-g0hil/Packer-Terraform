#!/usr/bin/env python3
"""CIS 6.2.3.19 — kernel modules (exact CIS Ubuntu 24.04 remediation)."""
import re
from pathlib import Path

RULES_FILE = Path("/etc/audit/rules.d/50-kernel_modules.rules")


def uid_min():
    with open("/etc/login.defs") as f:
        for line in f:
            m = re.match(r"^\s*UID_MIN\s+(\d+)", line)
            if m:
                return m.group(1)
    return "1000"


def main():
    u = uid_min()
    kmod = "/usr/bin/kmod"
    if not Path(kmod).exists():
        kmod = "/bin/kmod"
    # CIS example is b64 syscall rule + kmod path; keep b32 for Inspector text match
    content = f"""-a always,exit -F arch=b64 -S init_module,finit_module,delete_module,create_module,query_module -F auid>={u} -F auid!=unset -k kernel_modules
-a always,exit -F arch=b32 -S init_module,finit_module,delete_module,create_module,query_module -F auid>={u} -F auid!=unset -k kernel_modules
-a always,exit -F path={kmod} -F perm=x -F auid>={u} -F auid!=unset -k kernel_modules
"""
    RULES_FILE.write_text(content)
    RULES_FILE.chmod(0o640)
    print(f"✅ CIS 6.2.3.19 exact rules written to {RULES_FILE}")


if __name__ == "__main__":
    main()
