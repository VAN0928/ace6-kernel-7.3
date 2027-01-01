# M2 厂商驱动试编记录（OnePlusOSS ace_6）

## 流程

`.github/workflows/build.yml` 现在：

1. `FETCH_VENDOR=1 bash scripts/fetch.sh` 拉取 OnePlusOSS
   `oneplus/sm8750_b_16.0.0_ace_6` 的 `modules_and_devicetree` 仓库；
2. GKI 7.3.11 构建；
3. `bash scripts/build_vendor_probe.sh` 用 7.3 的 `src/common` +
   `out/gki-7311` 试编 `vendor/oplus/kernel/tp/hbp/hbp`（`oplus_hbp_core`，
   `CONFIG_TOUCHSCREEN_HBP_CORE=m`），日志写到
   `dist/vendor-probe/hbp-build.log` 并随 artifact 上传。
   该步骤 `continue-on-error: true`，所以 workflow 整体 green 但模块可能失败。
   试编脚本临时做的处理（只改 CI 里 fetch 下来的副本）：删除
   `obj-y += chips/`（先不编各芯片子驱动）、加 `KCFLAGS=-Wno-error`、加 `-k`。

## 结果（run 53112208723 / artifact ace6-gki-7311-8）

GKI `7.3.11-ace6` 构建成功；**HBP 核心模块仍然编译失败**，已定位到：

1. `hbp_notify.c`：需要 `CONFIG_QCOM_PANEL_EVENT_NOTIFIER`（Ace 6 走 QCOM
   显示通知）。未定义时 `#if IS_ENABLED(...)` 走 MTK 分支，调用
   `hbp_register_notify_cb_mtk` 未声明。需要：
   - 在厂商配置里打开 `CONFIG_QCOM_PANEL_EVENT_NOTIFIER`；
   - 提供 `include/linux/msm_drm_notify.h` 与
     `include/linux/soc/qcom/panel_event_notifier.h`（OnePlusOSS msm-kernel
     或 common 仓库里找，modules 仓库里没有）并把相应 include 目录加入 NOSTDINC_FLAGS；
   - 或者提供 `panel_event_notifier` 的实现/头文件（原 6.6 包里有
     `panel_event_notifier.ko`）。
2. `chips/touch_custom.c`：`#include "hbp_core.h"` 找不到 —— 探测用的编译参数
   缺 `-I` 模块根目录；需要在 Makefile 中确认 `ccflags-y += -I$(src)`（或
   类似）在 7.3 下生效。
3. `hbp_device.c`：`CREATE_TRACE_POINTS` + `#include "hbp_trace.h"`，
   `trace/define_trace.h` 按 `./hbp_trace.h` 找不到文件 —— 同样是 include
   路径问题（`hbp_trace.h` 实际就在模块目录里）。
4. `hbp_healthinfo.c`：`strncpy` 在 7.3 内核头里已不存在（`include/linux/string.h`
   现在只有 `strscpy`/`sized_strscpy` 等）—— 厂商代码里所有 `strncpy` 需要
   逐个换成 `strscpy`/`strscpy_pad`（Ace 6 原厂源码是 6.6 写法）。

## 下一步

- 解决上述 4 项后重新跑 HBP 核心探测，再逐个加入
  `chips/touchpanel` 下 S3910 等芯片驱动。
- 建立厂商模块编译的通用 include 路径与厂商配置（类似一加 13
  `build_vendor_7311.sh` 的 `NOSTDINC_FLAGS`/`KBUILD_EXTRA_SYMBOLS`）。
- 依次推进 SoC、显示、充电等模块；目前所有厂商模块都未产出可加载的 `.ko`。

## 参考

- OnePlusOSS `android_kernel_modules_and_devicetree_oneplus_sm8750`
  （`oneplus/sm8750_b_16.0.0_ace_6`）—— 全部 HBP / 充电 / 显示驱动源码与
  ktm-24851 设备树来源。
- 一加 13 的 `scripts/build_vendor_7311.sh` 与 `scripts/stage_*_7311.sh`。
