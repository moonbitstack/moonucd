#!/usr/bin/env python3
"""Write src/width/data.g.mbt and test vectors from wcwidth 0.2.14 and UCD 17.0.0.

    python scripts/tables/gen_width.py
"""

import argparse
import sys

sys.path.insert(0, str(__import__("pathlib").Path(__file__).resolve().parent))

import ucd
import unicodedata2 as ud
import wcwidth as wcw
from wcwidth.table_vs16 import VS16_NARROW_TO_WIDE
from wcwidth.table_wide import WIDE_EASTASIAN
from wcwidth.table_zero import ZERO_WIDTH

ROOT = ucd.ROOT
SRC = ROOT / "src" / "width"
VERSION = "17.0.0"

EAW_CODE = {"A": 0, "F": 1, "H": 2, "N": 3, "Na": 4, "W": 5}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", default=VERSION)
    version = parser.parse_args().version

    zero = ZERO_WIDTH[version]
    wide = WIDE_EASTASIAN[version]
    vs16 = VS16_NARROW_TO_WIDE["9.0.0"]

    zero_set = set()
    for a, b in zero:
        for cp in range(a, b + 1):
            zero_set.add(cp)
    wide_set = set()
    for a, b in wide:
        for cp in range(a, b + 1):
            wide_set.add(cp)
    vs16_set = set()
    for a, b in vs16:
        for cp in range(a, b + 1):
            vs16_set.add(cp)

    # East Asian Width (last matching range wins when 'N' nests inside broader ranges).
    eaw_map = {}
    for f in ucd.records(ucd.fetch(version, "EastAsianWidth.txt")):
        a, b = ucd.span(f[0])
        code = EAW_CODE[f[1]]
        for cp in range(a, b + 1):
            eaw_map[cp] = code

    # Pack into 1 byte per code point:
    #   bits 0..2: eaw (0=A, 1=F, 2=H, 3=N, 4=Na, 5=W)
    #   bits 3..4: wcwidth kind (0=1 cell, 1=0 cells, 2=2 cells, 3=-1 control)
    #   bit 5:     vs16 narrow-to-wide
    # Default byte for Neutral + width 1 = 3.
    packed = {}
    for cp in range(0x110000):
        e = eaw_map.get(cp, 3)
        if (cp != 0 and cp < 32) or (0x7F <= cp < 0xA0):
            wk = 3
        elif cp in zero_set:
            wk = 1
        elif cp in wide_set:
            wk = 2
        else:
            wk = 0
        v = e | (wk << 3) | ((1 << 5) if cp in vs16_set else 0)
        if v != 3:
            packed[cp] = v

    trie_code, trie_bytes = ucd.mbt_trie("width", packed, default=3, width=1)

    lines = ucd.header("gen_width.py", version) + [
        "",
        "///|",
        f'let ucd_version : String = "{version}"',
        "",
        trie_code,
        "",
    ]
    ucd.write(SRC / "data.g.mbt", lines)
    print(f"  width+eaw+vs16 trie={trie_bytes} bytes")

    # ---- conformance digests ----
    width_digest = 0x811C9DC5
    eaw_digest = 0x811C9DC5
    for cp in range(0x110000):
        w = wcw.wcwidth(chr(cp))
        width_digest = ((width_digest ^ (w & 0xFFFFFFFF)) * 0x01000193) & 0xFFFFFFFF
        eaw_digest = (
            (eaw_digest ^ EAW_CODE[ud.east_asian_width(chr(cp))]) * 0x01000193
        ) & 0xFFFFFFFF

    probes = [
        "",
        "A",
        "hello",
        "hello, world",
        "日本語",
        "日本語のテスト",
        "A\u200dB",
        "1\uFE0F",
        "©",
        "😀",
        "\u1F600\u1F600",
        "A\u1F600",
        "abc\u0301",
        "\u0915\u093c",
        "→",
        "　",
        "Café",
        "\u2615",
        "🫶",
    ]
    probe_expect = [wcw.wcswidth(p) for p in probes]

    vectors = ucd.header(
        "gen_width.py", version, "Test vectors only; not part of the package."
    ) + [
        "",
        "///|",
        f"let width_digest : UInt32 = {width_digest}",
        "",
        "///|",
        f"let eaw_digest : UInt32 = {eaw_digest}",
        "",
        "///|",
        "let text_width_probes : Array[String] = [",
        *[f"  {ucd.quote(p)}," for p in probes],
        "]",
        "",
        "///|",
        "let text_width_expect : Array[Int32] = [",
        *[f"  {e}," for e in probe_expect],
        "]",
        "",
    ]
    ucd.write(SRC / "width_vectors_test.mbt", vectors)
    print(f"  width_digest={width_digest} eaw_digest={eaw_digest}")


if __name__ == "__main__":
    main()
