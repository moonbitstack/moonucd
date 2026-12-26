#!/usr/bin/env python3
"""Write src/normalize/data.g.mbt and test vectors from the UCD 17.0.0.

    python scripts/tables/gen_normalize.py
"""

import argparse
import sys

sys.path.insert(0, str(__import__("pathlib").Path(__file__).resolve().parent))

import ucd
import unicodedata2 as ud

ROOT = ucd.ROOT
SRC = ROOT / "src" / "normalize"
VERSION = "17.0.0"

FNV_SEED = 0x811C9DC5
FNV_PRIME = 0x01000193


def fnv_str(h, s):
    for ch in s:
        h = ((h ^ ord(ch)) * FNV_PRIME) & 0xFFFFFFFF
    return h


def fnv_int(h, v):
    return ((h ^ (v & 0xFFFFFFFF)) * FNV_PRIME) & 0xFFFFFFFF


def parse_decomp(field):
    field = field.strip()
    if field.startswith("<"):
        tag = field.split()[0]
        return tag + " ", 1, [int(x, 16) for x in field.split()[1:]]
    if field:
        return "", 0, [int(x, 16) for x in field.split()]
    return "", 0, []


def parse_unicode_data(version):
    text = ucd.fetch(version, "UnicodeData.txt")
    ccc = {}
    dec = {}
    pending = None
    for line in text.splitlines():
        line = line.split("#", 1)[0].strip()
        if not line:
            continue
        f = [x.strip() for x in line.split(";")]
        cp0, cp1 = ucd.span(f[0])
        name = f[1]
        ccc_val = int(f[3])
        if name.endswith("First>"):
            pending = (cp0, ccc_val, f[5])
            continue
        if name.endswith("Last>"):
            start, rc, rd = pending
            for cp in range(start, cp1 + 1):
                if rc:
                    ccc[cp] = rc
                if rd:
                    dec[cp] = parse_decomp(rd)
            pending = None
            continue
        if ccc_val:
            ccc[cp0] = ccc_val
        if f[5].strip():
            dec[cp0] = parse_decomp(f[5])
    return ccc, dec


def parse_exclusions(version):
    text = ucd.fetch(version, "CompositionExclusions.txt")
    out = set()
    for f in ucd.records(text):
        out.add(int(f[0], 16))
    return out


def parse_quick_check(version):
    """Parse NFC_QC, NFD_QC, NFKC_QC, NFKD_QC from DerivedNormalizationProps.txt.

    Packed into 1 byte per code point:
      bits 0..1: NFC_QC  (0=Y, 1=N, 2=M)
      bits 2..3: NFD_QC  (0=Y, 1=N)
      bits 4..5: NFKC_QC (0=Y, 1=N, 2=M)
      bits 6..7: NFKD_QC (0=Y, 1=N)
    """
    text = ucd.fetch(version, "DerivedNormalizationProps.txt")
    shifts = {"NFC_QC": 0, "NFD_QC": 2, "NFKC_QC": 4, "NFKD_QC": 6}
    val_code = {"Y": 0, "N": 1, "M": 2}
    qc = {}
    for f in ucd.records(text):
        if len(f) < 3 or f[1] not in shifts:
            continue
        a, b = ucd.span(f[0])
        sh = shifts[f[1]]
        code = val_code[f[2]]
        if code == 0:
            continue
        bits = code << sh
        for cp in range(a, b + 1):
            qc[cp] = qc.get(cp, 0) | bits
    return qc


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", default=VERSION)
    version = parser.parse_args().version

    ccc, dec = parse_unicode_data(version)
    exclusions = parse_exclusions(version)
    qc = parse_quick_check(version)

    # ---- decomposition table (sorted by code point) ----
    dec_items = sorted(dec.items())
    dec_keys = [cp for cp, _ in dec_items]
    tag_list = [""]
    tag_index = {"": 0}
    dec_tag = []
    for _, (prefix, _, _) in dec_items:
        if prefix not in tag_index:
            tag_index[prefix] = len(tag_list)
            tag_list.append(prefix)
        dec_tag.append(tag_index[prefix])
    dec_offsets = [0]
    dec_targets = []
    for _, (_, _, targets) in dec_items:
        dec_targets.extend(targets)
        dec_offsets.append(len(dec_targets))

    # ---- canonical composition pairs ----
    pairs = []
    for cp, (_, kind, targets) in dec_items:
        if kind != 0 or len(targets) != 2:
            continue
        a, b = targets
        if ccc.get(a, 0) != 0:
            continue
        if cp in exclusions:
            continue
        pairs.append((a, b, cp))
    pairs.sort()
    comp_a = [p[0] for p in pairs]
    comp_b = [p[1] for p in pairs]
    comp_c = [p[2] for p in pairs]

    ccc_trie_code, ccc_tb = ucd.mbt_trie("ccc", ccc, default=0, width=1)
    qc_trie_code, qc_tb = ucd.mbt_trie("qc", qc, default=0, width=1)

    lines = ucd.header("gen_normalize.py", version) + [
        "",
        "///|",
        f'let ucd_version : String = "{version}"',
        "",
        ccc_trie_code,
        "",
        qc_trie_code,
        "",
        "///|",
        f"let dec_count : Int32 = {len(dec_keys)}",
        "",
        "///|",
        ucd.mbt_bytes("dec_keys", ucd.pack_u24_le(dec_keys)),
        "",
        "///|",
        ucd.mbt_bytes("dec_offsets", ucd.pack_u16_le(dec_offsets)),
        "",
        "///|",
        ucd.mbt_bytes("dec_tag", ucd.pack_u8(dec_tag)),
        "",
        "///|",
        ucd.mbt_strings("dec_tags", tag_list),
        "",
        "///|",
        ucd.mbt_bytes("dec_targets", ucd.pack_u24_le(dec_targets)),
        "",
        "///|",
        f"let comp_count : Int32 = {len(pairs)}",
        "",
        "///|",
        ucd.mbt_bytes("comp_a", ucd.pack_u24_le(comp_a)),
        "",
        "///|",
        ucd.mbt_bytes("comp_b", ucd.pack_u24_le(comp_b)),
        "",
        "///|",
        ucd.mbt_bytes("comp_c", ucd.pack_u24_le(comp_c)),
        "",
    ]
    ucd.write(SRC / "data.g.mbt", lines)
    print(
        f"  ccc_trie={ccc_tb}B qc_trie={qc_tb}B dec={len(dec_keys)} "
        f"targets={len(dec_targets)} pairs={len(pairs)}"
    )

    # ---- conformance digests ----
    cp_norm = FNV_SEED
    comb = FNV_SEED
    decomp = FNV_SEED
    for cp in range(0x110000):
        if 0xD800 <= cp <= 0xDFFF:
            continue
        s = chr(cp)
        for form in ("NFC", "NFD", "NFKC", "NFKD"):
            cp_norm = fnv_str(cp_norm, ud.normalize(form, s))
        comb = fnv_int(comb, ud.combining(s))
        decomp = fnv_str(decomp, ud.decomposition(s))

    nt_text = ucd.fetch(version, "NormalizationTest.txt")
    sources = []
    bounds = [0]
    nt_norm = FNV_SEED
    nt_norm_checkpoints = []
    for line in nt_text.splitlines():
        line = line.split("#", 1)[0].strip()
        if not line or line.startswith("@") or ";" not in line:
            continue
        cols = line.split(";")
        src = ""
        for part in cols[0].split():
            if part:
                src += chr(int(part, 16))
        sources.append(src)
        bounds.append(bounds[-1] + len(src))
        for form in ("NFC", "NFD", "NFKC", "NFKD"):
            nt_norm = fnv_str(nt_norm, ud.normalize(form, src))
        nt_norm_checkpoints.append(nt_norm)

    pool = ucd.mbt_string_pool(
        "nt_sources_concat", "".join(sources), escaper=ucd.quote_full
    )
    vectors = ucd.header(
        "gen_normalize.py", version, "Test vectors only; not part of the package."
    ) + [
        "",
        "///|",
        f"let cp_norm_digest : UInt32 = {cp_norm}",
        "",
        "///|",
        f"let nt_norm_digest : UInt32 = {nt_norm}",
        "",
        "///|",
        ucd.mbt_ints("nt_norm_checkpoints", nt_norm_checkpoints, typ="UInt32"),
        "",
        "///|",
        f"let combining_digest : UInt32 = {comb}",
        "",
        "///|",
        f"let decomposition_digest : UInt32 = {decomp}",
        "",
        "///|",
        pool,
        "",
        "///|",
        f"let nt_source_count : Int32 = {len(sources)}",
        "",
        "///|",
        ucd.mbt_ints("nt_source_bounds", bounds, typ="Int32"),
        "",
    ]
    ucd.write(SRC / "normalize_vectors_test.mbt", vectors)
    print(
        f"  cp_norm_digest={cp_norm} nt_norm_digest={nt_norm} "
        f"combining_digest={comb} decomposition_digest={decomp} nt_lines={len(sources)}"
    )


if __name__ == "__main__":
    main()
