# 一加 Ace 6 · Linux 7.3 内核移植

给一加 Ace 6（PLQ110 / ktm，骁龙 8 Elite / SM8750，ColorOS 17 / Android 17）
移植 Linux 7.3 LTS 内核的独立项目。参考已跑通的
[UserCrazyLove/op13_kernel_7.3](https://github.com/UserCrazyLove/op13_kernel_7.3)
（一加 13 / SM8750 的 ACK 7.3.11 移植）的方法论与公共补丁，但设备适配、
配置、模块清单与打包全部按 Ace 6 自己的原厂设备树与模块清单重做。

## 路线（与一加 13 7.3 移植一致）

| 部分 | 来源 |
| --- | --- |
| 核心内核 | Linux v7.3.11 合入 Google Android Common Kernel `android18-7.3-lts`（7.3.6，`eeb97cb`），`scripts/prepare_gki.sh` 用逐树哈希校验的可复现合并 |
| 厂商驱动 | OnePlusOSS 官方 `oneplus/sm8750_b_16.0.0_ace_6` 三个仓库（6.6.118 源码）：GKI common、msm-kernel、modules+devicetree，逐个移植到 7.3 |
| 设备树 | 沿用手机 `vendor_boot` / `dtbo` 里的原厂 DT（`qcom,sun`，dtbo #9 `ktm-g_mpc`） |
| 打包 | 7.3 `Image` + 适配后的厂商模块，做成 AnyKernel3 包（boot/vendor_boot/vendor_dlkm/system_dlkm）与 `boot.img` |

## 当前状态

- **M0（已完成，2027-01-01，[run 53100476380](https://github.com/VAN0928/ace6-kernel-7.3/actions/runs/53100476380)）**：
  ACK 7.3.6 + Linux 7.3.11 确定性合并、Ace 6 基础平台配置进入 GKI，
  CI（clang 22.1.8 / Rust 1.98.1 / bindgen 0.72.1）构建出
  **`7.3.11-ace6`**：`Image` 39,248,384 字节（ARM64 `ARMd`），
  `Module.symvers`，241 个 GKI `.ko`。产物在 Actions artifact
  `ace6-gki-7311-2`。**目前只有 GKI 内核与 GKI 模块，不含厂商驱动，
  还不能刷机启动。**
- **M1（进行中，GKI 侧已完成两项）**：
  1. `patches/ace6/0001-gki-boot-compat.patch`：从一加 13 7.3.11 移植的
     25 个文件设备无关兼容补丁（SELinux netlink、thermal 无传感器 zone 跳过、
     模块加载容错 `ace6_modload_tolerate=1`、SM8750 时钟 boot-hold、
     remoteproc 固件重试、walt→schedutil 降级、SDE 面板 GPIO 等），
     已由 [run 53105240705](https://github.com/VAN0928/ace6-kernel-7.3/actions/runs/53105240705) 构建通过。
  2. `patches/ace6/0002-sm8750-sun-compat.patch`：根据 OnePlusOSS `ace_6`
     原厂 DTS 核对后，给 14 个上游 SM8750 驱动追加 `qcom,sun-*`
     compatible 别名（gcc/camcc/dispcc/gpucc/videocc/tcsrcc/gxclkctl/
     cambistmclkcc/rpmh-clk、tlmm、14 个 interconnect、UFS QMP PHY、
     LLCC、modem remoteproc），详见 [docs/sm8750-sun-compat.md](docs/sm8750-sun-compat.md)；
     已由 [run 53107974348](https://github.com/VAN0928/ace6-kernel-7.3/actions/runs/53107974348)
     构建通过（产物 artifact `ace6-gki-7311-5`）。
  仍需做：adsp/cdsp remoteproc、rpmhpd、qfprom 等别名/数据核对；
  以上都只经过编译验证，尚未上真机。
- M2：OnePlusOSS `ace_6` 驱动移植（SoC 基础 → UFS/USB → 显示 → 触摸 → 充电），
  按一加 13 的经验拆 `soc` / `media` / `vendor` / `audcam` 四个阶段。
  **已开始并有首批编译产物**：[run 53314722913](https://github.com/VAN0928/ace6-kernel-7.3/actions/runs/53314722913)
  在 `7.3.11-ace6` 上累计编出约 20 个厂商模块：触摸栈 4 个（HBP 核心、S3910、
  触摸通知、面板通知）、`ufcs_class.ko`、充电主模块 **`oplus_chg_v2.ko`（19 MB）**，
  bootmode / projectinfo / device_info / cmdline_parser 等 10 个依赖模块，以及
  显示模块 **`msm_drm.ko`（35 MB，已通过 KBUILD_EXTRA_SYMBOLS 依赖真实
  `msm_ext_display.ko` 和 `sync_fence.ko`，`depends=msm_ext_display,sync_fence`）**、真实的
  **`msm_ext_display.ko`（235 KB，mm-drivers）** 和真实的 **`sync_fence.ko`**
  （mm-drivers，`CONFIG_QCOM_SPEC_SYNC`，已适配 7.3 dma_fence API）
  （artifact `ace6-gki-7311-69` 的
  `dist/vendor-probe/`）。只经过编译/modpost/vermagic 校验，未做 insmod 或真机测试，
  也还不能触摸；`msm_drm.ko` 目前为打通 7.3 编译/modpost 使用了大量探测桩
  （HDCP/ADFR/OFP/TEE/HW-fence 等私有接口并非真实实现），不能当作可用显示驱动。
  详见 [docs/m2-progress.md](docs/m2-progress.md)。
- **M1 补充**：USB 驱动别名已加入 `0002-sm8750-sun-compat.patch`
  （`qcom,dwc-usb3-msm`、`qcom,usb-m31-eusb2-phy`、`qcom,usb-ssphy-qmp-dp-combo`），
  `base.config` 增加了 `CONFIG_PHY_QCOM_M31_EUSB=y`，已由
  [run 53126600620](https://github.com/VAN0928/ace6-kernel-7.3/actions/runs/53126600620)
  编译验证（`7.3.11-ace6`）。USB 实际功能仍需真机验证。
- **M3 真机试启动镜像（仅供试启动）**：[run 53314722913](https://github.com/VAN0928/ace6-kernel-7.3/actions/runs/53314722913)
  已用 AOSP mkbootimg 产出 header v4 的 `dist/ace6-boot-test/boot.img`
  （artifact `ace6-gki-7311-69`，kernel 39,391,744 字节、无 ramdisk、无签名、
  cmdline 含 `ace6_hold_reboot=1 ace6_ramoops=0x880000000,0x240000`，把 ramoops
  固定到 recovery 报告的原厂 6.6 地址以跨内核读日志；另附 `boot-auto.img` 与
  `boot-88000000.img` 两个 ramoops 地址诊断变体）；补丁 `0003`/`0005` 负责
  `qcom,ramoops` 节点绑定与地址覆盖。
  **这不是可用系统**，刷机步骤、抓日志与回滚见 [docs/boot-test.md](docs/boot-test.md)。
- GKI 机型的厂商模块不在 `boot.img`，而在 `vendor_boot`（第一阶段）与
  `vendor_dlkm`（第二阶段）；原厂 `vendor_boot` 结构与后续 7.3 模块打包计划见
  [docs/vendor-boot-packaging.md](docs/vendor-boot-packaging.md)。
- M3：打包（AnyKernel3 / boot.img）与真机首启，pstore / dmesg 逐项排错。

路线细节见 [docs/porting-plan.md](docs/porting-plan.md)。

## 设备

| 项 | 值 |
| --- | --- |
| 型号 | 一加 Ace 6（PLQ110 / OP6113L1 / ktm） |
| SoC | SM8750（骁龙 8 Elite，DTS `qcom,sun`） |
| 系统 | ColorOS 17 / Android 17 |
| 原厂内核 | 6.6.118-android15-8 |
| 恢复环境 | OrangeFox（A/B，槽位 a） |

## 构建

GitHub Actions 的 `ace6-gki-7.3` workflow（push 到 `main` 或手动触发）：
`fetch.sh` → `prepare_gki.sh` → `build_gki.sh`。产物在运行页 artifact：
`Image`、`config`、`Module.symvers`、`modules-gki-7311.tar.gz`、
`build-gki.log`。

本地需要 git、clang 22 / lld / llvm、Rust 1.98.1（带 `rust-src`）、
bindgen 0.72.1、pahole、bc/bison/flex 等内核依赖：

```sh
bash scripts/fetch.sh       # mkbootimg（FETCH_VENDOR=1 时另取 OnePlusOSS ace_6 三仓库）
bash scripts/prepare_gki.sh # ACK 7.3.6 + Linux v7.3.11 -> src/common
bash scripts/build_gki.sh   # Image + 模块 -> dist/
```

CI 使用 Ubuntu 24.04 的 pahole 1.25（低于 BTF 需要的 1.26），因此构建脚本
自动关掉了 `DEBUG_INFO_BTF`；其余校验项全部通过。GKI 模块是内建 GKI 驱动，
不含 OnePlusOSS 厂商模块。

## 风险

自定义内核刷机有变砖风险。刷机前确认当前系统下 boot、init_boot、
vendor_boot、vendor_dlkm、system_dlkm、vbmeta 等分区都已备份，并且
不要格式化 data。7.3 与原厂 6.6 的模块 ABI 不同，原厂 dlkm 里的 .ko
必须重新编译，不能直接 load。
