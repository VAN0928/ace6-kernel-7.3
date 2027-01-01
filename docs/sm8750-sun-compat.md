# SM8750 (sun) 兼容别名

Ace 6（PLQ110 / ktm-24851）的原厂设备树来自 OnePlusOSS `ace_6` 分支，
各类控制器节点使用 `qcom,sun-*` 命名；上游 7.3 的 SM8750 驱动匹配
`qcom,sm8750-*`。`patches/ace6/0002-sm8750-sun-compat.patch` 给下列上游驱动
追加同数据的 `sun` compatible 条目（芯片同为 SM8750）。

| 驱动 | 上游 compatible | 追加的 Ace 6 compatible |
| --- | --- | --- |
| `clk/qcom/gcc-sm8750.c` | `qcom,sm8750-gcc` | `qcom,sun-gcc` |
| `clk/qcom/camcc-sm8750.c` | `qcom,sm8750-camcc` | `qcom,sun-camcc` |
| `clk/qcom/dispcc-sm8750.c` | `qcom,sm8750-dispcc` | `qcom,sun-dispcc` |
| `clk/qcom/gpucc-sm8750.c` | `qcom,sm8750-gpucc` | `qcom,sun-gpucc` |
| `clk/qcom/videocc-sm8750.c` | `qcom,sm8750-videocc` | `qcom,sun-videocc` |
| `clk/qcom/cambistmclkcc-sm8750.c` | `qcom,sm8750-cambistmclkcc` | `qcom,sun-cambistmclkcc` |
| `clk/qcom/tcsrcc-sm8750.c` | `qcom,sm8750-tcsr` | `qcom,sun-tcsrcc` |
| `clk/qcom/gxclkctl-kaanapali.c` | `qcom,sm8750-gxclkctl` | `qcom,sun-gx_clkctl` |
| `clk/qcom/clk-rpmh.c` | `qcom,sm8750-rpmh-clk` | `qcom,sun-rpmh-clk` |
| `pinctrl/qcom/pinctrl-sm8750.c` | `qcom,sm8750-tlmm` | `qcom,sun-tlmm` |
| `interconnect/qcom/sm8750.c` | `qcom,sm8750-aggre1-noc` 等 14 项 | `qcom,sun-aggre1_noc` 等（下划线命名） |
| `phy/qualcomm/phy-qcom-qmp-ufs.c` | `qcom,sm8750-qmp-ufs-phy` | `qcom,ufs-phy-qmp-v4-sun` |
| `soc/qcom/llcc-qcom.c` | `qcom,sm8750-llcc` | `qcom,sun-llcc` |
| `remoteproc/qcom_q6v5_pas.c` | `qcom,sm8750-mpss-pas` | `qcom,sun-modem-pas` |
| `usb/dwc3/dwc3-qcom.c` | `qcom,snps-dwc3` | `qcom,dwc-usb3-msm` |
| `phy/qualcomm/phy-qcom-m31-eusb2.c` | `qcom,sm8750-m31-eusb2-phy` | `qcom,usb-m31-eusb2-phy` |
| `phy/qualcomm/phy-qcom-qmp-combo.c` | `qcom,sm8750-qmp-usb3-dp-phy` | `qcom,usb-ssphy-qmp-dp-combo` |

USB 相关配置也已加入 `device/ace6/base.config`：`CONFIG_PHY_QCOM_M31_EUSB=y`、
`CONFIG_USB_DWC3_QCOM=y`（后者原本就是 GKI 的 `=y`）。以上由
run [53126600620](https://github.com/VAN0928/ace6-kernel-7.3/actions/runs/53126600620)
编译通过；仅证明配置与补丁可编译，USB 是否真正工作需真机验证。

interconnect 别名对应关系（原厂名 → 上游数据）：

`aggre1_noc/aggre2_noc/clk_virt/cnoc_cfg/cnoc_main/gem_noc/lpass_ag_noc/lpass_lpiaon_noc/lpass_lpicx_noc/mc_virt/mmss_noc/nsp_noc/pcie_anoc/system_noc`
分别复用 `sm8750_aggre1_noc/aggre2_noc/clk_virt/config_noc/cnoc_main/gem_noc/lpass_ag_noc/lpass_lpiaon_noc/lpass_lpicx_noc/mc_virt/mmss_noc/nsp_noc/pcie_anoc/system_noc`。

## 还没做别名的部分（后续阶段）

- **adsp/cdsp/spss/soccp remoteproc**：原厂 DT 用 `qcom,sun-adsp-pas` 等；
  上游 7.3 只有 `sm8750_mpss_resource`，adsp/cdsp 需要先确认 SM8750 的
  pas_id / 固件名 / 代理电源域，不能直接借用 SM8550 数据。
- **RPMh power domains**：原厂 DT 没有上游 `qcom,sm8750-rpmhpd` 节点；
  需要评估是否由 OnePlusOSS 的 rpmhpd 模块提供，或通过 DT overlay 补节点。
- **evacc / dispcc_mx / gx 等**：`qcom,sun-evacc` 在上游没有对应 SM8750 驱动
  （只有 `evacc-glymur.c`）。
- **qfprom**：原厂 `qcom,sun-qfprom` 尚未映射到上游 `qfprom.c` 的数据。
- **display / camera / audio** 等 SM8750 专有驱动在 OnePlusOSS `ace_6`
  源码里，计划在 M2 重新编译，而不是依赖上游驱动。
