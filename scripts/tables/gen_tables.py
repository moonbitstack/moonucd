#!/usr/bin/env python3
"""Write src/data.g.mbt and src/tables_vectors_test.mbt from the Unicode
Character Database using compact CodePointTrie and Bytes slabs.

    python scripts/tables/gen_tables.py
"""

import argparse
import sys

try:
    import unicodedata2 as ud
except ImportError:
    import unicodedata as ud

sys.path.insert(0, str(__import__("pathlib").Path(__file__).resolve().parent))

import ucd

ROOT = ucd.ROOT
OUT = ROOT / "src" / "data.g.mbt"
VECTORS = ROOT / "src" / "tables_vectors_test.mbt"

FILES = [
    "UnicodeData.txt",
    "SpecialCasing.txt",
    "CaseFolding.txt",
    "PropList.txt",
    "DerivedCoreProperties.txt",
    "PropertyAliases.txt",
    "emoji/emoji-data.txt",
    "extracted/DerivedNumericType.txt",
    "extracted/DerivedBidiClass.txt",
]

CATEGORIES = [
    "Lu", "Ll", "Lt", "Lm", "Lo", "Mn", "Mc", "Me", "Nd", "Nl", "No", "Pc",
    "Pd", "Ps", "Pe", "Pi", "Pf", "Po", "Sm", "Sc", "Sk", "So", "Zs", "Zl",
    "Zp", "Cc", "Cf", "Cs", "Co", "Cn",
]

BIDI = [
    "L", "R", "AL", "EN", "ES", "ET", "AN", "CS", "NSM", "BN", "B", "S", "WS",
    "ON", "LRE", "LRO", "RLE", "RLO", "PDF", "LRI", "RLI", "FSI", "PDI",
]

PROPERTIES = [
    # DerivedCoreProperties.txt
    "Alphabetic", "Lowercase", "Uppercase", "Cased", "Case_Ignorable",
    "Changes_When_Lowercased", "Changes_When_Uppercased",
    "Changes_When_Titlecased", "Changes_When_Casefolded",
    "Changes_When_Casemapped", "ID_Start", "ID_Continue", "XID_Start",
    "XID_Continue", "Default_Ignorable_Code_Point", "Grapheme_Extend",
    "Grapheme_Base", "Math",
    # PropList.txt
    "White_Space", "Bidi_Control", "Join_Control", "Dash", "Hyphen",
    "Quotation_Mark", "Terminal_Punctuation", "Hex_Digit", "ASCII_Hex_Digit",
    "Ideographic", "Diacritic", "Extender", "Noncharacter_Code_Point",
    "IDS_Binary_Operator", "IDS_Trinary_Operator", "Radical",
    "Unified_Ideograph", "Deprecated", "Soft_Dotted",
    "Logical_Order_Exception", "Sentence_Terminal", "Variation_Selector",
    "Pattern_White_Space", "Pattern_Syntax", "Prepended_Concatenation_Mark",
    "Regional_Indicator",
    # emoji-data.txt
    "Emoji", "Emoji_Presentation", "Emoji_Modifier", "Emoji_Modifier_Base",
    "Emoji_Component", "Extended_Pictographic",
]

NUMERIC = ["Decimal", "Digit", "Numeric"]


def loose_key(name):
    key = "".join(ch for ch in name if ch not in " \t_-").lower()
    if key.startswith("is"):
        key = key[2:]
    return key


def unicode_data(text):
    category, bidi, ccc, upper, lower, title = {}, {}, {}, {}, {}, {}
    numeric_value = {}
    first = None
    for f in ucd.records(text):
        cp = int(f[0], 16)
        if f[1].endswith(", First>"):
            first = cp
            continue
        lo = first if first is not None and f[1].endswith(", Last>") else cp
        first = None
        c_val = int(f[3])
        for c in range(lo, cp + 1):
            category[c] = f[2]
            bidi[c] = f[4]
            if c_val:
                ccc[c] = c_val
        if f[12]:
            upper[cp] = int(f[12], 16)
        if f[13]:
            lower[cp] = int(f[13], 16)
        if f[14]:
            title[cp] = int(f[14], 16)
        elif f[12]:
            title[cp] = int(f[12], 16)
        for field in (f[8], f[7], f[6]):
            if field:
                numeric_value[cp] = rational(field)
                break
    return category, bidi, ccc, upper, lower, title, numeric_value


def rational(field):
    if "/" in field:
        a, b = field.split("/")
        return int(a) / int(b)
    return float(field)


def unihan_numeric(text):
    primary, other, accounting = {}, {}, {}
    for line in text.splitlines():
        line = line.split("#", 1)[0].strip()
        if not line:
            continue
        cp, field, value = line.split("\t")
        at = int(cp[2:], 16)
        if field == "kPrimaryNumeric":
            primary[at] = rational(value.split()[0])
        elif field == "kOtherNumeric":
            other.setdefault(at, rational(value.split()[0]))
        elif field == "kAccountingNumeric":
            accounting.setdefault(at, rational(value.split()[0]))
    return {**accounting, **other, **primary}


def special_casing(text):
    out = {}
    for f in ucd.records(text):
        if len(f) > 4 and f[4]:
            continue
        cp = int(f[0], 16)
        out[cp] = tuple(
            [int(x, 16) for x in field.split()] for field in (f[1], f[2], f[3])
        )
    return out


def fnv(values):
    h = 0x811C9DC5
    for x in values:
        h = ((h ^ (x & 0xFFFFFFFF)) * 0x01000193) & 0xFFFFFFFF
    return h


def ranges_digest(buckets, order):
    seq = []
    for name in order:
        for a, b in buckets[name]:
            seq += [a, b]
    return fnv(seq)


def reference_categories(version):
    if ud.unidata_version != version:
        return None
    out = {name: [] for name in CATEGORIES}
    prev, start = None, 0
    for cp in range(0x110000):
        v = ud.category(chr(cp))
        if v != prev:
            if prev is not None:
                out[prev].append((start, cp - 1))
            prev, start = v, cp
    out[prev].append((start, 0x10FFFF))
    return out


def fold_orbits(simple):
    parent = {}

    def find(x):
        while parent[x] != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x

    for cp, to in simple.items():
        parent.setdefault(cp, cp)
        parent.setdefault(to, to)
        a, b = find(cp), find(to)
        if a != b:
            parent[max(a, b)] = min(a, b)
    classes = {}
    for cp in parent:
        classes.setdefault(find(cp), []).append(cp)
    orbit = {}
    for members in classes.values():
        members.sort()
        for cp in members:
            orbit[cp] = members
    return orbit


def write_vectors(version, cat_buckets, prop_buckets, simple, orbit, case, numeric):
    scalar = [cp for cp in range(0x110000) if not 0xD800 <= cp <= 0xDFFF]
    folded = [simple.get(cp, cp) for cp in scalar]
    classes = []
    for cp in scalar:
        members = orbit.get(cp, [cp])
        classes += [len(members)] + members
    pairs = sorted(simple)
    categories = ucd.enum_variants(ROOT / "src" / "prop.mbt", "Category")
    properties = ucd.enum_variants(ROOT / "src" / "prop.mbt", "Property")
    for variants, order in ((categories, CATEGORIES), (properties, PROPERTIES)):
        if variants != [ucd.camel(name) for name in order]:
            sys.exit("the enum and the table order no longer agree")
    nv = sorted(numeric)
    probes = nv[:: max(1, len(nv) // 32)]
    probes += [cp for cp in nv if numeric[cp] != int(numeric[cp])]
    probes += [cp for cp in nv if abs(numeric[cp]) >= 1000]
    probes = sorted(set(probes))
    lines = ucd.header("gen_tables.py", version, "Test vectors only; not part of the package.") + [
        "",
        "///|",
        "let category_ranges_order : FixedArray[@moonucd.Category] = [",
        *[f"  {v}," for v in categories],
        "]",
        "",
        "///|",
        "let property_ranges_order : FixedArray[@moonucd.Property] = [",
        *[f"  {v}," for v in properties],
        "]",
        "",
        "///|",
        f"let category_ranges_digest : UInt32 = {ranges_digest(cat_buckets, CATEGORIES)}",
        "",
        "///|",
        f"let property_ranges_digest : UInt32 = {ranges_digest(prop_buckets, PROPERTIES)}",
        "",
        "///|",
        f"let simple_fold_digest : UInt32 = {fnv(folded)}",
        "",
        "///|",
        f"let fold_orbit_digest : UInt32 = {fnv(classes)}",
        "",
        "///|",
        ucd.mbt_ints("simple_fold_from", pairs),
        "",
        "///|",
        ucd.mbt_ints("simple_fold_to", [simple[cp] for cp in pairs]),
        "",
    ]
    for label, table in case:
        mapped = [table.get(cp, cp) for cp in scalar]
        lines += [
            "///|",
            f"let simple_{label}_digest : UInt32 = {fnv(mapped)}",
            "",
        ]
    lines += [
        "///|",
        f"let numeric_value_count : Int32 = {len(nv)}",
        "",
        "///|",
        "let numeric_value_probes : Array[(Int32, Double)] = [",
        *[f"  ({cp}, {ucd.mbt_double(numeric[cp])})," for cp in probes],
        "]",
        "",
    ]
    ucd.write(VECTORS, lines)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", default="17.0.0")
    version = parser.parse_args().version
    text = {name: ucd.fetch(version, name) for name in FILES}

    category, bidi, ccc, upper, lower, title, numeric_value = unicode_data(
        text["UnicodeData.txt"]
    )
    for f in ucd.records(text["extracted/DerivedBidiClass.txt"]):
        a, b = ucd.span(f[0])
        for c in range(a, b + 1):
            bidi.setdefault(c, f[1])

    props = {name: [] for name in PROPERTIES}
    for source in ("PropList.txt", "DerivedCoreProperties.txt", "emoji/emoji-data.txt"):
        for f in ucd.records(text[source]):
            if len(f) == 2 and f[1] in props:
                props[f[1]].append(ucd.span(f[0]))

    numeric = {}
    for f in ucd.records(text["extracted/DerivedNumericType.txt"]):
        a, b = ucd.span(f[0])
        for c in range(a, b + 1):
            numeric[c] = f[1]

    for cp, value in unihan_numeric(
        ucd.fetch_member(version, "Unihan.zip", "Unihan_NumericValues.txt")
    ).items():
        numeric_value.setdefault(cp, value)

    special = special_casing(text["SpecialCasing.txt"])
    full_upper, full_lower, full_title = {}, {}, {}
    for cp in set(upper) | set(lower) | set(title) | set(special):
        lo, ti, up = special.get(cp, (None, None, None))
        full_lower[cp] = lo if lo is not None else [lower.get(cp, cp)]
        full_title[cp] = ti if ti is not None else [title.get(cp, cp)]
        full_upper[cp] = up if up is not None else [upper.get(cp, cp)]

    fold = {}
    simple = {}
    for f in ucd.records(text["CaseFolding.txt"]):
        cp = int(f[0], 16)
        if f[1] in ("C", "F"):
            fold[cp] = [int(x, 16) for x in f[2].split()]
        if f[1] in ("C", "S"):
            if len(f[2].split()) != 1:
                sys.exit(f"U+{cp:04X}: a C or S folding is one code point")
            simple[cp] = int(f[2], 16)

    # ---- CodePointTries: category, bidi, numeric, 52-bit property bitset ----
    cn_idx = CATEGORIES.index("Cn")
    cat_ids = {cp: CATEGORIES.index(v) for cp, v in category.items()}
    bidi_ids = {cp: BIDI.index(v) for cp, v in bidi.items()}
    num_ids = {cp: NUMERIC.index(v) + 1 for cp, v in numeric.items()}

    # Build 52-bit bitmask per code point:
    # bits 0..49 = PROPERTIES[0..49]
    # bit 50 = ccc != 0 (combining mark)
    # bit 51 = ccc == 230 (above combining mark, for Lithuanian/Turkic casing)
    prop_buckets = {name: ucd.merge(props[name]) for name in PROPERTIES}
    cp_masks = {}
    for pi, name in enumerate(PROPERTIES):
        bit = 1 << pi
        for a, b in prop_buckets[name]:
            for c in range(a, b + 1):
                cp_masks[c] = cp_masks.get(c, 0) | bit
    for c, cv in ccc.items():
        if cv != 0:
            cp_masks[c] = cp_masks.get(c, 0) | (1 << 50)
        if cv == 230:
            cp_masks[c] = cp_masks.get(c, 0) | (1 << 51)

    mask_to_id = {0: 0}
    unique_masks = [0]
    prop_ids = {}
    for c, m in cp_masks.items():
        mid = mask_to_id.get(m)
        if mid is None:
            mid = len(unique_masks)
            mask_to_id[m] = mid
            unique_masks.append(m)
        prop_ids[c] = mid

    mask_bytes = bytearray(len(unique_masks) * 7)
    for idx, m in enumerate(unique_masks):
        for b in range(7):
            mask_bytes[idx * 7 + b] = (m >> (b * 8)) & 0xFF

    # Property::of aliases from PropertyAliases.txt + enum names
    prop_idx_by_loose = {loose_key(name): i for i, name in enumerate(PROPERTIES)}
    for f in ucd.records(text["PropertyAliases.txt"]):
        if len(f) < 2:
            continue
        target = None
        for field in f:
            lk = loose_key(field)
            if lk in prop_idx_by_loose:
                target = prop_idx_by_loose[lk]
                break
        if target is not None:
            for field in f:
                if field:
                    prop_idx_by_loose.setdefault(loose_key(field), target)
    prop_alias_items = sorted(prop_idx_by_loose.items())
    pal_offs, pal_entries = ucd.encode_prefix_lexicon([k for k, _ in prop_alias_items], block_size=16)

    # Category & Property ranges (delta-varint)
    cat_buckets = {name: [] for name in CATEGORIES}
    for a, b, name in ucd.runs_all(category, "Cn"):
        cat_buckets[name].append((a, b))
    reference = reference_categories(version)
    for name in CATEGORIES:
        if reference is not None and reference[name] != cat_buckets[name]:
            sys.exit(f"category {name}: the files and unicodedata disagree")

    cat_rng_blob = bytearray()
    cat_rng_offs = [0]
    for name in CATEGORIES:
        cat_rng_blob.extend(ucd.encode_ranges(cat_buckets[name]))
        cat_rng_offs.append(len(cat_rng_blob))

    prop_rng_blob = bytearray()
    prop_rng_offs = [0]
    for name in PROPERTIES:
        prop_rng_blob.extend(ucd.encode_ranges(prop_buckets[name]))
        prop_rng_offs.append(len(prop_rng_blob))

    cat_trie_code, cat_tb = ucd.mbt_trie("cat", cat_ids, default=cn_idx, width=1)
    bidi_trie_code, bidi_tb = ucd.mbt_trie("bidi", bidi_ids, default=0, width=1)
    num_trie_code, num_tb = ucd.mbt_trie("num", num_ids, default=0, width=1)
    prop_width = 1 if len(unique_masks) <= 256 else 2
    prop_trie_code, prop_tb = ucd.mbt_trie("prop", prop_ids, default=0, width=prop_width)

    out = ucd.header("gen_tables.py", version) + [
        "",
        "///|",
        f'let ucd_version : String = "{version}"',
        "",
        cat_trie_code,
        "",
        bidi_trie_code,
        "",
        num_trie_code,
        "",
        prop_trie_code,
        "",
        "///|",
        "/// 7-byte (56-bit) masks per unique property combination.",
        ucd.mbt_bytes("prop_masks", bytes(mask_bytes)),
        "",
        "///|",
        "/// Delta-varint category ranges + 3-byte LE offsets.",
        ucd.mbt_bytes("cat_ranges_blob", bytes(cat_rng_blob)),
        "",
        "///|",
        ucd.mbt_bytes("cat_ranges_offs", ucd.pack_u24_le(cat_rng_offs)),
        "",
        "///|",
        "/// Delta-varint property ranges + 3-byte LE offsets.",
        ucd.mbt_bytes("prop_ranges_blob", bytes(prop_rng_blob)),
        "",
        "///|",
        ucd.mbt_bytes("prop_ranges_offs", ucd.pack_u24_le(prop_rng_offs)),
        "",
        "///|",
        "/// PropertyAliases LM3 loose keys -> Property index.",
        ucd.mbt_bytes("prop_alias_offs", pal_offs),
        "",
        "///|",
        ucd.mbt_bytes("prop_alias_entries", pal_entries),
        "",
        "///|",
        f"let prop_alias_lex : @trie.PrefixLexicon = @trie.PrefixLexicon::new(prop_alias_offs, prop_alias_entries, 16, {len(prop_alias_items)})",
        "",
        "///|",
        ucd.mbt_bytes("prop_alias_vals", ucd.pack_u8([v for _, v in prop_alias_items])),
        "",
    ]

    nv_keys = sorted(numeric_value)
    out += [
        "///|",
        f"let nv_count : Int32 = {len(nv_keys)}",
        "",
        "///|",
        ucd.mbt_bytes("nv_keys", ucd.pack_u24_le(nv_keys)),
        "",
        "///|",
        ucd.mbt_doubles("nv_values", [numeric_value[cp] for cp in nv_keys]),
        "",
    ]

    for label, table in (("upper", upper), ("lower", lower), ("title", title), ("fold", simple)):
        keys = sorted(cp for cp, to in table.items() if to != cp)
        out += [
            "///|",
            f"let simple_{label}_count : Int32 = {len(keys)}",
            "",
            "///|",
            ucd.mbt_bytes(f"simple_{label}_keys", ucd.pack_u24_le(keys)),
            "",
            "///|",
            ucd.mbt_bytes(f"simple_{label}_values", ucd.pack_u24_le([table[cp] for cp in keys])),
            "",
        ]

    orbit = fold_orbits(simple)
    orbit_keys = sorted(orbit)
    orbit_values, orbit_offsets = [], [0]
    for cp in orbit_keys:
        orbit_values += orbit[cp]
        orbit_offsets.append(len(orbit_values))
    out += [
        "///|",
        f"let fold_orbit_count : Int32 = {len(orbit_keys)}",
        "",
        "///|",
        ucd.mbt_bytes("fold_orbit_keys", ucd.pack_u24_le(orbit_keys)),
        "",
        "///|",
        ucd.mbt_bytes("fold_orbit_offsets", ucd.pack_u16_le(orbit_offsets)),
        "",
        "///|",
        ucd.mbt_bytes("fold_orbit_values", ucd.pack_u24_le(orbit_values)),
        "",
    ]

    def mapping(name, table):
        keys = sorted(cp for cp, v in table.items() if v != [cp])
        starts, values = [], []
        for cp in keys:
            starts.append(len(values))
            values += table[cp]
        starts.append(len(values))
        return [
            "///|",
            f"let {name}_count : Int32 = {len(keys)}",
            "",
            "///|",
            ucd.mbt_bytes(f"{name}_keys", ucd.pack_u24_le(keys)),
            "",
            "///|",
            ucd.mbt_bytes(f"{name}_offsets", ucd.pack_u16_le(starts)),
            "",
            "///|",
            ucd.mbt_bytes(f"{name}_values", ucd.pack_u24_le(values)),
            "",
        ]

    out += mapping("upper", full_upper)
    out += mapping("lower", full_lower)
    out += mapping("title", full_title)
    out += mapping("fold", fold)

    ucd.write(OUT, out)
    print(
        f"  tries: cat={cat_tb}B bidi={bidi_tb}B num={num_tb}B prop={prop_tb}B "
        f"(unique_masks={len(unique_masks)}), cat_rng={len(cat_rng_blob)}B prop_rng={len(prop_rng_blob)}B"
    )
    write_vectors(
        version,
        cat_buckets if reference is None else reference,
        prop_buckets,
        simple,
        orbit,
        (("upper", upper), ("lower", lower), ("title", title)),
        numeric_value,
    )


if __name__ == "__main__":
    main()
