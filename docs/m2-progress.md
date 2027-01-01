# M2 厂商驱动试编记录（OnePlusOSS ace_6）

## 当前结果（2026-01-01，run 53117887425，artifact ace6-gki-7311-12）

在 `7.3.11-ace6` GKI 上已**编译出 4 个厂商模块**（只验证了编译 + modpost，
尚未做 modinfo/insmod/真机测试）：

| 模块 | 来源 | 大小 | 说明 |
| --- | --- | --- | --- |
| `oplus_hbp_core.ko` | `vendor/oplus/kernel/tp/hbp/hbp` | 2.2 MB | HBP 触摸公共核心；试编时跳过 `chips/` 子目录（S3910 等芯片驱动另做） |
| `oplus_bsp_tp_notify.ko` | `vendor/oplus/kernel/touchpanel/touchpanel_notify` | 114 KB | 导出 `touchpanel_event_call_notifier` 等符号 |
| `panel_event_notifier.ko` | OnePlusOSS msm-kernel `drivers/soc/qcom/panel_event_notifier.c` | 195 KB | QCOM 面板事件通知（`CONFIG_QCOM_PANEL_EVENT_NOTIFIER=1`） |
| `oplus_bsp_tp_hbp_syna_s3910.ko` | `vendor/oplus/kernel/tp/hbp/hbp/chips/synaptics/s3910` | 2.0 MB | Synaptics S3910 HBP 触摸芯片驱动；已含 tcm v1/v2/base/touch/reflash/romboot，一次试编通过 |

产物在 artifact `ace6-gki-7311-12` 的 `dist/vendor-probe/`。HBP 编译日志在
`dist/vendor-probe/hbp-build.log`。

## 已做的移植性处理

- `scripts/fetch.sh`（`FETCH_VENDOR=1`）：拉取 OnePlusOSS `ace_6`
  `modules_and_devicetree` 仓库（固定 commit `b8d60e4c`），并从 OnePlusOSS
  `android_kernel_oneplus_sm8750` 的固定 commit `affd9c73` 只取 3 个 GPL
  文件：`panel_event_notifier.c`、`include/linux/soc/qcom/panel_event_notifier.h`、
  `include/linux/msm_drm_notify.h`，放到 `src/vendor-panel-notifier/`。
- `vendor-compat/panel_event_notifier.Makefile`：外部模块 Makefile。
- `vendor-compat/ace6_vendor_compat.h`：7.3 已移除 `strncpy`，提供和 C 语义
  一致的 `ace6_strncpy` shim（强制 include，仅用于厂商模块试编）。
- `scripts/build_vendor_probe.sh`（CI 步骤 `Probe vendor HBP module build (M2)`，
  `continue-on-error: true`）：
  - 编 `panel_event_notifier.ko`（需 `-DCONFIG_QCOM_PANEL_EVENT_NOTIFIER=1`）
    和 `oplus_bsp_tp_notify.ko`；
  - HBP：CI 里临时删掉 HBP Makefile 的 `obj-y += chips/` 只编核心；
    `KCFLAGS` 加 `-Wno-error`（厂商 6.6 代码有大量 missing-prototypes 等）、
    `-include ace6_vendor_compat.h`、`-DCONFIG_QCOM_PANEL_EVENT_NOTIFIER=1`、
    `-I` 两个目录（HBP 模块目录 + `src/vendor-panel-notifier/include`）；
    `KBUILD_EXTRA_SYMBOLS` 传两个依赖模块的 `Module.symvers`。
- 这些都是**试编**：尚未写成正式的源码补丁（vendor patch），也没有做
  `modinfo` / `insmod` / 真机验证。
- S3910 芯片驱动在 HBP 核心之后单独试编（`M=.../chips/synaptics/s3910`，
  `CONFIG_TOUCHSCREEN_HBP_SYNA_S3910=m`，include 路径加 HBP 根目录与 S3910
  目录，符号表加上 `oplus_hbp_core/Module.symvers`），同样一次通过；日志在
  `dist/vendor-probe/s3910-build.log`。

## 过程中定位并解决的问题

1. HBP Makefile 的 `chips/` 子目录（focal/ft3683g 等）在 7.3 下报
   missing-prototypes、函数指针类型不匹配等错误 → 本轮先跳过，芯片驱动待专门移植。
2. `hbp_notify.c` 需要 `CONFIG_QCOM_PANEL_EVENT_NOTIFIER=1`，否则走 MTK 分支
   调用未定义的 `hbp_register_notify_cb_mtk`。
3. `chips/touch_custom.c`、`hbp_device.c` 的 bare include（`hbp_core.h`、
   `./hbp_trace.h`）需要 `-I` 模块根目录。
4. `hbp_healthinfo.c` 用 `strncpy`，7.3 内核头已无此函数 → compat shim。
5. `panel_event_notifier.c` 若没有 `CONFIG_QCOM_PANEL_EVENT_NOTIFIER=1`，
   头文件的 static inline 桩与源文件定义冲突 → 定义该宏。
6. `oplus_hbp_core.ko` modpost 缺 `touchpanel_event_call_notifier` →
   一起编 `oplus_bsp_tp_notify.ko` 并传符号表。

## 下一步

- 把试编里的临时 sed/宏/兼容 shim 变成正式、可审查的补丁（vendor 源码 patch）。
- S3910 只验证了编译；仍需要 `/lib/modules` 加载、DT 匹配（`st,fts` /
  `synaptics_tcm_hbp` 节点）和真机触摸测试。其他芯片（focal/goodix）未编。
- 按同样方式推进 SoC/显示/充电模块；目前仅 3 个模块、远未到可启动。
- 真机测试（先在 recovery/fastboot 临时启动，抓 pstore）。

## 参考

- OnePlusOSS `android_kernel_modules_and_devicetree_oneplus_sm8750`
  （`oneplus/sm8750_b_16.0.0_ace_6`，`b8d60e4ca773ae7ffcfa62fe9611f2454561b556`）。
- OnePlusOSS `android_kernel_oneplus_sm8750`
  （`oneplus/sm8750_b_16.0.0_ace_6`，`affd9c73e846c6a0e4c8d564f5baedd448a65570`）。
- 一加 13 的 `scripts/build_vendor_7311.sh` 与 `scripts/stage_*_7311.sh`。
