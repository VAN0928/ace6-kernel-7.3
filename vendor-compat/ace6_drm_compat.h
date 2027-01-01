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
#include <drm/drm_atomic.h>

#define drm_atomic_state		drm_atomic_commit
#define drm_atomic_state_alloc		drm_atomic_commit_alloc
#define drm_atomic_state_clear		drm_atomic_commit_clear
#define drm_atomic_state_put		drm_atomic_commit_put
#define drm_atomic_state_get		drm_atomic_commit_get

#endif /* _ACE6_DRM_COMPAT_H */
