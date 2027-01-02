/* SPDX-License-Identifier: GPL-2.0-only */
/*
 * Best-effort compatibility mapping for the 7.3 DRM atomic API rename used
 * only when building the OnePlusOSS 6.6 display driver.
 *
 * In Linux 7.3 the DRM atomic state type and its lifecycle helpers were
 * renamed from drm_atomic_state* to drm_atomic_commit*. Vendor display code
 * written for 6.6 uses the old names; map them so the compiler can tell us
 * which remaining differences are real (not just renames).
 */
#ifndef _ACE6_DRM_COMPAT_H
#define _ACE6_DRM_COMPAT_H

#include "ace6_vendor_compat.h"
#include <linux/vmalloc.h>
#include <linux/irqdomain.h>
#include <linux/of.h>
#include <linux/fs.h>
#include <linux/device.h>
#include <drm/drm_atomic.h>
#include <drm/drm_atomic_state_helper.h>
#include <drm/drm_print.h>
#include <drm/drm_fb_helper.h>
#include <drm/drm_panel.h>
#include <drm/drm_mipi_dsi.h>
#include <drm/drm_vblank.h>

#define drm_atomic_state		drm_atomic_commit
#define drm_atomic_state_alloc		drm_atomic_commit_alloc
#define drm_atomic_state_clear		drm_atomic_commit_clear
#define drm_atomic_state_put		drm_atomic_commit_put
#define drm_atomic_state_get		drm_atomic_commit_get
#define drm_atomic_state_init		drm_atomic_commit_init
#define drm_atomic_state_default_clear	drm_atomic_commit_default_clear
#define drm_atomic_state_default_release drm_atomic_commit_default_release

/* DRM atomic state getters renamed: "existing" -> "new". */
#define drm_atomic_get_existing_plane_state	drm_atomic_get_new_plane_state
#define drm_atomic_get_existing_crtc_state	drm_atomic_get_new_crtc_state
#define drm_atomic_get_existing_connector_state	drm_atomic_get_new_connector_state
#define drm_atomic_get_existing_private_obj_state \
	drm_atomic_get_new_private_obj_state
#define drm_atomic_get_existing_bridge_state	drm_atomic_get_new_bridge_state

/* 7.3 removed the legacy bus-level IOMMU check; SM8750 always has an IOMMU. */
static inline bool ace6_iommu_present(const struct bus_type *bus)
{
	return true;
}
#define iommu_present			ace6_iommu_present
#define no_llseek			noop_llseek

/* 7.3 removed pfn_t; the vendor pfn_t.h and its users still expect it. */
typedef struct {
	unsigned long val;
} pfn_t;

/*
 * drm_wait_one_vblank(dev, pipe) was replaced by
 * drm_crtc_wait_one_vblank(crtc) with the crtc looked up by the caller.
 */
static inline void ace6_drm_wait_one_vblank(struct drm_device *dev,
					    unsigned int pipe)
{
	struct drm_crtc *crtc = drm_crtc_from_index(dev, pipe);

	if (crtc)
		drm_crtc_wait_one_vblank(crtc);
}
#define drm_wait_one_vblank		ace6_drm_wait_one_vblank

/* irq_domain_add_linear() removed; fwnode based create_linear() replaces it. */
static inline struct irq_domain *
ace6_irq_domain_add_linear(struct device_node *np, unsigned int size,
			   const struct irq_domain_ops *ops, void *host_data)
{
	return irq_domain_create_linear(of_fwnode_handle(np), size, ops,
					host_data);
}
#define irq_domain_add_linear		ace6_irq_domain_add_linear

/*
 * drm_panel_init() is gone in 7.3; panels are now allocated through
 * devm_drm_panel_alloc() which fills in the same fields.  Vendor panels are
 * embedded in their own structures, so fill the fields the public API touches.
 */
static inline int
ace6_drm_panel_init(struct drm_panel *panel, struct device *dev,
		    const struct drm_panel_funcs *funcs, int connector_type)
{
	INIT_LIST_HEAD(&panel->list);
	INIT_LIST_HEAD(&panel->followers);
	mutex_init(&panel->follower_lock);
	panel->dev = dev;
	panel->funcs = funcs;
	panel->connector_type = connector_type;
	kref_init(&panel->refcount);
	return 0;
}
#define drm_panel_init			ace6_drm_panel_init

/* Only the _multi variant exists in 7.3; probe-only no-op for the old call. */
static inline int
ace6_mipi_dsi_dcs_set_tear_off(struct mipi_dsi_device *dsi)
{
	return 0;
}
#define mipi_dsi_dcs_set_tear_off	ace6_mipi_dsi_dcs_set_tear_off

/* Vendor msm-kernel ICC power-state tags (not in the 7.3 dt-binding). */
#ifndef QCOM_ICC_TAG_PWR_ST_0
#define QCOM_ICC_TAG_PWR_ST_0		(1 << 0)
#define QCOM_ICC_TAG_PWR_ST_1		(1 << 1)
#define QCOM_ICC_TAG_PWR_ST_2		(1 << 2)
#define QCOM_ICC_TAG_PWR_ST_3		(1 << 3)
#define QCOM_ICC_TAG_PWR_ST_4		(1 << 4)
#endif

/*
 * Vendor SCM extension used by sde_kms for secure-display memory protection.
 * The 7.3 ACK has no implementation; probe-only stub returns -EOPNOTSUPP.
 */
static inline int qcom_scm_mem_protect_sd_ctrl(u32 devid, phys_addr_t mem_addr,
					       u64 mem_size, u32 vmid)
{
	return -EOPNOTSUPP;
}

/*
 * Vendor (msm-kernel) clock and LLCC extensions that the 6.6 display driver
 * calls but that are not present in the upstream 7.3 tree.  Probe-only
 * stubs: they let the rest of the driver compile and are inert on a kernel
 * that does not implement the vendor feature.
 */
struct clk;
struct llcc_slice_desc;

enum branch_mem_flags {
	CLKFLAG_RETAIN_PERIPH,
	CLKFLAG_NORETAIN_PERIPH,
	CLKFLAG_RETAIN_MEM,
	CLKFLAG_NORETAIN_MEM,
	CLKFLAG_PERIPH_OFF_SET,
	CLKFLAG_PERIPH_OFF_CLEAR,
};

static inline int qcom_clk_set_flags(struct clk *clk, unsigned long flags)
{
	return 0;
}

static inline int qcom_clk_crmb_set_rate(struct clk *clk, int client_type,
					 u32 client_idx, u32 nd_idx, u32 pwr_st,
					 u32 ab_rate, u32 ib_rate)
{
	return 0;
}

enum llcc_staling_mode {
	LLCC_STALING_MODE_CAPACITY,
	LLCC_STALING_MODE_NOTIFY,
	LLCC_STALING_MODE_MAX
};

enum llcc_staling_notify_op {
	LLCC_NOTIFY_STALING_WRITEBACK,
	LLCC_NOTIFY_STALING_NO_WRITEBACK,
	LLCC_NOTIFY_STALING_OPS_MAX
};

struct staling_mode_notify_params {
	u8 staling_distance;
	enum llcc_staling_notify_op op;
};

struct llcc_staling_mode_params {
	enum llcc_staling_mode staling_mode;
	union {
		struct staling_mode_notify_params notify_params;
	};
};

static inline int
llcc_configure_staling_mode(struct llcc_slice_desc *desc,
			    struct llcc_staling_mode_params *p)
{
	return 0;
}

static inline int llcc_notif_staling_inc_counter(struct llcc_slice_desc *desc)
{
	return 0;
}

#endif /* _ACE6_DRM_COMPAT_H */
