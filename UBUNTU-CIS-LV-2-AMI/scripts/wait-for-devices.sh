#!/bin/bash
set -euo pipefail

echo "⏳ Waiting for all EBS volumes to be attached..."

EXPECTED_DEVICES=8
MAX_WAIT=60  # seconds
WAIT_INTERVAL=2

elapsed=0
while [ $elapsed -lt $MAX_WAIT ]; do
  # Count non-root NVMe devices
  device_count=$(ls -1 /dev/nvme*n1 2>/dev/null | grep -v nvme0n1 | wc -l || echo 0)
  
  echo "   Found $device_count of $EXPECTED_DEVICES devices (${elapsed}s elapsed)"
  
  if [ "$device_count" -ge "$EXPECTED_DEVICES" ]; then
    echo "✅ All $EXPECTED_DEVICES devices are attached!"
    
    # Give udev a moment to finish
    sleep 2
    udevadm settle || true
    
    echo "📋 Final device list:"
    lsblk -d -o NAME,SIZE,TYPE | grep nvme
    exit 0
  fi
  
  sleep $WAIT_INTERVAL
  elapsed=$((elapsed + WAIT_INTERVAL))
done

echo "⚠️  Warning: Only found $device_count devices after ${MAX_WAIT}s"
echo "   Continuing anyway..."
exit 0