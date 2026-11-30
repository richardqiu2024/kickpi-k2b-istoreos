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

cp "$REPO_ROOT/patches/uboot/900-sunxi-h616-ths-and-dram-stability.patch" \
   "$UBOOT_PATCH_DIR/900-sunxi-h616-ths-and-dram-stability.patch"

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
