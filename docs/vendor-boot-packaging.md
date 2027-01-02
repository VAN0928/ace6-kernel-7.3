# 7.3 `vendor_boot` / 厂商模块打包计划

本文记录对 Ace 6 原厂 `vendor_boot_a.img` 备份的结构分析，以及把 7.3 模块
打进可刷镜像的计划。原厂镜像仅在本机分析，**不提交到仓库**。

## 原厂 `vendor_boot_a.img` 结构（实测）

- 镜像类型：Android boot header v4 的 `vendor_boot` 镜像，原厂大小
  100,663,296 字节。
- 解包出的部分：
  - `vendor_ramdisk00`：19,799,462 字节，**LZ4 legacy 压缩**，解压后为
    67,695,360 字节的 newc cpio；
  - `dtb`：6,821,771 字节（base DT）；
  - `bootconfig`：232 字节，内容为：
    ```
    androidboot.hardware=qcom
    androidboot.memcg=1
    androidboot.usbcontroller=a600000.dwc3
    androidboot.load_modules_parallel=true
    androidboot.hypervisor.protected_vm.supported=true
    androidboot.vendor.qspa=true
    androidboot.serialconsole=0
    ```
- vendor ramdisk 解压后有 530 个 cpio 条目：
  - 顶层有 `first_stage_ramdisk/`、`lib/`；
  - `lib/modules/` 下有 **519 个 `.ko`**（6.6 原厂模块，vermagic 远不是
    7.3，不能直接加载）；
  - `lib/modules/` 还有：
    - `modules.load`：第一阶段加载清单，**149 个模块**；
    - `modules.load.recovery`；
    - `modules.dep`（约 125 KB）；
    - `modules.alias`、`modules.softdep`、`modules.blocklist`；
  - 包含的关键模块举例：`msm_drm.ko`（7.8 MB）、`oplus_chg_v2.ko`（12.4 MB）、
    `oplus_hbp_core.ko`、`oplus_bsp_tp_hbp_syna_s3910.ko`、
    `panel_event_notifier.ko`、`synx-driver.ko`、`drm_display_helper.ko` 等。
- `modules.load` 中的 149 项主要是：显示器/时钟/互连/UFS/PMIC/RPMH/SMMU/
  QCOM SCM/IPCC/thermal 等第一阶段必需驱动，以及 OnePlus 调度相关模块。

## 我们已有的 7.3 模块

- GKI 构建产出 **241 个 GKI 模块**（CI artifact 的
  `dist/modules-gki-7311.tar.gz`）。
- 厂商探测构建产出 **18 个厂商 `.ko`**（`dist/vendor-probe/`，run 57 起含
  35 MB `msm_drm.ko`，但其依赖大量探测桩，功能不完整）。
- 按文件名比对：原厂 519 个模块中只有 20 个名字出现在我们的 GKI/厂商模块
  集合里；原厂 `modules.load` 的 149 项中只有 7 项有同名 7.3 模块
  （`boot_mode`、`buildvariant`、`device_info`、`oplus_bsp_boot_projectinfo`、
  `oplus_charger_present`、`oplus_ftm_mode`、`oplusboot`）。
- **但名字比对不等同于真实缺口**：`device/ace6/base.config` 已把大量原厂
  第一阶段驱动内建进 7.3 Image，例如：
  - `CONFIG_SM_GCC_8750=y`、`CONFIG_COMMON_CLK_QCOM=y`、`CONFIG_QCOM_CLK_RPMH=y`；
  - `CONFIG_PINCTRL_SM8750=y`、`CONFIG_INTERCONNECT_QCOM_SM8750=y`；
  - `CONFIG_SCSI_UFS_QCOM=y`、`CONFIG_PHY_QCOM_QMP_UFS=y`、
    `CONFIG_PHY_QCOM_QMP=y`；
  - `CONFIG_QCOM_RPMH=y`、`CONFIG_REGULATOR_QCOM_RPMH=y`、
    `CONFIG_SPMI_MSM_PMIC_ARB=y`；
  - `CONFIG_QCOM_SCM=y`、`CONFIG_QCOM_SMEM=y`、`CONFIG_QCOM_AOSS_QMP=y`、
    `CONFIG_QCOM_COMMAND_DB=y`、`CONFIG_QCOM_LLCC=y`、`CONFIG_QCOM_TSENS=y`；
  - `CONFIG_ARM_SMMU=y`、`CONFIG_QCOM_Q6V5_PAS=y`、`CONFIG_QCOM_MDT_LOADER=y`；
   - `CONFIG_QRTR=y`、`CONFIG_RPMSG_QCOM_GLINK_SMEM=y`。
  因此原厂 `modules.load` 中的这些模块在 7.3 上不需要再加载同名 `.ko`。
  - UFS 内联加密已确认内建：`CONFIG_SCSI_UFS_QCOM=y` 与
    `CONFIG_SCSI_UFS_CRYPTO=y` 会 `select QCOM_INLINE_CRYPTO_ENGINE`，
    实测构建配置里 `CONFIG_QCOM_INLINE_CRYPTO_ENGINE=y`；ACK 7.3 的
    `drivers/soc/qcom/ice.c` 支持原厂 DT 的 legacy `"ice"` reg 资源，且
    `drivers/ufs/host/ufs-qcom.c` 会调用 `ufs_qcom_ice_init()`。所以原厂
    `qcom_ice.ko`、`ufshcd-crypto-qti.ko` 不需要移植（basic ICE/FBE 已覆盖；
    原厂 `qcom,ice-use-hwkm`/`shared-ice-cfg` 的 HWKM 行为仍待真机验证）。
  - PDC 已内建（run 60）：`CONFIG_QCOM_PDC=y`，构建出
    `drivers/irqchip/qcom-pdc.o`；ACK 驱动匹配原厂 DT 的
    `qcom,sun-pdc` / `qcom,pdc` 回退，原厂 `qcom-pdc.ko` 不需要再加载。
  仍需逐项核对哪些第一阶段模块既没有内建、也没有编出（例如
  `phy-qcom-ufs-qmp-v4-sun`、`crm-v2`、`gh_*`、`mem_buf*`、
  `qcom_iommu_util`、`iommu-logger`、`icc-*` 等按配置核对）。

## 为什么 `boot.img` 不能直接放厂商模块

- GKI 的 `boot.img` 只包含 kernel（本机原厂 `boot_a` 与我们的测试镜像
  ramdisk 都为 0）。厂商模块的正常位置是：
  1. `vendor_boot` 的 vendor ramdisk（第一阶段模块，`lib/modules` + modules.load）；
  2. `vendor_dlkm` 分区（第二阶段模块，`/vendor/lib/modules` 等）。
- 把模块塞进 `boot.img` 的 ramdisk 不符合该设备的 GKI 启动流程，bootloader
  可能忽略 boot ramdisk；`vendor_boot`/`vendor_dlkm` 才是正确目标。

## 计划

1. **模板与工具**：需要一个原厂 `vendor_boot` 镜像作为模板（dtb、vendor
   init 脚本/firmware 和模块目录结构都在里面）。模板只留在本机，不提交仓库；
   CI 中无法直接获得原厂私有内容时，可由本机脚本用下载的 artifact 组装。
2. **实验包 1（只替换已有模块）**：
   - 在模板 vendor ramdisk 的 `lib/modules/` 中用同名 7.3 模块替换原厂模块
     （risk：其余 6.6 模块仍无法加载）；
   - 用 `mkbootimg.py --vendor_boot` 按原 header v4 参数重打包；
   - 目的只是验证 vendor_boot 打包/刷入/加载路径，不代表能开机。
   - **本地初版结果（2027-01-02，未提交二进制）**：
     - 产物：本机工作区根目录的 `vendor_boot-test.img`（100,663,296 字节，
       与原厂 vendor_boot 同尺寸，未放进仓库）；
     - 用原厂 vendor ramdisk 模板（530 个 cpio 条目），替换 21 个同名模块
       （14 个 7.3 厂商模块 + 7 个同名 GKI 模块）；另加入 4 个原库存中没有的
       厂商模块和 234 个 GKI 模块，共追加 238 个模块，合计 757 个模块；
     - vermagic 检查：259 个模块为 `7.3.11-ace6`（18 厂商 + 241 GKI），
       498 个仍是原厂 6.6 模块；
     - 用每个 `.ko` 的 `.modinfo` 重建了 `modules.dep`（47 KB）、
       `modules.alias`（141 KB）、`modules.softdep`，保留 `modules.load`
       （149 项）、`modules.load.recovery`、`modules.blocklist` 不变；
     - 仍有两个原厂 6.6 依赖找不到对应模块：`camera.ko`、`msm_kgsl.ko`
       （原厂 vendor_boot 里也没有，应该来自 vendor_dlkm）；
     - 新 ramdisk 为 gzip 压缩（47,166,826 字节；内核 `CONFIG_RD_GZIP=y`），
       dtb（6,821,771 字节）与 bootconfig（232 字节）原样保留；
     - header 与原厂一致：v4、page 4096、base 0、kernel_offset 0x8000、
       ramdisk_offset 0x1000000、dtb_offset 0x1f00000、tags_offset 0x100、
       vendor_ramdisk_table 1 项（108 字节）；
     - **没有 AVB footer**（原厂镜像末尾有 AVB footer），未做任何真机测试；
     - 预期问题：498 个 6.6 模块仍会因 vermagic 加载失败，`modules.load`
       中只有 7 项被替换为 7.3 模块（其余仍 6.6）；追加的 238 个 GKI 模块
       不在 `modules.load` 中，不会自动加载。因此该实验包**不预期能正常开机**，
       只用于后续验证 vendor_boot 打包/加载路径。
3. **可启动的第一阶段集合**：
   - 根据 7.3 base.config 的内建清单，逐项核对原厂 `modules.load`，列出
     “既未内建也未编出”的模块并逐个移植（或改为内建）；
   - 用 `depmod` 生成准确的 `modules.dep`/`modules.alias`/`modules.softdep`；
   - 生成新的 `modules.load`（7.3 第一阶段清单），替换原 vendor ramdisk
     中对应内容，保留 dtb/bootconfig/other files，重打包 `vendor_boot`。
4. **第二阶段模块**：显示（真实无桩版本）、触摸、充电等通常在
   `vendor_dlkm`；需要对应的原厂 `vendor_dlkm.img` 作模板并替换模块，或
   用新的 vendor init 脚本从 vendor_boot 加载。此部分尚未开始。
5. **验证**：每次只刷 `boot_a`（或用户确认后的 `vendor_boot_a`），先备份；
   需要可读日志（pstore 或 USB/ADB）才能确认模块加载失败点。

## 当前状态

- 本地已生成实验性 `vendor_boot-test.img`（见上，未提交、未真机测试）；
  CI 的测试 artifact 仍只含 kernel Image。
- 最优先仍是解决 7.3 早期日志抓取（`/sys/fs/pstore` 为空），否则无法判断
  模块加载和启动卡点。
