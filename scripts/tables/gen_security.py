#!/usr/bin/env python3
"""Generate src/security/data.g.mbt from Unicode 17.0.0 UTS #39
confusables.txt, IdentifierStatus.txt, and IdentifierType.txt.

    python scripts/tables/gen_security.py
"""

import argparse
import sys

sys.path.insert(0, str(__import__("pathlib").Path(__file__).resolve().parent))
import ucd

ROOT = ucd.ROOT
SRC = ROOT / "src" / "security"
VERSION = "17.0.0"

ID_TYPES = [
    "Not_Character",
    "Deprecated",
    "Default_Ignorable",
    "Not_NFKC",
    "Not_XID",
    "Exclusion",
    "Obsolete",
    "Technical",
    "Uncommon_Use",
    "Limited_Use",
    "Inclusion",
    "Recommended",
]
TYPE_BIT = {name: 1 << i for i, name in enumerate(ID_TYPES)}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", default=VERSION)
    version = parser.parse_args().version

    conf_text = ucd.fetch_extra(
        version,
        "security/confusables.txt",
        [
            f"https://www.unicode.org/Public/{version}/security/confusables.txt",
            f"https://www.unicode.org/Public/security/{version}/confusables.txt",
        ],
    )
    status_text = ucd.fetch_extra(
        version,
        "security/IdentifierStatus.txt",
        [
            f"https://www.unicode.org/Public/{version}/security/IdentifierStatus.txt",
            f"https://www.unicode.org/Public/security/{version}/IdentifierStatus.txt",
        ],
    )
    type_text = ucd.fetch_extra(
        version,
        "security/IdentifierType.txt",
        [
            f"https://www.unicode.org/Public/{version}/security/IdentifierType.txt",
            f"https://www.unicode.org/Public/security/{version}/IdentifierType.txt",
        ],
    )

    # Parse confusables.txt: src_cp -> [target_cps...]
    conf = {}
    for f in ucd.records(conf_text):
        if len(f) < 2:
            continue
        src = int(f[0], 16)
        tgt = [int(x, 16) for x in f[1].split()]
        conf[src] = tgt
    conf_keys = sorted(conf)
    conf_offs = [0]
    conf_vals = []
    for k in conf_keys:
        conf_vals.extend(conf[k])
        conf_offs.append(len(conf_vals))

    # Parse IdentifierStatus.txt (Allowed = 1, default Restricted = 0)
    allowed = set()
    for f in ucd.records(status_text):
        if len(f) >= 2 and f[1] == "Allowed":
            a, b = ucd.span(f[0])
            for cp in range(a, b + 1):
                allowed.add(cp)

    # Parse IdentifierType.txt -> 12-bit mask per code point + status bit (bit 12)
    # Default for unassigned code points: Not_Character (bit 0)
    default_mask = TYPE_BIT["Not_Character"]
    cp_mask = {}
    for f in ucd.records(type_text):
        if len(f) < 2:
            continue
        m = 0
        for tok in f[1].split():
            if tok in TYPE_BIT:
                m |= TYPE_BIT[tok]
        a, b = ucd.span(f[0])
        for cp in range(a, b + 1):
            cp_mask[cp] = m
    for cp in allowed:
        cp_mask[cp] = cp_mask.get(cp, default_mask) | (1 << 12)

    # Deduplicate (status + 12-bit type) masks into 1-byte trie!
    mask_to_id = {default_mask: 0}
    unique_masks = [default_mask]
    sec_ids = {}
    for cp, m in cp_mask.items():
        if m == default_mask:
            continue
        mid = mask_to_id.get(m)
        if mid is None:
            mid = len(unique_masks)
            mask_to_id[m] = mid
            unique_masks.append(m)
        sec_ids[cp] = mid

    sec_width = 1 if len(unique_masks) <= 256 else 2
    sec_trie_code, sec_tb = ucd.mbt_trie("sec", sec_ids, default=0, width=sec_width)

    lines = ucd.header("gen_security.py", version) + [
        "",
        "///|",
        f'let ucd_version : String = "{version}"',
        "",
        sec_trie_code,
        "",
        "///|",
        "/// 2-byte LE masks: bits 0..11 = IdentifierType flags, bit 12 = Allowed.",
        ucd.mbt_bytes("sec_masks", ucd.pack_u16_le(unique_masks)),
        "",
        "///|",
        f"let conf_count : Int32 = {len(conf_keys)}",
        "",
        "///|",
        ucd.mbt_bytes("conf_keys", ucd.pack_u24_le(conf_keys)),
        "",
        "///|",
        ucd.mbt_bytes("conf_offs", ucd.pack_u16_le(conf_offs)),
        "",
        "///|",
        ucd.mbt_bytes("conf_vals", ucd.pack_u24_le(conf_vals)),
        "",
    ]
    ucd.write(SRC / "data.g.mbt", lines)
    print(
        f"  confusables={len(conf_keys)} targets={len(conf_vals)} "
        f"sec_trie={sec_tb}B unique_masks={len(unique_masks)}"
    )


if __name__ == "__main__":
    main()
