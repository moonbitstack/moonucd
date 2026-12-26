#!/usr/bin/env python3
"""Write src/emoji/data.g.mbt and src/emoji/emoji_vectors_test.mbt from
Unicode 17.0.0 UTS #51 emoji-sequences.txt, emoji-zwj-sequences.txt, and
emoji-test.txt.

    python scripts/tables/gen_emoji.py
"""

import argparse
import sys

sys.path.insert(0, str(__import__("pathlib").Path(__file__).resolve().parent))
import ucd

ROOT = ucd.ROOT
SRC = ROOT / "src" / "emoji"
VERSION = "17.0.0"

KIND_CODE = {
    "Basic_Emoji": 1,
    "Emoji_Keycap_Sequence": 2,
    "RGI_Emoji_Flag_Sequence": 3,
    "RGI_Emoji_Tag_Sequence": 4,
    "RGI_Emoji_Modifier_Sequence": 5,
    "RGI_Emoji_ZWJ_Sequence": 6,
}


def parse_sequences(text):
    out = []
    for f in ucd.records(text):
        if len(f) < 2 or f[1] not in KIND_CODE:
            continue
        kind = KIND_CODE[f[1]]
        field = f[0].strip()
        if ".." in field:
            a, b = ucd.span(field)
            for cp in range(a, b + 1):
                out.append(((cp,), kind))
        else:
            cps = tuple(int(x, 16) for x in field.split())
            out.append((cps, kind))
    return out


def parse_emoji_test(text):
    """Return list of fully-qualified RGI code-point tuples from emoji-test.txt."""
    out = []
    for line in text.splitlines():
        line = line.split("#", 1)[0].strip()
        if not line or ";" not in line:
            continue
        lhs, rhs = [x.strip() for x in line.split(";", 1)]
        if rhs == "fully-qualified":
            out.append(tuple(int(x, 16) for x in lhs.split()))
    return out


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", default=VERSION)
    version = parser.parse_args().version

    seq_text = ucd.fetch_extra(
        version,
        "emoji/emoji-sequences.txt",
        [
            f"https://www.unicode.org/Public/{version}/emoji/emoji-sequences.txt",
            "https://www.unicode.org/Public/emoji/17.0/emoji-sequences.txt",
        ],
    )
    zwj_text = ucd.fetch_extra(
        version,
        "emoji/emoji-zwj-sequences.txt",
        [
            f"https://www.unicode.org/Public/{version}/emoji/emoji-zwj-sequences.txt",
            "https://www.unicode.org/Public/emoji/17.0/emoji-zwj-sequences.txt",
        ],
    )
    test_text = ucd.fetch_extra(
        version,
        "emoji/emoji-test.txt",
        [
            f"https://www.unicode.org/Public/{version}/emoji/emoji-test.txt",
            "https://www.unicode.org/Public/emoji/17.0/emoji-test.txt",
        ],
    )

    entries = parse_sequences(seq_text) + parse_sequences(zwj_text)
    single_basic = {}
    multi_map = {}
    for cps, kind in entries:
        if len(cps) == 1:
            single_basic[cps[0]] = kind
        else:
            multi_map[cps] = kind

    # Verify every fully-qualified entry in emoji-test.txt is covered.
    fq = parse_emoji_test(test_text)
    missing = [s for s in fq if (len(s) == 1 and s[0] not in single_basic) or (len(s) > 1 and s not in multi_map)]
    if missing:
        sys.exit(f"emoji-test.txt has {len(missing)} fully-qualified sequences missing from RGI files, e.g. {missing[0]}")

    multi_sorted = sorted(multi_map.items(), key=lambda kv: kv[0])
    max_len = max(len(k) for k, _ in multi_sorted)

    # Pack multi-cp sequences:
    #   seq_offs: u24_le offset into seq_cps (in code-point units, NOT bytes, so length = offs[i+1] - offs[i])
    #   seq_cps:  3-byte LE code points back-to-back
    #   seq_kinds: 1-byte kind code per sequence
    seq_offs = [0]
    seq_cps = []
    seq_kinds = []
    for cps, kind in multi_sorted:
        seq_cps.extend(cps)
        seq_offs.append(len(seq_cps))
        seq_kinds.append(kind)

    basic_trie_code, basic_tb = ucd.mbt_trie("basic", single_basic, default=0, width=1)

    lines = ucd.header("gen_emoji.py", version) + [
        "",
        "///|",
        f'let ucd_version : String = "{version}"',
        "",
        "///|",
        f"let seq_count : Int32 = {len(multi_sorted)}",
        "",
        "///|",
        f"let max_seq_len : Int32 = {max_len}",
        "",
        basic_trie_code,
        "",
        "///|",
        "/// Code-point start offsets into `seq_cps` (u16_le, length seq_count + 1).",
        ucd.mbt_bytes("seq_offs", ucd.pack_u16_le(seq_offs)),
        "",
        "///|",
        "/// Sorted multi-code-point RGI sequences, 3-byte LE per code point.",
        ucd.mbt_bytes("seq_cps", ucd.pack_u24_le(seq_cps)),
        "",
        "///|",
        "/// EmojiKind code (1..6) for each multi-code-point sequence.",
        ucd.mbt_bytes("seq_kinds", ucd.pack_u8(seq_kinds)),
        "",
    ]
    ucd.write(SRC / "data.g.mbt", lines)
    print(
        f"  single={len(single_basic)} multi={len(multi_sorted)} max_len={max_len} "
        f"basic_trie={basic_tb}B multi_bytes={len(seq_cps)*3 + len(seq_offs)*2 + len(seq_kinds)}B "
        f"fq_test={len(fq)}"
    )

    # Emit full emoji-test.txt fully-qualified vectors for test replay.
    fq_flat = []
    fq_bounds = [0]
    for seq in fq:
        fq_flat.extend(seq)
        fq_bounds.append(len(fq_flat))
    vectors = ucd.header("gen_emoji.py", version, "Test vectors only; not part of the package.") + [
        "",
        "///|",
        f"let emoji_case_count : Int32 = {len(fq)}",
        "",
        "///|",
        ucd.mbt_bytes("fq_bounds", ucd.pack_u16_le(fq_bounds)),
        "",
        "///|",
        ucd.mbt_bytes("fq_cps", ucd.pack_u24_le(fq_flat)),
        "",
    ]
    ucd.write(SRC / "emoji_vectors_test.mbt", vectors)


if __name__ == "__main__":
    main()
