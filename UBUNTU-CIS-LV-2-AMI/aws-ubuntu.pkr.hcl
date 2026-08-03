################################################################
packer {
  required_plugins {
    amazon = {
      version = ">= 1.2.8"
      source  = "github.com/hashicorp/amazon"
    }
  }
}
################################################################

variable "ubuntu_sudo_password" {
  type        = string
  # Must NOT contain the substring "ubuntu" (pam_pwquality rejects it)
  default     = "CisBreakGlass-2026!xK9"
  description = "Password for ubuntu sudo after CIS 5.2.4 (NOPASSWD removed). Rotate after launch."
  sensitive   = true
}

source "amazon-ebs" "ubuntu" {
  ami_name      = "Ubuntu-cis-lv2-${formatdate("YYYY-MM-DD-hhmm", timestamp())}"
  instance_type = "t4g.medium"
  region        = "us-east-1"

  # Pin source AMI (Ubuntu 24.04 arm64) instead of name filter
  source_ami = "ami-09f7444a9a9604198"

  ssh_username = "ubuntu"
  
  # Wait for cloud-init and device attachment
  pause_before_connecting = "30s"

  #  AMI tags here
  tags = {
    Name        = "Ubuntu-cis-lv2"
    Owner       = "parthraj"
  }

  # Volume sizes MUST stay unique and match scripts/filesystem.sh SIZE_TO_MOUNT.
  # filesystem.sh maps by GiB size (Nitro/Graviton renames sdb/sdc/... to nvme*).
  # Bare-minimum unique sizes for CIS partitions (gp3, billed per GiB-month).
  # Total extras: 36 GiB (was 44). Root stays 8 (Canonical AMI floor).

  # Root disk. Must match the source AMI's RootDeviceName (/dev/sda1 on Canonical
  # AMIs) or this adds a tenth volume instead of resizing root.
  launch_block_device_mappings {
    device_name           = "/dev/sda1"
    volume_size           = 8
    volume_type           = "gp3"
    delete_on_termination = true
  }

  # /var/log/audit → 1G (CIS separate mount; keep tiny)
  launch_block_device_mappings {
    device_name           = "/dev/sdg"
    volume_size           = 1
    volume_type           = "gp3"
    delete_on_termination = true
  }

  # /tmp → 2G
  launch_block_device_mappings {
    device_name           = "/dev/sdc"
    volume_size           = 2
    volume_type           = "gp3"
    delete_on_termination = true
  }

  # swap → 3G (t4g.medium has 4G RAM; small swap is enough for AMI)
  launch_block_device_mappings {
    device_name           = "/dev/sdi"
    volume_size           = 3
    volume_type           = "gp3"
    delete_on_termination = true
  }

  # /home → 4G
  launch_block_device_mappings {
    device_name           = "/dev/sdh"
    volume_size           = 4
    volume_type           = "gp3"
    delete_on_termination = true
  }

  # /var/log → 5G
  launch_block_device_mappings {
    device_name           = "/dev/sdd"
    volume_size           = 5
    volume_type           = "gp3"
    delete_on_termination = true
  }

  # /var/tmp → 6G
  launch_block_device_mappings {
    device_name           = "/dev/sde"
    volume_size           = 6
    volume_type           = "gp3"
    delete_on_termination = true
  }

  # /var → 7G (apt/cache; journals live on /var/log)
  launch_block_device_mappings {
    device_name           = "/dev/sdb"
    volume_size           = 7
    volume_type           = "gp3"
    delete_on_termination = true
  }

  # /usr → 8G (tight but OK for Ubuntu 24.04 + CIS pkgs; do not go below ~6)
  launch_block_device_mappings {
    device_name           = "/dev/sdf"
    volume_size           = 8
    volume_type           = "gp3"
    delete_on_termination = true
  }

}
################################################################################################

build {
  name    = "ubuntu"
  sources = ["source.amazon-ebs.ubuntu"]

  # cloud-init runs apt-daily and unattended-upgrades on first boot and holds the
  # dpkg lock, so wait it out before touching apt. Output is left visible on
  # purpose: redirecting to /dev/null makes provisioner failures undiagnosable.
  provisioner "shell" {
    execute_command = "sudo -E bash '{{ .Path }}'"
    inline = [
      "set -euxo pipefail",
      "export DEBIAN_FRONTEND=noninteractive",
      "cloud-init status --wait || true",
      "while fuser /var/lib/dpkg/lock-frontend >/dev/null 2>&1; do echo 'waiting for dpkg lock'; sleep 5; done",
      "apt-get update",
      "apt-get -y -o Dpkg::Options::=--force-confold upgrade",
      "apt-get -y -o Dpkg::Options::=--force-confold full-upgrade",
      "apt-get -y autoremove"
    ]
  }

  provisioner "shell" {
    execute_command = "sudo -E bash '{{ .Path }}'"
    scripts = [
      # General scripts
      "scripts/packages-lib.sh",
      "scripts/check-devices.sh",
      "scripts/wait-for-devices.sh",
      "scripts/filesystem.sh",
      "scripts/scm.sh",           
      "scripts/password-policy.sh",
      "scripts/disable-usb.sh",
      "scripts/grub.sh",
      "scripts/package-lock.sh",
      "scripts/CIS-fix.sh",
      "scripts/Hardening-Ubuntu-2024.sh",
      "scripts/ulimit.sh",
      "scripts/unwanted-users.sh",
      "scripts/version-hardening.sh",

      # CIS LEVEL 1 scripts
#      "CIS-LEVEL-1/update.sh",
      "CIS-LEVEL-1/1.1.1.9.sh",
      "CIS-LEVEL-1/1.3.1.2.sh",
      "CIS-LEVEL-1/1.4.1.sh",
      "CIS-LEVEL-1/2.3.2.1-2.sh",
      "CIS-LEVEL-1/2.4.1.8.sh",
      "CIS-LEVEL-1/3.3.2.sh",
      "CIS-LEVEL-1/3.3.6.sh",
      "CIS-LEVEL-1/3.3.7.sh",
      "CIS-LEVEL-1/3.3.8.sh",
      "CIS-LEVEL-1/3.3.9.sh",
#      "CIS-LEVEL-1/4.2.3.sh",
#      "CIS-LEVEL-1/4.2.4.sh",
      "CIS-LEVEL-1/4.2.1-3-6-7.sh",
#      "CIS-LEVEL-1/4.3.4.sh",
#      "CIS-LEVEL-1/4.3.5.sh",
#      "CIS-LEVEL-1/4.3.8.sh",
#      "CIS-LEVEL-1/4.3.10.sh",
#      "CIS-LEVEL-1/4.4.1.1.sh",
#      "CIS-LEVEL-1/4.4.2.2.sh",
      "CIS-LEVEL-1/5.2.7.sh",
      "CIS-LEVEL-1/5.3.2.2.sh",
      "CIS-LEVEL-1/5.3.2.4.sh",
      "CIS-LEVEL-1/5.3.3.1.1.sh",
      "CIS-LEVEL-1/5.3.3.1.2.sh",
      "CIS-LEVEL-1/5.3.3.2.1.sh",
      "CIS-LEVEL-1/5.3.3.2.2.sh",
      "CIS-LEVEL-1/5.3.3.2.4.sh",
      "CIS-LEVEL-1/5.3.3.2.5.sh",
      "CIS-LEVEL-1/5.3.3.2.8.sh",
      "CIS-LEVEL-1/5.3.3.3.1-2.sh",
      "CIS-LEVEL-1/5.3.3.3.sh",
      "CIS-LEVEL-1/5.3.3.4.1.sh",
      "CIS-LEVEL-1/5.4.3.2.sh",
      "CIS-LEVEL-1/6.1.4.1.sh",
      "CIS-LEVEL-1/6.3.1.sh",
      "CIS-LEVEL-1/6.3.2.sh",
      "CIS-LEVEL-1/7.1.12.sh",

    ]
  }


  # CIS LEVEL 2 — order matters:
  #   modules → AppArmor → GRUB audit → auditd.conf → audit rules → sanitize/load → perms → immutable → last
  # Do NOT put 6.2.3.20 early: -e 2 freezes rules and later scripts then fail.
  provisioner "shell" {
    execute_command = "sudo -E python3 '{{ .Path }}'"
    scripts = [
      # --- kernel modules ---
      "CIS-LEVEL-2/1.1.1.6.py",
      "CIS-LEVEL-2/1.1.1.8.py",
      "CIS-LEVEL-2/3.2.1.py",
      "CIS-LEVEL-2/3.2.2.py",
      "CIS-LEVEL-2/3.2.3.py",
      "CIS-LEVEL-2/3.2.4.py",

      # --- AppArmor enforce ---
      "CIS-LEVEL-2/1.3.1.4.py",

      # --- audit enabled early in boot (GRUB) ---
      "CIS-LEVEL-2/6.2.1.3.py",
      "CIS-LEVEL-2/6.2.1.4.py",

      # --- auditd.conf ---
      "CIS-LEVEL-2/6.2.2.2.py",
      "CIS-LEVEL-2/6.2.2.3.py",
      "CIS-LEVEL-2/6.2.2.4.py",

      # --- audit rules (all before immutable) ---
      "CIS-LEVEL-2/6.2.3.1.py",
      "CIS-LEVEL-2/6.2.3.2.py",
      "CIS-LEVEL-2/6.2.3.3.py",
      "CIS-LEVEL-2/6.2.3.4.py",
      "CIS-LEVEL-2/6.2.3.5.py",
      "CIS-LEVEL-2/6.2.3.6.py",
      "CIS-LEVEL-2/6.2.3.7.py",
      "CIS-LEVEL-2/6.2.3.8.py",
      "CIS-LEVEL-2/6.2.3.9.py",
      "CIS-LEVEL-2/6.2.3.10.py",
      "CIS-LEVEL-2/6.2.3.11.py",
      "CIS-LEVEL-2/6.2.3.12.py",
      "CIS-LEVEL-2/6.2.3.13.py",
      "CIS-LEVEL-2/6.2.3.14.py",
      "CIS-LEVEL-2/6.2.3.15.py",
      "CIS-LEVEL-2/6.2.3.16.py",
      "CIS-LEVEL-2/6.2.3.17.py",
      "CIS-LEVEL-2/6.2.3.18.py",
      "CIS-LEVEL-2/6.2.3.19.py",
    ]
  }

  # Filtered augenrules helper (Packer shell uploads one file; copy sibling first)
  provisioner "file" {
    source      = "CIS-LEVEL-2/cis-audit-filter-load.py"
    destination = "/tmp/cis-audit-filter-load.py"
  }

  provisioner "shell" {
    execute_command = "sudo -E python3 '{{ .Path }}'"
    scripts = [
      # --- install aarch64 filtered loader + prepare paths; keep rules.d CIS-exact ---
      "CIS-LEVEL-2/install-filtered-augenrules.py",

      # --- dedupe Hardening leftovers, then filtered load ---
      "CIS-LEVEL-2/cleanup_audit_duplicates.py",
      "CIS-LEVEL-2/sanitize-audit-rules.py",

      # --- permissions on audit configs (after rules exist) ---
      "CIS-LEVEL-2/6.2.4.5.py",

      # --- AIDE covers audit tools ---
      "CIS-LEVEL-2/6.3.3.py",

      # --- lock rules LAST among audit ---
      "CIS-LEVEL-2/6.2.3.20.py",

      # --- finisher ---
      "CIS-LEVEL-2/last.py"
    ]
  }

  # Finalizers that still need passwordless sudo (cloud-init NOPASSWD)
  provisioner "shell" {
    execute_command = "sudo -E bash '{{ .Path }}'"
    scripts = [
      "scripts/ensure-ufw.sh",            # 4.2.1 package present
      "CIS-LEVEL-1/6.3.2.sh",             # 6.3.2 after aide-common is installed
      "CIS-LEVEL-1/7.1.12.sh",            # unowned local FS (snap SSM removed)
      "scripts/ensure-ssm.sh",            # deb SSM agent + UFW IMDS/DNS for Inspector
      "scripts/cis-apparmor-final.sh",    # 1.3.1.4 after snap removal (snap profiles only)
      "CIS-LEVEL-1/6.1.4.1.sh",           # log perms after amazon/aide/chrony dirs exist
      "CIS-LEVEL-1/3.3.9.sh",             # re-assert log_martians + oneshot
      "scripts/ensure-ssm.sh",            # re-check agent while sudo still works
    ]
  }

  # CIS 5.2.4 MUST be last — after this, packer sudo provisioners cannot run
  provisioner "shell" {
    execute_command = "sudo -E bash '{{ .Path }}'"
    environment_vars = [
      "UBUNTU_SUDO_PASSWORD=${var.ubuntu_sudo_password}",
    ]
    scripts = ["scripts/remove-nopasswd.sh"]
  }
}


################################################################################################