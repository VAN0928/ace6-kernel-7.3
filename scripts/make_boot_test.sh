#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Build a boot-only test image from the built GKI Image using AOSP mkbootimg.
# Header v4 matches the stock Ace 6 boot_a header (no ramdisk, no signature);
# stock init_boot / vendor_boot stay untouched on the device.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD
IMG=${IMAGE:-$ROOT/dist/Image}
TOOL=${MKBOOTIMG:-$ROOT/src/mkbootimg/mkbootimg.py}
UNPACK=${UNPACK_BOOTIMG:-$ROOT/src/mkbootimg/unpack_bootimg.py}
OUT=$ROOT/dist/ace6-boot-test
CMDLINE=${CMDLINE:-"ace6_modload_tolerate=1 loglevel=7 panic=0 ace6_hold_reboot=1 ace6_ramoops=0x880000000,0x240000"}

[ -f "$IMG" ] || { echo "make_boot_test: missing $IMG" >&2; exit 1; }
[ -f "$TOOL" ] && [ -f "$UNPACK" ] || {
	echo "make_boot_test: AOSP mkbootimg tools missing under $ROOT/src/mkbootimg (run scripts/fetch.sh)" >&2
	exit 1
}
rm -rf "$OUT"
mkdir -p "$OUT"

python3 "$TOOL" --header_version 4 --kernel "$IMG" --cmdline "$CMDLINE" --output "$OUT/boot.img"
python3 "$UNPACK" --boot "$OUT/boot.img" > "$OUT/header.txt"
grep -q 'boot image header version: 4' "$OUT/header.txt" || { echo "make_boot_test: bad header version" >&2; exit 1; }
grep -qi 'ramdisk size: 0' "$OUT/header.txt" || { echo "make_boot_test: unexpected ramdisk in boot image" >&2; exit 1; }
( cd "$OUT" && sha256sum boot.img > SHA256SUMS )
echo "make_boot_test: $(cat "$OUT/header.txt" | tr '\n' ' ')"
echo "make_boot_test: OK -> $OUT/boot.img"
ls -lh "$OUT"
