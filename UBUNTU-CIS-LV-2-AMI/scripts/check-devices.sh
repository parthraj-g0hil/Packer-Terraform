#!/bin/bash
set -euo pipefail

echo "=========================================="
echo "🔍 Device Detection Debug Report"
echo "=========================================="
echo ""

echo "1️⃣  All Block Devices:"
echo "---"
lsblk -o NAME,SIZE,TYPE,MOUNTPOINT,FSTYPE
echo ""

echo "2️⃣  NVMe Devices:"
echo "---"
ls -la /dev/nvme* 2>/dev/null || echo "No NVMe devices found"
echo ""

echo "3️⃣  XVD Devices:"
echo "---"
ls -la /dev/xvd* 2>/dev/null || echo "No XVD devices found"
echo ""

echo "4️⃣  Non-root NVMe devices:"
echo "---"
ls -1 /dev/nvme*n1 2>/dev/null | grep -v nvme0n1 || echo "None found"
echo ""

echo "5️⃣  Device Count:"
echo "---"
nvme_count=$(ls -1 /dev/nvme*n1 2>/dev/null | grep -v nvme0n1 | wc -l)
echo "NVMe devices (excluding root): $nvme_count"
echo ""

echo "6️⃣  Detailed Block Device Info:"
echo "---"
lsblk -d -n -o NAME,SIZE,TYPE
echo ""

echo "7️⃣  EC2 Metadata - Block Device Mapping:"
echo "---"
TOKEN=$(curl -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600" 2>/dev/null)
curl -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/block-device-mapping/ 2>/dev/null || echo "Unable to fetch metadata"
echo ""

echo "=========================================="
echo "✅ Debug report complete"
echo "=========================================="