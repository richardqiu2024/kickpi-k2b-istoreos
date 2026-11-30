# KickPi K2B v1.1 — iStoreOS 云编译仓库（阶段一）

面向 **KickPi K2B v1.1（全志 Allwinner H618，2GB LPDDR4）** 的原生 **iStoreOS** 移植与 GitHub Actions 自动化云编译仓库。

- **源码基线**：[`istoreos/istoreos`](https://github.com/istoreos/istoreos) `istoreos-25.12` 分支（Linux 6.12 + U-Boot 2025.01）
- **当前阶段（Phase 1）**：TF 卡稳定启动 + 千兆有线网口 + 4 路 USB Host + TF/eMMC 存储 + iStore 应用商店 + 快捷向导 + Docker / Docker Compose / Dockerman

---

## 硬件实测参数（提取自 K2B v1.1 原厂镜像）

为避免直接套用其他 H618 板卡或 K2B V2.2（DDR3）参数导致无法开机或供电过压，本仓库的所有底层参数均已从 K2B v1.1 原厂 `boot0` 与设备树实测核对：

| 模块 | K2B v1.1 实测参数 | 对应配置 |
| --- | --- | --- |
| **SoC / 架构** | Allwinner H618 (`sun50i-h618`, Cortex-A53) | `sunxi/cortexa53` |
| **内存（DRAM）** | **LPDDR4 @ 792 MHz**（`dram_type=8`，Rayson 2GB 真机实测 2048 MiB） | `uboot/kickpi_k2b_defconfig`（`TPR6=0x48808080`, `TPR10=0x402f6663`, `TPR11=0x26262524`, `TPR12=0x100f100f` + 上游 `40c687ae/38080293` 容量探测补丁） |
| **PMIC 供电** | AXP1530 / AXP313A (`r_i2c @ 0x36`) | **`dcdc3 = 1.1V`（LPDDR4 专用，避开 Armbian 社区补丁 1.36V/1.5V 误配）** |
| **千兆有线网** | GMAC0 RGMII，`PI6` 低电平复位，`tx=700ps / rx=2300ps` | `dts/sun50i-h618-kickpi-k2b.dts`（避开 `PI16` 状态灯冲突，兼容 Realtek/Motorcomm PHY） |
| **USB 接口** | USB0–3（EHCI/OHCI 0–3 + USB OTG） | 全部启用，内置 USB 存储 / UAS / exFAT / NTFS3 / ext4 与 RTL8152/AX88179 USB 网卡驱动 |
| **存储介质** | `mmc0` TF 卡（`PF6` 检测）+ `mmc2` 8GB eMMC（HS200） | `mmc0` 启动，同时识别板载 eMMC |
| **状态指示灯** | 蓝色 LED（`PI16`） | 绑定 OpenWrt 启动 / 运行 / Failsafe 状态 |
| **调试串口** | `uart0`（`PH0/PH1`，`115200 8N1`） | 启动与排错日志输出 |

---

## 目录结构

```text
.
├── .github/workflows/build-istoreos-k2b.yml   # GitHub Actions 云编译工作流
├── config/k2b-istoreos.config                 # iStoreOS 种子配置（iStore + Docker + USB/存储）
├── dts/sun50i-h618-kickpi-k2b.dts             # 主线化 Linux 6.12 / U-Boot 2025.01 共用设备树
├── uboot/kickpi_k2b_defconfig                 # U-Boot 2025.01 K2B v1.1 LPDDR4 配置
├── patches/uboot/
│   └── 900-sunxi-h616-ths-and-dram-stability.patch  # H618 温控 THS + LPDDR4 探测稳定补丁
├── files/etc/uci-defaults/99-kickpi-k2b-init  # 首次启动主机名 / 可选自定义 IP 初始化
└── scripts/
    ├── diy-part1.sh                           # 注入 K2B 补丁、注册目标板卡、补全 mdadm/curl 与 feeds
    └── diy-part2.sh                           # 应用工作流可选参数（自定义 LAN IP / 根分区大小）
```

---

## 一、使用 GitHub Actions 云编译

1. 在 GitHub 上新建一个空仓库（如 `kickpi-k2b-istoreos`），将本目录推送上去：
   ```bash
   git init -b main
   git add .
   git commit -m "Initial KickPi K2B v1.1 iStoreOS port (Phase 1)"
   git remote add origin https://github.com/richardqiu2024/kickpi-k2b-istoreos.git
   git push -u origin main
   ```
2. 打开仓库页面 → **Settings → Actions → General → Workflow permissions**，确认勾选 **Read and write permissions**（用于自动发布 Release）。
3. 点击 **Actions → Build iStoreOS for KickPi K2B v1.1 → Run workflow**：
   - `lan_ip`：默认 `192.168.100.1`（如与你当前网段冲突，可改为例如 `192.168.31.2`）
   - `rootfs_size`：默认 `2048`（单位 MiB，建议 ≥ 1024）
   - `upload_release`：默认开启，编译完成后自动在 **Releases** 页面生成固件下载链接
4. 等待编译完成（首次全量约 60–90 分钟），在 **Releases** 或本次运行的 **Artifacts** 下载：
   - 推荐下载 **`*kickpi_k2b-squashfs-sdcard.img.gz`**（支持恢复出厂设置）或 **`*kickpi_k2b-ext4-sdcard.img.gz`**（整分区直接可写）。

---

## 二、烧录 TF 卡与首次启动

> ⚠️ 请务必使用**正品高速 TF 卡（≥ 8GB，推荐 16GB/32GB）**，切勿使用扩容卡或坏块卡。

### Linux 终端烧录示例
```bash
# 确认 TF 卡设备名（假设为 /dev/sdX，请用 lsblk 反复核对！）
lsblk -e 7

# 解压并写入整张卡
gunzip -c istoreos-*-sunxi-cortexa53-kickpi_k2b-squashfs-sdcard.img.gz | \
  sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
sync
```
Windows/macOS 也可直接使用 **balenaEtcher** 或 **Rufus** 直接选择 `.img.gz` 写入 TF 卡。

### 首次访问 iStoreOS
1. 将 TF 卡插入 KickPi K2B，**插上有线网线**，接通 5V Type-C 电源。
2. 等待约 30–60 秒（蓝色状态灯开始规律闪烁/常亮）。
3. 电脑直连网口或通过同网段设备访问：
   - **Web 后台**：`http://192.168.100.1`（或你自定义设置的 `lan_ip`）
   - **默认用户 / 密码**：`root` / `password`
4. 首次登录后建议在 **快捷向导（QuickStart）** 中配置为**旁路由模式**或**主路由模式**，并在磁盘/存储页面确认 TF 卡、USB 盘及板载 8GB eMMC 识别情况。

---

## 三、串口调试与常见微调（如首次点亮遇到问题）

接上 3.3V USB-TTL 串口（`115200 8N1`）即可看到完整启动日志：
- **U-Boot 卡在 DRAM**：核对 `uboot/kickpi_k2b_defconfig` 的 `TPR` 参数与你板卡批次（注意：本配置仅适用于 **LPDDR4 的 K2B v1.1**，不适用于 DDR3 的 K2B V2.2）。
- **能进系统但千兆网口链路不稳定 / 丢包**：微调 `dts/sun50i-h618-kickpi-k2b.dts` 中的 `allwinner,rx-delay-ps`（当前为原厂 `2300`，可尝试 `2000` 或 `1800`，步进 100ps）或检查 `mdio0` PHY 地址（`reg = <0>` 或 `<1>`）。
- **未插网线时想确认是否已启动**：可通过串口直接按回车进入 OpenWrt Shell，运行 `ip a`、`dmesg | grep -iE 'eth|phy|mmc|usb'` 查看状态。

---

## 四、后续路线（Phase 2 预留）

当前设备树已预留好 `mmc1`（SDIO Wi-Fi）与 `mmc2`（8GB eMMC）节点。阶段一在真机验证稳定后，后续只需增量添加：
1. **板载 AIC8800 SDIO Wi-Fi 驱动**：打包 `kmod-aic8800-sdio` + 原厂固件文件。
2. **写入板载 8GB eMMC**：增加一键写入 `mmcblk2`（eMMC）的脚本或专属镜像。
