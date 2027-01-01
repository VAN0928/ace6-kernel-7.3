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
#include <linux/timer.h>
#include <linux/alarmtimer.h>
#include <linux/fb.h>
#include <linux/idr.h>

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

/* Legacy timer API names removed by 7.3. */
#ifndef del_timer
#define del_timer(timer) timer_delete(timer)
#endif
#ifndef del_timer_sync
#define del_timer_sync(timer) timer_delete_sync(timer)
#endif
#ifndef from_timer
#define from_timer(var, callback_timer, timer_fieldname) \
	timer_container_of(var, callback_timer, timer_fieldname)
#endif

/* Legacy wakeup source API name removed by 7.3. */
#ifndef wakeup_source_remove
#define wakeup_source_remove(ws) wakeup_source_unregister(ws)
#endif

/* Legacy alarmtimer names removed by 7.3. */
#ifndef alarm_start_relative
#define alarm_start_relative(alarm, delta) \
	alarm_start_timer((alarm), (delta), true)
#endif
#ifndef ALARMTIMER_NORESTART
enum alarmtimer_restart {
	ALARMTIMER_NORESTART = 0,
	ALARMTIMER_RESTART = 1,
};
#endif

/* 7.3 alarm callbacks return void and no longer return a restart enum. Accept
 * the old callback type from vendor code and ignore the return value. */
#ifndef alarm_init
static inline void ace6_alarm_init(struct alarm *alarm, enum alarmtimer_type type,
				   enum alarmtimer_restart (*function)(struct alarm *, ktime_t))
{
	alarm_init(alarm, type, (void (*)(struct alarm *, ktime_t))function);
}
#define alarm_init ace6_alarm_init
#endif

/* Legacy IDA helpers removed by 7.3. */
#ifndef ida_simple_get
#define ida_simple_get(ida, start, end, gfp) \
	ida_alloc_range((ida), (start), (end), (gfp))
#endif
#ifndef ida_simple_remove
#define ida_simple_remove(ida, id) ida_free((ida), (id))
#endif

/* 7.3 removed the fb notifier blank event; vendor code only compares it in
 * its own fb fallback callback when CONFIG_DRM_MSM is not built in. */
#ifndef FB_EVENT_BLANK
#define FB_EVENT_BLANK 0x09
#endif

#endif /* _ACE6_VENDOR_COMPAT_H */
