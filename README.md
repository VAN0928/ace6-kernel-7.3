# 一加 Ace 6 · Linux 7.3 内核移植

给一加 Ace 6（PLQ110 / ktm，骁龙 8 Elite / SM8750，ColorOS 17 / Android 17）
移植 Linux 7.3 LTS 内核的独立项目。参考已跑通的
[UserCrazyLove/op13_kernel_7.3](https://github.com/UserCrazyLove/op13_kernel_7.3)
（一加 13 / SM8750 的 ACK 7.3.11 移植）的方法论与公共补丁，但设备适配、
配置、模块清单与打包全部按 Ace 6 自己的原厂备份重做。

## 路线（与一加 13 7.3 移植一致）

| 部分 | 来源 |
| --- | --- |
| 核心内核 | Linux v7.3.11 合入 Google Android Common Kernel `android18-7.3-lts`（7.3.6，`eeb97cb`），`scripts/prepare_gki.sh` 用逐树哈希校验的可复现合并 |
| 厂商驱动 | OnePlusOSS 官方 `oneplus/sm8750_b_16.0.0_ace_6` 三个仓库（6.6.118 源码）：GKI common、msm-kernel、modules+devicetree，逐个移植到 7.3 |
| 设备树 | 沿用手机 `vendor_boot` / `dtbo` 里的原厂 DT（`qcom,sun`，dtbo #9 `ktm-g_mpc`） |
| 打包 | 7.3 `Image` + 适配后的厂商模块，做成 AnyKernel3 包（boot/vendor_boot/vendor_dlkm/system_dlkm）与 `boot.img` |

## 当前状态

- **M0（本次，GKI 层）**：ACK 7.3.6 + Linux 7.3.11 合并树准备脚本、
  GKI 构建脚本、CI（clang 22 / rustc 1.98.1 / bindgen 0.72.1）——
  目标产出 7.3.11 `Image`、`.config`、`Module.symvers`、GKI 模块包。
- M1：Ace 6 平台配置（SM8750 时钟 / pinctrl / interconnect / UFS / USB PHY /
  SMMU / remoteproc）进内核。
- M2：OnePlusOSS `ace_6` 驱动移植（SoC 基础 → UFS/USB → 显示 → 触摸 → 充电），
  按一加 13 的经验拆 `soc` / `media` / `vendor` / `audcam` 四个阶段。
- M3：打包（AnyKernel3 / boot.img）与真机首启，pstore / dmesg 逐项排错。

## 设备

| 项 | 值 |
| --- | --- |
| 型号 | 一加 Ace 6（PLQ110 / OP6113L1 / ktm） |
| SoC | SM8750（骁龙 8 Elite，DTS `qcom,sun`） |
| 系统 | ColorOS 17 / Android 17 |
| 原厂内核 | 6.6.118-android15-8 |
| 恢复环境 | OrangeFox（A/B，槽位 a） |
| 分区备份 | `C:\Users\Cms\Desktop\ace6-backup`（boot_a / init_boot_a / vendor_boot_a / dtbo_a / vbmeta_a / abl_a） |

## 构建

GitHub Actions 的 `ace6-gki-7.3` workflow（push 到 `main` 或手动触发）：
`fetch.sh` → `prepare_gki.sh` → `build_gki.sh`。产物在运行页 artifact：
`Image`、`config`、`Module.symvers`、`modules-gki-7311.tar.gz`、
`build-gki.log`。

本地需要 git、clang 22 / lld / llvm、Rust 1.98.1（带 `rust-src`）、
bindgen 0.72.1、pahole、bc/bison/flex 等内核依赖：

```sh
bash scripts/fetch.sh       # OnePlusOSS ace_6 源码 + mkbootimg
bash scripts/prepare_gki.sh # ACK 7.3.6 + Linux v7.3.11 -> src/common
bash scripts/build_gki.sh   # Image + 模块 -> dist/
```

## 风险

自定义内核刷机有变砖风险。刷机前确认当前系统下 boot、init_boot、
vendor_boot、vendor_dlkm、system_dlkm、vbmeta 等分区都已备份，并且
不要格式化 data。7.3 与原厂 6.6 的模块 ABI 不同，原厂 dlkm 里的 .ko
必须重新编译，不能直接 load。
