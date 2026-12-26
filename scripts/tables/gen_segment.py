#!/usr/bin/env python3
"""Generate src/segment/data.g.mbt and src/segment/segment_vectors_test.mbt
(UAX #29 text segmentation) using compact CodePointTrie tables.

    python scripts/tables/gen_segment.py
"""

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import ucd

VERSION = "17.0.0"
SRC = pathlib.Path(__file__).resolve().parents[2] / "src" / "segment"

GCB_VALUES = [
    "Other", "CR", "LF", "Control", "Extend", "ZWJ", "Regional_Indicator",
    "Prepend", "SpacingMark", "L", "V", "T", "LV", "LVT",
]
WB_VALUES = [
    "Other", "CR", "LF", "Newline", "Extend", "ZWJ", "Format",
    "Regional_Indicator", "Katakana", "ALetter", "Hebrew_Letter", "MidLetter",
    "MidNumLet", "MidNum", "Numeric", "ExtendNumLet", "WSegSpace",
    "Double_Quote", "Single_Quote",
]
SB_VALUES = [
    "Other", "CR", "LF", "Sep", "Extend", "Format", "Sp", "Lower", "Upper",
    "OLetter", "Numeric", "ATerm", "STerm", "SContinue", "Close",
]
INCB_VALUES = ["None", "Consonant", "Extend", "Linker"]


def load_property_file(text):
    values = {}
    for f in ucd.records(text):
        if len(f) < 2:
            continue
        a, b = ucd.span(f[0])
        for cp in range(a, b + 1):
            values[cp] = f[1]
    return values


def parse_test(text):
    out = []
    for line in text.splitlines():
        line = line.split("#", 1)[0].strip()
        if not line or "÷" not in line:
            continue
        codepoints = []
        marks = []
        toks = line.split()
        i = 1
        while i < len(toks):
            codepoints.append(int(toks[i], 16))
            i += 1
            if i < len(toks):
                marks.append(toks[i] == "÷")
                i += 1
        out.append((codepoints, marks[:-1]))
    return out


def main():
    gcb_raw = load_property_file(ucd.fetch(VERSION, "auxiliary/GraphemeBreakProperty.txt"))
    wb_raw = load_property_file(ucd.fetch(VERSION, "auxiliary/WordBreakProperty.txt"))
    sb_raw = load_property_file(ucd.fetch(VERSION, "auxiliary/SentenceBreakProperty.txt"))

    ep = set()
    for f in ucd.records(ucd.fetch(VERSION, "emoji/emoji-data.txt")):
        if len(f) >= 2 and f[1] == "Extended_Pictographic":
            a, b = ucd.span(f[0])
            for cp in range(a, b + 1):
                ep.add(cp)

    incb_raw = {}
    for line in ucd.fetch(VERSION, "DerivedCoreProperties.txt").splitlines():
        line = line.split("#", 1)[0].strip()
        if "; InCB;" not in line:
            continue
        field, rest = line.split(";", 1)
        val = rest.split(";")[1].strip()
        a, b = ucd.span(field.strip())
        for cp in range(a, b + 1):
            incb_raw[cp] = val

    gcb_code = {v: i for i, v in enumerate(GCB_VALUES)}
    wb_code = {v: i for i, v in enumerate(WB_VALUES)}
    sb_code = {v: i for i, v in enumerate(SB_VALUES)}
    incb_code = {v: i for i, v in enumerate(INCB_VALUES)}

    # Pack gcb (bits 0..3), incb (bits 4..5), extended_pictographic (bit 6) into 1 byte!
    gcb_packed = {}
    all_gcb_cps = set(gcb_raw) | set(incb_raw) | ep
    for cp in all_gcb_cps:
        v = gcb_code.get(gcb_raw.get(cp, "Other"), 0)
        v |= incb_code.get(incb_raw.get(cp, "None"), 0) << 4
        if cp in ep:
            v |= 1 << 6
        if v:
            gcb_packed[cp] = v

    wb_vals = {cp: wb_code[v] for cp, v in wb_raw.items() if v in wb_code and wb_code[v] != 0}
    sb_vals = {cp: sb_code[v] for cp, v in sb_raw.items() if v in sb_code and sb_code[v] != 0}

    gcb_trie_code, gcb_tb = ucd.mbt_trie("gcb", gcb_packed, default=0, width=1)
    wb_trie_code, wb_tb = ucd.mbt_trie("wb", wb_vals, default=0, width=1)
    sb_trie_code, sb_tb = ucd.mbt_trie("sb", sb_vals, default=0, width=1)

    lines = ucd.header("gen_segment.py", VERSION) + [
        "",
        "///|",
        f'let ucd_version : String = "{VERSION}"',
        "",
        gcb_trie_code,
        "",
        wb_trie_code,
        "",
        sb_trie_code,
        "",
    ]
    ucd.write(SRC / "data.g.mbt", lines)
    print(f"  tries: gcb+incb+ep={gcb_tb}B wb={wb_tb}B sb={sb_tb}B")

    # Emit test vectors (unchanged format for segment_test.mbt + conformance.py)
    vec = ucd.header("gen_segment.py", VERSION, "Test vectors only; not part of the package.")
    for name, fname in (
        ("grapheme", "auxiliary/GraphemeBreakTest.txt"),
        ("word", "auxiliary/WordBreakTest.txt"),
        ("sentence", "auxiliary/SentenceBreakTest.txt"),
    ):
        cases = parse_test(ucd.fetch(VERSION, fname))
        all_cps = []
        bounds = [0]
        exp_bits = []
        for cps, exp in cases:
            all_cps.extend(cps)
            bounds.append(len(all_cps))
            exp_bits.extend("1" if b else "0" for b in exp)
        text = "".join(chr(c) for c in all_cps)
        vec += [
            "",
            "///|",
            f"let {name}_case_count : Int32 = {len(cases)}",
            "",
            ucd.mbt_string_pool(f"{name}_text", text, escaper=ucd.quote_full),
            "",
            "///|",
            ucd.mbt_ints(f"{name}_bounds", bounds, typ="Int32"),
            "",
            ucd.mbt_string_pool(f"{name}_expected", "".join(exp_bits)),
        ]
    ucd.write(SRC / "segment_vectors_test.mbt", vec)


if __name__ == "__main__":
    main()
