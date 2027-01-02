#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Fetch pinned source inputs into src/ (shallow).
#
# The GKI kernel itself is assembled by scripts/prepare_gki.sh from the
# pinned ACK + Linux stable commits; this script fetches the remaining
# inputs. Vendor sources (large, only needed from M2 on) are fetched with
# FETCH_VENDOR=1; they are the official OnePlusOSS ace_6 Android 16 (6.6.118)
# branches. Pins live in configs/sources.lock and are bumped deliberately.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD
GIT=${GIT:-git}
FETCH_VENDOR=${FETCH_VENDOR:-0}

MKBOOTIMG_URL=https://android.googlesource.com/platform/system/tools/mkbootimg
MKBOOTIMG_BRANCH=main-kernel-build-2024
VENDOR_REPOS=(
	"src/mods8750|https://github.com/OnePlusOSS/android_kernel_modules_and_devicetree_oneplus_sm8750.git|oneplus/sm8750_b_16.0.0_ace_6|OnePlus ace_6 modules+DT"
	"src/oplus_common|https://github.com/OnePlusOSS/android_kernel_common_oneplus_sm8750.git|oneplus/sm8750_b_16.0.0_ace_6|OnePlus ace_6 GKI common"
	"src/oplus_msm|https://github.com/OnePlusOSS/android_kernel_oneplus_sm8750.git|oneplus/sm8750_b_16.0.0_ace_6|OnePlus ace_6 msm-kernel"
)

fetch() { # fetch <path> <url> <rev-or-branch> <what>
	local path=$1 url=$2 rev=$3 what=$4
	if [ -d "$path/.git" ] && [ "$($GIT -C "$path" rev-parse -q --verify HEAD 2>/dev/null)" = "$($GIT -C "$path" rev-parse -q --verify FETCH_HEAD 2>/dev/null || true)" ]; then
		echo "$path: present (${what})"
		return 0
	fi
	[ ! -e "$path" ] || { echo "fetch: $path exists but is not the pinned checkout; remove it" >&2; return 1; }
	mkdir -p "$path"
	$GIT -C "$path" init -q
	$GIT -C "$path" remote add origin "$url"
	if ! $GIT -C "$path" fetch -q --depth 1 --no-tags origin "$rev" 2>/dev/null; then
		echo "fetch: $what ($rev) failed from $url" >&2
		return 1
	fi
	$GIT -C "$path" -c advice.detachedHead=false checkout -q FETCH_HEAD
	echo "$path: $( $GIT -C "$path" rev-parse --short HEAD ) ($what)"
}

mkdir -p src
fetch src/mkbootimg "$MKBOOTIMG_URL" "$MKBOOTIMG_BRANCH" "AOSP mkbootimg"

if [ "$FETCH_VENDOR" = 1 ]; then
	for spec in "${VENDOR_REPOS[@]}"; do
		IFS='|' read -r path url rev what <<< "$spec"
		fetch "$path" "$url" "$rev" "$what"
	done
	# The touch HBP driver needs the QCOM panel-event notifier from the
	# OnePlusOSS msm-kernel repo (oneplus/sm8750_b_16.0.0_ace_6 @
	# affd9c73e846c6a0e4c8d564f5baedd448a65570). Fetch only the three GPL
	# files this build needs instead of the multi-GB msm-kernel tree.
	MSM_PIN=affd9c73e846c6a0e4c8d564f5baedd448a65570
	NOTIF=src/vendor-panel-notifier
	RAW="https://raw.githubusercontent.com/OnePlusOSS/android_kernel_oneplus_sm8750/$MSM_PIN"
	mkdir -p "$NOTIF/include/linux/soc/qcom"
	for pair in \
		"drivers/soc/qcom/panel_event_notifier.c|panel_event_notifier.c" \
		"include/linux/soc/qcom/panel_event_notifier.h|include/linux/soc/qcom/panel_event_notifier.h" \
		"include/linux/msm_drm_notify.h|include/linux/msm_drm_notify.h"; do
		src=${pair%%|*}; dst=${pair#*|}
		curl -fsSL --retry 3 -o "$NOTIF/$dst" "$RAW/$src" || {
			echo "fetch: failed to download $src" >&2; exit 1; }
	done
	cp "$ROOT/vendor-compat/panel_event_notifier.Makefile" "$NOTIF/Makefile"
	echo "fetched QCOM panel_event_notifier files (pin ${MSM_PIN:0:10}) -> $NOTIF"
	# Headers the OnePlusOSS display driver includes from the msm-kernel tree
	# (same ace_6 commit). Only the files needed so far are fetched.
	MSM_INC=src/vendor-msm-include
	for h in \
		include/linux/hdcp_qseecom.h \
		include/linux/soc/qcom/msm_mmrm.h \
		include/linux/gunyah/gh_rm_drv.h \
		include/linux/gunyah/gh_msgq.h \
		include/linux/gunyah/gh_common.h \
		include/linux/soc/qcom/altmode-glink.h \
		include/linux/soc/qcom/wcd939x-i2c.h \
		include/linux/qcom-iommu-util.h \
		include/linux/qcom-dma-mapping.h \
		include/linux/ipc_logging.h \
		include/linux/qtee_shmbridge.h \
		include/linux/soc/qcom/spmi-pmic-arb.h \
		include/linux/pinctrl/qcom-pinctrl.h \
		include/linux/qti-smmu-proxy-callbacks.h \
		include/linux/pfn_t.h \
		include/linux/mem-buf.h \
		include/uapi/linux/mem-buf.h \
		include/linux/msm_dma_iommu_mapping.h \
		include/soc/qcom/crm.h \
		include/soc/qcom/of_common.h \
		include/soc/qcom/secure_buffer.h \
		include/linux/gunyah/gh_irq_lend.h \
		include/linux/gunyah/gh_mem_notifier.h \
		include/soc/oplus/oplus_trackpoint_report.h \
		include/linux/usb/dwc3-msm.h \
		include/soc/qcom/minidump.h \
		include/soc/oplus/system/boot_mode.h \
		include/soc/oplus/system/oplus_project.h \
		include/soc/oplus/device_info.h; do
		mkdir -p "$MSM_INC/$(dirname "$h")"
		curl -fsSL --retry 3 -o "$MSM_INC/$h" "$RAW/$h" || {
			echo "fetch: failed to download $h" >&2; exit 1; }
	done
	echo "fetched msm-kernel display headers (pin ${MSM_PIN:0:10}) -> $MSM_INC"
	# The msm-kernel include/soc/oplus/device_info.h is a symlink into the
	# mounted vendor tree; boot_mode.h/oplus_project.h wrappers point at
	# soc/oplus/boot/*. Provide the real files from the official modules repo
	# under the include paths the vendor sources expect.
	mkdir -p "$MSM_INC/include/soc/oplus/boot"
	MODS=src/mods8750
	cp "$MODS/vendor/oplus/kernel/boot/include/boot_mode.h" \
	   "$MSM_INC/include/soc/oplus/boot/boot_mode.h"
	cp "$MODS/vendor/oplus/kernel/boot/include/oplus_project.h" \
	   "$MSM_INC/include/soc/oplus/boot/oplus_project.h"
	cp "$MODS/vendor/oplus/kernel/device_info/device_info/device_info.h" \
	   "$MSM_INC/include/soc/oplus/device_info.h"
	cp "$MODS/vendor/qcom/opensource/display-drivers/oplus/common/trackpoint/oplus_trackpoint_report.h" \
	   "$MSM_INC/include/soc/oplus/oplus_trackpoint_report.h"
	mkdir -p "$MSM_INC/include/soc/oplus/system"
	cp "$MODS/vendor/oplus/kernel/multimedia/feedback/common/oplus_mm_kevent_fb.h" \
	   "$MSM_INC/include/soc/oplus/system/oplus_mm_kevent_fb.h"
	cp "$MODS/vendor/oplus/kernel/multimedia/feedback/common/oplus_mm_kevent_fb.h" \
	   "$MSM_INC/include/soc/oplus/oplus_mm_kevent_fb.h"
	echo "installed real oplus boot/device_info headers -> $MSM_INC"
else
	echo "vendor sources skipped (FETCH_VENDOR=1 fetches OnePlusOSS ace_6 modules/common/msm)"
fi
