// SPDX-License-Identifier: GPL-2.0-only
/*
 * Probe-only HDCP stubs for the OnePlusOSS display driver on Linux 7.3.
 *
 * The vendor msm_drm.ko links HDCP support that calls the QSEECom/TEE backed
 * hdcp1 and hdcp2 API exported by securemsm-kernel/hdcp/hdcp_main.c.  That
 * module needs the vendor QSEECom/SCM invoke stack which is not part of the
 * ACK 7.3 tree, so the probe links these stubs instead: feature detection
 * reports unsupported and operations return -EOPNOTSUPP.  This lets modpost
 * finish and produces msm_drm.ko for the compile/modinfo milestone; HDCP is
 * not functional until a real backend is ported.
 */

#include <linux/errno.h>
#include <linux/types.h>
#include <linux/qtee_shmbridge.h>
#include "oplus_display_interface.h"

void *hdcp1_init(void)
{
	return NULL;
}

void hdcp1_deinit(void *data)
{
}

bool hdcp1_feature_supported(void *data)
{
	return false;
}

int hdcp1_start(void *data, u32 *aksv_msb, u32 *aksv_lsb)
{
	return -EOPNOTSUPP;
}

void hdcp1_stop(void *data)
{
}

int hdcp1_set_enc(void *data, bool enable)
{
	return -EOPNOTSUPP;
}

int hdcp1_ops_notify(void *data, void *topo, bool is_authenticated)
{
	return -EOPNOTSUPP;
}

bool hdcp2_feature_supported(void *ctx)
{
	return false;
}

int hdcp2_open_stream(void *ctx, u8 vc_payload_id, u8 stream_number,
		      u32 *stream_id)
{
	return -EOPNOTSUPP;
}

int hdcp2_close_stream(void *ctx, u32 stream_id)
{
	return -EOPNOTSUPP;
}

/* Remaining HDCP2 entry points used by the vendor display module. */
void *hdcp2_init(u32 device_type)
{
	return NULL;
}

void hdcp2_deinit(void *ctx)
{
}

int hdcp2_force_encryption(void *ctx, u32 enable)
{
	return -EOPNOTSUPP;
}

int hdcp2_app_comm(void *ctx, int cmd, void *app_data)
{
	return -EOPNOTSUPP;
}

/*
 * Other out-of-tree OnePlus/Qualcomm interfaces the vendor display module
 * references but which are not part of ACK 7.3.  Probe-only stubs.
 */
unsigned int is_project(int project)
{
	return 0;
}

int msm_ext_disp_register_intf(void *pdev, void *init_data)
{
	return -EOPNOTSUPP;
}

int msm_ext_disp_deregister_intf(void *pdev, void *init_data)
{
	return 0;
}

bool oplus_ofp_is_supported(void)
{
	return false;
}

bool oplus_ofp_need_pcc_change(void *s_crtc)
{
	return false;
}

int spec_sync_wait_bind_array(void *fence_array, u32 timeout_ms)
{
	return -EINVAL;
}

/* oplus display core globals normally built from oplus/SM8750/*.c */
struct oplus_display_ops oplus_display_ops;
unsigned int oplus_display_trace_enable;

/* Engineering-mode version query (oplus project module) */
unsigned int get_eng_version(void)
{
	return 0;
}

/* MSM hardware-fence helper (mm-drivers/hw_fence) */
int msm_hw_fence_update_txq_error(void *client_handle, u64 handle, u32 error,
				  u32 update_flags)
{
	return -EOPNOTSUPP;
}

/* On-screen-fingerprint display hooks (oplus onscreenfingerprint.c). */
int oplus_ofp_lhbm_backlight_update(void *sde_encoder_virt, void *dsi_panel,
				    unsigned int *bl_level)
{
	return 0;
}

int oplus_ofp_hbm_handle(void *sde_encoder_virt)
{
	return 0;
}

int oplus_ofp_lhbm_handle_kick(void *sde_encoder_virt)
{
	return 0;
}

int oplus_ofp_aod_off_backlight_recovery(void *sde_encoder_virt)
{
	return 0;
}

int oplus_ofp_ultra_low_power_aod_update(void *sde_encoder_virt)
{
	return 0;
}

int oplus_ofp_video_mode_aod_handle(void *sde_encoder_virt)
{
	return 0;
}

/* ADFR / APUIR / trackpoint / OFP hooks living in oplus/SM8750 sources. */
int oplus_adfr_sa_handle(void *sde_encoder_virt)
{
	return 0;
}

int oplus_adfr_high_precision_handle(void *sde_enc_v)
{
	return 0;
}

int oplus_adfr_idle_mode_handle(void *sde_encoder_virt, bool enter_idle)
{
	return 0;
}

int oplus_adfr_get_osync_window_min_fps(void *drm_connector)
{
	return 0;
}

int oplus_adfr_osync_threshold_lines_update(void *drm_connector,
					    unsigned int *threshold_lines,
					    unsigned int yres)
{
	return 0;
}

bool oplus_adfr_is_oa_use_fixed_te(void *sde_encoder_phys)
{
	return false;
}

int oplus_apuir_set_ds(void *sde_enc_v)
{
	return 0;
}

struct trackpoint;

int trackpoint_report(struct trackpoint *tp)
{
	return 0;
}

int oplus_ofp_panel_hbm_status_update(void *sde_encoder_phys)
{
	return 0;
}

int oplus_ofp_notify_uiready(void *sde_encoder_phys)
{
	return 0;
}

int oplus_adfr_irq_handler(void *sde_encoder_phys, unsigned int irq_type)
{
	return 0;
}

int oplus_adfr_osync_tearcheck_update(void *sde_encoder_phys)
{
	return 0;
}

int oplus_adfr_force_off_osync_mode(void *sde_encoder_phys)
{
	return 0;
}

int oplus_ofp_aod_off_hbm_on_delay_check(void *sde_encoder_phys)
{
	return 0;
}

int oplus_ofp_pressed_icon_status_update(void *sde_encoder_phys,
					 unsigned int irq_type)
{
	return 0;
}

int oplus_ofp_aod_display_on_set(void *sde_encoder_phys)
{
	return 0;
}

/* securemsm-kernel smmu-proxy and qtee shmbridge interfaces. */
int smmu_proxy_get_csf_version(void *csf_version)
{
	return -EOPNOTSUPP;
}

int smmu_proxy_switch_sid(struct device *client_dev, u32 op)
{
	return -EOPNOTSUPP;
}

bool qtee_shmbridge_is_enabled(void)
{
	return false;
}

int32_t qtee_shmbridge_allocate_shm(size_t size, struct qtee_shm *shm)
{
	return -EOPNOTSUPP;
}
