// SPDX-License-Identifier: GPL-2.0-only
/*
 * Probe-only stubs for the remaining unresolved vendor symbols of the
 * OnePlusOSS display module on Linux 7.3.  This file is compiled into
 * msm_drm.ko only by scripts/build_vendor_probe.sh; it is not a real
 * implementation of these OnePlus / Qualcomm vendor services.
 *
 * The functions return zero (NULL/0/false naturally results from a zero
 * return value in the caller's ABI) and the data symbols are zeroed.  This
 * is enough to let modpost validate and produce msm_drm.ko for the module
 * build milestone while the real backends (OPLUS ADFR/OFP display code,
 * mm-drivers, synx, qtee shmbridge, etc.) are not yet ported.
 */

#include <linux/kernel.h>
#include <linux/types.h>

/* Data symbols. */
bool g_oplus_send_fps_code;
bool oplus_enhance_mipi_strength;
int oplus_adfr_display_id;
int oplus_adfr_log_level;
int oplus_display_log_level;
int oplus_display_log_type;
int oplus_ofp_display_id;
int oplus_ofp_log_now_level;
const char *cmd_set_prop_map[1];
const char *cmd_set_state_map[1];
char oplus_display_notify_tp_ops[4096] __aligned(8);

/* Function symbols: return 0 in a pointer-sized register. */
#define ACE6_STUB(name) long name(void) { return 0; }

ACE6_STUB(__oplus_read_apl_thread_ctl)
ACE6_STUB(bl_ic_ktz8868_exit)
ACE6_STUB(bl_ic_ktz8868_init)
ACE6_STUB(bl_ic_ktz8868_set_brightness)
ACE6_STUB(custom_fps_switch_send)
ACE6_STUB(get_main_display)
ACE6_STUB(mem_buf_dma_buf_copy_vmperm)
ACE6_STUB(mmrm_client_check_scaling_supported)
ACE6_STUB(mmrm_client_deregister)
ACE6_STUB(mmrm_client_register)
ACE6_STUB(mmrm_client_set_value)
ACE6_STUB(msm_fbdev_free)
ACE6_STUB(msm_fbdev_init)
ACE6_STUB(msm_gpio_get_pin_address)
ACE6_STUB(msm_hw_fence_register_error_cb)
ACE6_STUB(oplus_adfr_h_skew_is_different)
ACE6_STUB(oplus_adfr_init)
ACE6_STUB(oplus_adfr_is_oa_use_fixed_te_c)
ACE6_STUB(oplus_adfr_need_force_off_osync_mode)
ACE6_STUB(oplus_adfr_need_resend_osync_cmd)
ACE6_STUB(oplus_adfr_need_restore_osync_mode)
ACE6_STUB(oplus_adfr_osync_backlight_updated)
ACE6_STUB(oplus_adfr_osync_min_fps_update)
ACE6_STUB(oplus_adfr_parse_dtsi_config)
ACE6_STUB(oplus_adfr_pre_switch_send)
ACE6_STUB(oplus_adfr_property_update)
ACE6_STUB(oplus_adfr_register_test_te_irq)
ACE6_STUB(oplus_adfr_resend_osync_cmd)
ACE6_STUB(oplus_adfr_sa_mode_restore)
ACE6_STUB(oplus_adfr_set_osync_params)
ACE6_STUB(oplus_adfr_status_reset)
ACE6_STUB(oplus_display_set_power)
ACE6_STUB(oplus_ofp_bypass_dspp_gamut)
ACE6_STUB(oplus_ofp_cmd_post_wait)
ACE6_STUB(oplus_ofp_get_aod_state)
ACE6_STUB(oplus_ofp_init)
ACE6_STUB(oplus_ofp_lhbm_handle)
ACE6_STUB(oplus_ofp_lhbm_pressed_icon_gamma_update)
ACE6_STUB(oplus_ofp_optical_new_solution_is_enabled)
ACE6_STUB(oplus_ofp_parse_dtsi_config)
ACE6_STUB(oplus_ofp_property_update)
ACE6_STUB(oplus_ofp_set_dspp_pcc_feature)
ACE6_STUB(oplus_ofp_video_mode_30hz_aod_is_enabled)
ACE6_STUB(oplus_ofp_video_mode_refresh_flag_update)
ACE6_STUB(qcom_iommu_enable_s1_translation)
ACE6_STUB(qcom_iommu_sid_switch)
ACE6_STUB(qpnp_is_power_off_charging)
ACE6_STUB(qtee_shmbridge_free_shm)
ACE6_STUB(spmi_pmic_arb_map_address)
ACE6_STUB(synx_create)
ACE6_STUB(synx_enable_resources)
ACE6_STUB(synx_import)
ACE6_STUB(synx_initialize)
ACE6_STUB(synx_recover)
ACE6_STUB(synx_release)
ACE6_STUB(synx_signal)
ACE6_STUB(synx_uninitialize)
