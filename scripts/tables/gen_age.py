#!/usr/bin/env python3
"""Write src/age/data.g.mbt and the test vectors from the UCD.

DerivedAge.txt says when each code point was first assigned; a code point
that is still unassigned has no age at all.

    python scripts/tables/gen_age.py
"""

import argparse
import sys

sys.path.insert(0, str(__import__("pathlib").Path(__file__).resolve().parent))

import ucd

ROOT = ucd.ROOT
SRC = ROOT / "src" / "age"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", default="17.0.0")
    version = parser.parse_args().version
    text = ucd.fetch(version, "DerivedAge.txt")

    ages = []
    for f in ucd.records(text):
        a, b = ucd.span(f[0])
        major, minor = (int(x) for x in f[1].split("."))
        ages.append((a, b, major, minor))
    ages.sort(key=lambda x: x[0])

    # Distinct (major, minor) pairs indexed 1..K (0 = unassigned).
    distinct = sorted({(m, n) for _, _, m, n in ages})
    pair_id = {p: i + 1 for i, p in enumerate(distinct)}
    values = {}
    for a, b, major, minor in ages:
        pid = pair_id[(major, minor)]
        for cp in range(a, b + 1):
            values[cp] = pid

    trie_code, trie_bytes = ucd.mbt_trie("age", values, default=0, width=1)
    majors = [0] + [m for m, _ in distinct]
    minors = [0] + [n for _, n in distinct]

    lines = ucd.header("gen_age.py", version) + [
        "",
        "///|",
        f'let ucd_version : String = "{version}"',
        "",
        trie_code,
        "",
        "///|",
        ucd.mbt_bytes("age_major", ucd.pack_u8(majors)),
        "",
        "///|",
        ucd.mbt_bytes("age_minor", ucd.pack_u8(minors)),
        "",
    ]
    ucd.write(SRC / "data.g.mbt", lines)
    print(f"  {len(ages)} age runs, {len(distinct)} versions, trie={trie_bytes} bytes")

    # ---- test vectors -------------------------------------------------
    def fnv(seq):
        h = 0x811C9DC5
        for x in seq:
            h = ((h ^ (x & 0xFFFFFFFF)) * 0x01000193) & 0xFFFFFFFF
        return h

    seq = []
    for cp in range(0x110000):
        if 0xD800 <= cp <= 0xDFFF:
            continue
        pid = values.get(cp, 0)
        if pid == 0:
            seq += [255, 255]
        else:
            seq += [majors[pid], minors[pid]]
    h = fnv(seq)
    print(f"  age digest {h}")

    vectors = ucd.header("gen_age.py", version, "Test vectors only; not part of the package.") + [
        "",
        "///|",
        f"let age_digest : UInt32 = {h}",
        "",
    ]
    ucd.write(SRC / "age_vectors_test.mbt", vectors)


if __name__ == "__main__":
    main()
