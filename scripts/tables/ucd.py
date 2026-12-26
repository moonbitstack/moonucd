#!/usr/bin/env python3
"""Shared helpers for the table generators: the UCD cache, the file formats,
and the MoonBit emitters.

Every generator fetches the files it needs once into scripts/tables/.ucd/<version>/
and reuses them, so a second run works offline. The same version always writes
the same bytes.

The UCD files are the ground truth: what a generator writes is derived from
them here, in one place, so no two generators can disagree about a format.
"""

import pathlib
import urllib.request
import zipfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
CACHE = pathlib.Path(__file__).resolve().parent / ".ucd"
BASE = "https://www.unicode.org/Public/{v}/ucd/{f}"


def fetch(version, name):
    """The text of a UCD file, downloaded once per version and cached."""
    path = CACHE / version / name
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        with urllib.request.urlopen(BASE.format(v=version, f=name)) as r:
            path.write_bytes(r.read())
    return path.read_text(encoding="utf-8")


def fetch_extra(version, rel, urls):
    """Fetch a non-UCD Unicode file (emoji, security, uca) into the version cache."""
    path = CACHE / version / rel
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        last_err = None
        for url in urls:
            try:
                req = urllib.request.Request(url, headers={"User-Agent": "moonucd-generator"})
                with urllib.request.urlopen(req, timeout=60) as r:
                    path.write_bytes(r.read())
                break
            except Exception as err:
                last_err = err
        else:
            raise RuntimeError(f"failed to fetch {rel}: {last_err}")
    return path.read_text(encoding="utf-8")


def fetch_member(version, archive, member):
    """The text of one file inside a UCD archive, downloaded once and cached
    under the member's own name."""
    path = CACHE / version / member
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        with urllib.request.urlopen(BASE.format(v=version, f=archive)) as r:
            data = r.read()
        with zipfile.ZipFile(__import__("io").BytesIO(data)) as z:
            path.write_bytes(z.read(member))
    return path.read_text(encoding="utf-8")


def records(text):
    """Fields of every record, comments and blank lines dropped."""
    for line in text.splitlines():
        line = line.split("#", 1)[0].strip()
        if line:
            yield [field.strip() for field in line.split(";")]


def span(field):
    """A code point field: one value, or an inclusive `first..last` range."""
    if ".." in field:
        a, b = field.split("..")
        return int(a, 16), int(b, 16)
    return int(field, 16), int(field, 16)


def merge(pairs):
    """Sorted, non-overlapping (start, end) ranges with neighbours joined."""
    out = []
    for a, b in sorted(pairs):
        if out and a <= out[-1][1] + 1:
            out[-1] = (out[-1][0], max(out[-1][1], b))
        else:
            out.append((a, b))
    return out


def runs_all(values, default):
    """(start, end, value) runs over the whole code space, the default included:
    together they cover every code point exactly once."""
    out = []
    start = 0
    current = values.get(0, default)
    for cp in range(1, 0x110000):
        v = values.get(cp, default)
        if v != current:
            out.append((start, cp - 1, current))
            start, current = cp, v
    out.append((start, 0x10FFFF, current))
    return out


def runs(values, default):
    """(start, end, value) runs over the whole code space, the default left out."""
    return [r for r in runs_all(values, default) if r[2] != default]


def mbt_ints(name, values, per_line=12, typ="Int32"):
    """A `let` of a FixedArray of ints, wrapped for a readable width."""
    lines = [f"let {name} : FixedArray[{typ}] = ["]
    for i in range(0, len(values), per_line):
        chunk = ", ".join(str(v) for v in values[i : i + per_line])
        lines.append(f"  {chunk},")
    lines.append("]")
    return "\n".join(lines)


def mbt_double(v):
    """A MoonBit Double literal that reads back as exactly `v`."""
    text = repr(float(v))
    if "e" in text or "E" in text:
        # MoonBit reads a fractional literal, not an exponent: every value this
        # repository stores is an integer or a small fraction, so one decimal
        # place is exact.
        text = f"{float(v):.1f}"
    return text


def mbt_doubles(name, values, per_line=8):
    """A `let` of a FixedArray of doubles, wrapped for a readable width."""
    lines = [f"let {name} : FixedArray[Double] = ["]
    for i in range(0, len(values), per_line):
        chunk = ", ".join(mbt_double(v) for v in values[i : i + per_line])
        lines.append(f"  {chunk},")
    lines.append("]")
    return "\n".join(lines)


def mbt_strings(name, values, per_line=1):
    """A `let` of a FixedArray of string literals, one per line."""
    lines = [f"let {name} : FixedArray[String] = ["]
    for i in range(0, len(values), per_line):
        chunk = ", ".join(quote(v) for v in values[i : i + per_line])
        lines.append(f"  {chunk},")
    lines.append("]")
    return "\n".join(lines)


def mbt_string_pool(name, text, width=60, per_chunk_chars=180000, escaper=None):
    """A `let` holding `text` as a `String`, split into chunks small enough to
    stay under MoonBit's per-value string-literal length limit and its
    cumulative "text segment" line limit.

    `text` is cut into `width`-char pieces (each its own quoted literal, joined
    with `+`); the pieces are grouped into chunks whose total stays under
    `per_chunk_chars`, each chunk its own `let` preceded by a `///|` segment
    marker so MoonBit counts every chunk as its own text segment (it otherwise
    merges contiguous string-literal `let`s into one and trips
    `text_segment_excceed`), and the named value is the concatenation of every
    chunk. The result is one `String` equal to `text`, but no single
    literal—and no single segment—approaches the limit."""
    if escaper is None:
        escaper = quote_raw
    pieces = []
    i = 0
    while i < len(text):
        piece = text[i : i + width]
        # Escape each piece as a whole: no escape can be split across a piece
        # boundary, so no balancing of `\u{`/`}` against the raw text is needed
        # (and doing so would loop forever when the content contains a literal
        # `}` that is unrelated to an escape).
        pieces.append(f'"{escaper(piece)}"')
        i += len(piece)
    chunks = []
    cur = []
    curlen = 0
    for p in pieces:
        if curlen + len(p) > per_chunk_chars and cur:
            chunks.append(cur)
            cur = []
            curlen = 0
        cur.append(p)
        curlen += len(p)
    if cur:
        chunks.append(cur)
    lines = []
    varnames = []
    for ci, ch in enumerate(chunks):
        v = f"{name}_part{ci}"
        body = "\n".join(
            f"  {p} +" if idx < len(ch) - 1 else f"  {p}"
            for idx, p in enumerate(ch)
        )
        lines.append(f"///|\nlet {v} : String =\n{body}")
        varnames.append(v)
    lines.append(f"///|\nlet {name} : String = " + " + ".join(varnames))
    return "\n".join(lines)


def quote_raw(text):
    """A MoonBit string literal body (no surrounding quotes): escapes only what
    MoonBit string syntax needs; everything else passes through verbatim."""
    out = []
    for ch in text:
        if ch == '"':
            out.append('\\"')
        elif ch == "\\":
            out.append("\\\\")
        elif ch == "\n":
            out.append("\\n")
        elif ch == "\t":
            out.append("\\t")
        elif ch == "\r":
            out.append("\\r")
        else:
            out.append(ch)
    return "".join(out)


def quote_full(text):
    """The body of a MoonBit string literal that escapes every non-ASCII code
    point as `\\u{...}`, so the lexer never meets a character it refuses to read
    literally. Returns the body only (no surrounding quotes) — `mbt_string_pool`
    adds those."""
    out = []
    for ch in text:
        cp = ord(ch)
        if ch == '"':
            out.append('\\"')
        elif ch == "\\":
            out.append("\\\\")
        elif ch == "\n":
            out.append("\\n")
        elif ch == "\t":
            out.append("\\t")
        elif ch == "\r":
            out.append("\\r")
        elif cp < 0x20 or cp == 0x7F or cp >= 0x80:
            out.append(f"\\u{{{cp:04X}}}")
        else:
            out.append(ch)
    return "".join(out)


def quote(text):
    """A MoonBit string literal: escapes for backslash, quote and controls."""
    out = ['"']
    for ch in text:
        cp = ord(ch)
        if ch == '"':
            out.append('\\"')
        elif ch == "\\":
            out.append("\\\\")
        elif ch == "\n":
            out.append("\\n")
        elif ch == "\t":
            out.append("\\t")
        elif ch == "\r":
            out.append("\\r")
        elif cp < 0x20 or cp == 0x7F:
            out.append(f"\\u{{{cp:04X}}}")
        else:
            out.append(ch)
    out.append('"')
    return "".join(out)


def camel(name):
    """The enum variant a UCD long name is written as: `Case_Ignorable` is
    `CaseIgnorable`, `ID_Start` is `IdStart`, and `SignWriting` keeps its
    shape."""
    parts = []
    for part in name.replace("-", "_").split("_"):
        parts.append(part.capitalize() if part.isupper() or part.islower() else part)
    return "".join(parts)


def enum_variants(path, name):
    """The variants of `enum <name>`, in the order the source declares them, so
    a test vector can say the order instead of guessing it."""
    text = path.read_text(encoding="utf-8")
    try:
        block = text.split(f"enum {name} {{", 1)[1].split("}", 1)[0]
    except IndexError:
        raise SystemExit(f"{path.name} declares no enum {name}")
    return [line.strip() for line in block.splitlines() if line.strip()]


def header(script, version, extra=None):
    """The banner every generated file opens with."""
    lines = [
        f"// Generated by scripts/tables/{script} from the Unicode Character",
        f"// Database {version}. Do not edit by hand.",
    ]
    if extra:
        lines.append(f"// {extra}")
    return lines


def write(path, lines):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    print(f"wrote {path.relative_to(ROOT)}")


def pack_u8(values):
    return bytes(v & 0xFF for v in values)


def pack_u16_le(values):
    out = bytearray(len(values) * 2)
    for i, v in enumerate(values):
        out[i * 2] = v & 0xFF
        out[i * 2 + 1] = (v >> 8) & 0xFF
    return bytes(out)


def pack_u24_le(values):
    out = bytearray(len(values) * 3)
    for i, v in enumerate(values):
        out[i * 3] = v & 0xFF
        out[i * 3 + 1] = (v >> 8) & 0xFF
        out[i * 3 + 2] = (v >> 16) & 0xFF
    return bytes(out)


def pack_u32_le(values):
    out = bytearray(len(values) * 4)
    for i, v in enumerate(values):
        out[i * 4] = v & 0xFF
        out[i * 4 + 1] = (v >> 8) & 0xFF
        out[i * 4 + 2] = (v >> 16) & 0xFF
        out[i * 4 + 3] = (v >> 24) & 0xFF
    return bytes(out)


def encode_varint(v):
    if v < 0:
        raise ValueError(f"negative varint: {v}")
    out = bytearray()
    while True:
        b = v & 0x7F
        v >>= 7
        if v:
            out.append(b | 0x80)
        else:
            out.append(b)
            return bytes(out)


def encode_ranges(ranges):
    """Delta-varint encode sorted disjoint inclusive (start, end) ranges."""
    out = bytearray()
    prev = -1
    for lo, hi in ranges:
        out.extend(encode_varint(lo - prev - 1))
        out.extend(encode_varint(hi - lo))
        prev = hi
    return bytes(out)


def encode_delta_cps(cps, block_size=16):
    """Block-indexed delta-varint encoding of sorted code points."""
    block_cps = []
    block_offsets = []
    deltas = bytearray()
    for i in range(0, len(cps), block_size):
        chunk = cps[i : i + block_size]
        block_cps.append(chunk[0])
        block_offsets.append(len(deltas))
        prev = chunk[0]
        for cp in chunk[1:]:
            deltas.extend(encode_varint(cp - prev))
            prev = cp
    return pack_u24_le(block_cps), pack_u24_le(block_offsets), bytes(deltas)


def encode_prefix_lexicon(strings, block_size=16):
    """Front-coded ASCII prefix lexicon grouped in blocks of `block_size`."""
    block_offsets = []
    entries = bytearray()
    for i in range(0, len(strings), block_size):
        block_offsets.append(len(entries))
        prev = b""
        for s in strings[i : i + block_size]:
            raw = s.encode("ascii")
            plen = 0
            limit = min(len(prev), len(raw), 255)
            while plen < limit and prev[plen] == raw[plen]:
                plen += 1
            suffix = raw[plen:]
            if len(suffix) > 255:
                raise ValueError(f"suffix too long: {s!r}")
            entries.append(plen)
            entries.append(len(suffix))
            entries.extend(suffix)
            prev = raw
    return pack_u24_le(block_offsets), bytes(entries)


def build_trie(values, default=0, width=1):
    """Build compact 3-stage CodePointTrie Bytes slabs over 0..0x10FFFF.

    `values` may be a dict `{cp: int}` or a sequence of length 0x110000.
    Returns `(bmp_index, supp_l1, supp_l2, data)`.
    """
    is_dict = isinstance(values, dict)
    leaf_map = {}
    leaf_list = []

    def pack_block(base):
        blk = bytearray(64 * width)
        for j in range(64):
            v = values.get(base + j, default) if is_dict else values[base + j]
            off = j * width
            blk[off] = v & 0xFF
            if width >= 2:
                blk[off + 1] = (v >> 8) & 0xFF
            if width >= 3:
                blk[off + 2] = (v >> 16) & 0xFF
            if width >= 4:
                blk[off + 3] = (v >> 24) & 0xFF
        key = bytes(blk)
        idx = leaf_map.get(key)
        if idx is None:
            idx = len(leaf_list)
            leaf_map[key] = idx
            leaf_list.append(key)
        return idx

    bmp_ids = [pack_block(b << 6) for b in range(1024)]
    l2_map = {}
    l2_list = []
    supp_l1_ids = []
    for l1 in range(256):
        l2_ids = [pack_block(0x10000 + (l1 << 12) + (l2 << 6)) for l2 in range(64)]
        l2_key = pack_u16_le(l2_ids)
        l2_idx = l2_map.get(l2_key)
        if l2_idx is None:
            l2_idx = len(l2_list)
            l2_map[l2_key] = l2_idx
            l2_list.append(l2_key)
        supp_l1_ids.append(l2_idx)

    if len(leaf_list) >= 65536 or len(l2_list) >= 65536:
        raise ValueError("CodePointTrie block table overflow (>65535)")
    return (
        pack_u16_le(bmp_ids),
        pack_u16_le(supp_l1_ids),
        b"".join(l2_list),
        b"".join(leaf_list),
    )


def _escape_bytes(chunk):
    out = []
    for b in chunk:
        if 0x20 <= b <= 0x7E and b not in (0x22, 0x5C):
            out.append(chr(b))
        else:
            out.append(f"\\x{b:02x}")
    return "".join(out)


def mbt_bytes(name, data, max_line_chars=3000, parts_per_seg=16):
    """Emit a MoonBit `Bytes` constant with bounded line length and `///|` segments
    so neither the 65535-column limit nor `text_segment_excceed` can ever trigger."""
    # Partition `data` into byte slices whose escaped form is <= max_line_chars.
    slices = []
    cur = []
    cur_len = 0
    for b in data:
        if 0x20 <= b <= 0x7E and b not in (0x22, 0x5C):
            tok = chr(b)
        else:
            tok = f"\\x{b:02x}"
        if cur_len + len(tok) > max_line_chars and cur:
            slices.append("".join(cur))
            cur = [tok]
            cur_len = len(tok)
        else:
            cur.append(tok)
            cur_len += len(tok)
    if cur:
        slices.append("".join(cur))
    if not slices:
        return f'let {name} : Bytes = b""'
    if len(slices) == 1:
        return f'let {name} : Bytes = b"{slices[0]}"'
    lines = []
    seg_names = []
    for si in range(0, len(slices), parts_per_seg):
        seg = slices[si : si + parts_per_seg]
        sname = f"{name}_s{si // parts_per_seg}"
        seg_names.append(sname)
        body = "\n".join(f'  b"{s}",' for s in seg)
        lines.append(f"///|\nlet {sname} : Bytes = @trie.concat_bytes([\n{body}\n])")
    if len(seg_names) == 1:
        lines[-1] = lines[-1].replace(f"let {seg_names[0]} : Bytes =", f"let {name} : Bytes =", 1)
    else:
        lines.append(
            f"///|\nlet {name} : Bytes = @trie.concat_bytes([" + ", ".join(seg_names) + "])"
        )
    return "\n".join(lines)


def mbt_trie(prefix, values, default=0, width=1):
    """Emit `CodePointTrie` Bytes slabs and a raw trie binding `{prefix}_trie`."""
    bmp, l1, l2, data = build_trie(values, default=default, width=width)
    lines = [
        "///|",
        mbt_bytes(f"{prefix}_bmp", bmp),
        "///|",
        mbt_bytes(f"{prefix}_l1", l1),
        "///|",
        mbt_bytes(f"{prefix}_l2", l2),
        "///|",
        mbt_bytes(f"{prefix}_data", data),
        "///|",
        f"let {prefix}_trie : @trie.CodePointTrie[Int32] = @trie.CodePointTrie::raw({prefix}_bmp, {prefix}_l1, {prefix}_l2, {prefix}_data, {width})",
    ]
    total = len(bmp) + len(l1) + len(l2) + len(data)
    return "\n".join(lines), total
