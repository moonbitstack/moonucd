#!/usr/bin/env python3
"""Generate src/collate/data.g.mbt and src/collate/collate_vectors_test.mbt from
Unicode 17.0.0 UCA allkeys.txt and CollationTest_*_SHORT.txt.

    python scripts/tables/gen_collate.py
"""

import argparse
import re
import sys

sys.path.insert(0, str(__import__("pathlib").Path(__file__).resolve().parent))
import ucd

ROOT = ucd.ROOT
SRC = ROOT / "src" / "collate"
VERSION = "17.0.0"

CE_RE = re.compile(r"\[([.*])([0-9A-F]{4})\.([0-9A-F]{4})\.([0-9A-F]{4})\]")


def pack_ce(var, l1, l2, l3):
    assert 0 <= l1 <= 0xFFFF
    assert 0 <= l2 <= 0x1FF
    assert 0 <= l3 <= 0x1F
    return (l1 & 0xFFFF) | ((l2 & 0x1FF) << 16) | ((l3 & 0x1F) << 25) | ((1 << 30) if var else 0)


def sample_collation_test(text, max_pairs=400):
    rows = []
    for line in text.splitlines():
        s = line.split("#", 1)[0].strip()
        if not s:
            continue
        rows.append([int(x, 16) for x in s.split()])
    total = len(rows)
    step = max(1, (total - 1) // max_pairs)
    pairs = []
    for i in range(0, total - 1, step):
        pairs.append((rows[i], rows[i + 1]))
    return total, pairs


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", default=VERSION)
    version = parser.parse_args().version

    allkeys = ucd.fetch_extra(
        version,
        "uca/allkeys.txt",
        [
            f"https://www.unicode.org/Public/{version}/uca/allkeys.txt",
            f"https://www.unicode.org/Public/UCA/{version}/allkeys.txt",
        ],
    )

    singles = {}
    contrs = {}
    for line in allkeys.splitlines():
        s = line.split("#", 1)[0].strip()
        if not s or s.startswith("@") or ";" not in s:
            continue
        lhs, rhs = s.split(";", 1)
        cps = tuple(int(x, 16) for x in lhs.split())
        ces = [
            pack_ce(m.group(1) == "*", int(m.group(2), 16), int(m.group(3), 16), int(m.group(4), 16))
            for m in CE_RE.finditer(rhs)
        ]
        if len(cps) == 1:
            singles[cps[0]] = ces
        else:
            contrs[cps] = ces

    single_cps = sorted(singles)
    ce_pool = []
    single_info = []
    for cp in single_cps:
        ces = singles[cp]
        if len(ces) == 1:
            single_info.append(ces[0])
        else:
            off = len(ce_pool)
            ce_pool.extend(ces)
            assert len(ces) < 128 and off < (1 << 24)
            single_info.append((1 << 31) | (len(ces) << 24) | off)

    contr_items = sorted(contrs.items(), key=lambda kv: (len(kv[0]), kv[0]))
    # Sort lexicographically by code-point tuple (matching compare_contr in ducet.mbt)
    contr_items = sorted(contrs.items(), key=lambda kv: kv[0])
    contr_keys = bytearray()
    contr_info = []
    contr_firsts = sorted({k[0] for k, _ in contr_items})
    for cps, ces in contr_items:
        assert len(cps) in (2, 3)
        c0 = cps[0]
        c1 = cps[1]
        c2 = cps[2] if len(cps) == 3 else 0xFFFFFF
        contr_keys.append(len(cps))
        contr_keys.extend(ucd.pack_u24_le([c0, c1, c2]))
        off = len(ce_pool)
        ce_pool.extend(ces)
        contr_info.append((len(ces) << 24) | off)

    cp_heads, cp_offs, cp_deltas = ucd.encode_delta_cps(single_cps, block_size=16)

    lines = ucd.header("gen_collate.py", version) + [
        "",
        "///|",
        f'let ucd_version : String = "{version}"',
        "",
        "///|",
        f"let single_count : Int32 = {len(single_cps)}",
        "",
        "///|",
        ucd.mbt_bytes("cp_heads", cp_heads),
        "",
        "///|",
        ucd.mbt_bytes("cp_offs", cp_offs),
        "",
        "///|",
        ucd.mbt_bytes("cp_deltas", cp_deltas),
        "",
        "///|",
        "/// 4-byte LE per single code point: bit 31 == 0 inline packed CE, bit 31 == 1 (len<<24)|pool_off.",
        ucd.mbt_bytes("single_info", ucd.pack_u32_le(single_info)),
        "",
        "///|",
        "/// Packed 32-bit CEs for multi-CE singles and contractions.",
        ucd.mbt_bytes("ce_pool", ucd.pack_u32_le(ce_pool)),
        "",
        "///|",
        f"let contr_first_count : Int32 = {len(contr_firsts)}",
        "",
        "///|",
        ucd.mbt_bytes("contr_firsts", ucd.pack_u24_le(contr_firsts)),
        "",
        "///|",
        f"let contr_count : Int32 = {len(contr_items)}",
        "",
        "///|",
        "/// 10 bytes per contraction: len(1B) + cp0(3B) + cp1(3B) + cp2(3B, 0xFFFFFF if len=2).",
        ucd.mbt_bytes("contr_keys", bytes(contr_keys)),
        "",
        "///|",
        "/// 4-byte LE per contraction: (ce_len << 24) | pool_off.",
        ucd.mbt_bytes("contr_info", ucd.pack_u32_le(contr_info)),
        "",
    ]
    ucd.write(SRC / "data.g.mbt", lines)
    total_b = (
        len(cp_heads) + len(cp_offs) + len(cp_deltas)
        + len(single_info) * 4 + len(ce_pool) * 4
        + len(contr_keys) + len(contr_info) * 4
    )
    print(
        f"  singles={len(single_cps)} contrs={len(contr_items)} "
        f"pool_ces={len(ce_pool)} payload={total_b:,} bytes"
    )

    # Emit sampled official CollationTest vectors
    ni_text = (ucd.CACHE / version / "uca" / "CollationTest_NON_IGNORABLE_SHORT.txt").read_text(encoding="utf-8")
    sh_text = (ucd.CACHE / version / "uca" / "CollationTest_SHIFTED_SHORT.txt").read_text(encoding="utf-8")
    ni_total, ni_pairs = sample_collation_test(ni_text, max_pairs=400)
    sh_total, sh_pairs = sample_collation_test(sh_text, max_pairs=400)

    def pack_pairs(prefix, pairs):
        cps = []
        bounds = [0]
        for a, b in pairs:
            cps.extend(a)
            bounds.append(len(cps))
            cps.extend(b)
            bounds.append(len(cps))
        return [
            "///|",
            f"let {prefix}_pair_count : Int32 = {len(pairs)}",
            "",
            "///|",
            ucd.mbt_bytes(f"{prefix}_cps", ucd.pack_u24_le(cps)),
            "",
            "///|",
            ucd.mbt_bytes(f"{prefix}_bounds", ucd.pack_u16_le(bounds)),
            "",
        ]

    vec = ucd.header("gen_collate.py", version, "Test vectors only; not part of the package.") + [
        "",
        "///|",
        f"let uca_non_ignorable_source_count : Int32 = {ni_total}",
        "",
        "///|",
        f"let uca_shifted_source_count : Int32 = {sh_total}",
        "",
    ]
    vec += pack_pairs("ni", ni_pairs)
    vec += pack_pairs("sh", sh_pairs)
    ucd.write(SRC / "collate_vectors_test.mbt", vec)
    print(f"  CollationTest NI={ni_total} ({len(ni_pairs)} pairs), SHIFTED={sh_total} ({len(sh_pairs)} pairs)")


if __name__ == "__main__":
    main()
