# 首次真机启动测试包（boot-only）

**状态**：这是真机试启动用的测试镜像，不是可用系统。目前只编译通过了
GKI 内核 + 20 个厂商模块（触摸 4、UFCS、充电主模块及 10 个依赖，加上
  `msm_drm.ko` 35 MB、真实的 `msm_ext_display.ko` 235 KB、真实的 `sync_fence.ko`；
  均只在 artifact 的
  `dist/vendor-probe/`，**未打进 boot 镜像**）。
  `msm_drm.ko` 为打通 7.3 编译/modpost 使用了大量探测桩（HDCP/OFP/ADFR/TEE/
  HW-fence 等私有接口不是真实实现），**不代表显示功能可用**。**大概率到不了 ColorOS**。它的目的是验证内核能否启动，并通过 ramoops/pstore、USB `ttyGS0` console 抓最早启动日志。

## 产物

- CI run：[53314722913](https://github.com/VAN0928/ace6-kernel-7.3/actions/runs/53314722913)
- Artifact：`ace6-gki-7311-69`，解压后的
  `dist/ace6-boot-test/` 下有 `boot.img`、`boot-auto.img`、`boot-88000000.img`
  以及对应的 `header*.txt`、`SHA256SUMS`。
- 已校验的头部：`ANDROID!`、header version 4、kernel size 39,391,744 字节、
  ramdisk size 0、cmdline `ace6_modload_tolerate=1 loglevel=7 panic=0 ace6_hold_reboot=1 ace6_ramoops=0x880000000,0x240000`、
  boot signature size 0。与原厂 `boot_a` 一样是 header v4、无 ramdisk、
  无签名。
- 内核 `Image` 含：ACK 7.3.6 + Linux v7.3.11、Ace 6 base.config、
  `patches/ace6/0001-gki-boot-compat.patch`（含 `ace6_modload_tolerate`
  模块加载容错）、`0002-sm8750-sun-compat.patch`（17 个驱动的 sun/USB 别名）、
  `0003-ramoops-qcom.patch`（绑定原厂 `qcom,ramoops` / `memory-region`）、`0004-hold-reboot-debug.patch`（`ace6_hold_reboot=1` 调试开关）、`0005-ramoops-cmdline-override.patch`（`ace6_ramoops=地址,大小` 调试参数）。

## 刷前确认

- Bootloader 已解锁，当前槽位为 `a`，且已有 OrangeFox recovery 或别的回退手段。
- 设备上/电脑上保留了当前系统原厂的 `boot_a` 备份（以及 `init_boot`、
  `vendor_boot`、`dtbo`、`vbmeta`、`vendor_dlkm`、`system_dlkm` 等完整备份）。
- 不要格式化 data；本测试不写 `init_boot_a`、`vendor_boot_a`、`dtbo_a`、
  `vbmeta_a`，只写 `boot_a`。
- 如果设备开启了 AVB 校验，未签名 boot 可能被拒绝启动，需要先了解自己的
  vbmeta/解锁状态再决定是否测试。

## 刷入（任选其一，都会覆盖 boot_a 当前内核）

先把 `boot.img` 放到手机 `/sdcard/ace6-boot-test/boot.img`。

在 OrangeFox recovery 的终端里（先备份当前 boot_a）：

```sh
mkdir -p /sdcard/ace6-boot-test-backup
dd if=/dev/block/bootdevice/by-name/boot_a of=/sdcard/ace6-boot-test-backup/boot_a.img bs=1M
sync
```

确认备份大小与分区一致后刷入：

```sh
dd if=/sdcard/ace6-boot-test/boot.img of=/dev/block/bootdevice/by-name/boot_a bs=1M
sync
```

或在 fastboot 模式下执行 `fastboot flash boot_a boot.img`（确认当前活动槽位
为 a）。

## 启动与抓日志

1. 重启进入系统。预期：黑屏/停在开机早期——因为厂商模块和显示驱动不完整。
   测试内核带 `ace6_hold_reboot=1`：程序发起的 `kernel_restart()` 会被挂起并
   在日志里打印 `ace6: restart ... held`，**尽量不让设备自动循环重启**，方便
   等待进入系统/ADB 抓实时日志（如果设备停在半路，长按电源键+音量上键强制
   复位）。若自动重启来自 watchdog 等紧急路径，仍可能重启。
2. 强制重启进入 OrangeFox recovery（按设备组合键；若完全无法进入，用
   fastboot / EDL 回退到原厂 boot_a）。
3. 在 recovery 终端保存内核日志（不存在就跳过）：

   ```sh
   mkdir -p /sdcard/Download
   cp /sys/fs/pstore/console-ramoops-0 /sdcard/Download/ace6-7.3-console.log
   cp /sys/fs/pstore/pmsg-ramoops-0 /sdcard/Download/ace6-7.3-pmsg.log
   ```

   recovery 里 `/sys/fs/pstore` 是否能看到这次启动的 ramoops 日志取决于
   recovery 内核是否使用同一块 reserved memory；如果没有，可以回到原厂系统
   后再找 `pstore`（若已 root），或者把现象告诉我再调日志方案。
4. 把抓到的日志文件交给 AI 分析。

## 回滚

在 OrangeFox 终端：

```sh
dd if=/sdcard/ace6-boot-test-backup/boot_a.img of=/dev/block/bootdevice/by-name/boot_a bs=1M
sync
```

或 fastboot 刷回原厂/之前备份的 `boot_a.img`。本测试从未写 `init_boot_a`，
无需恢复它。

## 风险

仍在早期阶段：重启失败、黑屏、反复重启都可能发生；务必先确认备份与回退方式，
不要拿无法承受数据丢失的设备测试。

## 2027-01-02 真机测试记录（run 33/34，带 `ace6_hold_reboot=1`）

- 刷入测试 boot 镜像后，手机**没有自动重启**（`ace6_hold_reboot` 生效，说明之前
  的自动重启是程序调用 `kernel_restart()` 触发的）。
- 停住时**电脑上没有 ADB 设备**，无法用 `adb shell dmesg` 抓实时日志；屏幕无输出。
- 从 OrangeFox recovery 的 `/sys/fs/pstore/console-ramoops-0` 复制出的文件
  约 253,936 字节，内容逐字节损坏（不是压缩流），只能辨认出约 1.4 秒处的
  `rpmh-regulator`、`OPLUS_CHG`、`zram`、`libfdt`、`touch-hbp` 等启动片段。
  这更可能是 recovery 自己的 6.6 内核写/读的日志（与 7.3 的 ramoops 区域/格式
  不一致），或 stock 6.6 内核按旧格式读 7.3 写的 ramoops；**不能作为测试内核
  日志使用**。需要新的日志抓取通道（USB/ADB 起来，或自定义 initramfs 转存）。
- 此前还拿到过一份约 249,840 字节的 `console-ramoops-0`，同样损坏，能辨认到
  约 11.5 秒处反复出现 `gdsc ... sync_state() pending due to ...`，无法确定
  更晚的失败点。

### 跨内核读 ramoops：用 `ace6_ramoops` 把 7.3 的 pstore 固定到 6.6 的地址

7.3 测试内核的 `console-ramoops` 是明文写入的（不压缩）；从 recovery 读出乱码的
最大嫌疑是**6.6 recovery/stock 内核与 7.3 为动态 `ramoops_mem`（`alloc-ranges`，
无固定 `reg`）选到了不同的物理地址**，于是 recovery 读的位置不是 7.3 写的位置。

为此增加了调试用补丁 `patches/ace6/0005-ramoops-cmdline-override.patch`：
cmdline 参数 `ace6_ramoops=<物理地址>,<大小>`。它在 arm64 扫描 `reserved-memory`
之前用 `memblock_reserve()` 占住该区间，并让 ramoops 改用该区间；启动日志会打印
`ace6: ramoops override: ... (DT picked ...)`。

已从 OrangeFox recovery 的 `dmesg | grep -i ramoops` 得到 6.6 用的地址：
`0x240000@0x880000000`。因此 run 43 起（run 62 仍相同）的测试镜像 cmdline 已带上
`ace6_ramoops=0x880000000,0x240000`。启动日志里应出现
`ace6: ramoops override: 0x240000@0x880000000 (DT picked ...)`。

获取方式：在 recovery 的 `dmesg` 里看到 `ramoops: using 0x240000@0x880000000`。

### 2027-01-02 真机测试记录（run 55）：recovery 的 `/sys/fs/pstore` 为空

- 刷入 run 55（带 `ace6_ramoops=0x880000000,0x240000`）后，用户进 OrangeFox
  recovery 查看 `/sys/fs/pstore/` 为**空**，没有拿到 7.3 的日志。
- 待确认的原因：
  - `0x880000000` 换算为 34 GB，对 16 GB 的 Ace 6 而言偏高；实际 recovery
    dmesg 可能是 `0x88000000`（少一个 0，约 2.1 GB），若如此则当前 cmdline 地址错误，
    需要改成准确地址后重出镜像；
  - OrangeFox 启动时可能已经读取/移走了 `console-ramoops-0`，需要到 `/tmp`、
    `/sdcard` 搜索 `*ramoops*`/`*pstore*`，并用 `ls -la /sys/fs/pstore` 确认；
    已解包本机 OrangeFox ramdisk 检查：其 `system/etc/init/hw/init.rc` 在 `on fs`
    会执行 `mount pstore pstore /sys/fs/pstore`，没有发现 recovery 脚本读取或清理
    pstore；因此空目录更可能是 7.3 没有在 recovery 读取的地址写入有效记录，
    或 pstore 未挂载（需在 recovery 里 `mount | grep pstore` 确认）；
  - 也可能是 7.3 的 `ramoops_probe` 因地址无效或资源冲突失败，需要 recovery 的
    `dmesg | grep -i -E 'ramoops|pstore'` 与 `/proc/iomem` 的 System RAM 范围；
    `0x880000000` 也可能是有效地址（部分 64 位平台存在 32GB 以上的高内存区），
    以 recovery 的 `dmesg` 原样输出为准。
- 在拿到可读日志前，7.3 测试内核的早期启动失败点仍未知；run 57 的测试 boot 镜像
  与 run 55 相同（cmdline 未变），仍等待 recovery 侧信息。
- **先排除 pstore 未挂载**：OrangeFox ramdisk 中的
  `mount pstore pstore /sys/fs/pstore` 只出现在 `system/etc/init/hw/init.rc`，
  recovery 自己的 init 不一定执行它。请在 recovery 终端手动执行：
  ```sh
  mount -t pstore pstore /sys/fs/pstore 2>/dev/null
  ls -la /sys/fs/pstore
  ```
  如果挂载后出现 `console-ramoops-0`/`pmsg-ramoops-0`，说明之前只是没挂载。
  同时请执行 `uname -r`，确认 OrangeFox recovery 当前运行的是 6.6 原厂内核
  还是 7.3 测试内核（这决定 `dmesg` 里 `ramoops: using ...` 是哪一个内核的地址）。

### 真机反馈（run 55）与 run 62 三个诊断变体

- 用户实测 run 55：**没有自动重启、PC 完全认不到 USB 设备（无 ADB）、
  recovery 里 `/sys/fs/pstore/` 为空**。说明 7.3 停在很早的阶段，连 USB gadget
  都没起来，无法用 adb 抓日志；pstore 也未能在 recovery 看到。
- run 62 的 artifact 额外提供两个测试镜像（与 `boot.img` 同一个 kernel Image，
  只改 cmdline）：
  - `boot-auto.img`：cmdline 为 `ace6_modload_tolerate=1 loglevel=7 panic=0
    ace6_hold_reboot=1`，**不带 `ace6_ramoops`**，让 7.3 使用 DT 动态选出的
    ramoops 地址（验证是不是我们的地址覆盖导致 pstore 为空）；
  - `boot-88000000.img`：cmdline 带 `ace6_ramoops=0x88000000,0x240000`（比用户
    报告的地址少一个 0 的候选）。
- 建议按顺序试：先刷 `boot-auto.img`，重启等停住→进 OrangeFox 看
  `/sys/fs/pstore/` 是否有文件（即使是乱码也把文件或大小告诉我）；若仍为空，
  再试 `boot-88000000.img`。每次只写 `boot_a`，先备份；回滚用备份的 `boot_a.img`。

### 原厂 6.6 的 `qcom,ramoops` 路径核对与 run 59 安全校验

- OnePlusOSS ace_6 的 6.6 内核中，`qcom,ramoops` 由
  `drivers/soc/qcom/qcom_dynamic_ramoops.c` 的 `qcom_ramoops_probe` 处理：
  它解析 `memory-region` 得到 `rmem->base/size`，读取 `mem-type=2`、
  `console-size=0x40000`、`pmsg-size=0x200000`、`ecc-size`（未设置 => 0），
  再创建一个 `"ramoops"` 平台设备，真正写 pstore 的仍是上游
  `fs/pstore/ram.c`。6.6 与 7.3 的 `mem-type` 枚举一致（2 = MEM_TYPE_NORMAL），
  ECC 均为 0；因此两边 pstore 的布局应兼容，空 pstore 不是格式差异导致。
- run 59（commit `7376fb2`）给 `ace6_ramoops` 增加
  `memblock_is_region_memory(addr, size)` 校验：若指定地址不在内存范围内，
  打印错误并忽略覆盖，ramoops 回退到 DT 自选地址，避免把无效物理地址交给
  ioremap/ramoops 导致更早失败。默认 cmdline 仍带 `ace6_ramoops=0x880000000,0x240000`；
  另有 `boot-auto.img`（不带覆盖）与 `boot-88000000.img`。

### 2027-01-02 真机反馈（run 60 `boot-auto.img`）：纯绿色屏幕 + <10 秒自动重启

- 用户刷 run 60 的 `boot-auto.img`（已核对 artifact 的 `header-auto.txt`：
  cmdline 为 `ace6_modload_tolerate=1 loglevel=7 panic=0 ace6_hold_reboot=1`，
  **不带 `ace6_ramoops`**）：设备屏幕出现**深色纯绿色界面**，**10 秒内自动重启**；
  期间 PC 没有任何 USB 设备反应；之后在 recovery 看 `/sys/fs/pstore/` 仍为空。
- 因为 cmdline 明确带 `ace6_hold_reboot=1`，这次自动重启**不是**
  `kernel_restart()` 路径（那会被我们的补丁挂起），而更像 **watchdog/紧急复位**。
  原厂第一阶段加载清单里有 `qcom_wdt_core.ko`、`qcom_enhance_watchdog.ko`、
  `gh_virt_wdt.ko`，而 7.3 测试内核都没有加载对应 7.3 驱动。
- ACK 7.3 的 `qcom_scm.c` 会根据 Gunyah watchdog SMCCC 服务创建 `gunyah-wdt`
  平台设备；`drivers/watchdog/gunyah_wdt.c` 的 probe 会调用
  `gunyah_wdt_stop()` 停掉 hypervisor watchdog。此前配置
  `CONFIG_GUNYAH_WATCHDOG` 为未设置（`# CONFIG_GUNYAH_WATCHDOG is not set`）。
- 另核对官方 sun DTSI：只有 `gh_watchdog: qcom,gh-watchdog` 节点，
  `sun-pmic-overlay.dtsi` 中还有 `depends-on-supply = <&gh_watchdog>`，没有
  `qcom,kpss-wdt` / `qcom,msm-watchdog` 节点。因此 ACK 的
  `qcom_scm_gunyah_wdt_init()` 不会被 DT watchdog 判断挡住，Gunyah watchdog
  是唯一 watchdog，`CONFIG_GUNYAH_WATCHDOG=y` 是对口的修复（不需要先试
  `CONFIG_QCOM_WDT`）。
- 直接扫描原厂 vendor_boot 的 `dtb` 二进制确认：包含 `qcom,ramoops`、
  `ramoops_mem`、`ramoops-region`、`qcom,gh-watchdog`、`qcom,ipcc`、
  `qcom,tcsr-mutex`；**没有** `qcom,kpss-wdt`、`qcom,msm-watchdog`；DTB 的
  `bootargs` 里也没有 `panic=`，不会覆盖 cmdline 的 `panic=0`。因此 ramoops
  节点确实存在，且 Gunyah watchdog 是唯一 watchdog。
- 进一步扫描 DTB 中所有含 `wdt`/`watchdog` 的字符串：只有
  `/hypervisor/qcom,gh-watchdog`，没有 `apss-wdt`/`kpss-wdt`/`msm-watchdog`；
  run 63 构建日志也确认 `qcom_scm.o`、`qcom_scm-smc.o`、`gunyah_wdt.o` 均编入
  Image。静态证据一致指向 Gunyah watchdog 是唯一 watchdog。
- run 62（commit `40fbbad`）已启用 `CONFIG_GUNYAH_WATCHDOG=y` 并启动验证。
  如果自动重启确实来自 Gunyah watchdog，设备应不再在 <10 秒内复位，从而有机会
  进入 hold/抓取日志。
- run 61 因新推送触发并发取消，其 `CONFIG_QCOM_IPCC=y`、
  `CONFIG_HWSPINLOCK_QCOM=y`（对应原厂第一阶段 `qcom-ipcc.ko`、
  `qcom_hwspinlock.ko`）与 `CONFIG_GUNYAH_WATCHDOG=y` 一起在 run 62 验证：
  run 62 构建日志确认编入 `qcom-pdc.o`、`gunyah_wdt.o`、`qcom-ipcc.o`、
  `qcom_hwspinlock.o`，18 个厂商模块与 GKI/测试镜像全部通过。
- run 63（commit `75d1e18`，run `53300459232`，artifact `ace6-gki-7311-63`）
  额外启用 `CONFIG_MFD_SPMI_PMIC=y`、`CONFIG_PINCTRL_QCOM_SPMI_PMIC=y`、
  `CONFIG_ARM_QCOM_CPUFREQ_HW=y`；构建日志确认编出 `qcom-spmi-pmic.o`、
  `pinctrl-spmi-gpio.o`、`pinctrl-spmi-mpp.o`、`qcom-cpufreq-hw.o`，且此前
  `qcom-pdc.o`、`gunyah_wdt.o`、`qcom-ipcc.o`、`qcom_hwspinlock.o` 仍在；
  GKI、3 个测试镜像、18 个厂商模块全部通过。
- **run 64（commit `4ea6e1f`，run `53303377490`，artifact `ace6-gki-7311-64`，102,012,463 字节）：
  USB 串口控制台调试通道**：
  - 配置新增 `CONFIG_USB_G_SERIAL=y`、`CONFIG_U_SERIAL_CONSOLE=y`；
  - ACK 的 `f_serial.c` 调用 `gserial_alloc_line()`；开启 `U_SERIAL_CONSOLE` 后，
    `gserial_alloc_line()` 在分配 line 0 时调用 `gs_console_init()` 注册
    `ttyGS0` 内核 console（`CONSOLE` 名为 `ttyGS`、index 0）；
  - legacy `g_serial` 内建后 `gserial_init()` 会自动 `usb_composite_probe()`
    绑定第一个 UDC，不需要 Android 用户态 configfs/ADB；
  - 测试镜像 cmdline 追加 `console=ttyGS0`；
  - 构建日志确认编出 `drivers/usb/gadget/legacy/serial.o`、
    `drivers/usb/gadget/function/u_serial.o` 以及
    `CONFIG_U_SERIAL_CONSOLE=y`、`CONFIG_USB_G_SERIAL=y` 均被保留。
  - 如果 DWC3 UDC 能注册，PC 设备管理器会出现 `USB Serial Device (COMx)`，
    用 115200 8N1 打开就能读取 7.3 的 dmesg，不依赖 pstore/ADB。注意：legacy
    `g_serial` 会占用 UDC，可能阻止 Android configfs/adb gadget，当前只作为
    调试通道；拿到日志后再决定是否移除或改成独立调试镜像。
  - 本机根目录提供 `capture-serial.ps1`：可 `-Port COMx -Seconds 30` 抓取到
    `ace6-serial.log`，或省略 `-Port` 自动等待新出现的 COM 口。
  - 另核对 ACK `drivers/usb/dwc3/drd.c`：DT 有 `usb-role-switch` 且没有
    `role-switch-default-mode` 时，`dwc3_setup_role_switch()` 默认把角色设为
  `USB_DR_MODE_PERIPHERAL`、`PRTCAP_DEVICE`，并注册 UDC；所以即使外部 Type-C
    role provider 没起来，DWC3 也应默认进入 peripheral 模式，g_serial 有机会
   自动绑定并让 PC 看到 CDC ACM 串口。
- **run 65（commit `d3d0e63`，run `53305896056`，artifact `ace6-gki-7311-65`，102,121,060 字节）：
  真实的 `msm_ext_display.ko` 编出**：
  - 从官方 `mm-drivers/msm_ext_display` 编译 `msm_ext_display.ko`（235 KB）；
  - 7.3 只需把 `msm_ext_display.c` 的 `static int msm_ext_disp_remove(...)` 改成
    `static void` 并去掉末尾 `return ret;`（7.3 的 `platform_driver.remove` 返回 void）；
  - 构建日志：`probe: msm_ext_display build OK`，MANIFEST：
    `msm_ext_display.ko | vermagic=7.3.11-ace6 SMP preempt mod_unload modversions aarch64 | depends=`
  - run 65 时 `msm_drm.ko` 仍用内部 `ace6_hdcp_stubs.c` 的
    `msm_ext_disp_register_intf`/`msm_ext_disp_deregister_intf` stub；run 66 已删除
    这两个 stub 并改为引用真实模块（见下）。
  - 厂商模块总数从 18 增至 19；GKI、3 个测试镜像、全部模块通过。
- **run 66（commit `4cc429a`，run `53308178261`，artifact `ace6-gki-7311-66`，
  102,120,591 字节）：msm_drm 接入真实 msm_ext_display**：
  - 删除 `vendor-compat/ace6_hdcp_stubs.c` 中 `msm_ext_disp_register_intf`、
    `msm_ext_disp_deregister_intf` stub；
  - 显示探测通过 `KBUILD_EXTRA_SYMBOLS=$EXTDISP/Module.symvers` 链接真实
    `msm_ext_display.ko` 导出符号；
  - MANIFEST 确认 `msm_drm.ko | ... | depends=msm_ext_display`，
    `msm_ext_display.ko | ... | depends=`；编译/modpost/vermagic 全部通过，
    厂商模块仍为 19 个。
- **run 67/68：真实的 `sync_fence.ko`（mm-drivers）**：
  - run 67 首次试编因 7.3 `dma_fence` API 变化失败：
    `struct dma_fence` 不再有 `lock` 成员、`dma_fence_enable_sw_signaling()` 被移除；
  - run 68 在探测构建的源码拷贝中适配：
    - `dma_fence_array_create()` 去掉第 5 个 `signal_any` 参数；
    - `fence->lock` → `dma_fence_spinlock(fence)`；
    - `dma_fence_enable_sw_signaling()` → `dma_fence_enable_signaling()`；
  - run 68（commit `6d5d169`，run `53311999745`，artifact `ace6-gki-7311-68`，
    102,248,857 字节）通过，MANIFEST：
    `sync_fence.ko | vermagic=7.3.11-ace6 SMP preempt mod_unload modversions aarch64 | depends=`；
  - 厂商模块总数增至 20；run 68 尚未删除
    `ace6_extra_stubs.c` 中的 `spec_sync_wait_bind_array` stub，也尚未让
    msm_drm 依赖 sync_fence。
- **run 69（commit `aafe4a3`，run `53314722913`，artifact `ace6-gki-7311-69`，
  102,249,727 字节）：msm_drm 接入真实 sync_fence**：
  - 删除 `vendor-compat/ace6_hdcp_stubs.c` 中的 `spec_sync_wait_bind_array` stub；
  - 显示构建的 `KBUILD_EXTRA_SYMBOLS` 同时加入
    `$EXTDISP/Module.symvers` 和 `$SYNC_DIR/Module.symvers`；
  - 日志：`probe: msm_ext_display build OK`、`probe: sync_fence build OK`、
    `probe: display build OK`；
  - MANIFEST：`msm_drm.ko | ... | depends=msm_ext_display,sync_fence`，
    `msm_ext_display.ko | ... | depends=`，`sync_fence.ko | ... | depends=`；
  - 厂商模块仍为 20 个；GKI、3 个测试镜像、全部模块通过。

### 下一步真机测试（用 run 69 / artifact `ace6-gki-7311-69`）

1. 在 PC 先运行工作区根目录的 `capture-serial.ps1`（可先拔掉手机 USB，再运行后再插上），
   或打开设备管理器准备观察是否出现 `USB Serial Device (COMx)`。
2. 备份并用 run 69 的 `boot-auto.img` 刷 `boot_a`（只动 boot_a）。
3. 重启后观察：
   - PC 是否出现新的 USB 串口/COM 口？若出现，用 115200 8N1 读取日志，并把
     `ace6-serial.log` 发我。
   - 是否还出现深绿色屏幕、是否还会 10 秒内自动重启？
4. 若没有串口设备，仍按原流程进 OrangeFox recovery：
   ```sh
   uname -r
   mount -t pstore pstore /sys/fs/pstore 2>/dev/null
   ls -la /sys/fs/pstore
   dmesg | grep -i -E 'ramoops|pstore'
   ```
   把输出或屏幕照片发我。
5. 回滚：把备份的 `boot_a.img` 刷回 `boot_a`。
