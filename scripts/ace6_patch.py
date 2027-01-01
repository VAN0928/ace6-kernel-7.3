#!/usr/bin/env python3
"""Idempotent Ace6 patches to the prepared GKI source tree.

Applied by scripts/build_gki.sh after scripts/prepare_gki.sh and before the
kernel is configured. Only tree edits that cannot be expressed as a fragment
live here, each guarded by an exact anchor so a different upstream tree fails
loudly instead of silently doing nothing.
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / 'src' / 'common'


def edit(path: Path, old: str, new: str, count: int = 1) -> bool:
    text = path.read_text(encoding='utf-8')
    if new in text:
        return False
    if text.count(old) != count:
        raise SystemExit(f'ace6_patch: {path}: anchor found {text.count(old)} times, expected {count}')
    path.write_text(text.replace(old, new, 1), encoding='utf-8')
    return True


# 1. GKI_HIDDEN_DRM_CONFIGS must select DRM_CLIENT and DRM_DISPLAY_HELPER so
#    external display modules (msm, panel drivers) built against the GKI can
#    reach struct drm_client_dev and the display helpers. Same edit the
#    OnePlus 13 7.3.11 port makes in tools/prep_common.sh.
kg = SRC / 'init' / 'Kconfig.gki'
text = kg.read_text(encoding='utf-8')
start = text.index('config GKI_HIDDEN_DRM_CONFIGS')
end = text.index('\nconfig ', start + 1)
block = text[start:end]
add = ''
if 'select DRM_CLIENT' not in block:
    add += '\tselect DRM_CLIENT if (DRM)\n'
if 'select DRM_DISPLAY_HELPER' not in block:
    add += '\tselect DRM_DISPLAY_HELPER if (DRM)\n'
if add:
    anchor = 'config GKI_HIDDEN_DRM_CONFIGS\n'
    text = text.replace(anchor, anchor + add, 1)
    kg.write_text(text, encoding='utf-8')
    print('ace6_patch: init/Kconfig.gki: added DRM_CLIENT/DRM_DISPLAY_HELPER selects')

# 2. rustc: Android's own downstream compiler accepts -Zomit-*-disambiguators;
#    rustup releases do not. Drop the flags if the tree carries them (only
#    affects Rust symbol hashes, not code generation).
mk = SRC / 'Makefile'
lines = mk.read_text(encoding='utf-8').splitlines(keepends=True)
kept = [l for l in lines
        if not (l.lstrip().startswith('-Zomit-crate-disambiguators=y') or
                l.lstrip().startswith('-Zomit-impl-disambiguators=y'))]
if len(kept) != len(lines):
    mk.write_text(''.join(kept), encoding='utf-8')
    print('ace6_patch: Makefile: dropped Android-only -Zomit-*-disambiguators flags')

print('ace6_patch: done')
