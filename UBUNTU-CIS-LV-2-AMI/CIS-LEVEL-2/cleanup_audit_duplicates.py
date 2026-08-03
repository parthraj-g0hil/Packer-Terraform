#!/usr/bin/env python3
"""Clean Hardening leftovers that collide with CIS 50-*.rules ownership."""
from pathlib import Path
import sys

SCOPE = Path("/etc/audit/rules.d/50-scope.rules")
HARDENING = Path("/etc/audit/rules.d/40-hardening-bulk.rules")
STALE_PACKAGE = Path("/etc/audit/rules.d/audit.rules")

# Keys/paths that CIS scripts own — strip from Hardening bulk
DROP_SUBSTRINGS = (
    "-k scope",
    "-k identity",
    "-k system-locale",
    "-k time-change",
    "-k logins",
    "-k session",
    "-k MAC-policy",
    "-k user_emulation",
    "-k access",
    "-k delete",
    "-k mounts",
    "-k perm_mod",
    "-k privileged",
    "-k kernel_modules",
    "-k sudo_log_file",
)


def main():
    # Package ships audit.rules inside rules.d — sorts after 99-finalize and starts with -D
    if STALE_PACKAGE.exists():
        STALE_PACKAGE.unlink()
        print(f"[OK] Removed stale {STALE_PACKAGE}")

    if HARDENING.exists():
        kept = []
        removed = 0
        for line in HARDENING.read_text(errors="replace").splitlines():
            s = line.strip()
            if any(x in s for x in DROP_SUBSTRINGS):
                removed += 1
                continue
            kept.append(line)
        HARDENING.write_text("\n".join(kept) + ("\n" if kept else ""))
        print(f"[OK] Stripped {removed} CIS-overlapping line(s) from {HARDENING.name}")

    if SCOPE.exists():
        # Ensure exact CIS-only content
        text = SCOPE.read_text(errors="replace")
        if "specialfiles" in text or len(text.splitlines()) > 5:
            SCOPE.write_text(
                "-w /etc/sudoers -p wa -k scope\n"
                "-w /etc/sudoers.d -p wa -k scope\n"
            )
            print(f"[OK] Reset {SCOPE} to CIS-only watches")
        else:
            print(f"ℹ️ {SCOPE} looks clean")

    print("[OK] audit cleanup done")


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        print(f"⚠️ cleanup skipped: {e}")
        sys.exit(0)
