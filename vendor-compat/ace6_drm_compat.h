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
#include <drm/drm_atomic.h>
#include <drm/drm_print.h>

#define drm_atomic_state		drm_atomic_commit
#define drm_atomic_state_alloc		drm_atomic_commit_alloc
#define drm_atomic_state_clear		drm_atomic_commit_clear
#define drm_atomic_state_put		drm_atomic_commit_put
#define drm_atomic_state_get		drm_atomic_commit_get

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
