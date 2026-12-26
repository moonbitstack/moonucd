#!/usr/bin/env python3
"""Write src/block/data.g.mbt and the test vectors from the UCD.

Blocks.txt names every block of the code space; `block` reads it, and
`range` reads it backwards, by name, the loose way of UAX #44 (LM3).

    python scripts/tables/gen_block.py
"""

import argparse
import bisect
import sys

sys.path.insert(0, str(__import__("pathlib").Path(__file__).resolve().parent))

import ucd

ROOT = ucd.ROOT
SRC = ROOT / "src" / "block"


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
    text = ucd.fetch(version, "Blocks.txt")

    blocks = []
    for f in ucd.records(text):
        a, b = ucd.span(f[0])
        blocks.append((a, b, f[1]))
    blocks.sort(key=lambda x: x[0])

    # CodePointTrie maps cp -> block_idx + 1 (0 = no block).
    values = {}
    for i, (a, b, _) in enumerate(blocks):
        for cp in range(a, b + 1):
            values[cp] = i + 1

    pairs_by_key = {}
    for i, (_, _, name) in enumerate(blocks):
        key = loose_key(name)
        if key in pairs_by_key:
            sys.exit(f"two blocks share the loose key {key!r}")
        pairs_by_key[key] = i
    for f in ucd.records(ucd.fetch(version, "PropertyValueAliases.txt")):
        if f[0] != "blk" or f[2] == "No_Block":
            continue
        target = pairs_by_key.get(loose_key(f[2]))
        if target is None:
            sys.exit(f"the block alias {f[1]!r} names no block")
        for alias in [f[1], *f[3:]]:
            pairs_by_key.setdefault(loose_key(alias), target)
    pairs_by_key = sorted(pairs_by_key.items())

    trie_code, trie_bytes = ucd.mbt_trie("block", values, default=0, width=2)
    name_offs, name_entries = ucd.encode_prefix_lexicon([n for _, _, n in blocks], block_size=16)
    key_offs, key_entries = ucd.encode_prefix_lexicon([k for k, _ in pairs_by_key], block_size=16)

    lines = ucd.header("gen_block.py", version) + [
        "",
        "///|",
        f'let ucd_version : String = "{version}"',
        "",
        trie_code,
        "",
        "///|",
        "/// Start and end code points of each block, 3-byte LE.",
        ucd.mbt_bytes("block_starts", ucd.pack_u24_le([a for a, _, _ in blocks])),
        "",
        "///|",
        ucd.mbt_bytes("block_ends", ucd.pack_u24_le([b for _, b, _ in blocks])),
        "",
        "///|",
        "/// Block names in front-coded prefix lexicon.",
        ucd.mbt_bytes("block_name_offs", name_offs),
        "",
        "///|",
        ucd.mbt_bytes("block_name_entries", name_entries),
        "",
        "///|",
        f"let block_name_lex : @trie.PrefixLexicon = @trie.PrefixLexicon::new(block_name_offs, block_name_entries, 16, {len(blocks)})",
        "",
        "///|",
        "/// Sorted LM3 loose keys in front-coded prefix lexicon + 2-byte LE block indices.",
        ucd.mbt_bytes("loose_key_offs", key_offs),
        "",
        "///|",
        ucd.mbt_bytes("loose_key_entries", key_entries),
        "",
        "///|",
        f"let loose_key_lex : @trie.PrefixLexicon = @trie.PrefixLexicon::new(loose_key_offs, loose_key_entries, 16, {len(pairs_by_key)})",
        "",
        "///|",
        ucd.mbt_bytes("loose_values", ucd.pack_u16_le([v for _, v in pairs_by_key])),
        "",
    ]
    ucd.write(SRC / "data.g.mbt", lines)
    print(f"  {len(blocks)} blocks, trie={trie_bytes} bytes")

    # ---- test vectors -------------------------------------------------
    def fnv(seq):
        h = 0x811C9DC5
        for x in seq:
            h = ((h ^ (x & 0xFFFFFFFF)) * 0x01000193) & 0xFFFFFFFF
        return h

    def spelled(name):
        return [len(name)] + [ord(c) for c in name]

    starts = [a for a, _, _ in blocks]
    seq = []
    for cp in range(0x110000):
        if 0xD800 <= cp <= 0xDFFF:
            continue
        i = bisect.bisect_right(starts, cp) - 1
        if i >= 0 and blocks[i][0] <= cp <= blocks[i][1]:
            seq += spelled(blocks[i][2])
        else:
            seq.append(0)
    h = fnv(seq)
    print(f"  block digest {h}")

    vectors = ucd.header("gen_block.py", version, "Test vectors only; not part of the package.") + [
        "",
        "///|",
        f"let block_digest : UInt32 = {h}",
        "",
        "///|",
        "/// Every block name, in code point order, for `range` to be read back.",
        "let block_names_all : Array[String] = [",
        *[f"  {ucd.quote(name)}," for _, _, name in blocks],
        "]",
        "",
    ]
    ucd.write(SRC / "block_vectors_test.mbt", vectors)


if __name__ == "__main__":
    main()
