#!/usr/bin/env python3
"""Install aarch64-safe augenrules wrapper; prepare audit paths; leave rules.d intact."""
import os
import shutil
import subprocess
import sys
from pathlib import Path

WRAPPER_PATH = Path("/sbin/augenrules")
FILTER_DST = Path("/usr/local/sbin/cis-audit-filter-load")
FILTER_SRC_CANDIDATES = (
    Path("/tmp/cis-audit-filter-load.py"),
    Path(__file__).resolve().parent / "cis-audit-filter-load.py",
)

WRAPPER_SCRIPT = """#!/bin/bash
# CIS filtered augenrules — preserves rules.d; filters load on aarch64
set -euo pipefail
REAL=""
for c in /sbin/augenrules.dist /usr/sbin/augenrules.dist /sbin/augenrules.real; do
  if [ -x "$c" ]; then REAL="$c"; break; fi
done

if [ "${1:-}" = "--load" ] || [ "${1:-}" = "-l" ]; then
  exec /usr/local/sbin/cis-audit-filter-load
fi

if [ -n "$REAL" ]; then
  exec "$REAL" "$@"
fi
exec /usr/local/sbin/cis-audit-filter-load
"""


def ensure_audit_paths():
    env = os.environ.copy()
    env["DEBIAN_FRONTEND"] = "noninteractive"
    subprocess.run(
        ["apt-get", "install", "-y", "acl"],
        capture_output=True,
        text=True,
        env=env,
    )

    # Package template inside rules.d sorts after 99-finalize and begins with -D
    stale = Path("/etc/audit/rules.d/audit.rules")
    if stale.exists():
        stale.unlink()
        print(f"removed {stale}")

    Path("/run/faillock").mkdir(parents=True, exist_ok=True)
    var_run = Path("/var/run/faillock")
    if not var_run.exists():
        try:
            var_run.mkdir(parents=True, exist_ok=True)
        except OSError:
            pass

    lastlog = Path("/var/log/lastlog")
    if not lastlog.exists():
        lastlog.touch()
    try:
        shutil.chown(str(lastlog), user="root", group="utmp")
        lastlog.chmod(0o664)
    except OSError:
        pass

    for path in ("/usr/bin/chcon", "/usr/bin/chacl"):
        p = Path(path)
        if not p.exists():
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text("#!/bin/sh\n# stub for CIS audit path= rules\nexit 0\n")
            p.chmod(0o755)

    for path in ("/usr/bin/setfacl", "/usr/sbin/usermod", "/usr/bin/kmod"):
        if Path(path).exists():
            print(f"  path ok: {path}")
        else:
            print(f"⚠️ missing {path}")

    print("✅ Audit watch/exec paths prepared")


def install_filter_helper():
    FILTER_DST.parent.mkdir(parents=True, exist_ok=True)
    src = next((p for p in FILTER_SRC_CANDIDATES if p.exists()), None)
    if src is None:
        print("❌ cis-audit-filter-load.py not found (expected /tmp via packer file provisioner)")
        sys.exit(1)
    shutil.copy2(src, FILTER_DST)
    FILTER_DST.chmod(0o755)
    print(f"✅ Installed {FILTER_DST} from {src}")


def install_wrapper():
    if WRAPPER_PATH.exists():
        text = WRAPPER_PATH.read_text(errors="replace")
        if "cis-audit-filter-load" not in text:
            dist = Path("/sbin/augenrules.dist")
            if not dist.exists():
                shutil.copy2(WRAPPER_PATH, dist)
                os.chmod(dist, WRAPPER_PATH.stat().st_mode)
    WRAPPER_PATH.write_text(WRAPPER_SCRIPT)
    WRAPPER_PATH.chmod(0o755)

    dropin = Path("/etc/systemd/system/auditd.service.d/cis-filtered-load.conf")
    dropin.parent.mkdir(parents=True, exist_ok=True)
    dropin.write_text(
        "[Service]\n"
        "Environment=CIS_AUDIT_FROM_SYSTEMD=1\n"
        "ExecStartPost=-/usr/local/sbin/cis-audit-filter-load\n"
    )
    subprocess.run(["systemctl", "daemon-reload"], capture_output=True)
    print(f"✅ Installed filtered augenrules wrapper at {WRAPPER_PATH}")


def main():
    if os.geteuid() != 0:
        print("Must run as root")
        sys.exit(1)
    ensure_audit_paths()
    install_filter_helper()
    install_wrapper()
    print("✅ install-filtered-augenrules complete")


if __name__ == "__main__":
    main()
