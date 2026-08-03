# Packer-Terraform — CIS-hardened Ubuntu Golden AMIs

This repository builds **AWS golden AMIs** for Ubuntu using [HashiCorp Packer](https://www.packer.io/). The main goal is a **CIS Benchmark–hardened** base image (currently Level 2 on **Graviton / ARM64**) that can pass **AWS Inspector** CIS scans and later host application stacks (e.g. Laravel/PHP).

If you are new here: start with **What we are building**, then **Repo layout**, then **How to build**.

---

## What we are building

| Item | Detail |
|------|--------|
| **Product** | Reusable EC2 AMI (golden image) |
| **OS** | Ubuntu 24.04 LTS (Noble) |
| **Arch** | **ARM64 / Graviton** (`t4g.medium`) |
| **Region** | `us-east-1` (see Packer `source` block) |
| **Hardening** | CIS Ubuntu Linux 24.04 Benchmark — **Level 1 + Level 2** remediations |
| **Validation** | AWS Inspector CIS Level 2 scans against a launched instance |
| **Tooling** | Packer Amazon EBS builder + shell/Python provisioners |

### Why Packer?

Packer launches a temporary EC2 instance from a source Ubuntu AMI, runs hardening scripts, then **snapshots** the result into a new AMI. Every new instance from that AMI starts already hardened—no snowflake servers.

### Why separate EBS volumes?

CIS expects dedicated mounts for paths like `/var`, `/tmp`, `/home`, `/usr`, `/var/log`, `/var/log/audit`, and swap, with specific mount options (`nodev`, `nosuid`, `noexec`, etc.). Packer attaches extra **gp3** volumes; `scripts/filesystem.sh` matches them by **unique GiB size** (Nitro renames devices unpredictably).

---

## Repo layout

```text
Packer-Terraform/
├── README.md                 ← you are here
├── packer-tutorial/          ← early Packer learning template (not production)
└── UBUNTU-CIS-LV-2-AMI/      ← active CIS Level 2 golden AMI project
    ├── aws-ubuntu.pkr.hcl    ← Packer template (source AMI, volumes, provisioners)
    ├── scripts/              ← base OS setup (filesystems, UFW, SSM, hardening helpers)
    ├── CIS-LEVEL-1/          ← CIS Level 1 remediations (mostly bash)
    ├── CIS-LEVEL-2/          ← CIS Level 2 remediations (AppArmor, auditd, modules, …)
    └── report/               ← AWS Inspector CIS export reports (xlsx/csv)
```

> **Note:** An older `UBUNTU-CIS-LV-1-AMI` folder may appear in history; the live work is **`UBUNTU-CIS-LV-2-AMI`**.

---

## High-level build flow

```text
Canonical Ubuntu 24.04 arm64 AMI
        │
        ▼
Packer launches t4g.medium + extra EBS volumes
        │
        ▼
Wait for cloud-init / apt locks
        │
        ▼
scripts/  → filesystems, packages, Hardening helpers
        │
        ▼
CIS-LEVEL-1/  → firewall, sysctl, PAM, AIDE timer, …
        │
        ▼
CIS-LEVEL-2/  → kernel modules, AppArmor, audit rules, AIDE tools
        │
        ▼
Finalizers → UFW, SSM agent, AppArmor cleanup, log perms
        │
        ▼
remove-nopasswd.sh (LAST) → CIS 5.2.4 (password required for sudo)
        │
        ▼
New AMI registered → launch instance → Inspector CIS scan
```

**Important:** `scripts/remove-nopasswd.sh` **must run last**. After it, Packer can no longer `sudo` without a password.

---

## Filesystem / EBS map (must stay unique)

`filesystem.sh` maps disks **by size in GiB**. Every extra volume size must be unique and match Packer:

| Size (GiB) | Mount |
|-----------:|--------|
| 8 | root `/` |
| 1 | `/var/log/audit` |
| 2 | `/tmp` |
| 3 | swap |
| 4 | `/home` |
| 5 | `/var/log` |
| 6 | `/var/tmp` |
| 7 | `/var` |
| 8 | `/usr` |

Extras total **36 GiB** (+ 8 GiB root). Launch templates / Terraform that attach data disks later must use the **same unique sizes**.

---

## Prerequisites

1. **HashiCorp Packer** ≥ 1.2.8 plugin support (not the ancient Snap Packer 1.0.0).
2. **AWS credentials** with rights to run EC2, create AMIs, and use your target VPC/subnet defaults.
3. Network access from the Packer builder instance to apt mirrors and (for SSM) AWS endpoints.

```bash
# Example auth (prefer IAM role / SSO over long-lived keys)
export AWS_ACCESS_KEY_ID="..."
export AWS_SECRET_ACCESS_KEY="..."
export AWS_DEFAULT_REGION="us-east-1"
```

---

## How to build (CIS Level 2 AMI)

```bash
cd UBUNTU-CIS-LV-2-AMI

packer init .
packer fmt .
packer validate .

# Optional: set sudo password for ubuntu (must NOT contain the substring "ubuntu")
packer build -var 'ubuntu_sudo_password=YourStrongPass!9x' .

# Or use the Packer variable default
packer build .
```

Build time is typically **~45–55 minutes** (AIDE init + many CIS scripts).

### After the build

1. Note the new AMI ID from Packer output (`ami-...`).
2. Launch an instance (Graviton) with:
   - IAM instance profile that allows **SSM** (for Session Manager + Inspector).
   - Matching extra EBS sizes if you rely on the CIS partition layout at runtime.
3. Log in as `ubuntu` (SSH key or SSM). Elevate with:
   ```bash
   sudo -i
   ```
   Use the password from `-var ubuntu_sudo_password` or the Packer default (`CisBreakGlass-2026!xK9`). **Rotate it.**
4. Confirm SSM agent is **Online**, then run an **AWS Inspector CIS Level 2** scan.
5. Drop the export under `UBUNTU-CIS-LV-2-AMI/report/` for tracking.

---

## Operational constraints (read before changing things)

| Topic | Why it matters |
|--------|----------------|
| **NOPASSWD removed** | CIS 5.2.4 — `ubuntu` must use a password for `sudo`. |
| **SSM agent** | Inspector CIS needs a healthy **deb** `amazon-ssm-agent`. Snap SSM was removed (AppArmor complain + unowned snap files). |
| **UFW deny outbound** | Must allow DNS **UDP/53**, HTTPS **443**, and **169.254.169.254** (IMDS) or SSM/Inspector break. |
| **Audit on aarch64** | CIS example rules include `arch=b32` / legacy syscalls (`open`, `chmod`, …). We keep CIS text on disk for Inspector greps and load a filtered set that aarch64 can actually apply. |
| **AppArmor** | Target is **0 profiles in complain mode** (SSM snap profiles are disabled/unloaded). |
| **Time sync** | **chrony** + Amazon Time Sync (`169.254.169.123`); `systemd-timesyncd` masked. |

---

## Directory deep-dive (`UBUNTU-CIS-LV-2-AMI`)

### `aws-ubuntu.pkr.hcl`

- Pins source AMI (`ami-09f7444a9a9604198` Ubuntu 24.04 arm64).
- Declares launch EBS mappings.
- Ordered provisioners: base scripts → CIS L1 → CIS L2 → finalizers → NOPASSWD last.

### `scripts/`

Examples:

- `filesystem.sh` — size-matched CIS mounts + swap  
- `Hardening-Ubuntu-2024.sh` — bulk hardening helpers  
- `ensure-ssm.sh` — install/start Amazon SSM agent (S3 `.deb` fallback)  
- `ensure-ufw.sh` / UFW CIS scripts — firewall with SSM-safe egress  
- `remove-nopasswd.sh` — CIS 5.2.4 + set `ubuntu` password  
- `cis-apparmor-final.sh` — clear remaining AppArmor complain profiles  

### `CIS-LEVEL-1/` / `CIS-LEVEL-2/`

Numbered scripts map to CIS recommendation IDs (e.g. `3.3.9`, `6.2.3.7`). Level 2 focuses on AppArmor enforce, auditd rules, kernel module blacklists, AIDE, etc.

### `report/`

Inspector CSV/XLSX exports used to track fail/pass deltas between AMI builds.

---

## Packer concepts (short refresher)

Useful if you are new to Packer (details also live in `packer-tutorial/`).

### `packer {}`

Declares required plugins (here: Amazon EBS builder).

### `source "amazon-ebs" "ubuntu"`

How to launch the builder instance (AMI, instance type, region, disks, SSH user).

### `build {}`

What to run on that instance (provisioners), then how to turn it into an AMI.

```bash
packer init .
packer validate .
packer build .
```

---

## Troubleshooting

| Symptom | Likely cause | What to check |
|---------|--------------|----------------|
| Packer fails on `sudo: a password is required` | Something ran **after** `remove-nopasswd.sh` | Keep NOPASSWD script last |
| `chpasswd` / BAD PASSWORD | Password contains `ubuntu` | Use a password without that substring |
| Inspector scan **FAILED / 0 checks** | SSM agent offline / IMDS blocked | `systemctl status amazon-ssm-agent`; UFW allow out to `169.254.169.254`, `53/udp`, `443/tcp` |
| `sudo` prompts forever | CIS 5.2.4 — expected | Use the AMI sudo password |
| Filesystem script: duplicate size / missing mount | EBS sizes not unique or out of sync | Align `aws-ubuntu.pkr.hcl` ↔ `filesystem.sh` |
| Audit rules almost empty live | aarch64 rejected a bad syscall mid-load | Filtered loader under `CIS-LEVEL-2/cis-audit-filter-load.py` |

---


