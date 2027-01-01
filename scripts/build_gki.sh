#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Build the GKI kernel Image + modules for the Ace6 7.3 port.
#
# Prerequisites: scripts/fetch.sh, scripts/prepare_gki.sh (src/common on
# branch ace6-7311 at the merged 7.3.11 base), and an LLVM 22 + Rust 1.98
# toolchain (the project's CI installs them; see .github/workflows/build.yml).
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD

SRC=${SRC:-src/common}
OUT=${OUT:-out/gki-7311}
JOBS=${JOBS:-$(nproc)}
LOCALVERSION=${LOCALVERSION:--ace6}

for d in /usr/lib/llvm-22/bin /usr/lib/llvm-21/bin; do
	[ -x "$d/clang" ] && { PATH=$d:$PATH; break; }
done
export PATH
export LC_ALL=C.UTF-8
export KBUILD_BUILD_HOST=build-host KBUILD_BUILD_USER=build-user KBUILD_BUILD_VERSION=1
export KBUILD_BUILD_TIMESTAMP=${KBUILD_BUILD_TIMESTAMP:-$(date -u '+%a %b %d %H:%M:%S UTC %Y')}
# rustup-installed Rust must provide rust-src for the kernel's Rust support.
: "${RUSTUP_TOOLCHAIN:=1.98.1}"
export RUSTUP_TOOLCHAIN
[ -d /usr/lib/llvm-22/lib ] && export LIBCLANG_PATH=/usr/lib/llvm-22/lib

MAKE=(make -C "$SRC" O="$ROOT/$OUT" ARCH=arm64 LLVM=1 LLVM_IAS=1
	LOCALVERSION= KCPPFLAGS=-D__ANDROID_COMMON_KERNEL__
	KBUILD_BUILD_USER="$KBUILD_BUILD_USER" KBUILD_BUILD_HOST="$KBUILD_BUILD_HOST"
	KBUILD_BUILD_VERSION="$KBUILD_BUILD_VERSION")
if command -v ccache >/dev/null 2>&1; then
	MAKE+=(CC="ccache clang")
fi

[ -d "$SRC/.git" ] || { echo "build_gki: missing source tree $SRC (run scripts/prepare_gki.sh)" >&2; exit 1; }
mkdir -p "$ROOT/$OUT" "$ROOT/dist"

# Reviewed Ace6 GKI compatibility patches on top of the merged base tree
# (currently the shared Android 17 / SM8750 / 6.6-vendor-stack boot fixes
# from the OnePlus 13 7.3.11 port, with ace6 identifiers). Applied to the
# working tree each build; the CI always starts from a freshly prepared tree.
GIT=${GIT:-git}
for p in "$ROOT"/patches/ace6/*.patch; do
	[ -e "$p" ] || continue
	if "$GIT" -C "$SRC" apply --reverse --check "$p" >/dev/null 2>&1; then
		echo "build_gki: patch already applied: $(basename "$p")"
	elif "$GIT" -C "$SRC" apply "$p"; then
		echo "build_gki: patch applied: $(basename "$p")"
	else
		echo "ERROR: patch does not apply: $p" >&2
		exit 1
	fi
done

# Tree edits that are not expressible as config fragments (idempotent): the
# GKI hidden DRM selects the out-of-tree display modules need, and removing
# Android-only rustc flags that rustup releases reject.
python3 "$ROOT/scripts/ace6_patch.py" "$SRC"

echo "build_gki: $(clang --version | head -1), $(rustc -vV 2>/dev/null | head -1 || echo 'rustc missing')"
"${MAKE[@]}" rustavailable >/dev/null 2>&1 || true

# --- config: start from gki_defconfig, then apply the Ace6 fragments ----------
"${MAKE[@]}" gki_defconfig

# The 7.3.11 options the vendor modules and Android userspace need (a port of
# the reviewed options from the OnePlus 13 7.3.11 port's GKI config). Kept in
# patches/7.3.11/gki.args, one scripts/config argument per line, so it is
# reviewable as one list and values may contain spaces.
if [ -f patches/7.3.11/gki.args ]; then
	mapfile -t CFG_ARGS < <(grep -vE '^[[:space:]]*(#|$)' patches/7.3.11/gki.args)
	"$SRC/scripts/config" --file "$ROOT/$OUT/.config" "${CFG_ARGS[@]}"
fi
"$SRC/scripts/config" --file "$ROOT/$OUT/.config" --set-str LOCALVERSION "$LOCALVERSION" -d LOCALVERSION_AUTO

FRAGMENTS=(device/ace6/base.config)
for f in device/ace6/*.config; do
	[ "$f" = "device/ace6/base.config" ] && continue
	[ -e "$ROOT/$f" ] || continue
	FRAGMENTS+=("$f")
done
if [ "${#FRAGMENTS[@]}" -gt 0 ]; then
	"$SRC/scripts/kconfig/merge_config.sh" -m -O "$ROOT/$OUT" "$ROOT/$OUT/.config" "${FRAGMENTS[@]}"
fi
"${MAKE[@]}" olddefconfig

# Every explicitly requested CONFIG_*= line in the fragments must survive
# olddefconfig; a dropped line means the symbol moved, lost a dependency or
# was renamed, which must fail here instead of silently losing a driver.
bad=0
for f in "${FRAGMENTS[@]}"; do
	while IFS= read -r line; do
		case "$line" in
		CONFIG_*=*)
			if ! grep -qxF "$line" "$ROOT/$OUT/.config"; then
				echo "ERROR: $f line dropped: $line" >&2
				bad=1
			fi ;;
		esac
	done < "$ROOT/$f"
done
[ "$bad" = 0 ] || exit 1

# Essential GKI symbols for an Android 17 / 6.6 vendor stack (checked like the
# OnePlus 13 port's test_gki_7311.sh).
for key in ARM64 ARM64_4K_PAGES MODULES MODVERSIONS RUST ANDROID_BINDER_IPC_RUST ASHMEM_RUST \
	DRM_CLIENT DRM_DISPLAY_HELPER DRM_DISPLAY_DP_HELPER DRM_DISPLAY_HDCP_HELPER \
	DRM_DISPLAY_HDMI_HELPER DRM_BRIDGE_CONNECTOR DEBUG_INFO_BTF MODULE_ALLOW_BTF_MISMATCH \
	MODULE_SIG_SHA256 CMDLINE_EXTEND PID_IN_CONTEXTIDR TMPFS_XATTR TMPFS_POSIX_ACL \
	RD_ZSTD PSTORE_RAM MEMCG_V1; do
	grep -qx "CONFIG_$key=y" "$ROOT/$OUT/.config" || { echo "ERROR: missing CONFIG_$key=y" >&2; exit 1; }
done
grep -q '^CONFIG_CMDLINE=".*kvm-arm.mode=protected.*bootconfig' "$ROOT/$OUT/.config" || { echo "ERROR: GKI CMDLINE lost" >&2; exit 1; }

# Ubuntu's pahole can be too old for the tree's BTF; BTF is not needed to
# reach userspace for bring-up, so drop it when the tool is old.
pv=$(pahole --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -1 || true)
if [ -n "$pv" ] && [ "$(printf '%s\n1.26\n' "$pv" | sort -V | head -1)" != "1.26" ]; then
	echo "build_gki: pahole $pv < 1.26: disabling BTF"
	"$SRC/scripts/config" --file "$ROOT/$OUT/.config" -d DEBUG_INFO_BTF -d DEBUG_INFO_BTF_MODULES
	"${MAKE[@]}" olddefconfig
fi

echo "build_gki: compile Image modules (-j$JOBS)"
"${MAKE[@]}" -j"$JOBS" Image modules 2>&1 | tee "$ROOT/dist/build-gki.log"

rel=$(cat "$ROOT/$OUT/include/config/kernel.release")
echo "build_gki: kernel.release = $rel"
cp "$ROOT/$OUT/arch/arm64/boot/Image" "$ROOT/dist/Image"
cp "$ROOT/$OUT/.config" "$ROOT/dist/config"
cp "$ROOT/$OUT/Module.symvers" "$ROOT/dist/Module.symvers" 2>/dev/null || true
cp "$ROOT/$OUT/modules.order" "$ROOT/dist/modules.order" 2>/dev/null || true

stage=$(mktemp -d "$ROOT/out/modules-7311.XXXXXX")
"${MAKE[@]}" INSTALL_MOD_PATH="$stage" INSTALL_MOD_STRIP=1 modules_install >/dev/null
tar -C "$stage" -czf "$ROOT/dist/modules-gki-7311.tar.gz" "lib/modules"
rm -rf "$stage"
echo "build_gki: OK -> dist/Image ($(ls -lh "$ROOT/dist/Image" | awk '{print $5}')), dist/modules-gki-7311.tar.gz"
