# 设备调研笔记（2026-12-30）

以下内容来自本机原厂分区备份（`boot_a` / `vendor_boot_a` / `dtbo_a`，经核对为当前
ColorOS 17、内核 6.6.118 的镜像）和原厂模块清单。

## 设备树

- `vendor_boot_a.img` 的 ramdisk 之后有基础 SoC DTB，包含 sun / sunp / tuna / kera
  等平台；本机对应的根 compatible 是 `qcom,sun`（不是 `qcom,sm8750`）。
- `dtbo_a.img` 有 10 个 ktm 设备叠加 DTB，model 为
  `Qualcomm Technologies, Inc. Sun MTP,ktm-g_ti` 或 `...ktm-g_mpc`。
- 运行系统里 `ro.boot.dtbo_idx = 9`，即实际生效的是 dtbo #9：model
  `ktm-g_mpc`，`oplus,gauge-id = <4>`，`oplus,hw-id = <0x28 0x18 0x21 0x11 0x19 0x20>`，
  `qcom,touch-active = "st,fts"`。`ro.board.platform = sun`，`ro.boot.prjname = 24851`。
- 因此 ACK 7.3 里按 `qcom,sm8750` 匹配的上游驱动不会直接绑定原厂 DT：需要在驱动
  里补 `qcom,sun` 兼容别名，或者改写设备树；UBWC、SMMU 等平台数据表也需要补上
  sm8750 / sun 的条目。

## 显示与触摸（来自 dtbo #9）

- 面板节点 `qcom,mdss_dsi_panel_AA605_P_7_A0020_dsc_cmd`（DSC 命令模式），挂在
  `fragment@110 / qcom,mdss_mdp@ae00000` 下；基础属性在叠加层里。
- 触摸：DT 同时存在 `st_fts@49`（SPI，`qcom,touch-active = "st,fts"`，当前激活）
  和 `synaptics_tcm_hbp@0` 两个节点。ACK 7.3 上游的 `TOUCHSCREEN_STMFTS` 是 I2C
  且 compatible 为 `st,stmfts`，和这里的 SPI `st,fts` 不匹配；触摸还要看一加官方
  触摸驱动/QTS 链路。

## 原厂模块

- vendor_boot 第一阶段：519 个 `.ko`；`modules.load` 149 条，
  `modules.load.recovery` 510 条，`modules.blocklist` 63 条。
- `system_dlkm.load` 78 条，`vendor_dlkm.load` 635 条。
- 相应清单见 `device/ace6/`。

## ACK 7.3 已内建的 SM8750 支持

- 时钟：gcc / dispcc / camcc / gpucc / tcsrcc / videocc / cambistmclkcc
- `pinctrl-sm8750`，interconnect `sm8750`
- msm DRM 的 DPU 12.0 catalog、SM8750 DSI PHY
- `sm8750.dtsi`、`sm8750-mtp.dts`、`sm8750-qrd.dts`
- 注意：GKI defconfig 默认关闭 `QCOM_SCM`、`QCOM_RPMH`、`QCOM_SMEM`、
  `QCOM_PMIC_GLINK` 等，设备配置里需要逐项打开并补依赖。
