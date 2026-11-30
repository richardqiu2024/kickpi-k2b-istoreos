#!/bin/bash
#
# diy-part2.sh - Run inside OpenWrt/iStoreOS tree AFTER feeds install & .config load,
#                BEFORE `make defconfig`.
#
# Optional environment variables (passed from GitHub Actions workflow_dispatch):
#   OVERLAY_SIZE - Override p3 /overlay partition size in gen_sunxi_sdcard_img.sh (MiB, default 2048)
#   ROOTFS_SIZE  - Override CONFIG_TARGET_ROOTFS_PARTSIZE (p2 squashfs in MiB, default 256)
#   LAN_IP       - Override default iStoreOS LAN IP (default: 192.168.100.1)

set -euo pipefail

if [ -n "${OVERLAY_SIZE:-}" ]; then
  if [[ "$OVERLAY_SIZE" =~ ^[0-9]+$ ]] && [ "$OVERLAY_SIZE" -ge 512 ]; then
    IMG_SCRIPT="target/linux/sunxi/image/gen_sunxi_sdcard_img.sh"
    if [ -f "$IMG_SCRIPT" ]; then
      sed -i "s/^USERDATASIZE=.*/USERDATASIZE=\"${OVERLAY_SIZE}\"/" "$IMG_SCRIPT"
      echo "[diy-part2] Set p3 overlay USERDATASIZE=${OVERLAY_SIZE} MiB"
    fi
  else
    echo "[diy-part2] ERROR: Invalid OVERLAY_SIZE='$OVERLAY_SIZE' (must be integer >= 512)" >&2
    exit 1
  fi
fi

if [ -n "${ROOTFS_SIZE:-}" ]; then
  if [[ "$ROOTFS_SIZE" =~ ^[0-9]+$ ]] && [ "$ROOTFS_SIZE" -ge 256 ]; then
    sed -i "s/^CONFIG_TARGET_ROOTFS_PARTSIZE=.*/CONFIG_TARGET_ROOTFS_PARTSIZE=${ROOTFS_SIZE}/" .config
    echo "[diy-part2] Set CONFIG_TARGET_ROOTFS_PARTSIZE=${ROOTFS_SIZE}"
  else
    echo "[diy-part2] ERROR: Invalid ROOTFS_SIZE='$ROOTFS_SIZE' (must be integer >= 256)" >&2
    exit 1
  fi
fi

if [ -n "${LAN_IP:-}" ]; then
  if [[ "$LAN_IP" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
    INIT_FILE="files/etc/uci-defaults/99-kickpi-k2b-init"
    if [ -f "$INIT_FILE" ]; then
      sed -i "s|^CUSTOM_LAN_IP=.*|CUSTOM_LAN_IP=\"${LAN_IP}\"|" "$INIT_FILE"
      echo "[diy-part2] Configured LAN IP: ${LAN_IP}"
    fi
  else
    echo "[diy-part2] ERROR: Invalid LAN_IP='$LAN_IP'" >&2
    exit 1
  fi
fi

echo "[diy-part2] Done."
