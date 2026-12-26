#!/usr/bin/env python3
"""Generate src/ident/data.g.mbt and test vectors from UCD 17.0.0
DerivedCoreProperties.txt and PropList.txt (UAX #31).

    python scripts/tables/gen_ident.py
"""

import argparse
import sys

sys.path.insert(0, str(__import__("pathlib").Path(__file__).resolve().parent))
import ucd

ROOT = ucd.ROOT
SRC = ROOT / "src" / "ident"
VERSION = "17.0.0"

BITS = {
    "XID_Start": 1 << 0,
    "XID_Continue": 1 << 1,
    "ID_Start": 1 << 2,
    "ID_Continue": 1 << 3,
    "Pattern_Syntax": 1 << 4,
    "Pattern_White_Space": 1 << 5,
}

# UAX #31 Table 3a: Candidate Characters for Inclusion in Identifiers (Medial)
MEDIAL = {
    0x0027, 0x002D, 0x002E, 0x003A, 0x00B7, 0x058A, 0x05F4,
    0x0F0B, 0x200C, 0x200D, 0x2010, 0x2019, 0x2027, 0x30A0, 0x30FB,
}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", default=VERSION)
    version = parser.parse_args().version

    flags = {}
    for fname in ("DerivedCoreProperties.txt", "PropList.txt"):
        for f in ucd.records(ucd.fetch(version, fname)):
            if len(f) == 2 and f[1] in BITS:
                bit = BITS[f[1]]
                a, b = ucd.span(f[0])
                for cp in range(a, b + 1):
                    flags[cp] = flags.get(cp, 0) | bit
    for cp in MEDIAL:
        flags[cp] = flags.get(cp, 0) | (1 << 6)

    ascii_tbl = bytes(flags.get(cp, 0) for cp in range(128))
    trie_code, trie_bytes = ucd.mbt_trie("ident", flags, default=0, width=1)

    lines = ucd.header("gen_ident.py", version) + [
        "",
        "///|",
        f'let ucd_version : String = "{version}"',
        "",
        "///|",
        "/// Direct 128-byte ASCII fast-path bitmask table.",
        ucd.mbt_bytes("ascii_flags", ascii_tbl),
        "",
        trie_code,
        "",
    ]
    ucd.write(SRC / "data.g.mbt", lines)

    # Compute FNV-1a digest over all 1,112,064 scalar values for all 6 flags.
    h = 0x811C9DC5
    for cp in range(0x110000):
        if 0xD800 <= cp <= 0xDFFF:
            continue
        v = flags.get(cp, 0) & 0x3F
        h = ((h ^ v) * 0x01000193) & 0xFFFFFFFF

    vectors = ucd.header("gen_ident.py", version, "Test vectors only; not part of the package.") + [
        "",
        "///|",
        f"let ident_digest : UInt32 = {h}",
        "",
    ]
    ucd.write(SRC / "ident_vectors_test.mbt", vectors)
    print(f"  ident trie={trie_bytes}B, digest={h}")


if __name__ == "__main__":
    main()
