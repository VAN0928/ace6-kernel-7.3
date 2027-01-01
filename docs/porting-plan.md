# Ace 6 Linux 7.3 移植路线

参考项目：[UserCrazyLove/op13_kernel_7.3](https://github.com/UserCrazyLove/op13_kernel_7.3)
（一加 13 / PJZ110，SM8750，ACK 7.3.11，已到 r5-fix3 可刷版）。Ace 6 与一加 13
同为 SM8750（sun）平台，因此 GKI 内核基线、ACK 补丁与大部分厂商驱动适配可以
复用其方法论，但设备专用部分（Ace 6 的 DT、面板 AA605、触摸 S3910、原厂
OnePlusOSS `ace_6` 驱动源码、模块清单）必须按 Ace 6 自己做。

## 源码基线

| 项 | 版本 / 提交 |
| --- | --- |
| Android Common Kernel | `android18-7.3-lts` @ `eeb97cb`（7.3.6 合入提交） |
| Linux stable | `v7.3.11` @ `5e357b1` |
| 合并结果 | 与一加 13 7.3.11 同一 GKI 基线树 `02acd9f4`（`prepare_gki.sh` 逐树哈希校验） |
| OnePlusOSS 驱动 | `oneplus/sm8750_b_16.0.0_ace_6`（common / msm-kernel / modules+DT，6.6.118 源码） |
| 工具链 | LLVM 22 + lld，Rust 1.98.1（rust-src），bindgen 0.72.1 |

## 阶段

### M0 — GKI 7.3.11 基线（已完成，2027-01-01）

Actions [run 53100476380](https://github.com/VAN0928/ace6-kernel-7.3/actions/runs/53100476380)
成功：`7.3.11-ace6`，`Image` 39,248,384 字节（ARM64 `ARMd`，sha256
`8501a1d2cdaf2496dac9cef6d4514730cd07998f488e92230ef3c68511b31fa4`），
241 个 GKI `.ko`，`Module.symvers` 与最终 `.config` 均已随 artifact 保存。
因 Ubuntu 24.04 的 pahole 1.25 低于 BTF 所需 1.26，BTF 自动关闭；其余校验项
（ARM64 4K、RUST、binder/ashmem rust、SM8750 时钟/pinctrl/interconnect、
SMMU、UFS、SCSI_UFS_QCOM、QCOM_SCM/SMEM/RPMH、DRM helpers、MEMCG_V1、
PSTORE_RAM 等）全部通过。本阶段产物只是 GKI 内核，不是可刷机包。

- `scripts/fetch.sh`：取 mkbootimg；`FETCH_VENDOR=1` 时取 OnePlusOSS 三仓库。
- `scripts/prepare_gki.sh`：复现 ACK 7.3.6 + Linux v7.3.11 的确定性合并，
  应用 `patches/7.3.11/merge.patch`（共享一加 13 的冲突消解）与 `icc.patch`，
  校验中间树 `e8f8d211` 与最终树 `02acd9f4`。
- `scripts/ace6_patch.py`：按需补 `GKI_HIDDEN_DRM_CONFIGS` 的 DRM selects、
  去掉 rustup 不认识的 Android-only rustc flags。
- `scripts/build_gki.sh`：`gki_defconfig` + `patches/7.3.11/gki.args` +
  `device/ace6/*.config` → `olddefconfig`，逐项校验配置存活，编译
  `Image` + 模块，产出 `dist/Image`、`dist/config`、`dist/Module.symvers`、
  `dist/modules-gki-7311.tar.gz`。
- GitHub Actions `ace6-gki-7.3`（`.github/workflows/build.yml`）。

### M1 — Ace 6 平台配置（进行中）

`device/ace6/base.config` 已声明 SM8750 基础平台（时钟、pinctrl、interconnect、
RPMH/SCM/SMEM、UFS、USB PHY、SMMU、remoteproc 等）。M0 配置通过后按 ACK 7.3
的 Kconfig 依赖逐项调通，再按原厂 `boot.load` 补齐第一阶段必需项（PMIC glink、
TSENS、LLCC、SMMU 等）。

已完成并在 CI 编译通过：

- GKI 启动兼容补丁 `patches/ace6/0001-gki-boot-compat.patch`（25 个文件，
  来自一加 13 7.3.11 移植里设备无关的部分）。
- `qcom,sun-*` compatible 别名 `patches/ace6/0002-sm8750-sun-compat.patch`
  （14 个上游 SM8750 驱动；Ace 6 原厂 DTS 取自 OnePlusOSS `ace_6` 分支的
  `ktm-24851` 设备树），与上面的启动兼容补丁一起由
  [run 53107974348](https://github.com/VAN0928/ace6-kernel-7.3/actions/runs/53107974348)
  构建通过（`7.3.11-ace6`，artifact `ace6-gki-7311-5`）。
  详见 [sm8750-sun-compat.md](sm8750-sun-compat.md)。

待办：adsp/cdsp/spss/soccp remoteproc 的 SM8750 数据、rpmhpd 与 qfprom、
USB/PHY 其余 compatible、真机启动日志验证。

### M2 — 厂商驱动移植

OnePlusOSS `ace_6` 三仓库（6.6.118）的源码在 7.3 上重新编译，沿用一加 13
项目的分阶段方式：

1. **SoC 基础**（时钟、pinctrl、interconnect、UFS、SMMU、remoteproc、
   PMIC/ADC、thermal）
2. **显示 / 媒体**（display-drivers、panel AA605、DSP、firmware）
3. **触摸**（`st,fts` SPI / S3910 / oplus_hbp_core / oplus_bsp_tp_notify）
4. **充电 / 电量**（oplus_chg_v2、gauge、ufcs）
5. **开机最小集**（其余第一阶段模块）

每个阶段：记录原厂模块清单 → 对照 OnePlusOSS 源码 → 逐个在 7.3 头文件/符号下
编译 → `modpost` 校验 → 生成 `modules.load`；不能编的模块必须显式记录原因，
不得静默缺失（一加 13 项目的 `no-source.txt` / `mods-drop.txt` 做法）。

### M3 — 打包与验证

- AnyKernel3 包：内核 `Image` + 7.3 编译出的模块；写入前校验分区空间与设备型号。
- 刷机前备份当前槽位全部分区（仅本地保存，不提交到仓库）。
- 首启用 pstore / console-ramoops 抓日志，按 `dmesg` 逐项排错。
- 原厂 6.6 模块不能加载到 7.3，必须全部重新编译。

## 风险

- 自定义内核刷机有变砖风险；务必先备份并保留 recovery。
- 7.3 与原厂 6.6 的 ABI、SELinux netlink、thermal DT 解析等差异会导致启动问题，
  需按一加 13 项目 `tools/prep_common.sh` 里的兼容补丁逐项处理。
- 除 GKI `Image` 外，所有厂商模块与刷机包在真机验证前都只是“构建候选”。
