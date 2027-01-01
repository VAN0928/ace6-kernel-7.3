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
# The HBP Makefile pulls in every chip driver with `obj-y += chips/`; for this
# probe build only the common core module, so drop that subdir from the
# fetched (CI) copy. Chip drivers are ported separately in M2.
if grep -q '^obj-y += chips/$' "$VENDOR/$MODDIR/Makefile"; then
	sed -i '\|^obj-y += chips/$|d' "$VENDOR/$MODDIR/Makefile"
	echo "probe: disabled chips/ subdir in fetched HBP Makefile"
fi
make -k -C "$SRC" O="$OUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 LOCALVERSION= \
	KCPPFLAGS=-D__ANDROID_COMMON_KERNEL__ KCFLAGS=-Wno-error \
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
ls -lh "$DEST"
