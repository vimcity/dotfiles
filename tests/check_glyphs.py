#!/usr/bin/env python3
"""Verify every glyph the prompt uses actually exists in the installed font.

The prompt shipped two codepoints JetBrainsMono NF does not contain — U+2718
(the exit marker) and U+21A1 (the "ahead" arrow) — which render as tofu or
nothing at all. Nothing here is cosmetic: a missing glyph is a silent bug.

Usage:
    python3 tests/check_glyphs.py
    python3 tests/check_glyphs.py --font ~/Library/Fonts/JetBrainsMonoNerdFont-Regular.ttf
"""

import glob
import os
import struct
import sys

# Glyphs the prompt renders. Keep in sync with prompt_glyphs_* in prompt-themes.zsh
# and INDEX_MARKERS in tests/prompt-index-render.zsh.
USED = {
    "branch": 0xE0A0,
    "staged": 0x25CF,
    "modified": 0x0394,
    "stashed": 0x2261,
    "ahead": 0x2191,
    "behind": 0x2193,
    "bad exit": 0x2717,
    "arrow (robby caret)": 0x2794,
}

# Offered in the glyph picker on the reference page.
PICKER = {
    "branch": [0xE0A0, 0xF418, 0xF417, 0xE703, 0xE728, 0xF126],
    "staged": [0x25CF, 0x2713, 0xF0C6, 0x25C9, 0x25AA],
    "modified": [0x0394, 0x0021, 0x00B1, 0x004D, 0xF040, 0x25B2],
    "stashed": [0x2261, 0xF187, 0xF192, 0xF0C5, 0xF022],
    "ahead": [0x2191, 0xF062, 0x25B2, 0x2196],
    "behind": [0x2193, 0xF063, 0x25BC, 0x2197],
    "bad exit": [0x2717, 0xF057, 0xF00D, 0xF05E, 0x2715],
}


def table_dir(path):
    with open(path, "rb") as fh:
        data = fh.read()
    num = struct.unpack(">H", data[4:6])[0]
    tables = {}
    for i in range(num):
        off = 12 + i * 16
        tag = data[off:off + 4].decode("latin1")
        start, length = struct.unpack(">II", data[off + 8:off + 16])
        tables[tag] = (start, length)
    return data, tables


def codepoints(path):
    """Codepoints covered by a TTF/OTF cmap (format 4 or 12 subtable)."""
    data, tables = table_dir(path)
    if "cmap" not in tables:
        raise ValueError("no cmap table in " + path)
    co = tables["cmap"][0]
    n = struct.unpack(">H", data[co + 2:co + 4])[0]
    best = None
    for i in range(n):
        pid, eid, off = struct.unpack(">HHI", data[co + 4 + i * 8:co + 12 + i * 8])
        sub = co + off
        fmt = struct.unpack(">H", data[sub:sub + 2])[0]
        score = {(3, 10): 0, (0, 4): 1, (0, 6): 2, (3, 1): 3}.get((pid, eid), 9)
        if fmt in (4, 12) and score < 9:
            if best is None or score < best[0]:
                best = (score, sub, fmt)
    if best is None:
        raise ValueError("no usable cmap subtable in " + path)

    _, sub, fmt = best
    cps = set()
    if fmt == 4:
        seg_x2 = struct.unpack(">H", data[sub + 6:sub + 8])[0]
        seg = seg_x2 // 2
        end_o, start_o = sub + 14, end_o + seg_x2 + 2
        delta_o, range_o = start_o + seg_x2, start_o + seg_x2 * 2
        for i in range(seg):
            end = struct.unpack(">H", data[end_o + i * 2:end_o + i * 2 + 2])[0]
            start = struct.unpack(">H", data[start_o + i * 2:start_o + i * 2 + 2])[0]
            delta = struct.unpack(">h", data[delta_o + i * 2:delta_o + i * 2 + 2])[0]
            ro = struct.unpack(">H", data[range_o + i * 2:range_o + i * 2 + 2])[0]
            if start == 0xFFFF:
                continue
            for cp in range(start, min(end, 0xFFFE) + 1):
                if ro == 0:
                    glyph = (cp + delta) & 0xFFFF
                else:
                    gi = range_o + i * 2 + ro + (cp - start) * 2
                    glyph = struct.unpack(">H", data[gi:gi + 2])[0]
                    glyph = (glyph + delta) & 0xFFFF if glyph else 0
                if glyph:
                    cps.add(cp)
    else:
        groups = struct.unpack(">I", data[sub + 12:sub + 16])[0]
        for i in range(groups):
            s, e, g = struct.unpack(">III", data[sub + 16 + i * 12:sub + 28 + i * 12])
            for cp in range(s, min(e, 0x10FFFF) + 1):
                if g + (cp - s):
                    cps.add(cp)
    return cps


def find_font():
    patterns = [
        os.path.expanduser("~/Library/Fonts/JetBrainsMonoNerdFont-Regular.ttf"),
        os.path.expanduser("~/Library/Fonts/JetBrainsMonoNLNerdFont-Regular.ttf"),
    ]
    for pat in patterns:
        if os.path.exists(pat):
            return pat
    hits = glob.glob(os.path.expanduser("~/Library/Fonts/*NerdFont-Regular.ttf"))
    return hits[0] if hits else None


def main():
    path = None
    if "--font" in sys.argv:
        path = sys.argv[sys.argv.index("--font") + 1]
    path = path or find_font()
    if not path or not os.path.exists(path):
        print("FAIL: could not locate a JetBrainsMono Nerd Font")
        return 1

    cps = codepoints(path)
    print(f"font: {os.path.basename(path)}  ({len(cps)} codepoints)")

    failures = 0
    for label, groups in (("used by the prompt", USED), ("offered in the picker", None)):
        if groups is None:
            seen, missing = set(), []
            for cands in PICKER.values():
                for cp in cands:
                    if cp not in cps:
                        missing.append(cp)
                    seen.add(cp)
            print(f"{label}: {len(seen)} distinct, {len(missing)} missing")
            for cp in missing:
                print(f"  MISSING U+{cp:04X}")
                failures += 1
        else:
            for label_name, cp in groups.items():
                ok = cp in cps
                print(f"  {'ok  ' if ok else 'MISS'} U+{cp:04X}  {label_name}")
                if not ok:
                    failures += 1

    if failures:
        print(f"\nFAIL: {failures} glyph(s) missing from the font")
        return 1
    print("\nOK: every glyph resolves")
    return 0


if __name__ == "__main__":
    sys.exit(main())