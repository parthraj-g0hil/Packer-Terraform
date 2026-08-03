#!/bin/bash
set -euo pipefail

LOGFILE="/root/setup_disk_setup.log"
exec > >(tee -a "$LOGFILE") 2>&1

echo "=========================================="
echo "🔧 Starting filesystem + swap setup (size-matched EBS)"
echo "=========================================="

# Unique sizes (GiB). Match by SIZE, not NVMe name order.
# Must stay in sync with aws-ubuntu.pkr.hcl launch_block_device_mappings.
# Bare-minimum map: 1+2+3+4+5+6+7+8 = 36 GiB extras (+ 8 GiB root).
declare -A SIZE_TO_MOUNT=(
  [1]="/var/log/audit"
  [2]="/tmp"
  [3]="swap"
  [4]="/home"
  [5]="/var/log"
  [6]="/var/tmp"
  [7]="/var"
  [8]="/usr"
)

# Nested mounts: parent before child
declare -a MOUNT_ORDER=(
  "/var"
  "/tmp"
  "/var/log"
  "/var/tmp"
  "/usr"
  "/var/log/audit"
  "/home"
  "swap"
)

declare -A MOUNT_OPTIONS=(
  ["/home"]="nodev,nosuid"
  ["/var"]="nodev,nosuid"
  ["/tmp"]="nodev,nosuid,noexec"
  ["/var/tmp"]="nodev,nosuid,noexec"
  ["/var/log"]="defaults,rw,nosuid,nodev,noexec,relatime"
  ["/var/log/audit"]="nodev,noexec,nosuid"
  ["/usr"]="nodev"
)

# --- helpers ---

root_disk() {
  # Resolve the whole disk backing /. Nitro does not guarantee the root volume
  # is nvme0n1, and the root disk here is the same size as the /var volume.
  local src
  src=$(findmnt -n -o SOURCE / | sed 's/\[.*\]//')
  lsblk -no PKNAME "$src" 2>/dev/null | head -1
}

list_extra_disks() {
  local root_dev name
  root_dev=$(root_disk)

  if [ -z "$root_dev" ]; then
    echo "Unable to determine root disk — refusing to continue" >&2
    exit 1
  fi

  while read -r name; do
    [ "$name" = "$root_dev" ] && continue
    echo "/dev/$name"
  done < <(lsblk -d -n -o NAME,TYPE | awk '$2 == "disk" { print $1 }')
}

disk_size_gib() {
  # SIZE from lsblk is like "8G" or "7.3G"; round to nearest whole GiB for matching.
  local size_raw
  size_raw=$(lsblk -d -n -b -o SIZE "$1" 2>/dev/null || echo 0)
  # Convert bytes → GiB, nearest integer
  awk -v b="$size_raw" 'BEGIN { printf "%d", int((b / 1073741824) + 0.5) }'
}

echo "🔍 Block devices:"
lsblk -d -o NAME,SIZE,TYPE,MODEL || true
echo ""

mapfile -t EXTRA_DISKS < <(list_extra_disks)

if [ "${#EXTRA_DISKS[@]}" -eq 0 ]; then
  echo "⚠️  No additional block devices found — skipping filesystem setup."
  exit 0
fi

echo "📦 Extra disks found (${#EXTRA_DISKS[@]}):"
for d in "${EXTRA_DISKS[@]}"; do
  echo "   $d  ($(disk_size_gib "$d")G)"
done
echo ""

# Build mount → device map by unique size
declare -A MOUNT_TO_DEVICE=()
declare -A USED_DEVICES=()

for disk in "${EXTRA_DISKS[@]}"; do
  gib=$(disk_size_gib "$disk")
  mount_point="${SIZE_TO_MOUNT[$gib]:-}"

  if [ -z "$mount_point" ]; then
    echo "⚠️  No mount mapping for ${disk} (${gib}G) — leaving unused"
    continue
  fi

  if [ -n "${MOUNT_TO_DEVICE[$mount_point]:-}" ]; then
    echo "❌ Duplicate size ${gib}G: ${MOUNT_TO_DEVICE[$mount_point]} and $disk"
    echo "   Each volume size must be unique for size-based matching."
    exit 1
  fi

  MOUNT_TO_DEVICE["$mount_point"]="$disk"
  USED_DEVICES["$disk"]=1
  echo "✓ Matched ${gib}G → ${mount_point} ($disk)"
done

echo ""
echo "📋 Final mapping:"
echo "=========================================="
missing=0
for dir in "${MOUNT_ORDER[@]}"; do
  if [ -n "${MOUNT_TO_DEVICE[$dir]:-}" ]; then
    echo "   ${MOUNT_TO_DEVICE[$dir]} → ${dir}"
  else
    echo "   ❌ MISSING device for ${dir}"
    missing=1
  fi
done
echo "=========================================="

if [ "$missing" -eq 1 ]; then
  echo "❌ Not all required volumes were matched by size."
  echo "   Expected GiB sizes: ${!SIZE_TO_MOUNT[*]}"
  exit 1
fi

# Soft warning: /usr on a tiny disk often fails on Ubuntu
usr_dev="${MOUNT_TO_DEVICE[/usr]}"
usr_gib=$(disk_size_gib "$usr_dev")
usr_used_gib=$(du -sx -B1G /usr 2>/dev/null | awk '{print $1}')
if [ "${usr_used_gib:-0}" -ge "$usr_gib" ]; then
  echo "❌ /usr currently uses ~${usr_used_gib}G but target disk is only ${usr_gib}G"
  echo "   Enlarge the /usr volume before continuing."
  exit 1
fi
if [ "$usr_gib" -lt 6 ]; then
  echo "⚠️  /usr disk is ${usr_gib}G — may be too small after apt/CIS packages (prefer ≥8G)."
fi

mkdir -p /var/log/audit /var/tmp

# --- process mounts ---

for dir in "${MOUNT_ORDER[@]}"; do
  device="${MOUNT_TO_DEVICE[$dir]}"

  echo ""
  echo "=========================================="
  echo "Processing: $dir → $device ($(disk_size_gib "$device")G)"
  echo "=========================================="

  if [ ! -b "$device" ]; then
    echo "❌ Device $device not found"
    exit 1
  fi

  label_name=$(echo "$dir" | sed 's|/|_|g; s|^_||')
  temp_mount="/mnt/$label_name"

  if [[ "$dir" == "swap" ]]; then
    echo "🌀 Setting up swap on $device"
    if blkid "$device" 2>/dev/null | grep -q 'TYPE="swap"'; then
      echo "✓ Already formatted as swap"
    else
      wipefs -a "$device" >/dev/null 2>&1 || true
      mkswap -L "$label_name" "$device"
    fi

    swapon "$device" 2>/dev/null || echo "⚠️  Swap already active or failed to enable"

    uuid=$(blkid -s UUID -o value "$device")
    if ! grep -q "$uuid" /etc/fstab 2>/dev/null; then
      echo "UUID=$uuid none swap sw,nofail 0 0" >> /etc/fstab
    fi

    sysctl -w vm.swappiness=40
    if grep -q "^vm.swappiness" /etc/sysctl.conf 2>/dev/null; then
      sed -i 's/^vm.swappiness=.*/vm.swappiness=40/' /etc/sysctl.conf
    else
      echo "vm.swappiness=40" >> /etc/sysctl.conf
    fi

    echo "✅ Swap configured on $device"
    continue
  fi

  mount_opts="${MOUNT_OPTIONS[$dir]:-defaults}"
  fs_type=$(blkid -s TYPE -o value "$device" 2>/dev/null || echo "none")

  if [[ "$fs_type" != "ext4" ]]; then
    echo "🌀 Formatting $device as ext4..."
    wipefs -a "$device" >/dev/null 2>&1 || true
    mkfs.ext4 -F -L "$label_name" "$device"
  else
    echo "✓ ext4 exists, relabeling..."
    e2label "$device" "$label_name" 2>/dev/null || true
  fi

  mkdir -p "$temp_mount"
  if ! mount "$device" "$temp_mount"; then
    echo "❌ Failed to mount $device → $temp_mount"
    exit 1
  fi

  if [ -d "$dir" ]; then
    data_count=$(find "$dir" -maxdepth 1 -mindepth 1 2>/dev/null | wc -l)
    if [ "$data_count" -gt 0 ]; then
      echo "📋 Copying existing data from $dir ($data_count top-level items)..."
      if command -v rsync >/dev/null 2>&1; then
        rsync -aHAX --info=progress2 "$dir/" "$temp_mount/"
      else
        cp -a "$dir/." "$temp_mount/"
      fi
    else
      echo "ℹ️  $dir is empty"
    fi
  fi

  umount "$temp_mount"
  rmdir "$temp_mount" 2>/dev/null || true

  # If already mounted at target, remount; else mount fresh
  if findmnt -n "$dir" >/dev/null 2>&1; then
    echo "ℹ️  $dir already mounted — remounting with options"
    umount "$dir" || { echo "❌ Cannot unmount $dir"; exit 1; }
  fi

  mkdir -p "$dir"
  if ! mount -o "$mount_opts" "$device" "$dir"; then
    echo "❌ Failed to mount $device → $dir"
    exit 1
  fi

  uuid=$(blkid -s UUID -o value "$device")
  if ! grep -q "$uuid" /etc/fstab 2>/dev/null; then
    echo "UUID=$uuid $dir ext4 $mount_opts 0 2" >> /etc/fstab
  fi

  echo "✅ $dir mounted on $device"
done

echo ""
echo "=========================================="
echo "✅ Filesystem + swap setup complete"
echo "=========================================="
echo ""
df -hT | grep -E 'Filesystem|/(var|tmp|usr|home)(/|$)' || df -hT
echo ""
swapon --show || true
free -h
echo ""
echo "📄 fstab:"
grep -E 'UUID=.*(/(var|tmp|usr|home)|swap)|swap' /etc/fstab | grep -v '^#' || true
echo ""
echo "📝 Log: $LOGFILE"
