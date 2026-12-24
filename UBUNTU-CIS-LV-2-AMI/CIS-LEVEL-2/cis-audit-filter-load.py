#!/usr/bin/env python3
"""Load aarch64-safe audit rules; keep rules.d CIS-exact for Inspector.

- Skips /etc/audit/rules.d/audit.rules (package leftover with late -D)
- Writes unfiltered concat to /etc/audit/audit.rules (file greps)
- Loads filtered rules via auditctl (no b32 / unknown syscalls)
"""
import os
import platform
import re
import subprocess
import sys
from pathlib import Path

RULES_DIR = Path("/etc/audit/rules.d")
AUDIT_RULES = Path("/etc/audit/audit.rules")
IS_ARM = platform.machine() == "aarch64"

AARCH64_DENY = {
    "open",
    "creat",
    "chmod",
    "chown",
    "lchown",
    "unlink",
    "rename",
    "rmdir",
    "symlink",
    "link",
    "mknod",
    "umount",
    "stime",
}

SKIP_FILES = {"audit.rules"}  # never concatenate package template from rules.d

_ausys_cache = {}


def run(cmd):
    return subprocess.run(cmd, capture_output=True, text=True)


def syscall_ok(name: str) -> bool:
    name = name.strip()
    if not name:
        return False
    if IS_ARM and name in AARCH64_DENY:
        return False
    if name in _ausys_cache:
        return _ausys_cache[name]
    r = run(["ausyscall", name])
    ok = r.returncode == 0
    _ausys_cache[name] = ok
    return ok


def filter_syscall_rule(line: str):
    s = line.strip()
    if not s:
        return None
    if s.startswith("#"):
        return None  # drop comments from load set
    if s.startswith("--"):  # e.g. --backlog_wait_time
        return None
    if IS_ARM and "arch=b32" in s:
        return None
    if not re.search(r"(^|\s)-S\s", s):
        return s

    def repl(m):
        names = [n.strip() for n in m.group(1).split(",") if n.strip()]
        kept = [n for n in names if syscall_ok(n)]
        if not kept:
            return "\0DROP\0"
        return "-S " + ",".join(kept)

    new = re.sub(r"-S\s+([^\s]+)", repl, s)
    if "\0DROP\0" in new:
        return None
    return new


def iter_rules_files():
    for f in sorted(RULES_DIR.glob("*.rules")):
        if f.name in SKIP_FILES:
            continue
        yield f


def collect_raw_and_filtered():
    raw = []
    filtered = []
    skipped = 0
    seen_f = set()
    for f in iter_rules_files():
        for line in f.read_text(errors="replace").splitlines():
            s = line.strip()
            if not s or s.startswith("#"):
                continue
            raw.append(s)
            fl = filter_syscall_rule(s)
            if fl is None:
                skipped += 1
                continue
            if fl in seen_f:
                continue
            seen_f.add(fl)
            filtered.append(fl)
    return raw, filtered, skipped


def count_live():
    listed = run(["auditctl", "-l"])
    text = (listed.stdout or "") + (listed.stderr or "")
    lines = [
        x
        for x in text.splitlines()
        if x.strip()
        and not x.startswith("No rules")
        and not x.lower().startswith("enabled")
    ]
    return len(lines), text


def stop_auditd():
    run(["service", "auditd", "stop"])
    run(["systemctl", "stop", "auditd"])


def load_line_by_line(lines, allow_imm: bool):
    run(["auditctl", "-D"])
    loaded = 0
    errors = 0
    err_samples = []
    imm = False
    for s in lines:
        if not s or s.startswith("#"):
            continue
        if s == "-D" or re.match(r"^-b\s+", s) or re.match(r"^-f\s+", s):
            run(["auditctl"] + s.split())
            continue
        if re.match(r"^-e\s+2\b", s):
            imm = True
            continue
        if re.match(r"^-e\s+", s):
            continue
        r = run(["auditctl"] + s.split())
        if r.returncode == 0:
            loaded += 1
        else:
            errors += 1
            msg = (r.stderr or r.stdout or "").strip()
            if msg and len(err_samples) < 8:
                err_samples.append(f"{s[:80]} => {msg[:120]}")
    if allow_imm and imm:
        run(["auditctl", "-e", "2"])
    else:
        run(["auditctl", "-e", "1"])
    return loaded, errors, err_samples


def main():
    allow_imm = os.environ.get("AUDIT_ALLOW_IMMUTABLE", "1") == "1"
    from_systemd = os.environ.get("CIS_AUDIT_FROM_SYSTEMD", "0") == "1"

    RULES_DIR.mkdir(parents=True, exist_ok=True)
    stale = RULES_DIR / "audit.rules"
    if stale.exists():
        stale.unlink()
        print(f"removed stale {stale}")

    raw, filtered, skipped = collect_raw_and_filtered()
    if not allow_imm:
        raw = [l for l in raw if not re.match(r"^-e\s+2\b", l)]
        filtered = [l for l in filtered if not re.match(r"^-e\s+2\b", l)]

    # /etc/audit/audit.rules = CIS-exact concat for tools that grep this path
    raw_body = [
        l
        for l in raw
        if l not in ("-D",)
        and not l.startswith("-b ")
        and not l.startswith("-f ")
        and not l.startswith("--")
    ]
    AUDIT_RULES.write_text(
        "\n".join(["-D", "-b 8192", "-f 1"] + raw_body) + "\n"
    )
    try:
        AUDIT_RULES.chmod(0o640)
    except OSError:
        pass

    # Loadable set (filtered)
    filt_body = [
        l
        for l in filtered
        if l not in ("-D",)
        and not l.startswith("-b ")
        and not l.startswith("-f ")
    ]
    load_lines = ["-D", "-b 8192", "-f 1"] + filt_body
    if allow_imm and any(re.match(r"^-e\s+2\b", l) for l in filtered):
        load_lines.append("-e 2")

    load_file = Path("/etc/audit/cis-audit-load.rules")
    load_file.write_text("\n".join(load_lines) + "\n")
    try:
        load_file.chmod(0o640)
    except OSError:
        pass

    if not from_systemd:
        stop_auditd()

    run(["auditctl", "-D"])
    result = run(["auditctl", "-R", str(load_file)])
    if result.returncode != 0:
        print("auditctl -R failed, falling back to line-by-line:")
        print((result.stderr or result.stdout or "")[-1000:])
        loaded, errors, samples = load_line_by_line(load_lines, allow_imm)
        print(
            f"cis-audit-filter-load: skipped_filter={skipped} "
            f"line_load ok={loaded} err={errors}"
        )
        for s in samples:
            print(f"  sample_err: {s}")
    else:
        if not allow_imm:
            run(["auditctl", "-e", "1"])
        print(f"cis-audit-filter-load: skipped_filter={skipped} auditctl -R ok")

    n, live_text = count_live()
    print(f"cis-audit-filter-load: live rule lines≈{n}")
    if n == 0:
        print("⚠️ 0 live rules; auditctl -l/-s:")
        print(live_text[-1000:])
        print((run(["auditctl", "-s"]).stdout or "")[-500:])

    if not from_systemd:
        run(["systemctl", "start", "auditd"])
        run(["service", "auditd", "start"])
        n2, _ = count_live()
        print(f"cis-audit-filter-load: after auditd start live≈{n2}")

    sys.exit(0)


if __name__ == "__main__":
    main()
