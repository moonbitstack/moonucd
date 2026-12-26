#!/usr/bin/env python3
"""Generate src/linebreak/data.g.mbt and src/linebreak/linebreak_vectors_test.mbt
(UAX #14 line breaking) using compact CodePointTrie tables.

    python scripts/tables/gen_linebreak.py
"""

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import ucd

VERSION = "17.0.0"
SRC = pathlib.Path(__file__).resolve().parents[2] / "src" / "linebreak"

CLASSES = [
    "XX",  # 0 (resolved to AL by LB1)
    "AI", "AK", "AL", "AP", "AS", "B2", "BA", "BB", "BK", "CB", "CJ", "CL",
    "CM", "CP", "CR", "EB", "EM", "EX", "GL", "H2", "H3", "HH", "HL", "HY",
    "ID", "IN", "IS", "JL", "JT", "JV", "LF", "NL", "NS", "NU", "OP", "PO",
    "PR", "QU", "RI", "SA", "SG", "SP", "SY", "VF", "VI", "WJ", "ZW", "ZWJ",
]
C = {name: i for i, name in enumerate(CLASSES)}
EAW_CODE = {"A": 1, "F": 2, "H": 3, "N": 4, "Na": 5, "W": 6}
GC_CODE = {"Mn": 1, "Mc": 2, "Pi": 3, "Pf": 4, "Cn": 5}


def load_eaw():
    eaw = {}
    for f in ucd.records(ucd.fetch(VERSION, "EastAsianWidth.txt")):
        if len(f) < 2:
            continue
        a, b = ucd.span(f[0])
        for cp in range(a, b + 1):
            eaw[cp] = f[1]
    return eaw


def load_gc():
    gc = {}
    for line in ucd.fetch(VERSION, "UnicodeData.txt").splitlines():
        f = line.split(";")
        if len(f) < 3:
            continue
        gc[int(f[0], 16)] = f[2]
    return gc


def load_raw_lb():
    raw = {}
    for f in ucd.records(ucd.fetch(VERSION, "LineBreak.txt")):
        if len(f) < 2:
            continue
        a, b = ucd.span(f[0])
        for cp in range(a, b + 1):
            raw[cp] = f[1]
    return raw


def load_extpict():
    out = set()
    for f in ucd.records(ucd.fetch(VERSION, "emoji/emoji-data.txt")):
        if len(f) >= 2 and f[1] == "Extended_Pictographic":
            a, b = ucd.span(f[0])
            for cp in range(a, b + 1):
                out.add(cp)
    return out


def parse_test(text):
    out = []
    for line in text.splitlines():
        line = line.split("#", 1)[0].strip()
        if not line or "÷" not in line:
            continue
        toks = line.split()
        codepoints = []
        marks = []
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
    eaw = load_eaw()
    gc = load_gc()
    raw = load_raw_lb()
    ep = load_extpict()

    # Resolve LB1: AI/SG/XX -> AL; CJ -> NS; SA -> CM if Mn/Mc else AL.
    resolved = {}
    cj_set = set()
    for cp, v in raw.items():
        if v == "CJ":
            cj_set.add(cp)
            resolved[cp] = C["NS"]
        elif v in ("AI", "SG", "XX"):
            resolved[cp] = C["AL"]
        elif v == "SA":
            resolved[cp] = C["CM"] if gc.get(cp) in ("Mn", "Mc") else C["AL"]
        else:
            resolved[cp] = C[v]

    # Pack meta_trie (1 byte):
    #   bits 0..2: eaw (0..6)
    #   bits 3..5: gc (0=assigned other, 1=Mn, 2=Mc, 3=Pi, 4=Pf, 5=Cn, 7=unassigned)
    #   bit 6:     Extended_Pictographic
    #   bit 7:     original LineBreak == CJ (Conditional Japanese Starter, for CSS Strict/Loose)
    default_meta = 7 << 3  # eaw=0, gc=7 (unassigned), ep=0, cj=0
    meta = {}
    all_cps = set(eaw) | set(gc) | ep | cj_set
    for cp in all_cps:
        ev = EAW_CODE.get(eaw.get(cp, ""), 0)
        gv = GC_CODE.get(gc[cp], 0) if cp in gc else 7
        v = ev | (gv << 3) | ((1 << 6) if cp in ep else 0) | ((1 << 7) if cp in cj_set else 0)
        if v != default_meta:
            meta[cp] = v

    lb_trie_code, lb_tb = ucd.mbt_trie("lb", resolved, default=C["AL"], width=1)
    meta_trie_code, meta_tb = ucd.mbt_trie("meta", meta, default=default_meta, width=1)

    lines = ucd.header("gen_linebreak.py", VERSION) + [
        "",
        "///|",
        f'let ucd_version : String = "{VERSION}"',
        "",
        lb_trie_code,
        "",
        meta_trie_code,
        "",
    ]
    ucd.write(SRC / "data.g.mbt", lines)
    print(f"  tries: lb={lb_tb}B meta={meta_tb}B")

    # Emit LineBreakTest.txt vectors
    cases = parse_test(ucd.fetch(VERSION, "auxiliary/LineBreakTest.txt"))
    all_cps_v = []
    bounds = [0]
    exp_bits = []
    for cps, exp in cases:
        all_cps_v.extend(cps)
        bounds.append(len(all_cps_v))
        exp_bits.extend("1" if b else "0" for b in exp)
    text = "".join(chr(c) for c in all_cps_v)
    vec = ucd.header("gen_linebreak.py", VERSION, "Test vectors only; not part of the package.") + [
        "",
        "///|",
        f"let lb_case_count : Int32 = {len(cases)}",
        "",
        ucd.mbt_string_pool("lb_text", text, escaper=ucd.quote_full),
        "",
        "///|",
        ucd.mbt_ints("lb_bounds", bounds, typ="Int32"),
        "",
        ucd.mbt_string_pool("lb_expected", "".join(exp_bits)),
        "",
    ]
    ucd.write(SRC / "linebreak_vectors_test.mbt", vec)


if __name__ == "__main__":
    main()
