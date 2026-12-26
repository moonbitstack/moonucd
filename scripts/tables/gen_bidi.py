#!/usr/bin/env python3
"""Generate src/bidi/data.g.mbt and src/bidi/bidi_vectors_test.mbt from
Unicode 17.0.0 BidiMirroring.txt, BidiBrackets.txt, BidiTest.txt, and
BidiCharacterTest.txt.

    python scripts/tables/gen_bidi.py
"""

import argparse
import sys

sys.path.insert(0, str(__import__("pathlib").Path(__file__).resolve().parent))
import ucd

ROOT = ucd.ROOT
SRC = ROOT / "src" / "bidi"
VERSION = "17.0.0"

BIDI_ORDER = [
    "L", "R", "AL", "EN", "ES", "ET", "AN", "CS", "NSM", "BN", "B", "S", "WS",
    "ON", "LRE", "LRO", "RLE", "RLO", "PDF", "LRI", "RLI", "FSI", "PDI",
]
BIDI_CODE = {name: i for i, name in enumerate(BIDI_ORDER)}


def parse_mirroring(text):
    pairs = []
    for f in ucd.records(text):
        if len(f) >= 2:
            pairs.append((int(f[0], 16), int(f[1], 16)))
    pairs.sort()
    return pairs


def parse_brackets(text):
    rows = []
    for f in ucd.records(text):
        if len(f) >= 3 and f[2] in ("o", "c"):
            rows.append((int(f[0], 16), int(f[1], 16), 1 if f[2] == "o" else 2))
    rows.sort()
    return rows


def sample_bidi_character_test(text, max_cases=600):
    """Extract a representative deterministic stride of official BidiCharacterTest.txt
    cases covering all paragraph directions (0, 1, 2) and bracket/isolate rules."""
    all_rows = []
    for line in text.splitlines():
        line = line.split("#", 1)[0].strip()
        if not line:
            continue
        parts = line.split(";")
        if len(parts) < 5:
            continue
        cps = [int(x, 16) for x in parts[0].split()]
        para_dir = int(parts[1])
        para_lvl = int(parts[2])
        levels = [-1 if x == "x" else int(x) for x in parts[3].split()]
        order = [int(x) for x in parts[4].split()] if parts[4].strip() else []
        all_rows.append((cps, para_dir, para_lvl, levels, order))
    total = len(all_rows)
    step = max(1, total // max_cases)
    selected = [all_rows[i] for i in range(0, total, step)]
    return total, selected


def sample_bidi_test(text, max_cases=600):
    """Extract a deterministic stride of official BidiTest.txt cases."""
    all_rows = []
    cur_levels = None
    cur_reorder = None
    for line in text.splitlines():
        line = line.split("#", 1)[0].strip()
        if not line:
            continue
        if line.startswith("@Levels:"):
            toks = line[8:].strip().split()
            cur_levels = [-1 if x == "x" else int(x) for x in toks]
            continue
        if line.startswith("@Reorder:"):
            toks = line[9:].strip().split()
            cur_reorder = [int(x) for x in toks]
            continue
        if ";" in line and cur_levels is not None:
            lhs, rhs = line.split(";", 1)
            classes = [BIDI_CODE[t] for t in lhs.split()]
            bitset = int(rhs.strip(), 16)
            all_rows.append((classes, bitset, cur_levels, cur_reorder))
    total = len(all_rows)
    step = max(1, total // max_cases)
    selected = [all_rows[i] for i in range(0, total, step)]
    return total, selected


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", default=VERSION)
    version = parser.parse_args().version

    mirroring = parse_mirroring(ucd.fetch(version, "BidiMirroring.txt"))
    brackets = parse_brackets(ucd.fetch(version, "BidiBrackets.txt"))

    lines = ucd.header("gen_bidi.py", version) + [
        "",
        "///|",
        f'let ucd_version : String = "{version}"',
        "",
        "///|",
        f"let bmg_count : Int32 = {len(mirroring)}",
        "",
        "///|",
        ucd.mbt_bytes("bmg_keys", ucd.pack_u24_le([a for a, _ in mirroring])),
        "",
        "///|",
        ucd.mbt_bytes("bmg_vals", ucd.pack_u24_le([b for _, b in mirroring])),
        "",
        "///|",
        f"let bracket_count : Int32 = {len(brackets)}",
        "",
        "///|",
        ucd.mbt_bytes("bracket_keys", ucd.pack_u24_le([a for a, _, _ in brackets])),
        "",
        "///|",
        ucd.mbt_bytes("bracket_pairs", ucd.pack_u24_le([b for _, b, _ in brackets])),
        "",
        "///|",
        ucd.mbt_bytes("bracket_kinds", ucd.pack_u8([k for _, _, k in brackets])),
        "",
    ]
    ucd.write(SRC / "data.g.mbt", lines)

    bct_total, bct_sel = sample_bidi_character_test(ucd.fetch(version, "BidiCharacterTest.txt"))
    bt_total, bt_sel = sample_bidi_test(ucd.fetch(version, "BidiTest.txt"))

    # Pack BidiCharacterTest sample vectors
    bct_cps, bct_bounds = [], [0]
    bct_pdir, bct_plvl = [], []
    bct_lvls = []
    bct_ord, bct_obounds = [], [0]
    for cps, pdir, plvl, lvls, order in bct_sel:
        bct_cps.extend(cps)
        bct_bounds.append(len(bct_cps))
        bct_pdir.append(pdir)
        bct_plvl.append(plvl)
        bct_lvls.extend(255 if x < 0 else x for x in lvls)
        bct_ord.extend(order)
        bct_obounds.append(len(bct_ord))

    # Pack BidiTest sample vectors
    bt_cls, bt_bounds = [], [0]
    bt_bits = []
    bt_lvls = []
    bt_ord, bt_obounds = [], [0]
    for classes, bitset, lvls, order in bt_sel:
        bt_cls.extend(classes)
        bt_bounds.append(len(bt_cls))
        bt_bits.append(bitset)
        bt_lvls.extend(255 if x < 0 else x for x in lvls)
        bt_ord.extend(order)
        bt_obounds.append(len(bt_ord))

    vec = ucd.header("gen_bidi.py", version, "Test vectors only; not part of the package.") + [
        "",
        "///|",
        f"let bidi_char_source_count : Int32 = {bct_total}",
        "",
        "///|",
        f"let bidi_char_sample_count : Int32 = {len(bct_sel)}",
        "",
        "///|",
        ucd.mbt_bytes("bct_cps", ucd.pack_u24_le(bct_cps)),
        "",
        "///|",
        ucd.mbt_bytes("bct_bounds", ucd.pack_u16_le(bct_bounds)),
        "",
        "///|",
        ucd.mbt_bytes("bct_pdir", ucd.pack_u8(bct_pdir)),
        "",
        "///|",
        ucd.mbt_bytes("bct_plvl", ucd.pack_u8(bct_plvl)),
        "",
        "///|",
        ucd.mbt_bytes("bct_lvls", ucd.pack_u8(bct_lvls)),
        "",
        "///|",
        ucd.mbt_bytes("bct_ord", ucd.pack_u8(bct_ord)),
        "",
        "///|",
        ucd.mbt_bytes("bct_obounds", ucd.pack_u16_le(bct_obounds)),
        "",
        "///|",
        f"let bidi_test_source_count : Int32 = {bt_total}",
        "",
        "///|",
        f"let bidi_test_sample_count : Int32 = {len(bt_sel)}",
        "",
        "///|",
        ucd.mbt_bytes("bt_cls", ucd.pack_u8(bt_cls)),
        "",
        "///|",
        ucd.mbt_bytes("bt_bounds", ucd.pack_u16_le(bt_bounds)),
        "",
        "///|",
        ucd.mbt_bytes("bt_bits", ucd.pack_u8(bt_bits)),
        "",
        "///|",
        ucd.mbt_bytes("bt_lvls", ucd.pack_u8(bt_lvls)),
        "",
        "///|",
        ucd.mbt_bytes("bt_ord", ucd.pack_u8(bt_ord)),
        "",
        "///|",
        ucd.mbt_bytes("bt_obounds", ucd.pack_u16_le(bt_obounds)),
        "",
    ]
    ucd.write(SRC / "bidi_vectors_test.mbt", vec)
    print(
        f"  bmg={len(mirroring)} brackets={len(brackets)} "
        f"BidiCharacterTest={bct_total} (sampled {len(bct_sel)}) "
        f"BidiTest={bt_total} (sampled {len(bt_sel)})"
    )


if __name__ == "__main__":
    main()
