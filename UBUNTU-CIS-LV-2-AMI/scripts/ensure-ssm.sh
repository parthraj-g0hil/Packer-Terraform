#!/bin/bash
# Ensure AWS SSM agent works (Inspector CIS + Session Manager require it)
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

ARCH=$(dpkg --print-architecture) # arm64 | amd64
case "$ARCH" in
  arm64) SSM_DEB_ARCH=arm64 ;;
  amd64) SSM_DEB_ARCH=amd64 ;;
  *)     SSM_DEB_ARCH=arm64 ;;
esac

echo "Ensuring amazon-ssm-agent (${SSM_DEB_ARCH})..."

# Prefer deb agent (avoids snap AppArmor complain profiles)
if command -v snap >/dev/null 2>&1; then
  snap stop amazon-ssm-agent 2>/dev/null || true
  snap remove amazon-ssm-agent 2>/dev/null || true
fi

install_deb_from_s3() {
  local url="https://s3.amazonaws.com/ec2-downloads-windows/SSMAgent/latest/debian_${SSM_DEB_ARCH}/amazon-ssm-agent.deb"
  local deb="/tmp/amazon-ssm-agent.deb"
  echo "Downloading $url"
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL -o "$deb" "$url"
  else
    wget -q -O "$deb" "$url"
  fi
  dpkg -i "$deb" || apt-get install -f -y
  rm -f "$deb"
}

if ! dpkg-query -W -f='${Status}' amazon-ssm-agent 2>/dev/null | grep -q 'ok installed'; then
  apt-get update -y || true
  if ! apt-get install -y amazon-ssm-agent; then
    install_deb_from_s3
  fi
fi

# UFW: SSM needs DNS(UDP), HTTPS, and link-local IMDS for instance role creds
if command -v ufw >/dev/null 2>&1; then
  ufw allow out 53/udp comment 'DNS UDP for SSM' >/dev/null 2>&1 || true
  ufw allow out 53/tcp comment 'DNS TCP for SSM' >/dev/null 2>&1 || true
  ufw allow out 443/tcp comment 'HTTPS for SSM endpoints' >/dev/null 2>&1 || true
  ufw allow out 80/tcp comment 'HTTP for package/IMDS fallback' >/dev/null 2>&1 || true
  # Instance metadata (IMDS) — required for IAM role used by SSM agent
  ufw allow out to 169.254.169.254 comment 'AWS IMDS' >/dev/null 2>&1 || true
  ufw allow out to 169.254.0.0/16 comment 'AWS link-local' >/dev/null 2>&1 || true
  ufw reload >/dev/null 2>&1 || true
fi

systemctl unmask amazon-ssm-agent 2>/dev/null || true
systemctl enable amazon-ssm-agent
systemctl restart amazon-ssm-agent
sleep 2
systemctl --no-pager --full status amazon-ssm-agent || true

if systemctl is-active --quiet amazon-ssm-agent; then
  echo "✅ amazon-ssm-agent is active"
else
  echo "❌ amazon-ssm-agent failed to start"
  journalctl -u amazon-ssm-agent -n 40 --no-pager || true
  exit 1
fi
