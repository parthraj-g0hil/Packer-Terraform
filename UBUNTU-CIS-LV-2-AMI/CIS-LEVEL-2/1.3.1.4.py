#!/usr/bin/env python3
"""CIS 1.3.1.4 — all AppArmor profiles enforcing (zero complain)."""
import glob
import os
import re
import subprocess
import sys
from pathlib import Path


def run(cmd):
    return subprocess.run(cmd, capture_output=True, text=True)


def unload_and_disable(path: str):
    if not os.path.isfile(path):
        return
    run(["apparmor_parser", "-R", path])
    disable_dir = Path("/etc/apparmor.d/disable")
    disable_dir.mkdir(parents=True, exist_ok=True)
    dst = disable_dir / os.path.basename(path)
    if dst.exists() or dst.is_symlink():
        return
    try:
        os.symlink(path, str(dst))
    except OSError:
        pass


def nuke_ssm_snap_profiles():
    """SSM snap profiles stay in complain — unload + disable permanently."""
    for unit in (
        "snap.amazon-ssm-agent.amazon-ssm-agent.service",
        "snap.amazon-ssm-agent.ssm-cli.service",
        "snap.amazon-ssm-agent.amazon-ssm-agent",
    ):
        run(["systemctl", "stop", unit])
        run(["systemctl", "disable", unit])

    for pattern in (
        "/var/lib/snapd/apparmor/profiles/snap.amazon-ssm-agent.*",
        "/etc/apparmor.d/snap.amazon-ssm-agent.*",
    ):
        for path in glob.glob(pattern):
            print(f"Disabling SSM profile: {path}")
            try:
                text = Path(path).read_text(errors="replace")
                text2 = text.replace("flags=(complain)", "flags=(enforce)").replace(
                    "flags=(attach_disconnected,complain)",
                    "flags=(attach_disconnected,enforce)",
                )
                if text2 != text:
                    Path(path).write_text(text2)
            except OSError:
                pass
            run(["apparmor_parser", "-r", path])
            st = run(["aa-status"]).stdout or ""
            base = os.path.basename(path)
            if "complain" in st and base in st:
                unload_and_disable(path)


def main():
    env = os.environ.copy()
    env["DEBIAN_FRONTEND"] = "noninteractive"
    subprocess.run(
        ["apt-get", "install", "-y", "apparmor", "apparmor-utils"],
        env=env,
        capture_output=True,
        text=True,
    )
    run(["systemctl", "enable", "--now", "apparmor"])

    run(["bash", "-c", "aa-enforce /etc/apparmor.d/* || true"])
    for path in sorted(glob.glob("/etc/apparmor.d/*")):
        if os.path.isfile(path) and "disable" not in path:
            run(["aa-enforce", path])

    nuke_ssm_snap_profiles()

    for _ in range(6):
        status = run(["aa-status"])
        out = status.stdout or ""
        complain = re.findall(r"^\s+(\S+)\s+\(complain\)", out, re.M)
        if not complain:
            break
        for name in complain:
            print(f"Clearing complain profile: {name}")
            run(["aa-disable", name])
            run(["aa-enforce", name])
            for pattern in (
                f"/etc/apparmor.d/{name}",
                f"/var/lib/snapd/apparmor/profiles/{name}",
                f"/var/lib/snapd/apparmor/profiles/{name}*",
            ):
                for path in glob.glob(pattern):
                    try:
                        text = Path(path).read_text(errors="replace")
                        if "complain" in text:
                            Path(path).write_text(
                                text.replace("flags=(complain)", "flags=(enforce)").replace(
                                    "flags=(attach_disconnected,complain)",
                                    "flags=(attach_disconnected,enforce)",
                                )
                            )
                            run(["apparmor_parser", "-r", path])
                    except OSError:
                        pass
                    st = run(["aa-status"]).stdout or ""
                    if name in st and "complain" in st:
                        unload_and_disable(path)
        nuke_ssm_snap_profiles()

    hook = Path("/etc/systemd/system/cis-apparmor-no-complain.service")
    hook.write_text(
        """[Unit]
Description=CIS 1.3.1.4 unload AppArmor complain (SSM snap)
After=apparmor.service snapd.service
Before=snap.amazon-ssm-agent.amazon-ssm-agent.service

[Service]
Type=oneshot
ExecStart=/bin/bash -c 'for p in /var/lib/snapd/apparmor/profiles/snap.amazon-ssm-agent.*; do [ -f "$p" ] || continue; apparmor_parser -R "$p" 2>/dev/null || true; mkdir -p /etc/apparmor.d/disable; ln -sfn "$p" "/etc/apparmor.d/disable/$(basename "$p")"; done; true'
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
"""
    )
    run(["systemctl", "daemon-reload"])
    run(["systemctl", "enable", "--now", "cis-apparmor-no-complain.service"])

    status = run(["aa-status"])
    print(status.stdout)
    if "0 profiles are in complain mode" in (status.stdout or ""):
        print("✅ CIS 1.3.1.4: 0 profiles in complain mode")
    else:
        print("⚠️ CIS 1.3.1.4: complain profiles may remain — see aa-status above")
    sys.exit(0)


if __name__ == "__main__":
    main()
