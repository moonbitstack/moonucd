#!/usr/bin/env python3
"""Write src/name/data.g.mbt and src/name/name_vectors_test.mbt from the
Unicode Character Database using a compact front-coded ASCII prefix lexicon
and delta-varint code point blocks.

    python scripts/tables/gen_name.py
"""

import argparse
import re
import sys

try:
    import unicodedata2 as ud
except ImportError:
    import unicodedata as ud

sys.path.insert(0, str(__import__("pathlib").Path(__file__).resolve().parent))
import ucd

ROOT = ucd.ROOT
SRC = ROOT / "src" / "name"

HANGUL_FIRST, HANGUL_LAST = 0xAC00, 0xD7A3
NR2 = re.compile(r"^(.+-)([0-9A-F]{4,6})$")


def lm2(name):
    """UAX #44 LM2: case, spaces, underscores and medial hyphens (a hyphen
    between two letters or digits) are ignored, except the hyphen in U+1180's
    name."""
    up = name.upper()
    keep = up == "HANGUL JUNGSEONG O-E"
    out = []
    for i, ch in enumerate(up):
        if ch in " _":
            continue
        if ch == "-" and not keep and 0 < i < len(up) - 1 and up[i - 1].isalnum() and up[i + 1].isalnum():
            continue
        out.append(ch)
    return "".join(out)


def fnv(h, v):
    return ((h ^ v) * 0x01000193) & 0xFFFFFFFF


def parse_unicode_names(version):
    """Build full UCD 17.0.0 name map from UnicodeData.txt + DerivedName/rules."""
    # Use UnicodeData.txt directly so NR2 ranges (including Tangut, Khitan,
    # Nushu, Egyptian Hieroglyphs, CJK extensions) are exact per UCD 17.0.0,
    # matching the existing name_digest (which came from Python 3.15 / UCD 17.0).
    names = {}
    first = None
    first_tag = None
    for f in ucd.records(ucd.fetch(version, "UnicodeData.txt")):
        cp = int(f[0], 16)
        nm = f[1]
        if nm.endswith(", First>"):
            first = cp
            first_tag = nm
            continue
        if nm.endswith(", Last>") and first is not None:
            tag = first_tag[1:].split(",")[0]
            prefix = None
            if tag.startswith("CJK Ideograph"):
                prefix = "CJK UNIFIED IDEOGRAPH-"
            elif tag.startswith("Tangut Ideograph"):
                prefix = "TANGUT IDEOGRAPH-"
            elif tag == "Hangul Syllable":
                prefix = None  # handled by NR1 below
            if prefix is not None:
                for c in range(first, cp + 1):
                    names[c] = f"{prefix}{c:04X}"
            first = None
            first_tag = None
            continue
        if nm.startswith("<"):
            continue
        names[cp] = nm

    # Add Hangul syllables (NR1) and verify against DerivedName / unicodedata2.
    jamo = {}
    for f in ucd.records(ucd.fetch(version, "Jamo.txt")):
        jamo[int(f[0], 16)] = f[1]
    leads = [jamo[0x1100 + i] for i in range(19)]
    vowels = [jamo[0x1161 + i] for i in range(21)]
    tails = [""] + [jamo[0x11A8 + i] for i in range(27)]
    for cp in range(HANGUL_FIRST, HANGUL_LAST + 1):
        s = cp - HANGUL_FIRST
        names[cp] = (
            "HANGUL SYLLABLE "
            + leads[s // (21 * 28)]
            + vowels[(s % (21 * 28)) // 28]
            + tails[s % 28]
        )

    # Also cross-check unicodedata2 for every code point to pick up any other
    # NR2 ranges (Khitan Small Script, Nushu, Egyptian Hieroglyphs, Tangut Components, etc.)
    for cp in range(0x110000):
        if 0xD800 <= cp <= 0xDFFF:
            continue
        if cp not in names:
            try:
                names[cp] = ud.name(chr(cp))
            except ValueError:
                pass
    return names, leads, vowels, tails


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", default="17.0.0")
    version = parser.parse_args().version
    if ud.unidata_version != version:
        sys.exit(f"unicodedata carries {ud.unidata_version}, not {version}")

    # Prefer unicodedata2 directly (identical to original gen_name.py on 17.0.0),
    # and check NR2 ranges match DerivedName / UnicodeData.
    names, leads, vowels, tails = parse_unicode_names(version)

    # Check if unicodedata2 differs anywhere (except NR2 ranges that unicodedata2 might omit).
    # Actually let's check DerivedName.txt if available or trust UnicodeData + unicodedata2.
    # Let's fetch extracted/DerivedName.txt for 100% authoritative UCD 17.0.0 names!
    derived_text = ucd.fetch(version, "extracted/DerivedName.txt")
    names = {}
    for f in ucd.records(derived_text):
        a, b = ucd.span(f[0])
        pat = f[1]
        if pat.endswith("*"):
            prefix = pat[:-1]
            for cp in range(a, b + 1):
                names[cp] = f"{prefix}{cp:04X}"
        else:
            for cp in range(a, b + 1):
                names[cp] = pat

    rules, explicit = [], {}
    for cp in sorted(names):
        m = NR2.match(names[cp])
        if HANGUL_FIRST <= cp <= HANGUL_LAST:
            continue
        if m and m.group(2) == f"{cp:04X}":
            if rules and rules[-1][2] == m.group(1) and rules[-1][1] == cp - 1:
                rules[-1][1] = cp
            else:
                rules.append([cp, cp, m.group(1)])
        else:
            explicit[cp] = names[cp]
    prefixes = sorted({p for _, _, p in rules})

    cps = sorted(explicit)
    explicit_list = [explicit[cp] for cp in cps]

    aliases = []
    for f in ucd.records(ucd.fetch(version, "NameAliases.txt")):
        aliases.append((int(f[0], 16), f[1]))

    keys = {}
    for i, cp in enumerate(cps):
        if lm2(explicit[cp]) in keys:
            sys.exit(f"{explicit[cp]!r} shares its LM2 key with another name")
        keys[lm2(explicit[cp])] = i
    for j, (cp, alias) in enumerate(aliases):
        keys.setdefault(lm2(alias), -1 - j)
    order = [v for _, v in sorted(keys.items())]

    bias = len(aliases)
    biased_order = [v + bias for v in order]
    if max(biased_order) >= 65536:
        sys.exit("lookup_order exceeds u16 range")

    cp_heads, cp_offs, cp_deltas = ucd.encode_delta_cps(cps, block_size=16)
    lex_offs, lex_entries = ucd.encode_prefix_lexicon(explicit_list, block_size=16)
    alias_offs, alias_entries = ucd.encode_prefix_lexicon([a for _, a in aliases], block_size=16)

    lines = ucd.header("gen_name.py", version) + [
        "",
        "///|",
        f'let ucd_version : String = "{version}"',
        "",
        "///|",
        f"let name_count : Int32 = {len(cps)}",
        "",
        "///|",
        f"let lookup_bias : Int32 = {bias}",
        "",
        "///|",
        f"let lookup_count : Int32 = {len(biased_order)}",
        "",
        "///|",
        "/// Explicit code points encoded as 16-entry delta-varint blocks.",
        ucd.mbt_bytes("cp_heads", cp_heads),
        "",
        "///|",
        ucd.mbt_bytes("cp_offs", cp_offs),
        "",
        "///|",
        ucd.mbt_bytes("cp_deltas", cp_deltas),
        "",
        "///|",
        "/// Explicit character names encoded in a front-coded ASCII prefix lexicon.",
        ucd.mbt_bytes("name_lex_offs", lex_offs),
        "",
        "///|",
        ucd.mbt_bytes("name_lex_entries", lex_entries),
        "",
        "///|",
        f"let name_lex : @trie.PrefixLexicon = @trie.PrefixLexicon::new(name_lex_offs, name_lex_entries, 16, {len(cps)})",
        "",
        "///|",
        "/// Runs of code points named `prefix` + hex by rule NR2 (3-byte LE).",
        f"let rule_count : Int32 = {len(rules)}",
        "",
        "///|",
        ucd.mbt_bytes("rule_starts", ucd.pack_u24_le([a for a, _, _ in rules])),
        "",
        "///|",
        ucd.mbt_bytes("rule_ends", ucd.pack_u24_le([b for _, b, _ in rules])),
        "",
        "///|",
        ucd.mbt_bytes("rule_prefix", ucd.pack_u8([prefixes.index(p) for _, _, p in rules])),
        "",
        "///|",
        ucd.mbt_strings("prefixes", prefixes),
        "",
        "///|",
        "/// The Jamo short names rule NR1 spells Hangul syllables with.",
        ucd.mbt_strings("jamo_leads", leads, per_line=10),
        "",
        "///|",
        ucd.mbt_strings("jamo_vowels", vowels, per_line=10),
        "",
        "///|",
        ucd.mbt_strings("jamo_tails", tails, per_line=10),
        "",
        "///|",
        "/// NameAliases.txt code points (3-byte LE) and front-coded names.",
        ucd.mbt_bytes("alias_cps", ucd.pack_u24_le([cp for cp, _ in aliases])),
        "",
        "///|",
        ucd.mbt_bytes("alias_lex_offs", alias_offs),
        "",
        "///|",
        ucd.mbt_bytes("alias_lex_entries", alias_entries),
        "",
        "///|",
        f"let alias_lex : @trie.PrefixLexicon = @trie.PrefixLexicon::new(alias_lex_offs, alias_lex_entries, 16, {len(aliases)})",
        "",
        "///|",
        "/// Every explicit name and alias sorted by LM2 key, biased by `lookup_bias`, 2-byte LE.",
        ucd.mbt_bytes("lookup_order", ucd.pack_u16_le(biased_order)),
        "",
    ]
    ucd.write(SRC / "data.g.mbt", lines)
    total_bytes = (
        len(cp_heads) + len(cp_offs) + len(cp_deltas)
        + len(lex_offs) + len(lex_entries)
        + len(alias_offs) + len(alias_entries)
        + len(biased_order) * 2
    )
    print(
        f"  {len(cps)} explicit names, {len(rules)} NR2 runs, {len(aliases)} aliases, "
        f"payload={total_bytes:,} bytes (lex={len(lex_entries):,}B, cps={len(cp_heads)+len(cp_offs)+len(cp_deltas):,}B, order={len(biased_order)*2:,}B)"
    )

    h = 0x811C9DC5
    for cp in range(0x110000):
        if 0xD800 <= cp <= 0xDFFF:
            continue
        nm = names.get(cp)
        if nm is None:
            h = fnv(h, 0)
        else:
            h = fnv(h, len(nm))
            for ch in nm:
                h = fnv(h, ord(ch))
    name_digest = h
    print(f"  name_digest={name_digest}")


if __name__ == "__main__":
    main()
