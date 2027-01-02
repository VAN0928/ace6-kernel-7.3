# M2 厂商驱动试编记录（OnePlusOSS ace_6）

## 当前结果（2026-01-01，run 53129880040，artifact ace6-gki-7311-18）

在 `7.3.11-ace6` GKI 上已**编译出 5 个厂商模块**（只验证了编译 + modpost，
尚未做 modinfo/insmod/真机测试）：

| 模块 | 来源 | 大小 | 说明 |
| --- | --- | --- | --- |
| `oplus_hbp_core.ko` | `vendor/oplus/kernel/tp/hbp/hbp` | 2.2 MB | HBP 触摸公共核心；试编时跳过 `chips/` 子目录（S3910 等芯片驱动另做） |
| `oplus_bsp_tp_notify.ko` | `vendor/oplus/kernel/touchpanel/touchpanel_notify` | 114 KB | 导出 `touchpanel_event_call_notifier` 等符号 |
| `panel_event_notifier.ko` | OnePlusOSS msm-kernel `drivers/soc/qcom/panel_event_notifier.c` | 195 KB | QCOM 面板事件通知（`CONFIG_QCOM_PANEL_EVENT_NOTIFIER=1`） |
| `oplus_bsp_tp_hbp_syna_s3910.ko` | `vendor/oplus/kernel/tp/hbp/hbp/chips/synaptics/s3910` | 2.0 MB | Synaptics S3910 HBP 触摸芯片驱动；已含 tcm v1/v2/base/touch/reflash/romboot，一次试编通过 |
| `ufcs_class.ko` | `vendor/oplus/kernel/charger/v2/ufcs` | 1.6 MB | UFCS 快充协议类（13 个源文件）；7.3 下需要 `-DCONFIG_OPLUS_UFCS_CLASS=1 -DOPLUS_CHG_KO_BUILD`，并加 hrtimer shim |

产物在 artifact `ace6-gki-7311-18` 的 `dist/vendor-probe/`。HBP 编译日志在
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
- 充电：`vendor/oplus/kernel/charger/v2/ufcs` 单独试编 `ufcs_class.ko`
  （`CONFIG_OPLUS_UFCS_CLASS=m`）已通过。两个 7.3 适配点：
  `CONFIG_OPLUS_UFCS_CLASS` 必须同时以 C 宏定义（否则 `ufcs_class.h` 走
  static inline 桩与源文件重定义）；`hrtimer_init()` 在 7.3 已移除，
  `vendor-compat/ace6_vendor_compat.h` 里加了 `hrtimer_init -> hrtimer_setup`
  的 shim（保留厂商在 init 之后赋 `timer->function` 的写法）。
  充电主模块 `oplus_chg_v2.ko`（几十个源文件）还没开始试编。

### oplus_chg_v2 本体试编（run 53133247957 / artifact ace6-gki-7311-20）

`scripts/build_vendor_probe.sh` 增加充电主模块探测后，已确认：

- 用官方 `vendor/oplus/kernel/charger/v2/scripts/ic_cfg_parse.py` 从
  `config/oplus_chg_ic.json` + `config/ic/*.json` 可以在 CI 生成
  `oplus_chg_ic_cfg.h`（67,518 字节）和 `oplus_chg_ic_cfg_str.h`；本地也用
  自带 Python 验证过生成成功。这是官方 Kleaf `gen_oplus_chg_ic_cfg.bzl`
  调用的同一个生成器。
- `oplus_chg_v2` 本体仍失败，错误分组：
  - 从 OnePlusOSS msm-kernel `include/` 下载的 `soc/oplus/system/boot_mode.h`
    与 `oplus_project.h` 是转发头，继续 include `soc/oplus/boot/boot_mode.h`、
    `soc/oplus/boot/oplus_project.h`（真实定义应在 OnePlusOSS common/msm 的
    另一路径，待定位）。
  - `include/soc/oplus/device_info.h` 通过 contents API 取下来的是一个符号链接
    的目标路径文本，不是头文件内容（导致 “expected identifier or '('”）；需要
    下载真实文件或对应模块头。
  - 缺 `test-kit.h`（同仓库 `charger/test-kit` 目录，需加 include 路径）。
  - `oplus_chg_ic_cfg_str.h` 生成的代码里用到 `oplus_chg_ic_type_text` 与
    `OPLUS_CHG_IC_VIRQ_CLIENT_MAX`，在 7.3 试编配置下未定义；`hal/oplus_chg_ic.c`
    调用 `oplus_chg_ic_call` 与 `register_device_proc` 需对应声明/宏。
  - `Makefile.json-build` 在 out-of-tree 直接 make 环境下路径不对（
    `src/common/././Makefile.json-build`），可能需要模拟 Kleaf 变量或补副本。
- 本轮没有新增成功模块：仍是 5 个（HBP 4 个 + `ufcs_class.ko`）。

### oplus_chg_v2 后续（run 53137706943 / artifact ace6-gki-7311-23）

- 之前缺失的 `soc/oplus/system/boot_mode.h`、`oplus_project.h` 实际来自
  OnePlusOSS modules 仓库 `vendor/oplus/kernel/boot/include/`；`device_info.h`
  在 msm-kernel 里是指向 vendor 树的符号链接，真实文件是 modules 仓库
  `vendor/oplus/kernel/device_info/device_info/device_info.h`。`fetch.sh` 现在
  把这些官方真实头文件放到 `src/vendor-msm-include/include/soc/oplus/` 下，
  并加了 `charger/test-kit`、`boot/include`、`device_info` 的 include 路径。
- 头文件缺失基本清除，剩余的编译错误变成 7.3 的 API/配置差异：
  - `fortify`/timer API：`from_timer`、`del_timer` 在 7.3 中已无（timer 重构，
    应改用 `timer_container_of`/`timer_delete` 等）。
  - `wakeup_source_remove` 已不存在（应使用 `wakeup_source_unregister` 等）。
  - `alarm_start_relative`、`enum alarmtimer_restart`/`ALARMTIMER_NORESTART`
    未声明（可能缺 `<linux/alarmtimer.h>` 或 API 改动）。
  - `FB_EVENT_BLANK` 未声明（`<linux/fb.h>`/fb notifier 在 7.3 有变化）。
  - `hal/oplus_chg_ic.c`：`OPLUS_CHG_IC_VIRQ_CLIENT_MAX` 未定义、
    `oplus_chg_ic_call` 未声明/类型冲突。
  - 仍有 `Makefile.json-build` 路径问题（`src/common/././Makefile.json-build`）。
- `oplus_chg_v2.ko` 仍未编过；成功模块仍是 5 个（HBP 4 + `ufcs_class`）。
- 本轮 run 23 同时也重新产出了 boot-only 测试镜像
  `dist/ace6-boot-test/boot.img`（同 run 22 参数）。

### oplus_chg_v2：C 编译通过，只剩 modpost（run 53142588266 / artifact ace6-gki-7311-26）

- 通过 `vendor-compat/ace6_vendor_compat.h` 增加 7.3 兼容宏后，`oplus_chg_v2`
  **所有 C 源文件编译通过**（没有 compile error）；但 modpost 仍失败，因为以下
  符号由其它厂商模块提供，当前试编没编/没传：
  - `get_boot_mode`、`get_eng_version`、`get_Operator_Version`、`get_project`
    （OnePlusOSS boot/project-info 模块）；
  - `ufcs_reg_event_notifier`、`ufcs_unreg_event_notifier`
    （可由我们已编过的 `ufcs_class.ko` 提供；需要把它的 `Module.symvers`
    传给 `oplus_chg_v2` 的 `KBUILD_EXTRA_SYMBOLS`）；
  - `oplus_chg_ic_debug_get_func`、`oplus_chg_ic_debug_get_func_data`、
    `oplus_chg_ic_debug_set_func_data`（charger debug/IC debug 相关模块）；
  - `register_device_proc`（设备信息/回调注册模块）。
- 本轮新增的兼容 shim：`del_timer/del_timer_sync`→`timer_delete*`、
  `from_timer`→`timer_container_of`、`wakeup_source_remove`→
  `wakeup_source_unregister`、`alarm_start_relative`→`alarm_start_timer(...,true)`、
  `ida_simple_get/remove`→`ida_alloc_range/ida_free`、旧式
  `alarm_init` 回调包装、`FB_EVENT_BLANK` 常量；以及
  `-DCONFIG_OPLUS_CHG_IC_DEBUG=1`。
- 试编副本里把 charger `Makefile` 第 218 行的 `Makefile.json-build` include
  从 `$(srctree)/$(src)` 改成 `$(M)`，解决了 out-of-tree 路径错误。
- 尚未产出一个可加载的 `oplus_chg_v2.ko`：还差把这些依赖模块一起编出并
  传符号表；触摸栈 4 模块与 `ufcs_class.ko` 仍编译通过，boot-only 测试镜像
  仍正常生成。

### 充电主模块及依赖全部编过（run 53155396021 / artifact ace6-gki-7311-32）

- **`oplus_chg_v2.ko`（19 MB）编译 + modpost 全部通过**，另加它依赖的
  provider 模块：
  - `oplus_bsp_boot_projectinfo.ko`（QCOM 变体，需要 C 宏
    `CONFIG_OPLUS_SYSTEM_KERNEL_QCOM=1` 才能启用 `oplus_midplat.h`）；
  - `boot_mode.ko`（`CONFIG_OPLUS_FEATURE_BOOTMODE=m`）；
  - `cmdline_parser` 的 8 个模块：`oplusboot.ko`、`oplus_ftm_mode.ko`、
    `oplus_charger_present.ko`、`buildvariant.ko`、`cdt_integrity.ko`、
    `shutdown_speed.ko`、`oplus_bootargs.ko`、`saupwk.ko`；
  - `device_info.ko`（`CONFIG_OPLUS_DEVICE_IFNO=m`）：需删掉它直接 include 的
    `fs/proc/internal.h`（7.3 下模块编译会触发其中 static_assert），并追加
    `MODULE_IMPORT_NS("IIO_CONSUMER")`；
  - `ufcs_class.ko`、HBP 触摸栈 4 个模块仍通过。
- 关键修复：
  - 充电构建要传 make 变量 `CONFIG_OPLUS_CHG_IC_DEBUG=y`（不只 C 宏），
    才会编 `hal/debug/oplus_chg_ic_debug.o`；同时用官方
    `ic_cfg_parse.py -df` 生成 `oplus_chg_ic_auto_debug.h`。
  - `oplus_chg_v2` 同样需要 `MODULE_IMPORT_NS("IIO_CONSUMER")`（否则 modpost
    拒绝 iio 命名空间符号）；加到 `oplus_chg_core.c` 后通过。
  - `device_info` 的 provider 构建不能放在子 shell 里，否则它的
    `Module.symvers` 传不回父 shell，充电模块会一直缺 `register_device_proc`。
  - 各 provider 的 `KBUILD_EXTRA_SYMBOLS` 按顺序累积传下去。
- 累计已编译通过的厂商模块约 17 个（触摸 4、UFCS 1、cmdline_parser 8、
  boot_mode 1、boot_projectinfo 1、device_info 1、oplus_chg_v2 1）。
- 仍只是编译 + modpost；还没有做 modinfo/insmod/真机充电测试。显示驱动
  （msm_drm）依旧失败未解决。

### 模块元数据核对（run 53160055809 / artifact ace6-gki-7311-34）

`scripts/build_vendor_probe.sh` 现在对编出的每个 `.ko` 运行 `modinfo`，生成
`dist/vendor-probe/MANIFEST.txt` 并检查 vermagic。run 34 结果：

- 17 个模块的 vermagic 全部是
  `7.3.11-ace6 SMP preempt mod_unload modversions aarch64`，无异常。
- 记录到的依赖链：`oplus_chg_v2` →
  `boot_mode, oplus_bsp_boot_projectinfo, ufcs_class, device_info`；
  `boot_mode` → `oplus_ftm_mode, oplusboot, oplus_charger_present`；
  `oplus_bsp_boot_projectinfo` → `buildvariant, oplusboot`；
  `oplus_hbp_core` → `panel_event_notifier, oplus_bsp_tp_notify`；
  `oplus_bsp_tp_hbp_syna_s3910` → `oplus_hbp_core`。
- 仍只是编译 + modinfo 静态检查，未加载到内核/真机；boot-only 测试镜像
  （含 `ace6_hold_reboot=1` 调试 cmdline）在 run 33、34 中均重新生成。

### 显示驱动进一步试编（run 53167743457 / 53165713050 / 53163456332，artifact 36-38）

- 通过增加 vendor 头文件与 `DRM atomic` 改名兼容头（`vendor-compat/ace6_drm_compat.h`：
  `drm_atomic_state`→`drm_atomic_commit` 等），显示驱动已经越过此前所有
  “找不到头文件”和 `drm_atomic_state` 不完整类型的早期错误，进入真正的 API 适配阶段。
- run 39 暴露的 7.3 API 不兼容（尚未处理）：
  - `drm_bridge_funcs`：`pre_enable`/`enable`/`disable`/`post_disable` 在 7.3 已不存在；
  - `drm_bridge_attach` 多了参数（调用处 expected 3, have 4）；
  - `drm_dp_mst_topology_mgr` 的 atomic payload 回调签名改变；
  - `clk_ops.round_rate` 已移除（`dp_pll_5nm.c` / `4nm.c` / `3nm.c`）；
  - 多个 `platform_driver.remove` 仍是 `int (*)(struct platform_device *)`，7.3 要求 void；
  - 仍缺头文件：`qcom_sync_file.h`、`oplus_display_sysfs_attrs.h`（在后续轮次可继续定位），
    以及更早的 `synx_header.h`（已通过 `-I synx-kernel/include/uapi/synx/media` 解决）、
    `linux/ipc_logging.h`（已下载解决）。
- 结论：显示厂商驱动不是补几个头就能编过，需要成片修改 DRM bridge/MST/时钟 API 的厂商源码，
  这是一个独立的大工程；目前没有显示 `.ko`。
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

## 显示驱动试编（run 53120513471 / artifact ace6-gki-7311-14）

已把 OnePlusOSS `vendor/qcom/opensource/display-drivers/msm`（`msm_drm`，
`CONFIG_ARCH_SUN=y`）加入试编。当前仍然失败，但比上一轮推进了：

- 已从 OnePlusOSS msm-kernel 固定提交 `affd9c73` 下载到
  `src/vendor-msm-include/include/` 的 6 个头：
  `hdcp_qseecom.h`、`soc/qcom/msm_mmrm.h`、`gunyah/gh_rm_drv.h`、
  `gunyah/gh_msgq.h`、`soc/qcom/altmode-glink.h`、`soc/qcom/wcd939x-i2c.h`；
  并加了 `mm-drivers/msm_ext_display/include` 路径。上一轮的这些“找不到头文件”
  错误已消失。
- 试编脚本在 CI 副本里把 `msm/Kbuild` 的 `-Werror` 改成 `-Wno-error`，但
  `hdcp/msm_hdcp.c:332` 的 platform `.remove` 函数指针类型不匹配（7.3 要求返回
  void）仍以 error 形式报出，需要真正改源码。
- 还缺的头文件（错误日志中出现）：
  `linux/qcom-iommu-util.h`、`soc/qcom/crm.h`、`gh_common.h`
  （gunyah/gh_rm_drv.h 依赖）、`linux/usb/dwc3-msm.h`、
  `soc/qcom/minidump.h`。需要在 vendor/msm 源码树中定位并把对应 include
  目录加入 `KCFLAGS`，或继续从 msm-kernel 固定提交下载到
  `src/vendor-msm-include/`。
- 真实 API 错误：`msm_kms.h:175` `field has incomplete type 'struct drm_atomic_state'`
  —— 7.3 的 DRM 头不再通过间接 include 提供该结构，需要给相关头/源文件补
  `#include <drm/drm_atomic.h>` 或等价修复。
- 日志：artifact `ace6-gki-7311-14` 的 `dist/vendor-probe/display-build.log`
  （脚本只打印前 40 条错误到 job log）。

显示驱动目前编译不通过，未生成 `.ko`；也未开始改厂商源码。触摸栈的 4 个模块
不受影响，仍然编译通过。

### 后续探测（run 53123141266 / artifact ace6-gki-7311-15）

- 又补了 5 个官方头：`include/linux/qcom-iommu-util.h`、`include/soc/qcom/crm.h`、
  `include/linux/gunyah/gh_common.h`、`include/linux/usb/dwc3-msm.h`、
  `include/soc/qcom/minidump.h`；`hdcp/msm_hdcp.c` 的 `.remove` 回调在 CI 副本中
  改成了 7.3 要求的 `void` 签名；`msm_kms.h` 尝试显式 include `drm_atomic.h`。
- 新的缺头文件：`soc/qcom/secure_buffer.h`、`oplus_panel.h`、
  `linux/gunyah/gh_irq_lend.h`、`soc/oplus/system/oplus_project.h`（在 msm-kernel
  或 OnePlus common 仓库里，待下载）。
- **根本问题**：`msm_kms.h:176` 的 `struct drm_atomic_state base;` 报
  incomplete type。在 ACK 7.3.6 源码里，`struct drm_atomic_state` 在其
  `include/drm`、`drivers/gpu/drm`、`include/linux` 中**没有任何定义**（只剩声明/API），
  即 7.3 已把它变成 DRM 内部不透明类型。厂商 6.6 显示驱动把该结构体内嵌进
  `struct msm_kms_state` 的写法无法只靠加 include 修好，需要重设计原子状态
  的分配/私有状态保存方式。这是显示移植的主要障碍，尚未开始处理。

触摸栈的 `panel_event_notifier`、`oplus_bsp_tp_notify`、`oplus_hbp_core`、
`oplus_bsp_tp_hbp_syna_s3910` 四个模块在 run 15 中仍编译通过。

## 参考

- OnePlusOSS `android_kernel_modules_and_devicetree_oneplus_sm8750`
  （`oneplus/sm8750_b_16.0.0_ace_6`，`b8d60e4ca773ae7ffcfa62fe9611f2454561b556`）。
- OnePlusOSS `android_kernel_oneplus_sm8750`
  （`oneplus/sm8750_b_16.0.0_ace_6`，`affd9c73e846c6a0e4c8d564f5baedd448a65570`）。
- 一加 13 的 `scripts/build_vendor_7311.sh` 与 `scripts/stage_*_7311.sh`。

### ramoops 跨内核读取调试参数（run 53243939919 / artifact ace6-gki-7311-40）

- 新增 `patches/ace6/0005-ramoops-cmdline-override.patch`：cmdline
  `ace6_ramoops=<物理地址>,<大小>`，通过 `early_param` 在 arm64 扫描
  `reserved-memory` 前 `memblock_reserve()` 该区间，并让 ramoops 使用它；
  用于把 7.3 的 pstore 固定到 stock 6.6 / recovery 选中的同一物理窗口，
  解决从 recovery 读 7.3 `console-ramoops` 得到乱码的地址不一致嫌疑。
- run 40 验证：5 个补丁全部应用，GKI 7.3.11 与测试镜像重新生成，17 个厂商
  模块仍编译通过（artifact `ace6-gki-7311-40`）。该参数默认不在 cmdline 里，
  需要先从 recovery 的 `dmesg | grep -i ramoops` 得到 6.6 选用的地址后再设置。

### 显示兼容层第一批（run 53246958121 / artifact ace6-gki-7311-41）

- 原因别：run 39 的 342 条编译错误中约 250 条只是厂商显示代码没有间接包含
  `<drm/drm_print.h>`（`DRM_DEV_ERROR`、`DRM_ERROR`、`DRM_WARN` 等宏在 7.3
  的 `drm_print.h` 里仍然存在），另外 `vzalloc/vfree` 缺 `<linux/vmalloc.h>`、
  `irq_domain_add_linear` 缺 `<linux/irqdomain.h>`。
- 本轮落地（`vendor-compat/ace6_drm_compat.h` + `scripts/build_vendor_probe.sh`）：
  - 显示兼容头加入 `drm_print.h`、`vmalloc.h`、`irqdomain.h`；
  - 新增官方 vendor 头拷贝：`linux/qcom-dma-mapping.h`、`linux/qtee_shmbridge.h`、
    `linux/soc/qcom/spmi-pmic-arb.h`；include 路径补
    `mm-drivers/sync_fence/include`（`qcom_sync_file.h`）与 `oplus/SM8750`；
  - 7.3 已没有的 vendor API 兼容桩：`qcom_clk_set_flags`、
    `qcom_clk_crmb_set_rate`、`llcc_configure_staling_mode`、
    `llcc_notif_staling_inc_counter` 与 `struct llcc_staling_mode_params`；
  - 临时源码修补（仅探测用）：`sde_fence.c` 删除 7.3 已移除的
    `dma_fence_ops.fence_value_str/.timeline_value_str` 设计器并把 timeline 串置空；
    `sde_hw_reg_dma_v1.c` 的 `->struct_mutex` 改用 `->mode_config.mutex`。
- 结果：显示编译错误行 **342 → 101**（run 41 的 `display-build.log`），其余 17 个
  厂商模块、GKI 7.3.11、测试镜像仍全部通过。但显示仍**未**编出 `.ko`。
- 剩余 101 条的主要类别（下一批要做）：
  - `sde_trace.h` 19 条：7.3 tracepoint `__assign_str(dst)` 改为单参数；
  - `msm_drv.c` 16 条：`drm_driver`/`drm_mode_config_funcs` 字段移除或签名变化
    （`lastclose`、`date`、`output_poll_changed`、`fb_create` 多 `format_info`）、
    `iommu_present`、`struct_mutex` 等；
  - `clk_ops.round_rate` 移除 12 条（dp/dsi pll 3nm/4nm/5nm）；
  - 3 处 `platform_driver.remove` 仍返回 int（dp_display、dp_pll，以及 sde 内）；
  - `drm_bridge_funcs`：`attach` 多 encoder 参数、`pre_enable/enable/disable/
    post_disable` 被 7.3 移除（dp_drm、dp_mst_drm、dsi_drm 共 3 个文件）；
  - DRM atomic 改名：`drm_atomic_state_init/default_clear/default_release` →
    `drm_atomic_commit_*`、`drm_atomic_get_existing_plane_state` →
    `drm_atomic_get_new_plane_state`；
  - `drm_panel_init` 改为 devm 分配路径、`mipi_dsi_dcs_set_tear_off` 只有 `_multi`
    版本、`drm_wait_one_vblank`→`drm_crtc_wait_one_vblank`、`irq_domain_add_linear`
    移除、`drm_dp_mst` 回调签名变化、`drm_atomic_private_obj_init` 去掉 state 参数。

### 显示迁移第三批与 ramoops 地址真机测试（run 43–45）

- **用户从 OrangeFox recovery 的 `dmesg | grep -i ramoops` 得到 6.6 用的地址**：
  `ramoops: using 0x240000@0x880000000`。测试镜像 cmdline 从 run 43 起携带
  `ace6_ramoops=0x880000000,0x240000`；run 43 验证：5 个内核补丁全部应用，
  boot.img 头部记录 `ace6_ramoops=0x880000000,0x240000`（artifact `ace6-gki-7311-43`）。
  目的：7.3 强制写到 recovery 能读的同一物理区间，解决此前 pstore 乱码。
- run 44 首次尝试在 `base.config` 直接加 `CONFIG_DRM_CLIENT_SELECTION=y` +
  `CONFIG_DRM_FBDEV_EMULATION=y`，GKI 构建失败：前者是隐藏符号（fragment 行被
  olddefconfig 丢弃，后者依赖它也被丢弃）。run 45 改为启用
  `CONFIG_DRM_VKMS=y`（会 `select DRM_CLIENT_SELECTION`）后两个配置均保留，
  GKI 构建成功（`drm_fbdev_client.o`、`drm_fbdev_shmem.o` 编出）。
- run 42 显示迁移（错误行 66）：`pfn_t` 类型 7.3 已移除（补 `typedef struct { unsigned long val; } pfn_t;`）；
  `MODULE_IMPORT_NS(DMA_BUF)` → 带引号；`of_property_for_each_u32` 7.3 改为 3 参数
  （去掉 prop/cur）；`msm_fb.c` 的 `drm_get_format_info()` 改为 `(dev, pixel_format, modifier)`、
  `drm_helper_mode_fill_fb_struct()` 增加 format info 参数、`fb_create` 回调增加
  format info 参数；`msm_drv.c` 移除 `drm_driver` 的 `lastclose`/`date` 和
  `mode_config_funcs.output_poll_changed`；`compare_name_mdp` 第二参数改 `const void *`。
- run 45 显示探测（artifact `ace6-gki-7311-45`，`display-build.log`）：
  **错误行 66 → 31**。剩余 31 条分类：
  - `drm_bridge_funcs` 的 `attach` 签名变化、`pre_enable/enable/disable/post_disable`
    被 7.3 移除：`dp_drm.c` 5 条、`dp_mst_drm.c` 5 条、`dsi_drm.c` 5 条；
  - `dp_mst_drm.c`：MST atomic payload 回调签名 1 条 + `drm_atomic_private_obj_init`
    多一个参数 1 条 + `dp_mst_drm.c` 内 bridge attach 相关的 `too many arguments` 等；
  - `sde_connector.c` 2 条：`mode_valid` 回调第二参数应 `const`；
  - `sde_kms.c` 1 条：`qcom_scm_mem_protect_sd_ctrl` 在 7.3 ACK 中找不到（原 vendor SCM 扩展）；
  - `sde_cesta.c` 2 条：`QCOM_ICC_TAG_PWR_ST_0/1` 不存在；
  - `sde_rsc` 的 enum `sde_rsc_client_type` 不完整（`sde_rsc.h` 2 条）；
  - `msm_cooling_device.c`、`msm_gem.c`(pfn_t 传给 unsigned long)、`msm_gem_prime.c`、
    `sde_fence.c`(`dma_fence_array_create` 参数少 1)、`sde_encoder_phys_wb.c`
    (`drm_atomic_get_private_obj_state` 参数变化) 各 1–2 条；
  - 仍缺头 `linux/qti-smmu-proxy-callbacks.h`（需从 msm-kernel include 取）；
  - `pfn_t.h` 与 7.3 类型/函数签名的小冲突若干。
- 结论：显示驱动仍**没有 `.ko`**，但剩余错误已从 342 降到 31，且已高度集中在
  DRM bridge 重构和少数 vendor API 上。真机测试镜像（run 45）已带上 ramoops 地址固定参数，
  等待用户实测后读取 recovery 中的 `/sys/fs/pstore/console-ramoops-0` 获取真实启动日志。

### 显示迁移第四批（run 46 只剩 1 条编译错误，run 47 编译全通过）

- run 46（commit `23c59ab`，artifact `ace6-gki-7311-46`）：显示 `display-build.log`
  只剩 **1 条**编译错误（`sde_connector.c:3607` 把 `const struct drm_display_mode *`
  传给要求非 const 的 `c_conn->ops.mode_valid`）。本轮还批量修复了：
  `thermal_of_cooling_device_register` 增加 `cdev_id=0`；
  `drm_fb_helper_restore_fbdev_mode_unlocked` 增加 `force=false`；
  `sde_encoder_phys_wb.c` 的 `drm_get_format_info` 3 参数化；
  `msm_gem.c` 的 `vmf_insert_mixed` 传 `unsigned long pfn`；
  `sde_fence.c` 的 `dma_fence_array_create` 去掉第 5 个参数；
  `sde_connector_mode_valid` 的 mode 参数加 `const`；
  `dp_drm.c` / `dp_mst_drm.c` / `dsi_drm.c` 的 `drm_bridge_funcs` 旧回调
  （`pre_enable`/`enable`/`disable`/`post_disable`）改为 7.3 的 `atomic_*`
  回调并加 `struct drm_atomic_commit *state` 参数，`attach` 回调加
  `struct drm_encoder *encoder` 参数；
  `dp_mst_drm.c` 增加 `atomic_create_state` 回调、适配
  `drm_atomic_private_obj_init` 的新签名、给 7.3 的 `drm_dp_add_payload_part2`
  加 3 参数包装；官方头 `qti-smmu-proxy-callbacks.h` 与真实的
  `oplus_mm_kevent_fb.h`（此前是 symlink 文本）已加入抓取/复制。
- run 47（commit `9bb0f2a`，artifact `ace6-gki-7311-47`）：补上 const 转换后，
  **显示驱动的所有目标文件都编译通过**（`LD [M] msm_drm.o` 成功），但
  modpost 阶段失败：`msm/Kbuild` 内 Android 构建遗留的两行
  `KBUILD_EXTRA_SYMBOLS += $(OUT)/obj/vendor/qcom/opensource/display-drivers/.../Module.symvers`
  在 `OUT` 为空时变成 `/obj/...`，modpost 因找不到该文件退出
  （`/obj/vendor/.../hdcp/Module.symvers: No such file or directory`）。
  msm_drm.ko 本身已把 `../hdcp/msm_hdcp.o` 等对象链接进同一模块，不需要外部 symvers。
- run 48（commit `d52ecc0`）：探测脚本在生成的 Kbuild 拷贝中删除这两行
  `KBUILD_EXTRA_SYMBOLS`，并在失败日志里同时匹配大写 `ERROR:`，
  以便看到 modpost 的未解析符号列表。等待结果。

### 显示驱动编译全通、modpost 迭代（run 49–54）

- run 48 起 modpost 已能运行，唯一问题变成未解析符号（每轮 modpost 最多只报告 10 个）。
- 探测桩文件 `vendor-compat/ace6_hdcp_stubs.c` 被复制到 `$DISP/msm/` 并加入
  `msm_drm-y`（只在探测脚本中，不修改官方仓库源码）。目前包含：
  - QSEECom/TEE backed HDCP 后端（`hdcp1_*` 7 个、`hdcp2_*` 8 个）；
  - 官方仓库无公开 Kbuild 规则的 OnePlus display 功能符号：
    `is_project`, `get_eng_version`, `oplus_display_ops`（用
    `oplus_display_interface.h` 里的完整结构体定义）, `oplus_display_trace_enable`,
    `oplus_ofp_*`（aod/hbm/lhbm/uiready 等钩子）, `oplus_adfr_*`,
    `oplus_apuir_set_ds`, `trackpoint_report`, `msm_hw_fence_update_txq_error`,
    `msm_ext_disp_register_intf/deregister_intf`, `spec_sync_wait_bind_array`,
    `smmu_proxy_get_csf_version/switch_sid`, `qtee_shmbridge_is_enabled/allocate_shm`；
  - 这些桩返回「功能未启用/不支持」的保守值，只是为了让 modpost 通过拿到
    `msm_drm.ko` 做编译/模块元数据里程碑，**不等于对应功能可用**；
  - 注册的真实符号：`qtee_shm` 原型来自 `linux/qtee_shmbridge.h`，
    `get_eng_version` 为 `unsigned int`（来自 `oplus_project.h`，之前误写 int
    导致 run 52 编译冲突），`oplus_display_ops` 使用 vendor 头里的完整结构体。
- 各批 modpost 未解析符号（每批 10 个为 modpost 上限）：HDCP1 → HDCP2/`is_project`/
  `msm_ext_disp_*`/`oplus_ofp_is_supported`/`spec_sync_wait_bind_array` →
  `msm_hw_fence_update_txq_error`/`get_eng_version`/`oplus_display_ops`/`oplus_ofp_*` →
  `oplus_adfr_*`/`oplus_apuir_set_ds`/`trackpoint_report`/`oplus_ofp_panel_hbm_status_update` →
  `oplus_adfr_force_off_osync_mode` 等 + `smmu_proxy_*` + `qtee_shmbridge_*`。
- run 55：探测脚本在失败时用 `llvm-nm -u msm_drm.o` 与 `$OUT/Module.symvers`
  求差，写出 `dist/vendor-probe/display-unresolved.txt`，一次性得到全部未解析
  非内核符号，便于后续批量处理（不用再每轮挤 10 个）。
- 结论：显示驱动**所有编译单元保持全通过**，当前只差 modpost 未解析符号
  （属于 OnePlus 私有 display 功能 / TEE / smmu-proxy / qtee 等未移植后端）；
  仍未产出可加载的 `msm_drm.ko`，且当前探测桩只用于编译验证。


### run 55：67 个未解析 vendor 符号（run 53276381453 / artifact ace6-gki-7311-55）

- 显示编译单元全部通过（`LD [M] msm_drm.o` 成功），modpost 仍失败。
- 新增 `llvm-nm -u msm_drm.o` 与 `$OUT/Module.symvers` 差分诊断，得到完整的 67 个未解析符号（写入 `dist/vendor-probe/display-unresolved.txt`）：
  - OnePlus display 私有功能：`oplus_adfr_*`（约 25 个，包括 `oplus_adfr_init`、`oplus_adfr_parse_dtsi_config`、`oplus_adfr_register_test_te_irq`、`oplus_adfr_*_osync_*`、`oplus_adfr_log_level`、`oplus_adfr_display_id` 等）、`oplus_ofp_*`（约 15 个，包括 `oplus_ofp_init`、`oplus_ofp_parse_dtsi_config`、`oplus_ofp_lhbm_*`、`oplus_ofp_aod_*`、`oplus_ofp_*_property_update` 等）、`oplus_display_set_power`、`oplus_display_log_level/type`、`oplus_display_notify_tp_ops`、`oplus_enhance_mipi_strength`、`cmd_set_prop_map`、`cmd_set_state_map`、`g_oplus_send_fps_code`、`custom_fps_switch_send`、`get_main_display`、`qpnp_is_power_off_charging`、`bl_ic_ktz8868_*`（3 个背光 IC 接口）；
  - MSM/mm-drivers 外部模块：`msm_hw_fence_register_error_cb`、`msm_gpio_get_pin_address`、`mem_buf_dma_buf_copy_vmperm`、`mmrm_client_*`（4 个）、`msm_fbdev_init/free`、`qcom_iommu_enable_s1_translation`、`qcom_iommu_sid_switch`、`spmi_pmic_arb_map_address`、`synx_create/enable_resources/import/initialize/recover/release/signal/uninitialize`（SynX 8 个接口）；
  - TEE/securemsm：`qtee_shmbridge_free_shm`、`smmu_proxy_*` 等（部分已用桩补）。
- 结论：显示驱动的编译层已经通关；要产出 `msm_drm.ko`，下一步要么为这 67 个符号补探测桩，要么把对应的 OnePlus display/ADFR/OFP 源码、mm-drivers（hw_fence/mmrm/sync_fence/mem_buf）、`synx-kernel`、securemsm 子模块真正编译进来并导出符号。后一条更接近实际可用的显示驱动。
- run 55 的测试镜像仍是可刷的真机测试包（artifact `ace6-gki-7311-55`），cmdline 含 `ace6_hold_reboot=1 ace6_ramoops=0x880000000,0x240000`。


### 显示模块 msm_drm.ko 首次构建成功（run 57 / artifact ace6-gki-7311-57）

- run 57（commit `8991287`，run `53281995714`）：`probe: display build OK`，产出
  `dist/vendor-probe/msm_drm.ko`（**35 MB**），modpost 通过；`MANIFEST.txt` 行：
  `msm_drm.ko | vermagic=7.3.11-ace6 SMP preempt mod_unload modversions aarch64 | depends=`
- 至此 `dist/vendor-probe/` 共 **18 个 `.ko`**，vermagic 全部为 `7.3.11-ace6`：
  原 17 个（触摸 4、`ufcs_class`、`oplus_chg_v2`、10 个 provider）加 `msm_drm.ko`。
- `msm_drm.ko` 为打通 7.3 编译/modpost 使用了 `vendor-compat/ace6_hdcp_stubs.c` 与
  `vendor-compat/ace6_extra_stubs.c` 的探测桩（HDCP1/2、OPLUS display ops/ADFR/OFP/
  trackpoint、mmrm、msm_ext_disp、hw_fence、synx、smmu_proxy、qtee shmbridge 等大量
  私有接口；桩返回 0/NULL/false）。**仅证明可编译并满足 modpost，不代表这些功能存在。**
- 真正可用的显示还需要把 OnePlus display 私有源码（`oplus/SM8750/*.c` 等）、
  mm-drivers、synx-kernel、securemsm 等按官方方式编译/移植进来，并把 `msm_drm.ko`
  等 7.3 模块打包进可启动镜像（目前均未打进 boot 镜像）。
- 真机方面：run 55 测试时 OrangeFox recovery 的 `/sys/fs/pstore/` 为空，尚未拿到
  7.3 可读日志；待确认 recovery dmesg 的 ramoops 地址到底是 `0x880000000` 还是
  `0x88000000`（后者少一个 0），以及 `/proc/iomem` 的 System RAM 范围。


### run 59：ace6_ramoops 越界保护（run 53290459697 / artifact ace6-gki-7311-59）

- 核对 OnePlusOSS ace_6 的 6.6 源码：`qcom,ramoops` 由
  `drivers/soc/qcom/qcom_dynamic_ramoops.c` 处理（解析 `memory-region` 后创建
  `"ramoops"` 平台设备），实际后端仍是 `fs/pstore/ram.c`；DT 无 `ecc-size`（ECC=0），
  `mem-type=2` 在 6.6/7.3 枚举一致，因此格式应兼容。
- `patches/ace6/0005-ramoops-cmdline-override.patch` 增加
  `memblock_is_region_memory(addr, size)` 检查：若 `ace6_ramoops=` 指定的地址
  不在内存范围，则打印错误并忽略覆盖，回退到 DT 自选地址，避免无效地址进入
  ioremap/ramoops。
- run 59（commit `7376fb2`）验证通过：5 个内核补丁全部应用、GKI 7.3.11 构建成功、
  3 个测试 boot 镜像（boot.img / boot-auto.img / boot-88000000.img）生成、
  18 个厂商模块（含 35 MB msm_drm.ko）仍全部编译并进入 MANIFEST。
- 另：本机用原厂 vendor_boot 模板组装了实验性 7.3 vendor_boot（757 模块，其中
  259 个为 7.3.11-ace6），详情见 docs/vendor-boot-packaging.md；未提交二进制、未真机测试。


### run 60：内建 QCOM PDC（run 53293088130 / artifact ace6-gki-7311-60）

- 原厂 `modules.load` 第一阶段需要 `qcom-pdc.ko`（原厂 DT：
  `pdc: interrupt-controller@b220000`，`compatible = "qcom,sun-pdc", "qcom,pdc"`）。
  ACK 7.3 有 `drivers/irqchip/qcom-pdc.c`，匹配 `"qcom,pdc"` 回退，但原配置未启用。
- `device/ace6/base.config` 新增 `CONFIG_QCOM_PDC=y`；run 60 构建日志显示
  `CC drivers/irqchip/qcom-pdc.o`，配置片段被 olddefconfig 保留。
- run 60 验证：5 个内核补丁应用、GKI 7.3.11 构建、3 个测试镜像生成、
  18 个厂商模块（含 `msm_drm.ko`）及 vermagic 全部通过。
- 另外确认 UFS ICE 已由 ACK 7.3 内建（`CONFIG_QCOM_INLINE_CRYPTO_ENGINE=y`，
  `ufs-qcom` 的 legacy `"ice"` reg 支持），不需要原厂 `qcom_ice.ko` /
  `ufshcd-crypto-qti.ko`。


### run 62：GUNYAH_WATCHDOG + QCOM_IPCC + HWSPINLOCK_QCOM 内建

- 真机反馈（run 60 `boot-auto.img`，cmdline 含 `ace6_hold_reboot=1`、无
  `ace6_ramoops`）：设备出现深色纯绿色屏幕，**<10 秒自动重启**，PC 无任何 USB
  设备；recovery 的 `/sys/fs/pstore/` 仍为空。自动重启不是
  `kernel_restart()` 路径，怀疑为未被喂狗的 bootloader/Gunyah watchdog 复位。
- 配置新增（run 62，commit `40fbbad`）：
  - `CONFIG_QCOM_IPCC=y`（原厂第一阶段 `qcom-ipcc.ko`；ACK
    `drivers/mailbox/qcom-ipcc.c`，DT `qcom,ipcc`）
  - `CONFIG_HWSPINLOCK_QCOM=y`（原厂 `qcom_hwspinlock.ko`；ACK
    `drivers/hwspinlock/qcom_hwspinlock.c`，DT `qcom,tcsr-mutex`）
  - `CONFIG_GUNYAH_WATCHDOG=y`（原厂 `gh_virt_wdt.ko`；ACK
    `drivers/watchdog/gunyah_wdt.c`。ACK `qcom_scm.c` 的
    `qcom_scm_gunyah_wdt_init()` 在 Gunyah hypervisor 上、且 DT 没有
    `qcom,kpss-wdt`/`arm,sbsa-gwdt` 时创建 `gunyah-wdt` 平台设备；
    `gunyah_wdt_probe()` 会调用 `gunyah_wdt_stop()` 停掉 hypervisor watchdog，
    可能避免 <10 秒复位。）
- run 62（run `53297986342`，artifact `ace6-gki-7311-62`，101.9 MB）验证通过：
  - 构建日志编出 `qcom-pdc.o`、`gunyah_wdt.o`、`qcom-ipcc.o`、`qcom_hwspinlock.o`；
  - 5 个内核补丁应用、GKI 7.3.11 构建、3 个测试镜像（boot.img/boot-auto.img/
    boot-88000000.img）生成；
  - 18 个厂商模块（含 35 MB `msm_drm.ko`）及 vermagic 全部通过。
- run 61（仅 IPCC/hwspinlock）因新推送触发并发取消，其改动已包含在 run 62 中。
- 下一步真机测试：用 run 62 的 `boot-auto.img`（无 ramoops 覆盖）刷 boot_a，
  观察是否还 <10 秒自动重启；若不再重启/能停住，再进 recovery 检查 pstore。


### run 63：SPMI PMIC MFD/PINCTRL + CPUFREQ_HW 内建（run 53300459232 / artifact ace6-gki-7311-63）

- 配置新增：
  - `CONFIG_MFD_SPMI_PMIC=y`（原厂第一阶段 `qcom-spmi-pmic.ko`；ACK
    `drivers/mfd/qcom-spmi-pmic.c`）
  - `CONFIG_PINCTRL_QCOM_SPMI_PMIC=y`（PMIC GPIO/MPP，触摸/ICC/ADC 使用）
  - `CONFIG_ARM_QCOM_CPUFREQ_HW=y`（原厂 `qcom-cpufreq-hw.ko`；ACK
    `drivers/cpufreq/qcom-cpufreq-hw.c`）
- run 63（commit `75d1e18`）验证通过：构建日志显示编出
  `qcom-spmi-pmic.o`、`pinctrl-spmi-gpio.o`、`pinctrl-spmi-mpp.o`、
  `qcom-cpufreq-hw.o`，且此前 `qcom-pdc.o`、`gunyah_wdt.o`、`qcom-ipcc.o`、
  `qcom_hwspinlock.o` 仍在；GKI 7.3.11、3 个测试镜像、18 个厂商模块（含
  `msm_drm.ko`）与 vermagic 全部通过。
- 测试镜像 kernel 39,391,744 字节；产物 artifact `ace6-gki-7311-63`（102.0 MB）。
- 真机仍待反馈：run 60 `boot-auto.img` 时深绿色纯屏、<10 秒自动重启、PC 无 USB；
  run 62/63 已启用 Gunyah watchdog 等驱动，需验证是否不再自动重启。


### USB/ADB 配置审计（run 63 后）

- 7.3 构建配置中 USB gadget 全部为内建（不是未加载的模块）：
  `CONFIG_USB=y`、`CONFIG_USB_GADGET=y`、`CONFIG_USB_CONFIGFS=y`、
  `CONFIG_USB_F_FS=y`、`CONFIG_USB_CONFIGFS_F_FS=y`、`CONFIG_USB_DWC3=y`、
  `CONFIG_USB_DWC3_QCOM=y`、`CONFIG_USB_LIBCOMPOSITE=y`、`CONFIG_USB_F_SERIAL=y`、
  `CONFIG_USB_F_ACM=y`；
- Type-C/角色切换/USB PHY：`CONFIG_TYPEC=y`、`CONFIG_TYPEC_UCSI=y`、
  `CONFIG_USB_ROLE_SWITCH=y`、`CONFIG_EXTCON=y`、`CONFIG_PHY_QCOM_QMP_USB=y`、
  `CONFIG_PHY_QCOM_EUSB2_REPEATER=y`、`CONFIG_PHY_QCOM_M31_EUSB=y`。
- 因此 PC 无 ADB/USB 反应不是缺 USB gadget 模块或 configfs 配置，更可能是早期
  启动/用户态未起来，或 USB 角色/PHY 由未移植的 vendor 模块（如 qcom USB
  role switch）处理；需 run 63 停住后再判断。


### run 64：内建 legacy g_serial + ttyGS0 内核 console（USB 串口日志调试通道）

- 目的：Android 的 ADB 依赖用户态通过 configfs 绑定 USB gadget；用户态没起来时 PC
  完全看不到 USB 设备。内核内建 legacy `CONFIG_USB_G_SERIAL=y` 会自动绑定 UDC；
  开启 `CONFIG_U_SERIAL_CONSOLE=y` 后，`gserial_alloc_line()`（由 `f_serial.c` 调用）
  在分配 line 0 时执行 `gs_console_init()`，注册名为 `ttyGS`、index 0 的内核 console。
  测试镜像 cmdline 追加 `console=ttyGS0`，即可把 7.3 的 printk 日志通过 USB CDC ACM
  串口输出到 PC，不依赖 pstore/ADB/用户态。
- 配置：`device/ace6/base.config` 新增 `CONFIG_USB_G_SERIAL=y`、
  `CONFIG_U_SERIAL_CONSOLE=y`；`scripts/make_boot_test.sh` 的三个测试镜像 cmdline
  均追加 `console=ttyGS0`。
- run 64（commit `4ea6e1f`，run `53303377490`，artifact `ace6-gki-7311-64`，
  102,012,463 字节）验证通过：构建日志确认 `CONFIG_USB_G_SERIAL=y`、
  `CONFIG_U_SERIAL_CONSOLE=y` 被 olddefconfig 保留，并编出
  `drivers/usb/gadget/legacy/serial.o`、`drivers/usb/gadget/function/u_serial.o`；
  GKI、3 个测试镜像（含 `console=ttyGS0`）、18 个厂商模块全部通过。
- 注意：legacy g_serial 会占用 UDC，可能阻止 Android 的 configfs/adb gadget 绑定，
  当前仅作为调试通道；拿到日志后再决定移除或拆成独立调试镜像。
- 本机根目录新增 `capture-serial.ps1`，可在 PC 上抓取 COM 口输出到
  `ace6-serial.log`（`-Port COMx -Seconds 30`，或省略 `-Port` 等待新 COM 口）。


### run 65：真实的 msm_ext_display.ko 编出（run 53305896056 / artifact ace6-gki-7311-65）

- 从官方 `vendor/qcom/opensource/mm-drivers/msm_ext_display` 编译出真实的
  `msm_ext_display.ko`（235 KB），vermagic
  `7.3.11-ace6 SMP preempt mod_unload modversions aarch64`，已进入 MANIFEST。
- 7.3 适配仅需把 `src/msm_ext_display.c` 的
  `static int msm_ext_disp_remove(struct platform_device *pdev)` 改为
  `static void` 并去掉末尾 `return ret;`（7.3 platform_driver.remove 返回 void）；
  所用 extcon API（devm_extcon_dev_allocate/register/unregister、
  extcon_set_state_sync、extcon_get_state）在 ACK 7.3 中均存在。
- run 65（commit `d3d0e63`）验证通过：`msm_ext_display build OK`，GKI、3 个
  测试镜像（含 g_serial/ttyGS0 console）、19 个厂商模块（含 `msm_drm.ko` 35 MB）
  全部通过；artifact `ace6-gki-7311-65`（102,121,060 字节）。
- 目前 `msm_drm.ko` 里仍用 `vendor-compat/ace6_extra_stubs.c` 的
  `msm_ext_disp_register_intf/deregister_intf` stub；下一步可删除这两个 stub，
  让 msm_drm 通过 KBUILD_EXTRA_SYMBOLS 引用真实的 msm_ext_display.ko。
- 真机仍卡在早期日志：run 64 内建 legacy g_serial + ttyGS0 console，预期
  PC 出现 USB CDC ACM COM 口以直接读取 7.3 日志；等待用户真机结果。


### run 66：msm_drm 接入真实 msm_ext_display.ko（run 53308178261 / artifact ace6-gki-7311-66）

- 删除 `vendor-compat/ace6_hdcp_stubs.c` 中的 `msm_ext_disp_register_intf` 与
  `msm_ext_disp_deregister_intf` 两个 stub。
- `scripts/build_vendor_probe.sh` 显示构建传递
  `KBUILD_EXTRA_SYMBOLS=$EXTDISP/Module.symvers`，让 msm_drm 引用真实
  `msm_ext_display.ko` 的导出符号。
- run 66 验证通过：
  - `probe: msm_ext_display build OK`、`probe: display build OK`；
  - MANIFEST：`msm_drm.ko | vermagic=7.3.11-ace6 ... | depends=msm_ext_display`，
    `msm_ext_display.ko | vermagic=7.3.11-ace6 ... | depends=`；
  - GKI、3 个测试镜像、19 个厂商模块全部通过。
- run 66 artifact `ace6-gki-7311-66`，102,120,591 字节；kernel 39,391,744 字节。
- 现在真实模块替换 stub 的第一个接口（mm-drivers msm_ext_display）已完成；
  其余显示私有接口（ADFR/OFP/HDCP/HW-fence/synx 等）仍为探测桩。


### run 67/68：真实 sync_fence.ko 编出（run 53311999745 / artifact ace6-gki-7311-68）

- 源码：`vendor/qcom/opensource/mm-drivers/sync_fence`（`qcom_sync_file.c`，模块
  `sync_fence.ko`，Kbuild 由 `CONFIG_QCOM_SPEC_SYNC` 控制）。
- run 67 首次试编失败：
  - `dma_fence_array_create()` 在 7.3 只有 4 个参数（去掉 signal_on_any）；
  - `struct dma_fence` 不再有 `lock` 成员；
  - `dma_fence_enable_sw_signaling()` 被移除。
- run 68（commit `6d5d169`）在探测构建的源码拷贝中做 7.3 适配：
  - `dma_fence_array_create()` 去掉第 5 个 `signal_any`；
  - `fence->lock` → `dma_fence_spinlock(fence)`；
  - `dma_fence_enable_sw_signaling()` → `dma_fence_enable_signaling()`。
- run 68 验证通过：`probe: sync_fence build OK`，MANIFEST：
  `sync_fence.ko | vermagic=7.3.11-ace6 SMP preempt mod_unload modversions aarch64 | depends=`；
  GKI、3 个测试镜像、20 个厂商模块（含 `msm_drm.ko` / `msm_ext_display.ko`）全部通过；
  artifact `ace6-gki-7311-68`，102,248,857 字节。
- 尚未删除 `vendor-compat/ace6_extra_stubs.c` 中的 `spec_sync_wait_bind_array` stub，
  也尚未让 msm_drm 依赖 `sync_fence.ko`（下一步可删除 stub 并加入 KBUILD_EXTRA_SYMBOLS）。


### run 69：msm_drm 接入真实 sync_fence.ko（run 53314722913 / artifact ace6-gki-7311-69）

- 删除 `vendor-compat/ace6_hdcp_stubs.c` 中的 `spec_sync_wait_bind_array` stub；
  源码 `mm-drivers/sync_fence/src/qcom_sync_file.c` 导出
  `EXPORT_SYMBOL_GPL(spec_sync_wait_bind_array)` 提供真实实现。
- `scripts/build_vendor_probe.sh` 显示构建的 `EXT_SYMS` 追加
  `$SYNC_DIR/Module.symvers`（`KBUILD_EXTRA_SYMBOLS` 同时含 msm_ext_display 与
  sync_fence）。
- run 69 验证通过（commit `aafe4a3`）：
  - 日志：`probe: msm_ext_display build OK`、`probe: sync_fence build OK`、
    `probe: display build OK`；
  - MANIFEST：`msm_drm.ko | vermagic=7.3.11-ace6 SMP preempt mod_unload modversions aarch64 | depends=msm_ext_display,sync_fence`，
    `msm_ext_display.ko | ... | depends=`，`sync_fence.ko | ... | depends=`；
  - artifact `ace6-gki-7311-69`，102,249,727 字节；厂商模块仍为 20 个，GKI、
    3 个测试镜像全部通过。
- 目前 msm_drm 仍保留的探测桩：HDCP、OFP、ADFR、HW-fence、synx、mmrm、mem_buf 等
  私有接口；真实模块替换工作继续。
