#!/bin/bash
#
# diy-part2.sh - Run inside OpenWrt/iStoreOS tree AFTER feeds install & .config load,
#                BEFORE `make defconfig`.
#
# Optional environment variables (passed from GitHub Actions workflow_dispatch):
#   ROOTFS_SIZE  - Override CONFIG_TARGET_ROOTFS_PARTSIZE (in MiB, e.g. 2048)
#   LAN_IP       - Override default iStoreOS LAN IP (default: 192.168.100.1)

set -euo pipefail

if [ -n "${ROOTFS_SIZE:-}" ]; then
  if [[ "$ROOTFS_SIZE" =~ ^[0-9]+$ ]] && [ "$ROOTFS_SIZE" -ge 512 ]; then
    sed -i "s/^CONFIG_TARGET_ROOTFS_PARTSIZE=.*/CONFIG_TARGET_ROOTFS_PARTSIZE=${ROOTFS_SIZE}/" .config
    echo "[diy-part2] Set CONFIG_TARGET_ROOTFS_PARTSIZE=${ROOTFS_SIZE}"
  else
    echo "[diy-part2] ERROR: Invalid ROOTFS_SIZE='$ROOTFS_SIZE' (must be integer >= 512)" >&2
    exit 1
  fi
fi

if [ -n "${LAN_IP:-}" ] && [ "$LAN_IP" != "192.168.100.1" ]; then
  if [[ "$LAN_IP" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
    INIT_FILE="files/etc/uci-defaults/99-kickpi-k2b-init"
    if [ -f "$INIT_FILE" ]; then
      sed -i "s|^CUSTOM_LAN_IP=.*|CUSTOM_LAN_IP=\"${LAN_IP}\"|" "$INIT_FILE"
      echo "[diy-part2] Configured custom LAN IP: ${LAN_IP}"
    fi
  else
    echo "[diy-part2] ERROR: Invalid LAN_IP='$LAN_IP'" >&2
    exit 1
  fi
fi

echo "[diy-part2] Done."
