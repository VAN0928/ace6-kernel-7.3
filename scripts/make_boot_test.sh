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
CMDLINE=${CMDLINE:-"ace6_modload_tolerate=1 loglevel=7 panic=0 ace6_hold_reboot=1 ace6_ramoops=0x880000000,0x240000 console=ttyGS0"}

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

# Diagnostic variants for the empty /sys/fs/pstore case:
#  - boot-auto.img: no ace6_ramoops override (kernel uses the DT-picked region)
#  - boot-88000000.img: alternate address with one fewer zero (2.1 GB), in
#    case the recovery dmesg address was actually 0x88000000.
CMDLINE_AUTO=${CMDLINE_AUTO:-"ace6_modload_tolerate=1 loglevel=7 panic=0 ace6_hold_reboot=1 console=ttyGS0"}
CMDLINE_88000000=${CMDLINE_88000000:-"ace6_modload_tolerate=1 loglevel=7 panic=0 ace6_hold_reboot=1 ace6_ramoops=0x88000000,0x240000 console=ttyGS0"}
python3 "$TOOL" --header_version 4 --kernel "$IMG" --cmdline "$CMDLINE_AUTO" --output "$OUT/boot-auto.img"
python3 "$UNPACK" --boot "$OUT/boot-auto.img" > "$OUT/header-auto.txt"
python3 "$TOOL" --header_version 4 --kernel "$IMG" --cmdline "$CMDLINE_88000000" --output "$OUT/boot-88000000.img"
python3 "$UNPACK" --boot "$OUT/boot-88000000.img" > "$OUT/header-88000000.txt"
grep -q 'boot image header version: 4' "$OUT/header-auto.txt" || { echo "make_boot_test: bad auto header" >&2; exit 1; }
grep -q 'boot image header version: 4' "$OUT/header-88000000.txt" || { echo "make_boot_test: bad 88000000 header" >&2; exit 1; }
( cd "$OUT" && sha256sum boot.img boot-auto.img boot-88000000.img > SHA256SUMS )
echo "make_boot_test: $(cat "$OUT/header.txt" | tr '\n' ' ')"
echo "make_boot_test: OK -> $OUT/boot.img"
ls -lh "$OUT"
