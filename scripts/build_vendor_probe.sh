#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# M2 probe: build the OnePlusOSS ace_6 HBP touch core module against the GKI
# 7.3.11 build. Expected to fail until the vendor source is ported; the goal
# is a real compile log to drive that port.
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD

VENDOR=${VENDOR:-$ROOT/src/mods8750}
SRC=${SRC:-$ROOT/src/common}
OUT=${OUT:-$ROOT/out/gki-7311}
MODDIR=${HBP_MODDIR:-vendor/oplus/kernel/tp/hbp/hbp}
DEST=$ROOT/dist/vendor-probe
LOG=$DEST/hbp-build.log

[ -d "$VENDOR/$MODDIR" ] || { echo "probe: missing vendor module dir $VENDOR/$MODDIR" >&2; exit 1; }
[ -d "$SRC" ] && [ -f "$OUT/.config" ] || { echo "probe: GKI build tree missing ($OUT)" >&2; exit 1; }
mkdir -p "$DEST"

export PATH=/usr/lib/llvm-22/bin:$PATH
export LC_ALL=C.UTF-8 RUSTUP_TOOLCHAIN=1.98.1 LIBCLANG_PATH=/usr/lib/llvm-22/lib
export KBUILD_BUILD_USER=ace6 KBUILD_BUILD_HOST=ace6-ci KBUILD_BUILD_VERSION=1

echo "probe: building $MODDIR (CONFIG_TOUCHSCREEN_HBP_CORE=m) against 7.3.11-ace6"

# 1) QCOM panel-event notifier (OnePlusOSS msm-kernel GPL source, fetched by
#    scripts/fetch.sh into src/vendor-panel-notifier). HBP's QCOM display
#    notifier path needs its exported symbols.
NOTIF=$ROOT/src/vendor-panel-notifier
NOTIF_SYM=""
if [ -f "$NOTIF/panel_event_notifier.c" ]; then
	echo "probe: building panel_event_notifier.ko"
	if ! make -k -C "$SRC" O="$OUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 LOCALVERSION= \
		KCPPFLAGS=-D__ANDROID_COMMON_KERNEL__ KCFLAGS="-Wno-error -DCONFIG_QCOM_PANEL_EVENT_NOTIFIER=1" \
		M="$NOTIF" modules >"$DEST/panel-notifier-build.log" 2>&1; then
		echo "probe: panel_event_notifier build FAILED:"
		grep -nE 'error:|fatal error:|undefined' "$DEST/panel-notifier-build.log" | head -20 || true
		exit 1
	fi
	NOTIF_SYM="$NOTIF/Module.symvers"
	echo "probe: panel_event_notifier build OK"
fi

# 2) touchpanel_notify (oplus_bsp_tp_notify.ko): exports
#    touchpanel_event_call_notifier that oplus_hbp_core links against.
TPNOTIFY=$VENDOR/vendor/oplus/kernel/touchpanel/touchpanel_notify
TPNOTIFY_SYM=""
if [ -d "$TPNOTIFY" ]; then
	echo "probe: building oplus_bsp_tp_notify.ko"
	if ! make -k -C "$SRC" O="$OUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 LOCALVERSION= \
		KCPPFLAGS=-D__ANDROID_COMMON_KERNEL__ KCFLAGS=-Wno-error \
		M="$TPNOTIFY" CONFIG_TOUCHPANEL_NOTIFY=m modules \
		>"$DEST/tp-notify-build.log" 2>&1; then
		echo "probe: touchpanel_notify build FAILED:"
		grep -nE 'error:|fatal error:|undefined' "$DEST/tp-notify-build.log" | head -20 || true
		exit 1
	fi
	TPNOTIFY_SYM="$TPNOTIFY/Module.symvers"
	echo "probe: touchpanel_notify build OK"
fi

# 3) HBP common core only (chips/ subdir is skipped for this probe).
# The HBP Makefile pulls in every chip driver with `obj-y += chips/`; for this
# probe build only the common core module, so drop that subdir from the
# fetched (CI) copy. Chip drivers are ported separately in M2.
if grep -q '^obj-y += chips/$' "$VENDOR/$MODDIR/Makefile"; then
	sed -i '\|^obj-y += chips/$|d' "$VENDOR/$MODDIR/Makefile"
	echo "probe: disabled chips/ subdir in fetched HBP Makefile"
fi
# -I $MODDIR: bare "hbp_core.h" / trace "./hbp_trace.h" includes in subdirs
# -include compat header: strncpy() was removed from the 7.3 kernel API
HBP_CFLAGS="-Wno-error -include $ROOT/vendor-compat/ace6_vendor_compat.h -DCONFIG_QCOM_PANEL_EVENT_NOTIFIER=1 -I$NOTIF/include -I$VENDOR/$MODDIR"
EXTRA_SYMS=()
SYMS="$NOTIF_SYM"
[ -n "$TPNOTIFY_SYM" ] && SYMS="$SYMS $TPNOTIFY_SYM"
[ -n "${SYMS// /}" ] && EXTRA_SYMS=(KBUILD_EXTRA_SYMBOLS="$SYMS")
make -k -C "$SRC" O="$OUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 LOCALVERSION= \
	KCPPFLAGS=-D__ANDROID_COMMON_KERNEL__ "KCFLAGS=$HBP_CFLAGS" "${EXTRA_SYMS[@]}" \
	M="$VENDOR/$MODDIR" CONFIG_TOUCHSCREEN_HBP_CORE=m modules \
	>"$LOG" 2>&1
rc=$?
if [ "$rc" -ne 0 ]; then
	echo "probe: HBP build FAILED (rc=$rc); first errors:"
	grep -nE 'error:|fatal error:|Error [0-9]|No rule|undefined' "$LOG" | head -40 || true
	exit "$rc"
fi
echo "probe: HBP build OK"
find "$VENDOR/$MODDIR" -name '*.ko' -exec cp -v {} "$DEST/" \;
for ko in "$NOTIF/panel_event_notifier.ko" "$TPNOTIFY/oplus_bsp_tp_notify.ko"; do
	[ -f "$ko" ] && cp -v "$ko" "$DEST/"
done

# 4) S3910 touch chip driver (Ace 6's HBP chip, oplus_bsp_tp_hbp_syna_s3910.ko).
#    Probe only: collect 7.3 compile errors; failure is reported but does not
#    discard the modules already built above.
S3910=$VENDOR/$MODDIR/chips/synaptics/s3910
S3910_RC=0
if [ -d "$S3910" ]; then
	echo "probe: building S3910 chip module"
	S3910_LOG=$DEST/s3910-build.log
	S3910_CFLAGS="-Wno-error -include $ROOT/vendor-compat/ace6_vendor_compat.h -DCONFIG_QCOM_PANEL_EVENT_NOTIFIER=1 -I$NOTIF/include -I$VENDOR/$MODDIR -I$S3910"
	S3910_SYMS="$SYMS $VENDOR/$MODDIR/Module.symvers"
	if make -k -C "$SRC" O="$OUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 LOCALVERSION= \
		KCPPFLAGS=-D__ANDROID_COMMON_KERNEL__ "KCFLAGS=$S3910_CFLAGS" \
		KBUILD_EXTRA_SYMBOLS="$S3910_SYMS" \
		M="$S3910" CONFIG_TOUCHSCREEN_HBP_SYNA_S3910=m modules \
		>"$S3910_LOG" 2>&1; then
		echo "probe: S3910 build OK"
		find "$S3910" -name '*.ko' -exec cp -v {} "$DEST/" \;
	else
		S3910_RC=1
		echo "probe: S3910 build FAILED; first errors:"
		grep -nE 'error:|fatal error:|Error [0-9]|No rule|undefined' "$S3910_LOG" | head -40 || true
	fi
fi

# 4b) mm-drivers: msm_ext_display.ko (real module replacing msm_drm stubs later).
MMDRV=$VENDOR/vendor/qcom/opensource/mm-drivers
EXTDISP=$MMDRV/msm_ext_display
EXTDISP_RC=0
if [ -d "$EXTDISP/src" ]; then
	echo "probe: building mm-drivers msm_ext_display module"
	EXTDISP_LOG=$DEST/msm-ext-display-build.log
	# 7.3: platform_driver.remove returns void.
	python3 - "$EXTDISP/src/msm_ext_display.c" <<'PY'
import re
import sys

p = sys.argv[1]
s = open(p, encoding="utf-8").read()
s = s.replace("static int msm_ext_disp_remove(struct platform_device *pdev)",
              "static void msm_ext_disp_remove(struct platform_device *pdev)", 1)
m = re.search(r"static void msm_ext_disp_remove\(struct platform_device \*pdev\)\n\{.*?\n\}\n",
              s, re.S)
if m:
    body = m.group(0)
    body = body.replace("\treturn ret;\n", "")
    s = s[:m.start()] + body + s[m.end():]
open(p, "w", encoding="utf-8").write(s)
print("probe: msm_ext_display remove converted to void")
PY
	EXTDISP_CFLAGS="-Wno-error -I$EXTDISP/include"
	if make -k -C "$SRC" O="$OUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 LOCALVERSION= \
		KCPPFLAGS=-D__ANDROID_COMMON_KERNEL__ "KCFLAGS=$EXTDISP_CFLAGS" \
		M="$EXTDISP" MSM_EXT_DISPLAY_ROOT="$MMDRV" \
		modules >"$EXTDISP_LOG" 2>&1; then
		echo "probe: msm_ext_display build OK"
		cp -v "$EXTDISP/msm_ext_display.ko" "$DEST/" || EXTDISP_RC=1
	else
		EXTDISP_RC=1
		echo "probe: msm_ext_display build FAILED; first errors:"
		grep -nE 'error:|fatal error:|ERROR:|Error [0-9]|No rule|undefined' "$EXTDISP_LOG" | head -30 || true
	fi
fi

# 4c) mm-drivers: sync_fence.ko (real CONFIG_QCOM_SPEC_SYNC provider).
SYNC_DIR=$MMDRV/sync_fence
SYNC_RC=0
if [ -d "$SYNC_DIR/src" ]; then
	echo "probe: building mm-drivers sync_fence module"
	SYNC_LOG=$DEST/sync-fence-build.log
	# 7.3: dma_fence_array_create() dropped the signal_on_any argument.
	python3 - "$SYNC_DIR/src/qcom_sync_file.c" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
old = ("dma_fence_array_create(f->num_fences, fences,\n"
       "\t\t\t\tdma_fence_context_alloc(1), 0, signal_any);")
new = ("dma_fence_array_create(f->num_fences, fences,\n"
       "\t\t\t\tdma_fence_context_alloc(1), 0);")
if old in s:
    s = s.replace(old, new)
s = s.replace("fence->lock", "dma_fence_spinlock(fence)")
s = s.replace("dma_fence_enable_sw_signaling(", "dma_fence_enable_signaling(")
open(p, "w", encoding="utf-8").write(s)
print("probe: sync_fence dma_fence_array_create argument fix applied")
PY
	SYNC_CFLAGS="-Wno-error -I$SYNC_DIR/include -I$SYNC_DIR/include/uapi"
	if make -k -C "$SRC" O="$OUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 LOCALVERSION= \
		KCPPFLAGS=-D__ANDROID_COMMON_KERNEL__ "KCFLAGS=$SYNC_CFLAGS" \
		M="$SYNC_DIR" SYNC_FENCE_ROOT="$MMDRV/" CONFIG_QCOM_SPEC_SYNC=y \
		modules >"$SYNC_LOG" 2>&1; then
		echo "probe: sync_fence build OK"
		cp -v "$SYNC_DIR/sync_fence.ko" "$DEST/" || SYNC_RC=1
	else
		SYNC_RC=1
		echo "probe: sync_fence build FAILED; first errors:"
		grep -nE 'error:|fatal error:|ERROR:|Error [0-9]|No rule|undefined' "$SYNC_LOG" | head -30 || true
	fi
fi

# 5) Display driver (OnePlusOSS display-drivers, msm_drm.ko) -- probe only.
#    Needs DISPLAY_ROOT + CONFIG_ARCH_SUN=y so msm/Kbuild includes
#    config/gki_sundisp.conf and gki_sundispconf.h; KERNEL_SRC/ROOT point at
#    our GKI tree for its include paths.
DISP=$VENDOR/vendor/qcom/opensource/display-drivers
DISP_RC=0
if [ -d "$DISP/msm" ]; then
	echo "probe: building display msm_drm module"
	DISP_LOG=$DEST/display-build.log
	# The display Kbuild adds its own -Werror (CDEFINES); relax it for the
	# probe in the fetched copy only so all real errors are visible.
	sed -i 's/-Werror/-Wno-error/g' "$DISP/msm/Kbuild"
	# Android GKI build leftovers: these point at $(OUT)/obj/... symvers files
	# that do not exist in an out-of-tree probe. msm_drm.ko already links the
	# hdcp/ objects into itself, so no external symvers are needed here.
	sed -i '/KBUILD_EXTRA_SYMBOLS +=$(OUT)\/obj\/vendor\/qcom\/opensource\/display-drivers\//d' "$DISP/msm/Kbuild"
	# Link the probe-only HDCP stubs (QSEECom/TEE backed hdcp1_*/hdcp2_*
	# backend from securemsm-kernel/hdcp is not part of the ACK 7.3 tree).
	cp "$ROOT/vendor-compat/ace6_hdcp_stubs.c" "$DISP/msm/ace6_hdcp_stubs.c"
	cp "$ROOT/vendor-compat/ace6_extra_stubs.c" "$DISP/msm/ace6_extra_stubs.c"
	printf '\nmsm_drm-y += ace6_hdcp_stubs.o ace6_extra_stubs.o\n' >> "$DISP/msm/Kbuild"
	# 7.3: drm_atomic_state is no longer pulled in transitively.
	sed -i 's|#include "msm_drv.h"|#include <drm/drm_atomic.h>\n#include "msm_drv.h"|' "$DISP/msm/msm_kms.h"
	# 7.3: platform_driver.remove returns void.
	perl -0pi -e 's/static int msm_hdcp_remove\(struct platform_device \*pdev\)/static void msm_hdcp_remove(struct platform_device *pdev)/; s/\tif \(!hdcp\)\n\t\treturn -ENODEV;/\tif (!hdcp)\n\t\treturn;/; s/\n\treturn 0;\n\}\n\nstatic struct platform_driver msm_hdcp_driver/\n}\n\nstatic struct platform_driver msm_hdcp_driver/' "$DISP/hdcp/msm_hdcp.c"
	# 7.3 removed dma_fence_ops.fence_value_str / .timeline_value_str and
	# drm_device.struct_mutex.  Temporary compile-probe edits in the fetched
	# copy only: drop the removed fence callbacks (empty timeline string) and
	# use drm_device.mode_config.mutex for the register-DMA locks.
	python3 - "$DISP/msm/sde/sde_fence.c" "$DISP/msm/sde/sde_hw_reg_dma_v1.c" <<'PY'
import re
import sys

fence, regdma = sys.argv[1], sys.argv[2]
s = open(fence, encoding="utf-8").read()
s = s.replace("\t.fence_value_str = sde_fence_value_str,\n", "")
s = s.replace("\t.timeline_value_str = sde_fence_timeline_value_str,\n", "")
s, n = re.subn(
    r"if \(fence->ops->timeline_value_str\)\s*\n\s*fence->ops->timeline_value_str\(fence,\s*(?:timeline_str,\s*)?TIMELINE_VAL_LENGTH\);",
    "timeline_str[0] = '\\0';",
    s,
)
print("probe: sde_fence.c timeline_value_str sites patched:", n)
open(fence, "w", encoding="utf-8").write(s)

s = open(regdma, encoding="utf-8").read()
n = s.count("->struct_mutex")
s = s.replace("->struct_mutex", "->mode_config.mutex")
print("probe: sde_hw_reg_dma_v1.c struct_mutex uses patched:", n)
open(regdma, "w", encoding="utf-8").write(s)
PY
	# 7.3 mechanical migrations in the fetched display source copy:
	#   - tracepoints: __assign_str(dst, src) -> __assign_str(dst)
	#   - clk_ops.round_rate removed (probe: drop the descriptors)
	#   - drm_device.struct_mutex removed (use mode_config.mutex)
	#   - platform_driver.remove now returns void (rewrite matching funcs)
	python3 - "$DISP/msm" <<'PY'
import os
import re
import sys

root = sys.argv[1]

def rd(p):
    return open(p, encoding="utf-8").read()

def wr(p, s):
    open(p, "w", encoding="utf-8").write(s)

trace = os.path.join(root, "sde", "sde_trace.h")
s = rd(trace)
s, n = re.subn(r"__assign_str\(\s*([A-Za-z_]\w*)\s*,[^;]*\);",
               r"__assign_str(\1);", s)
wr(trace, s)
print("probe: sde_trace.h __assign_str(dst, src) -> (dst):", n)

for rel in ("dp/dp_pll_5nm.c", "dp/dp_pll_4nm.c", "dp/dp_pll_3nm.c",
            "dsi/dsi_pll_5nm.c", "dsi/dsi_pll_4nm.c", "dsi/dsi_pll_3nm.c"):
    p = os.path.join(root, rel)
    if not os.path.exists(p):
        print("probe: missing", rel)
        continue
    s = rd(p)
    s, n = re.subn(r"(?m)^[ \t]*\.round_rate[ \t]*=.*\n", "", s)
    wr(p, s)
    print("probe: removed .round_rate entries from", rel, ":", n)

mutex_hits = 0
for dp, _dn, fn in os.walk(root):
    for f in fn:
        if not f.endswith((".c", ".h")):
            continue
        p = os.path.join(dp, f)
        s = rd(p)
        if "->struct_mutex" in s:
            c = s.count("->struct_mutex")
            s = s.replace("->struct_mutex", "->mode_config.mutex")
            wr(p, s)
            mutex_hits += c
print("probe: ->struct_mutex -> ->mode_config.mutex:", mutex_hits)

# --- 7.3 API migrations that are mechanical / probe-only ------------------
ns_hits = 0
for dp, _dn, fn in os.walk(root):
    for f in fn:
        if not f.endswith((".c", ".h")):
            continue
        p = os.path.join(dp, f)
        s = rd(p)
        s2, n = re.subn(r"MODULE_IMPORT_NS\(\s*([A-Za-z_]\w*)\s*\)",
                        r'MODULE_IMPORT_NS("\1")', s)
        if n:
            wr(p, s2)
            ns_hits += n
print("probe: MODULE_IMPORT_NS(token) -> quoted:", ns_hits)

io = os.path.join(root, "sde_io_util.c")
s = rd(io)
s, n = re.subn(r"of_property_for_each_u32\(\s*([^,]+),\s*(\"[^\"]+\"),\s*"
               r"prop,\s*cur,\s*val\s*\)",
               r"of_property_for_each_u32(\1, \2, val)", s, flags=re.S)
wr(io, s)
print("probe: of_property_for_each_u32 5-arg -> 3-arg:", n)

# msm_fb.c / msm_drv.h: 7.3 passes a struct drm_format_info * into
# fb_create, drm_get_format_info() takes (dev, pixel_format, modifier), and
# drm_helper_mode_fill_fb_struct() also takes the format info.
fb = os.path.join(root, "msm_fb.c")
s = rd(fb)
s, n1 = re.subn(r"drm_get_format_info\(dev,\s*mode_cmd\)",
                "drm_get_format_info(dev, mode_cmd->pixel_format, mode_cmd->modifier[0])",
                s, flags=re.S)
s, n2 = re.subn(r"drm_helper_mode_fill_fb_struct\(dev, fb, mode_cmd\);",
                "drm_helper_mode_fill_fb_struct(dev, fb, info, mode_cmd);", s)
s, n3 = re.subn(r"msm_framebuffer_create\(struct drm_device \*dev,\s*"
                r"struct drm_file \*file, const struct drm_mode_fb_cmd2 \*mode_cmd\)",
                "msm_framebuffer_create(struct drm_device *dev,\n\t\t"
                "struct drm_file *file, const struct drm_format_info *fmt_info,\n\t\t"
                "const struct drm_mode_fb_cmd2 *mode_cmd)", s)
wr(fb, s)
drvh = os.path.join(root, "msm_drv.h")
s = rd(drvh)
s, n4 = re.subn(r"msm_framebuffer_create\(struct drm_device \*dev,\s*"
                r"struct drm_file \*file, const struct drm_mode_fb_cmd2 \*mode_cmd\);",
                "msm_framebuffer_create(struct drm_device *dev,\n\t"
                "struct drm_file *file, const struct drm_format_info *fmt_info,\n\t"
                "const struct drm_mode_fb_cmd2 *mode_cmd);", s)
wr(drvh, s)
print("probe: msm_fb format-info migration counts:", n1, n2, n3, n4)

drv = os.path.join(root, "msm_drv.c")
s = rd(drv)
s, n1 = re.subn(r"(?m)^[ \t]*\.lastclose[ \t]*=.*\n", "", s)
s, n2 = re.subn(r"(?m)^[ \t]*\.date[ \t]*=.*\n", "", s)
s, n3 = re.subn(r"(?m)^[ \t]*\.output_poll_changed[ \t]*=.*\n", "", s)
s, n4 = re.subn(r"static int compare_name_mdp\(struct device \*dev, void \*data\)",
                "static int compare_name_mdp(struct device *dev, const void *data)",
                s)
wr(drv, s)
print("probe: msm_drv.c removed lastclose/date/output_poll_changed, const match:",
      n1, n2, n3, n4)

# --- more mechanical 7.3 API migrations (probe-only source edits) --------
p = os.path.join(root, "msm_cooling_device.c")
s = rd(p)
s, n = re.subn(
    r"thermal_of_cooling_device_register\(\s*dev->of_node,\s*\n(\s*)\(char \*\)dev_name",
    r"thermal_of_cooling_device_register(dev->of_node, 0,\n\1(char *)dev_name",
    s)
wr(p, s)
print("probe: thermal_of_cooling_device_register got cdev_id=0:", n)

p = os.path.join(root, "msm_drv.c")
s = rd(p)
s, n = re.subn(r"drm_fb_helper_restore_fbdev_mode_unlocked\(priv->fbdev\)",
               "drm_fb_helper_restore_fbdev_mode_unlocked(priv->fbdev, false)", s)
wr(p, s)
print("probe: fb_helper_restore got force=false:", n)

p = os.path.join(root, "sde", "sde_encoder_phys_wb.c")
s = rd(p)
s, n = re.subn(r"drm_get_format_info\(dev,\s*&mode_cmd\)",
               "drm_get_format_info(dev, mode_cmd.pixel_format, "
               "mode_cmd.modifier[0])", s)
wr(p, s)
print("probe: sde_encoder_phys_wb drm_get_format_info 3-arg:", n)

p = os.path.join(root, "msm_gem.c")
s = rd(p)
s, n = re.subn(r"vmf_insert_mixed\(vma,\s*vmf->address,\s*"
               r"__pfn_to_pfn_t\(pfn,\s*PFN_DEV\)\)",
               "vmf_insert_mixed(vma, vmf->address, pfn)", s)
wr(p, s)
print("probe: msm_gem vmf_insert_mixed takes unsigned long pfn:", n)

p = os.path.join(root, "sde", "sde_fence.c")
s = rd(p)
s, n = re.subn(r"dma_fence_array_create\(fence_list_index,\s*fence_list,\s*"
               r"data->dma_context,\s*seqno,\s*0\)",
               "dma_fence_array_create(fence_list_index, fence_list,\n"
               "\t\t\t\tdata->dma_context, seqno)", s)
wr(p, s)
print("probe: dma_fence_array_create dropped last arg:", n)

p = os.path.join(root, "sde", "sde_connector.c")
s = rd(p)
s, n = re.subn(r"sde_connector_mode_valid\(struct drm_connector \*connector,\s*"
               r"struct drm_display_mode \*mode\)",
               "sde_connector_mode_valid(struct drm_connector *connector,\n"
               "\t\tconst struct drm_display_mode *mode)", s)
s, n2 = re.subn(r"c_conn->ops\.mode_valid\(connector,\s*mode,",
                "c_conn->ops.mode_valid(connector, "
                "(struct drm_display_mode *)mode,", s)
wr(p, s)
print("probe: sde_connector_mode_valid const mode:", n,
      "ops.mode_valid const cast:", n2)

# 7.3 dropped the legacy drm_bridge_funcs.pre_enable/enable/disable/post_disable
# hooks; the atomic_* variants get the atomic state passed in.  Add the state
# parameter to the vendor callbacks and rename the field designators.
for rel in ("dp/dp_drm.c", "dp/dp_mst_drm.c", "dsi/dsi_drm.c"):
    p = os.path.join(root, rel)
    s = rd(p)
    funcs = set()

    def rename_ops(m):
        head, body, tail = m.group(1), m.group(2), m.group(3)
        nb = body
        for field in ("pre_enable", "enable", "disable", "post_disable",
                      "attach"):
            mm = re.search(r"\." + field + r"\s*=\s*([A-Za-z_]\w*)", nb)
            if mm:
                funcs.add((field, mm.group(1)))
        for field in ("pre_enable", "enable", "disable", "post_disable"):
            nb = re.sub(r"\." + field + r"\b", ".atomic_" + field, nb)
        return head + nb + tail

    s = re.sub(r"(struct\s+drm_bridge_funcs\s+\w+\s*=\s*\{)(.*?)(\n\};)",
               rename_ops, s, flags=re.S)
    for field, name in sorted(funcs):
        if field == "attach":
            pat = (r"(static\s+int\s+" + re.escape(name) +
                   r"\s*\(\s*struct\s+drm_bridge\s*\*\s*\w+\s*,\s*)"
                   r"(enum\s+drm_bridge_attach_flags\s+\w+\s*\))")
            s, n = re.subn(pat, r"\1struct drm_encoder *encoder, \2", s)
        else:
            pat = (r"(static\s+void\s+" + re.escape(name) +
                   r"\s*\(\s*struct\s+drm_bridge\s*\*\s*\w+\s*)(\))")
            s, n = re.subn(pat, r"\1, struct drm_atomic_commit *state\2", s)
        print("probe: bridge", rel, field, name, "patched:", n)
    wr(p, s)

# dp_mst_drm.c: 7.3 private objects allocate their state through
# atomic_create_state(), and drm_dp_add_payload_part2() lost its state arg.
p = os.path.join(root, "dp", "dp_mst_drm.c")
s = rd(p)
create_fn = (
    "static struct drm_private_state *\n"
    "dp_mst_create_bridge_state(struct drm_private_obj *obj)\n"
    "{\n"
    "\tstruct dp_mst_bridge_state *state;\n\n"
    "\tstate = kzalloc(sizeof(*state), GFP_KERNEL);\n"
    "\tif (!state)\n"
    "\t\treturn ERR_PTR(-ENOMEM);\n\n"
    "\t__drm_atomic_helper_private_obj_create_state(obj, &state->base);\n\n"
    "\treturn &state->base;\n"
    "}\n\n"
)
anchor = ("static const struct drm_private_state_funcs "
          "dp_mst_bridge_state_funcs = {")
if anchor in s and "dp_mst_create_bridge_state" not in s:
    s = s.replace(anchor, create_fn + anchor, 1)
s = s.replace(
    "\t.atomic_duplicate_state = dp_mst_duplicate_bridge_state,",
    "\t.atomic_create_state = dp_mst_create_bridge_state,\n"
    "\t.atomic_duplicate_state = dp_mst_duplicate_bridge_state,", 1)
s, n = re.subn(r"&state->base,\s*\n\s*&dp_mst_bridge_state_funcs",
               "&dp_mst_bridge_state_funcs", s)
print("probe: dp_mst private state create callback + init arg:", n)

payload_wrapper = (
    "static int dp_mst_add_payload_part2(struct drm_dp_mst_topology_mgr *mgr,\n"
    "\t\t\t\t    struct drm_atomic_commit *state,\n"
    "\t\t\t\t    struct drm_dp_mst_atomic_payload *payload)\n"
    "{\n"
    "\treturn drm_dp_add_payload_part2(mgr, payload);\n"
    "}\n\n"
)
anchor = ("static const struct dp_drm_mst_fw_helper_ops "
          "drm_dp_mst_fw_helper_ops = {")
if anchor in s and "dp_mst_add_payload_part2" not in s:
    s = s.replace(anchor, payload_wrapper + anchor, 1)
s, n = re.subn(r"\.update_payload_part2\s*=\s*drm_dp_add_payload_part2\b",
               ".update_payload_part2      = dp_mst_add_payload_part2", s)
print("probe: dp_mst update_payload_part2 wrapper:", n)
wr(p, s)

remove_done = []
for dp, _dn, fn in os.walk(root):
    for f in fn:
        if not f.endswith(".c"):
            continue
        p = os.path.join(dp, f)
        s = rd(p)
        names = set(re.findall(r"\.remove\s*=\s*([A-Za-z_]\w*)", s))
        if not names:
            continue
        changed = False
        for name in names:
            m = re.search(r"(?m)^(?:static[ \t]+)?int[ \t]+" + re.escape(name) +
                          r"[ \t]*\([^)]*\)[ \t\r\n]*\{", s)
            if not m:
                continue
            brace = s.find("{", m.start())
            depth = 0
            i = brace
            while i < len(s):
                if s[i] == "{":
                    depth += 1
                elif s[i] == "}":
                    depth -= 1
                    if depth == 0:
                        break
                i += 1
            if i >= len(s):
                continue
            head = s[m.start():brace]
            body = s[brace:i + 1]
            head = re.sub(r"^(static[ \t]+)?int",
                          lambda mm: (mm.group(1) or "") + "void", head)
            body2 = re.sub(r"\breturn\s+[^;]+;", "return;", body)
            s = s[:m.start()] + head + body2 + s[i + 1:]
            changed = True
            remove_done.append(os.path.relpath(p, root) + ":" + name)
        if changed:
            wr(p, s)
print("probe: .remove functions converted to void:", ", ".join(remove_done))
# Keep prototypes (e.g. dsi_display.h) in sync with non-static remove funcs.
for dp, _dn, fn in os.walk(root):
    for f in fn:
        if not f.endswith((".c", ".h")):
            continue
        p = os.path.join(dp, f)
        s = rd(p)
        changed = False
        for full in remove_done:
            name = full.rsplit(":", 1)[1]
            pat = r"(?m)^(extern[ \t]+)?int[ \t]+" + re.escape(name) + r"\("
            s2 = re.sub(pat, lambda mm: (mm.group(1) or "") + "void " + name + "(", s)
            if s2 != s:
                s = s2
                changed = True
        if changed:
            wr(p, s)
PY
	DISP_CFLAGS="-Wno-error -include $ROOT/vendor-compat/ace6_drm_compat.h -I$ROOT/vendor-compat -I$ROOT/src/vendor-msm-include/include -I$VENDOR/vendor/qcom/opensource/securemsm-kernel -I$VENDOR/vendor/qcom/opensource/mm-drivers/msm_ext_display/include -I$VENDOR/vendor/qcom/opensource/mm-drivers/sync_fence/include -I$DISP/oplus/SM8750 -I$DISP/oplus/SM8750/include -I$VENDOR/vendor/oplus/kernel/boot/include -I$ROOT/src/vendor-panel-notifier/include -I$VENDOR/vendor/qcom/opensource/synx-kernel/msm/synx -I$VENDOR/vendor/qcom/opensource/synx-kernel/include -I$VENDOR/vendor/qcom/opensource/synx-kernel/include/uapi -I$VENDOR/vendor/qcom/opensource/synx-kernel/include/uapi/synx/media"
	EXT_SYMS=""
	[ -s "$EXTDISP/Module.symvers" ] && EXT_SYMS="$EXTDISP/Module.symvers"
	[ -s "$SYNC_DIR/Module.symvers" ] && EXT_SYMS="$EXT_SYMS $SYNC_DIR/Module.symvers"
	if make -k -C "$SRC" O="$OUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 LOCALVERSION= \
		KCPPFLAGS=-D__ANDROID_COMMON_KERNEL__ "KCFLAGS=$DISP_CFLAGS" \
		KBUILD_EXTRA_SYMBOLS="$EXT_SYMS" \
		M="$DISP/msm" DISPLAY_ROOT="$DISP" CONFIG_ARCH_SUN=y \
		KERNEL_SRC="$SRC" KERNEL_ROOT="$SRC" modules \
		>"$DISP_LOG" 2>&1; then
		echo "probe: display build OK"
		find "$DISP/msm" -maxdepth 1 -name '*.ko' -exec cp -v {} "$DEST/" \;
	else
		DISP_RC=1
		echo "probe: display build FAILED; first errors:"
		grep -nE 'error:|fatal error:|ERROR:|Error [0-9]|No rule|undefined' "$DISP_LOG" | head -40 || true
		# Full (non-truncated by modpost's 10-report limit) list of unresolved
		# symbols in msm_drm.o that the kernel/other modules do not export.
		if [ -f "$DISP/msm/msm_drm.o" ] && command -v llvm-nm >/dev/null 2>&1; then
			llvm-nm -u "$DISP/msm/msm_drm.o" 2>/dev/null | awk '{print $NF}' | sort -u > /tmp/ace6-undef-all.txt
			if [ -f "$OUT/Module.symvers" ]; then
				awk '{print $2}' "$OUT/Module.symvers" | sort -u > /tmp/ace6-ksym.txt
			else
				: > /tmp/ace6-ksym.txt
			fi
			comm -23 /tmp/ace6-undef-all.txt /tmp/ace6-ksym.txt | \
				grep -vE '^(_GLOBAL_OFFSET_TABLE_|__this_module|__.*|.*\.o)$' > "$DEST/display-unresolved.txt" || true
			echo "probe: msm_drm.o unresolved non-kernel symbols ($(wc -l < "$DEST/display-unresolved.txt")):"
			head -80 "$DEST/display-unresolved.txt" || true
		fi
	fi
fi

# 6) Charging: UFCS class (oplus charger v2/ufcs, ufcs_class.ko) -- probe.
UFCS=$VENDOR/vendor/oplus/kernel/charger/v2/ufcs
UFCS_RC=0
if [ -d "$UFCS" ]; then
	echo "probe: building charger ufcs_class module"
	UFCS_LOG=$DEST/ufcs-build.log
	UFCS_CFLAGS="-Wno-error -include $ROOT/vendor-compat/ace6_vendor_compat.h -DCONFIG_OPLUS_UFCS_CLASS=1 -DOPLUS_CHG_KO_BUILD -I$VENDOR/vendor/oplus/kernel/charger/v2/include -I$UFCS/include -I$UFCS/include/internal"
	if make -k -C "$SRC" O="$OUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 LOCALVERSION= \
		KCPPFLAGS=-D__ANDROID_COMMON_KERNEL__ "KCFLAGS=$UFCS_CFLAGS" \
		M="$UFCS" CONFIG_OPLUS_UFCS_CLASS=m modules \
		>"$UFCS_LOG" 2>&1; then
		echo "probe: ufcs_class build OK"
		find "$UFCS" -maxdepth 1 -name '*.ko' -exec cp -v {} "$DEST/" \;
	else
		UFCS_RC=1
		echo "probe: ufcs_class build FAILED; first errors:"
		grep -nE 'error:|fatal error:|Error [0-9]|No rule|undefined' "$UFCS_LOG" | head -40 || true
	fi
fi

# 7) Provider modules needed by oplus_chg_v2 modpost: bootmode,
#    project-info (QCOM variant), device_info.
PROV_CFLAGS="-Wno-error -include $ROOT/vendor-compat/ace6_vendor_compat.h -DCONFIG_OPLUS_SYSTEM_KERNEL_QCOM=1 -I$ROOT/src/vendor-msm-include/include -I$VENDOR/vendor/oplus/kernel/boot/include -I$VENDOR/vendor/oplus/kernel/device_info/device_info"
PROV_SYMS=""
PROV_RC=0
build_provider() { # name dir log extra make args...
	local name=$1 dir=$2 log=$DEST/$1-build.log
	shift 2
	echo "probe: building provider $name"
	if make -k -C "$SRC" O="$OUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 LOCALVERSION= \
		KCPPFLAGS=-D__ANDROID_COMMON_KERNEL__ "KCFLAGS=$PROV_CFLAGS" \
		KBUILD_EXTRA_SYMBOLS="$PROV_SYMS" \
		M="$dir" "$@" modules >"$log" 2>&1; then
		echo "probe: $name build OK"
		find "$dir" -maxdepth 2 -name '*.ko' -exec cp -v {} "$DEST/" \;
		[ -s "$dir/Module.symvers" ] && PROV_SYMS="$PROV_SYMS $dir/Module.symvers"
	else
		PROV_RC=1
		echo "probe: $name build FAILED; first errors:"
		grep -nE 'error:|fatal error:|Error [0-9]|No rule|undefined' "$log" | head -40 || true
	fi
}
[ -d "$VENDOR/vendor/oplus/kernel/boot/cmdline_parser" ] && \
	build_provider cmdline_parser "$VENDOR/vendor/oplus/kernel/boot/cmdline_parser" \
		CONFIG_OPLUS_FEATURE_SAUPWK=m CONFIG_OPLUS_FEATURE_OPLUSBOOT=m \
		CONFIG_OPLUS_FEATURE_FTMMODE=m CONFIG_OPLUS_FEATURE_CHARGERPRESENT=m \
		CONFIG_OPLUS_FEATURE_BUILDVARIANT=m CONFIG_OPLUS_FEATURE_CDT=m \
		CONFIG_OPLUS_FEATURE_SHUTDOWN_SPEED=m CONFIG_OPLUS_FEATURE_BOOTARGS=m
[ -d "$VENDOR/vendor/oplus/kernel/boot/bootmode" ] && \
	build_provider bootmode "$VENDOR/vendor/oplus/kernel/boot/bootmode" \
		CONFIG_OPLUS_FEATURE_BOOTMODE=m
[ -d "$VENDOR/vendor/oplus/kernel/boot/oplus_projectinfo" ] && \
	build_provider oplus_projectinfo "$VENDOR/vendor/oplus/kernel/boot/oplus_projectinfo" \
		CONFIG_OPLUS_FEATURE_OPROJECT=m CONFIG_OPLUS_SYSTEM_KERNEL_QCOM=y
if [ -d "$VENDOR/vendor/oplus/kernel/device_info/device_info" ]; then
	DEVINFO_SRC=$VENDOR/vendor/oplus/kernel/device_info/device_info/device_info.c
	sed -i '\|#include "../../../../fs/proc/internal.h"|d' "$DEVINFO_SRC"
	grep -q 'MODULE_IMPORT_NS("IIO_CONSUMER")' "$DEVINFO_SRC" || \
		echo 'MODULE_IMPORT_NS("IIO_CONSUMER");' >> "$DEVINFO_SRC"
	build_provider device_info "$VENDOR/vendor/oplus/kernel/device_info/device_info" \
		CONFIG_OPLUS_DEVICE_IFNO=m
fi

# 8) Charging: the main oplus_chg_v2.ko (charger/v2) -- probe.
CHG=$VENDOR/vendor/oplus/kernel/charger/v2
CHG_RC=0
if [ -d "$CHG" ]; then
	echo "probe: building charger oplus_chg_v2 module"
	CHG_LOG=$DEST/chg-v2-build.log
	CHG_GEN=$DEST/gen-chg
	mkdir -p "$CHG_GEN"
	# Official generator: oplus_chg_ic.h needs oplus_chg_ic_cfg.h derived from
	# config/oplus_chg_ic.json + config/ic/*.json (normally a Kleaf action).
	if python3 "$CHG/scripts/ic_cfg_parse.py" "$CHG/config/oplus_chg_ic.json" \
		-hd "$CHG_GEN/oplus_chg_ic_cfg.h" -s "$CHG_GEN/oplus_chg_ic_cfg_str.h" \
		-df "$CHG_GEN/oplus_chg_ic_auto_debug.h" \
		>"$DEST/gen-chg.log" 2>&1; then
		echo "probe: generated oplus_chg_ic_cfg.h ($(wc -c < "$CHG_GEN/oplus_chg_ic_cfg.h") bytes)"
	else
		echo "probe: ic_cfg_parse FAILED; see gen-chg.log"
		tail -5 "$DEST/gen-chg.log" || true
	fi
	CHG_CFLAGS="-Wno-error -include $ROOT/vendor-compat/ace6_vendor_compat.h -DOPLUS_CHG_KO_BUILD -DCONFIG_OPLUS_CHG_V2=1 -DCONFIG_OPLUS_CHG_IC_DEBUG=1 -DCONFIG_OPLUS_UFCS_CLASS=1 -I$ROOT/src/vendor-msm-include/include -I$CHG_GEN -I$CHG/include -I$CHG/ufcs/include -I$CHG/ufcs/include/internal -I$VENDOR/vendor/oplus/kernel/charger/test-kit -I$VENDOR/vendor/oplus/kernel/boot/include -I$VENDOR/vendor/oplus/kernel/device_info/device_info"
	# In an out-of-tree build $(src) is not the vendor directory for this
	# Makefile's include; point it at the fetched vendor Makefile.json-build.
	sed -i 's#^include $(srctree)/$(src)/Makefile.json-build#include $(M)/Makefile.json-build#' "$CHG/Makefile"
	# oplus_chg_v2 imports IIO consumer symbols; 7.3 enforces symbol namespaces.
	grep -q 'MODULE_IMPORT_NS("IIO_CONSUMER")' "$CHG/oplus_chg_core.c" || {
		printf '\n#include <linux/module.h>\nMODULE_IMPORT_NS("IIO_CONSUMER");\n' >> "$CHG/oplus_chg_core.c"
	}
	CHG_SYMS="$PROV_SYMS"
	[ -s "$UFCS/Module.symvers" ] && CHG_SYMS="$CHG_SYMS $UFCS/Module.symvers"
	if make -k -C "$SRC" O="$OUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 LOCALVERSION= \
		KCPPFLAGS=-D__ANDROID_COMMON_KERNEL__ "KCFLAGS=$CHG_CFLAGS" \
		KBUILD_EXTRA_SYMBOLS="$CHG_SYMS" \
		M="$CHG" CONFIG_OPLUS_CHG_V2=m CONFIG_OPLUS_CHG_IC_DEBUG=y modules \
		>"$CHG_LOG" 2>&1; then
		echo "probe: oplus_chg_v2 build OK"
		find "$CHG" -maxdepth 1 -name '*.ko' -exec cp -v {} "$DEST/" \;
	else
		CHG_RC=1
		echo "probe: oplus_chg_v2 build FAILED; first errors:"
		grep -nE 'error:|fatal error:|Error [0-9]|No rule|undefined' "$CHG_LOG" | head -40 || true
	fi
fi
if command -v modinfo >/dev/null 2>&1; then
	{
		echo "kernel.release=$(cat "$OUT/include/config/kernel.release")"
		for ko in "$DEST"/*.ko; do
			[ -f "$ko" ] || continue
			printf '%s | vermagic=%s | depends=%s\n' "$(basename "$ko")" \
				"$(modinfo -F vermagic "$ko" 2>/dev/null)" \
				"$(modinfo -F depends "$ko" 2>/dev/null)"
		done
	} > "$DEST/MANIFEST.txt"
	echo "probe: module manifest:"
	cat "$DEST/MANIFEST.txt"
	bad=0
	while IFS= read -r line; do
		case "$line" in
			*.ko\ \|*) case "$line" in *vermagic=7.3.11-ace6*) ;; *) bad=1; echo "BAD VERMAGIC: $line";; esac ;;
		esac
	done < "$DEST/MANIFEST.txt"
	[ "$bad" = 0 ] || PROV_RC=1
fi
ls -lh "$DEST"
if [ "$S3910_RC" != 0 ] || [ "$EXTDISP_RC" != 0 ] || [ "$SYNC_RC" != 0 ] || [ "$DISP_RC" != 0 ] || [ "$UFCS_RC" != 0 ] || [ "$PROV_RC" != 0 ] || [ "$CHG_RC" != 0 ]; then exit 1; fi
