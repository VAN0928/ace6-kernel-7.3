/* SPDX-License-Identifier: GPL-2.0-only */
/*
 * Ace6 vendor-module compatibility shim for building OnePlusOSS 6.6
 * out-of-tree modules against Linux 7.3.
 *
 * Linux 7.3 removed strncpy() from the kernel's string API. Some vendor
 * files still call it; provide the exact C semantics (copy up to count,
 * zero-pad the rest) only for those builds. Prefer replacing individual
 * calls with strscpy()/strscpy_pad() when the vendor source is patched.
 */
#ifndef _ACE6_VENDOR_COMPAT_H
#define _ACE6_VENDOR_COMPAT_H

#include <linux/string.h>
#include <linux/types.h>
#include <linux/hrtimer.h>

#ifndef strncpy
static inline char *ace6_strncpy(char *dest, const char *src, size_t count)
{
	size_t i;

	for (i = 0; i < count && src[i]; i++)
		dest[i] = src[i];
	for (; i < count; i++)
		dest[i] = '\0';
	return dest;
}
#define strncpy ace6_strncpy
#endif

/* Linux 7.3 removed hrtimer_init() in favour of hrtimer_setup(timer, fn,
 * clock, mode). Some vendor code calls hrtimer_init() and assigns
 * timer->function afterwards; for those builds route the old call through
 * hrtimer_setup with the callback slot left as it was (normally NULL from a
 * zeroed allocation) and let the vendor assignment follow.
 */
#ifndef hrtimer_init
static inline void ace6_hrtimer_init(struct hrtimer *timer, clockid_t clock_id,
				     enum hrtimer_mode mode)
{
	hrtimer_setup(timer, timer->function, clock_id, mode);
}
#define hrtimer_init ace6_hrtimer_init
#endif

#endif /* _ACE6_VENDOR_COMPAT_H */
