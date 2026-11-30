#!/bin/bash
#
# diy-part1.sh - Run inside OpenWrt/iStoreOS tree BEFORE feeds update/install.
#
# Responsibilities:
#   1. Inject KickPi K2B v1.1 Linux 6.12 DTS patch (arch/arm64/boot/dts/allwinner)
#   2. Inject KickPi K2B v1.1 U-Boot 2025.01 patches (THS/DRAM fixes + defconfig + DTS)
#   3. Register Device/kickpi_k2b in target/linux/sunxi/image/cortexa53.mk
#   4. Register U-Boot/kickpi_k2b in package/boot/uboot-sunxi/Makefile
#   5. Vendor mdadm and curl from OpenWrt 25.12 (required by quickstart & iStore)
#   6. Append official linkease feeds (luci-app-quickstart / nas-packages)
#   7. Patch gen_sunxi_sdcard_img.sh to create p3 (/overlay) with RESET000 magic
#   8. Patch package/kernel/aic8800 for AIC8801 (5449:0145) SDIO firmware & fw_path
#   9. Vendor luci-app-openclash from vernesong/OpenClash (with po2lmo build dep)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "[diy-part1] Repo root: $REPO_ROOT"
echo "[diy-part1] OpenWrt dir: $PWD"

# --- 1. Generate & install Linux 6.12 kernel patch for KickPi K2B v1.1 ---
KERNEL_PATCH_DIR="target/linux/sunxi/patches-6.12"
mkdir -p "$KERNEL_PATCH_DIR"

python3 - "$REPO_ROOT/dts/sun50i-h618-kickpi-k2b.dts" \
          "$KERNEL_PATCH_DIR/901-arm64-dts-allwinner-add-kickpi-k2b.patch" <<'PYEOF'
import sys

dts_path, out_path = sys.argv[1], sys.argv[2]
with open(dts_path, "r", encoding="utf-8") as f:
    dts_lines = f.read().splitlines()

n = len(dts_lines)
patch_lines = [
    "From: KickPi K2B iStoreOS Port",
    "Subject: [PATCH] arm64: dts: allwinner: add KickPi K2B v1.1 (H618 LPDDR4)",
    "",
    "--- a/arch/arm64/boot/dts/allwinner/Makefile",
    "+++ b/arch/arm64/boot/dts/allwinner/Makefile",
    "@@ -44,6 +44,7 @@",
    " dtb-$(CONFIG_ARCH_SUNXI) += sun50i-h616-bigtreetech-pi.dtb",
    " dtb-$(CONFIG_ARCH_SUNXI) += sun50i-h616-orangepi-zero2.dtb",
    " dtb-$(CONFIG_ARCH_SUNXI) += sun50i-h616-x96-mate.dtb",
    "+dtb-$(CONFIG_ARCH_SUNXI) += sun50i-h618-kickpi-k2b.dtb",
    " dtb-$(CONFIG_ARCH_SUNXI) += sun50i-h618-longanpi-3h.dtb",
    " dtb-$(CONFIG_ARCH_SUNXI) += sun50i-h618-orangepi-zero2w.dtb",
    " dtb-$(CONFIG_ARCH_SUNXI) += sun50i-h618-orangepi-zero3.dtb",
    "--- /dev/null",
    "+++ b/arch/arm64/boot/dts/allwinner/sun50i-h618-kickpi-k2b.dts",
    f"@@ -0,0 +1,{n} @@",
]
patch_lines.extend("+" + line for line in dts_lines)

with open(out_path, "w", encoding="utf-8", newline="\n") as f:
    f.write("\n".join(patch_lines) + "\n")
print(f"[diy-part1] Wrote kernel patch: {out_path} ({n} DTS lines)")
PYEOF

# --- 2. Install U-Boot 2025.01 patches for KickPi K2B v1.1 ---
UBOOT_PATCH_DIR="package/boot/uboot-sunxi/patches"
mkdir -p "$UBOOT_PATCH_DIR"

for p in "$REPO_ROOT"/patches/uboot/*.patch; do
  [ -f "$p" ] && cp "$p" "$UBOOT_PATCH_DIR/$(basename "$p")"
done

python3 - "$REPO_ROOT/uboot/kickpi_k2b_defconfig" \
          "$REPO_ROOT/dts/sun50i-h618-kickpi-k2b.dts" \
          "$UBOOT_PATCH_DIR/901-sunxi-add-kickpi-k2b-v1-support.patch" <<'PYEOF'
import sys

defconfig_path, dts_path, out_path = sys.argv[1], sys.argv[2], sys.argv[3]
with open(defconfig_path, "r", encoding="utf-8") as f:
    def_lines = f.read().splitlines()
with open(dts_path, "r", encoding="utf-8") as f:
    dts_lines = f.read().splitlines()

patch_lines = [
    "From: KickPi K2B iStoreOS Port",
    "Subject: [PATCH] sunxi: add KickPi K2B v1.1 (H618 LPDDR4) defconfig and DTS",
    "",
    "--- /dev/null",
    "+++ b/configs/kickpi_k2b_defconfig",
    f"@@ -0,0 +1,{len(def_lines)} @@",
]
patch_lines.extend("+" + line for line in def_lines)
patch_lines.extend([
    "--- /dev/null",
    "+++ b/dts/upstream/src/arm64/allwinner/sun50i-h618-kickpi-k2b.dts",
    f"@@ -0,0 +1,{len(dts_lines)} @@",
])
patch_lines.extend("+" + line for line in dts_lines)

with open(out_path, "w", encoding="utf-8", newline="\n") as f:
    f.write("\n".join(patch_lines) + "\n")
print(f"[diy-part1] Wrote U-Boot patch: {out_path} ({len(def_lines)} defconfig + {len(dts_lines)} DTS lines)")
PYEOF

# --- 3. Register Device/kickpi_k2b in target/linux/sunxi/image/cortexa53.mk ---
CORTEXA53_MK="target/linux/sunxi/image/cortexa53.mk"
if ! grep -q "Device/kickpi_k2b" "$CORTEXA53_MK"; then
cat >> "$CORTEXA53_MK" <<'EOF'

define Device/kickpi_k2b
  DEVICE_VENDOR := KickPi
  DEVICE_MODEL := K2B
  DEVICE_VARIANT := v1.1 (LPDDR4)
  DEVICE_PACKAGES := kmod-gpio-button-hotplug
  $(Device/sun50i-h618)
  SUNXI_DTS := $$(SUNXI_DTS_DIR)$$(SOC)-kickpi-k2b
endef
TARGET_DEVICES += kickpi_k2b
EOF
echo "[diy-part1] Registered Device/kickpi_k2b in $CORTEXA53_MK"
else
echo "[diy-part1] Device/kickpi_k2b already present in $CORTEXA53_MK"
fi

# --- 4. Register U-Boot/kickpi_k2b in package/boot/uboot-sunxi/Makefile ---
UBOOT_MK="package/boot/uboot-sunxi/Makefile"
python3 - "$UBOOT_MK" <<'PYEOF'
import sys

mk_path = sys.argv[1]
with open(mk_path, "r", encoding="utf-8") as f:
    content = f.read()

if "define U-Boot/kickpi_k2b" in content:
    print(f"[diy-part1] U-Boot/kickpi_k2b already present in {mk_path}")
    sys.exit(0)

anchor_def = """define U-Boot/orangepi_zero3
  BUILD_SUBTARGET:=cortexa53
  NAME:=Xunlong Orange Pi Zero3
  BUILD_DEVICES:=xunlong_orangepi-zero3
  DEPENDS:=+PACKAGE_u-boot-orangepi_zero3:trusted-firmware-a-sunxi-h616
  UENV:=h616
  ATF:=h616
endef"""

k2b_def = """define U-Boot/kickpi_k2b
  BUILD_SUBTARGET:=cortexa53
  NAME:=KickPi K2B v1.1 (H618)
  BUILD_DEVICES:=kickpi_k2b
  DEPENDS:=+PACKAGE_u-boot-kickpi_k2b:trusted-firmware-a-sunxi-h616
  UENV:=h616
  ATF:=h616
endef"""

assert anchor_def in content, "Could not locate U-Boot/orangepi_zero3 block in uboot-sunxi Makefile"
content = content.replace(anchor_def, anchor_def + "\n\n" + k2b_def, 1)

anchor_target = "\torangepi_zero3 \\"
assert anchor_target in content, "Could not locate orangepi_zero3 in UBOOT_TARGETS"
content = content.replace(anchor_target, "\tkickpi_k2b \\\n" + anchor_target, 1)

with open(mk_path, "w", encoding="utf-8", newline="\n") as f:
    f.write(content)
print(f"[diy-part1] Registered U-Boot/kickpi_k2b in {mk_path}")
PYEOF

# --- 5. Vendor mdadm (needed by quickstart) & curl (needed by iStore/OTA) ---
if [ ! -d "package/utils/mdadm" ]; then
  rm -rf /tmp/owrt-mdadm
  git clone --depth 1 --filter=blob:none --sparse -b openwrt-25.12 \
    https://github.com/openwrt/openwrt.git /tmp/owrt-mdadm
  git -C /tmp/owrt-mdadm sparse-checkout set package/utils/mdadm
  mkdir -p package/utils
  cp -r /tmp/owrt-mdadm/package/utils/mdadm package/utils/mdadm
  rm -rf /tmp/owrt-mdadm
  echo "[diy-part1] Vendored package/utils/mdadm from openwrt/openwrt (openwrt-25.12)"
fi

if [ ! -d "package/vendor/curl" ]; then
  rm -rf /tmp/owrt-curl
  git clone --depth 1 --filter=blob:none --sparse -b openwrt-25.12 \
    https://github.com/openwrt/packages.git /tmp/owrt-curl
  git -C /tmp/owrt-curl sparse-checkout set net/curl
  mkdir -p package/vendor
  cp -r /tmp/owrt-curl/net/curl package/vendor/curl
  rm -rf /tmp/owrt-curl
  echo "[diy-part1] Vendored package/vendor/curl from openwrt/packages (openwrt-25.12)"
fi

# --- 6. Append official linkease feeds (luci-app-quickstart) ---
if ! grep -q "linkease/nas-packages" feeds.conf.default; then
cat >> feeds.conf.default <<'EOF'
# iStoreOS quickstart & NAS packages
src-git nas https://github.com/linkease/nas-packages.git;master
src-git nasluci https://github.com/linkease/nas-packages-luci.git;main
EOF
echo "[diy-part1] Appended linkease nas & nasluci feeds"
fi

# --- 7. Patch gen_sunxi_sdcard_img.sh to add p3 (/overlay) with RESET000 ---
# iStoreOS istoreos-boot.sh mounts partition 3 (p3) as writable /overlay on squashfs
# images and auto-formats it as ext4 on first boot when sector 0 begins with "RESET000".
IMG_SCRIPT="target/linux/sunxi/image/gen_sunxi_sdcard_img.sh"
if ! grep -q "USERDATASIZE" "$IMG_SCRIPT"; then
python3 - "$IMG_SCRIPT" <<'PYEOF'
import sys

p = sys.argv[1]
with open(p, "r", encoding="utf-8") as f:
    content = f.read()

old_ptgen = 'set $(ptgen -o $OUTPUT -h $head -s $sect -l 1024 -t c -p ${BOOTFSSIZE}M -t 83 -p ${ROOTFSSIZE}M)'
new_ptgen = '''USERDATASIZE="2048"

set $(ptgen -o $OUTPUT -h $head -s $sect -l 1024 -t c -p ${BOOTFSSIZE}M -t 83 -p ${ROOTFSSIZE}M -t 83 -p ${USERDATASIZE}M)'''
assert old_ptgen in content, f"Could not find ptgen line in {p}"
content = content.replace(old_ptgen, new_ptgen, 1)

old_offsets = '''ROOTFSOFFSET="$(($3 / 512))"
ROOTFSSIZE="$(($4 / 512))"'''
new_offsets = '''ROOTFSOFFSET="$(($3 / 512))"
ROOTFSSIZE="$(($4 / 512))"
USERDATAOFFSET="$(($5 / 512))"'''
assert old_offsets in content, f"Could not find ROOTFSOFFSET lines in {p}"
content = content.replace(old_offsets, new_offsets, 1)

old_dd = 'dd bs=512 if="$ROOTFS" of="$OUTPUT" seek="$ROOTFSOFFSET" conv=notrunc'
new_dd = '''dd bs=512 if="$ROOTFS" of="$OUTPUT" seek="$ROOTFSOFFSET" conv=notrunc
echo "RESET000" | dd of="$OUTPUT" bs=512 seek="$USERDATAOFFSET" conv=notrunc,sync count=1'''
assert old_dd in content, f"Could not find ROOTFS dd line in {p}"
content = content.replace(old_dd, new_dd, 1)

with open(p, "w", encoding="utf-8", newline="\n") as f:
    f.write(content)
print(f"[diy-part1] Patched {p} to include p3 overlay partition with RESET000")
PYEOF
fi

# --- 8. Patch package/kernel/aic8800 for KickPi K2B v1.1 SDIO AIC8801 (5449:0145) ---
# Upstream istoreos aic8800s only copies fw/aic8800D80/*; K2B v1.1 has AIC8801
# (SDIO 5449:0145) which loads fmacfw.bin / fw_adid*.bin / fw_patch*.bin / aic_userconfig.txt
# from fw/aic8800/. Also populate aic_fw_path in SDIO fdrv so userconfig loads cleanly.
AIC_MK="package/kernel/aic8800/Makefile"
if [ -f "$AIC_MK" ] && ! grep -q "fw/aic8800/\*" "$AIC_MK"; then
python3 - "$AIC_MK" <<'PYEOF'
import sys

p = sys.argv[1]
with open(p, "r", encoding="utf-8") as f:
    content = f.read()

old_install = "\t$(CP) $(PKG_BUILD_DIR)/src/SDIO/driver_fw/fw/aic8800D80/* $(1)/lib/firmware/aic8800/sdio"
new_install = (
    "\t$(CP) $(PKG_BUILD_DIR)/src/SDIO/driver_fw/fw/aic8800/* $(1)/lib/firmware/aic8800/sdio\n"
    "\t$(CP) $(PKG_BUILD_DIR)/src/SDIO/driver_fw/fw/aic8800DC/* $(1)/lib/firmware/aic8800/sdio\n"
    "\t$(CP) $(PKG_BUILD_DIR)/src/SDIO/driver_fw/fw/aic8800D80/* $(1)/lib/firmware/aic8800/sdio"
)
assert old_install in content, f"Could not locate aic8800s install line in {p}"
content = content.replace(old_install, new_install, 1)

with open(p, "w", encoding="utf-8", newline="\n") as f:
    f.write(content)
print(f"[diy-part1] Patched {p} to install AIC8801/AIC8800DC/AIC8800D80 SDIO firmware")
PYEOF
fi

mkdir -p package/kernel/aic8800/patches
cat > package/kernel/aic8800/patches/090-sdio-init-fw-path.patch <<'EOF'
--- a/src/SDIO/driver_fw/driver/aic8800/aic8800_fdrv/rwnx_main.c
+++ b/src/SDIO/driver_fw/driver/aic8800/aic8800_fdrv/rwnx_main.c
@@ -5875,6 +5875,7 @@ int rwnx_cfg80211_init(struct rwnx_plat
 
 	memset(fw_path, 0, 200);
 	aicbsp_get_feature(&feature, fw_path);
+	memcpy(aic_fw_path, fw_path, sizeof(aic_fw_path));
 
 	get_random_bytes(&dflt_mac[4], 2);
 #ifdef CONFIG_POWER_LIMIT
EOF
echo "[diy-part1] Added package/kernel/aic8800/patches/090-sdio-init-fw-path.patch"

# --- 9. Vendor luci-app-openclash (vernesong/OpenClash) ---
if [ ! -d "package/vendor/luci-app-openclash" ]; then
  rm -rf /tmp/owrt-openclash
  git clone --depth 1 --filter=blob:none --sparse -b master \
    https://github.com/vernesong/OpenClash.git /tmp/owrt-openclash
  git -C /tmp/owrt-openclash sparse-checkout set luci-app-openclash
  mkdir -p package/vendor
  cp -r /tmp/owrt-openclash/luci-app-openclash package/vendor/luci-app-openclash
  rm -rf /tmp/owrt-openclash
  # Ensure luci-base/host (po2lmo) is always built before luci-app-openclash in parallel builds
  if ! grep -q "PKG_BUILD_DEPENDS:=luci-base/host" package/vendor/luci-app-openclash/Makefile; then
    sed -i '/^PKG_BUILD_DIR:=/a PKG_BUILD_DEPENDS:=luci-base/host' package/vendor/luci-app-openclash/Makefile
  fi
  echo "[diy-part1] Vendored package/vendor/luci-app-openclash from vernesong/OpenClash"
fi
