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
