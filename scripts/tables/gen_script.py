#!/usr/bin/env python3
"""Write src/script/data.g.mbt and the test vectors from the UCD.

Scripts.txt gives every code point its script, ScriptExtensions.txt the
scripts a code point can belong to, and PropertyValueAliases.txt the long
name and four-letter code of each. The script enum is ordered by long
name; the tables index into that order.

    python scripts/tables/gen_script.py
"""

import argparse
import sys

sys.path.insert(0, str(__import__("pathlib").Path(__file__).resolve().parent))

import ucd

ROOT = ucd.ROOT
SRC = ROOT / "src" / "script"

FILES = ["Scripts.txt", "ScriptExtensions.txt", "PropertyValueAliases.txt"]


def aliases(text):
    """(code, long name) for every script, from the `sc` section."""
    out = []
    in_scripts = False
    for line in text.splitlines():
        if line.startswith("# Script ("):
            in_scripts = True
            continue
        if in_scripts and line.startswith("#") and "(" in line:
            break
        if not in_scripts:
            continue
        f = [x.strip() for x in line.split(";")]
        if len(f) >= 3 and f[0] == "sc":
            out.append((f[1], f[2]))
    return out


def loose_key(name):
    """UAX44-LM3: case, whitespace, underscore, hyphen and a leading "is" go."""
    key = "".join(ch for ch in name if ch not in " \t_-").lower()
    if key.startswith("is"):
        key = key[2:]
    return key


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", default="17.0.0")
    version = parser.parse_args().version
    text = {name: ucd.fetch(version, name) for name in FILES}

    pairs = aliases(text["PropertyValueAliases.txt"])
    by_long = {long: code for code, long in pairs}
    code_index = {code: long for code, long in pairs}
    long_names = sorted(by_long)
    index = {long: i for i, long in enumerate(long_names)}
    codes = [by_long[long] for long in long_names]
    unknown_id = index["Unknown"]

    scripts = {}
    script_ids = {}
    for f in ucd.records(text["Scripts.txt"]):
        a, b = ucd.span(f[0])
        long = f[1]
        if long not in index:
            sys.exit(f"script {long!r} has no alias in PropertyValueAliases.txt")
        sid = index[long]
        for c in range(a, b + 1):
            scripts[c] = long
            script_ids[c] = sid

    extensions = {}
    ext_sets = {}
    ext_list = []
    ext_cp_map = {}
    for f in ucd.records(text["ScriptExtensions.txt"]):
        a, b = ucd.span(f[0])
        seq = tuple(index[code_index[code]] for code in f[1].split())
        eid = ext_sets.get(seq)
        if eid is None:
            eid = len(ext_list) + 1  # 0 means no extension override
            ext_sets[seq] = eid
            ext_list.append(seq)
        for c in range(a, b + 1):
            extensions[c] = list(seq)
            ext_cp_map[c] = eid

    pairs_by_key = {}
    for long in long_names:
        pairs_by_key.setdefault(loose_key(long), index[long])
    for code, long in zip(codes, long_names):
        key = loose_key(code)
        if key in pairs_by_key and pairs_by_key[key] != index[long]:
            sys.exit(f"loose key {key!r} names two scripts")
        pairs_by_key[key] = index[long]
    pairs_by_key = sorted(pairs_by_key.items())
    keys = [k for k, _ in pairs_by_key]

    if len(set(keys)) != len(keys):
        sys.exit("two scripts share a loose key")
    if any(k.startswith("is") for k in keys):
        sys.exit("a script alias starts with 'is'; the input-side strip would shadow it")

    # Pack script extension lists as u8 values + u16_le offsets.
    ext_flat = []
    ext_offs = [0]
    for seq in ext_list:
        ext_flat.extend(seq)
        ext_offs.append(len(ext_flat))

    # Build Script::ranges and Script::extended_ranges delta-varint blobs.
    script_buckets = {i: [] for i in range(len(long_names))}
    for a, b, long in ucd.runs_all(scripts, "Unknown"):
        script_buckets[index[long]].append((a, b))

    scx_buckets = {i: [] for i in range(len(long_names))}
    prev, start = None, 0
    for cp in range(0x110000):
        seq = extensions.get(cp)
        key = tuple(seq) if seq is not None else (index[scripts.get(cp, "Unknown")],)
        if key != prev:
            if prev is not None:
                for s in prev:
                    scx_buckets[s].append((start, cp - 1))
            prev, start = key, cp
    for s in prev:
        scx_buckets[s].append((start, 0x10FFFF))
    for s in scx_buckets:
        scx_buckets[s] = ucd.merge(scx_buckets[s])

    script_rng_blob = bytearray()
    script_rng_offs = [0]
    scx_rng_blob = bytearray()
    scx_rng_offs = [0]
    for i in range(len(long_names)):
        script_rng_blob.extend(ucd.encode_ranges(script_buckets[i]))
        script_rng_offs.append(len(script_rng_blob))
        scx_rng_blob.extend(ucd.encode_ranges(scx_buckets[i]))
        scx_rng_offs.append(len(scx_rng_blob))

    sc_trie_code, sc_bytes = ucd.mbt_trie("script", script_ids, default=unknown_id, width=1)
    ext_width = 1 if len(ext_list) < 255 else 2
    ext_trie_code, ext_bytes = ucd.mbt_trie("ext", ext_cp_map, default=0, width=ext_width)
    sname_offs, sname_entries = ucd.encode_prefix_lexicon(long_names, block_size=16)
    lkey_offs, lkey_entries = ucd.encode_prefix_lexicon(keys, block_size=16)

    lines = ucd.header("gen_script.py", version) + [
        "",
        "///|",
        f'let ucd_version : String = "{version}"',
        "",
        sc_trie_code,
        "",
        ext_trie_code,
        "",
        "///|",
        "/// Script long names in front-coded prefix lexicon.",
        ucd.mbt_bytes("script_name_offs", sname_offs),
        "",
        "///|",
        ucd.mbt_bytes("script_name_entries", sname_entries),
        "",
        "///|",
        f"let script_name_lex : @trie.PrefixLexicon = @trie.PrefixLexicon::new(script_name_offs, script_name_entries, 16, {len(long_names)})",
        "",
        "///|",
        "/// The Script value of each index, in enum order.",
        "let scripts : FixedArray[Script] = [",
        *[f"  {ucd.camel(long)}," for long in long_names],
        "]",
        "",
        "///|",
        "/// Delta-varint ranges per script and 3-byte LE offsets.",
        ucd.mbt_bytes("script_ranges_blob", bytes(script_rng_blob)),
        "",
        "///|",
        ucd.mbt_bytes("script_ranges_offs", ucd.pack_u24_le(script_rng_offs)),
        "",
        "///|",
        "/// Unique Script_Extensions lists (u8 script indices) + u16_le offsets.",
        ucd.mbt_bytes("ext_offs", ucd.pack_u16_le(ext_offs)),
        "",
        "///|",
        ucd.mbt_bytes("ext_vals", ucd.pack_u8(ext_flat)),
        "",
        "///|",
        "/// Delta-varint ranges per script under Script_Extensions + 3-byte LE offsets.",
        ucd.mbt_bytes("scx_ranges_blob", bytes(scx_rng_blob)),
        "",
        "///|",
        ucd.mbt_bytes("scx_ranges_offs", ucd.pack_u24_le(scx_rng_offs)),
        "",
        "///|",
        "/// Sorted LM3 loose keys in front-coded prefix lexicon + u8 script indices.",
        ucd.mbt_bytes("loose_key_offs", lkey_offs),
        "",
        "///|",
        ucd.mbt_bytes("loose_key_entries", lkey_entries),
        "",
        "///|",
        f"let loose_key_lex : @trie.PrefixLexicon = @trie.PrefixLexicon::new(loose_key_offs, loose_key_entries, 16, {len(keys)})",
        "",
        "///|",
        ucd.mbt_bytes("loose_values", ucd.pack_u8([v for _, v in pairs_by_key])),
        "",
    ]
    ucd.write(SRC / "data.g.mbt", lines)
    print(
        f"  {len(long_names)} scripts, script_trie={sc_bytes}B, "
        f"ext_trie={ext_bytes}B, ranges={len(script_rng_blob)}B, scx={len(scx_rng_blob)}B"
    )

    # ---- test vectors -------------------------------------------------
    def fnv(seq):
        h = 0x811C9DC5
        for x in seq:
            h = ((h ^ (x & 0xFFFFFFFF)) * 0x01000193) & 0xFFFFFFFF
        return h

    def spelled(name):
        return [len(name)] + [ord(c) for c in name]

    script_seq, ext_seq = [], []
    for cp in range(0x110000):
        if 0xD800 <= cp <= 0xDFFF:
            continue
        long = scripts.get(cp, "Unknown")
        script_seq += spelled(long)
        ext = extensions.get(cp)
        names = [long_names[i] for i in ext] if ext is not None else [long]
        ext_seq.append(len(names))
        for nm in names:
            ext_seq += spelled(nm)
    h, h2 = fnv(script_seq), fnv(ext_seq)
    print(f"  script digest {h}, extensions digest {h2}")

    def ranges_digest(buckets):
        seq = []
        for i in range(len(long_names)):
            for a, b in buckets[i]:
                seq += [a, b]
        return fnv(seq)

    h3, h4 = ranges_digest(script_buckets), ranges_digest(scx_buckets)

    of_pairs = [(long, long) for long in long_names] + [
        (code, long) for code, long in zip(codes, long_names)
    ]

    variants = ucd.enum_variants(SRC / "script.mbt", "Script")
    if variants != [ucd.camel(long) for long in long_names]:
        sys.exit("the enum and the table order no longer agree")

    vectors = ucd.header("gen_script.py", version, "Test vectors only; not part of the package.") + [
        "",
        "///|",
        "/// Every script in the order the enum declares them, the order the range",
        "/// digests were taken in.",
        "let script_ranges_order : FixedArray[@script.Script] = [",
        *[f"  {v}," for v in variants],
        "]",
        "",
        "///|",
        f"let script_digest : UInt32 = {h}",
        "",
        "///|",
        f"let extensions_digest : UInt32 = {h2}",
        "",
        "///|",
        "/// Every script's ranges, in the order the enum declares them, each as",
        "/// its start and then its end.",
        f"let script_ranges_digest : UInt32 = {h3}",
        "",
        "///|",
        "/// The same over Script_Extensions.",
        f"let scx_ranges_digest : UInt32 = {h4}",
        "",
        "///|",
        "/// Every long name and four-letter code, with the long name it names.",
        "let of_keys : Array[String] = [",
        *[f"  {ucd.quote(k)}," for k, _ in of_pairs],
        "]",
        "",
        "///|",
        "let of_names : Array[String] = [",
        *[f"  {ucd.quote(n)}," for _, n in of_pairs],
        "]",
        "",
    ]
    ucd.write(SRC / "script_vectors_test.mbt", vectors)


if __name__ == "__main__":
    main()
