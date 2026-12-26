"""Write docs/api.html from each package's interface file and the `///`
comments in its sources, so the reference follows the code. Usage:
python scripts/gen_api.py, from the repository root."""
import html
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
PACKAGES = [
    ("moonucd", "src", "What a character is and how it changes case."),
    ("trie", "src/trie", "Three-stage shift `CodePointTrie` and front-coded `PrefixLexicon` over compact `Bytes` slabs."),
    ("age", "src/age", "The Unicode version that first assigned a code point."),
    ("block", "src/block", "The block a code point sits in, and the range of a block."),
    ("name", "src/name", "The name of a code point, and the code point a name names."),
    ("script", "src/script", "The script of a code point, and the scripts it is shared with."),
    ("normalize", "src/normalize", "The four normalization forms of UAX #15, combining classes and decompositions."),
    ("emoji", "src/emoji", "UTS #51 RGI emoji classification and sequence prefix matching."),
    ("width", "src/width", "East Asian Width and cluster/emoji-aware terminal cell width with ANSI stripping."),
    ("segment", "src/segment", "Grapheme clusters, words and sentences, by UAX #29."),
    ("linebreak", "src/linebreak", "UAX #14 line breaking with CSS Text Level 4 styles, open `Tailoring`, and `LineBreakStream`."),
    ("bidi", "src/bidi", "UAX #9 Bidirectional Algorithm with N0 paired brackets, `bmg` mirroring, and L1–L4 visual reordering."),
    ("ident", "src/ident", "UAX #31 fast identifier and pattern syntax checks (`XID_*`, `ID_*`, `Pattern_*`)."),
    ("security", "src/security", "UTS #39 confusables skeleton, 6-level restriction checks, and CVE-2021-42574 BiDi Trojan detection."),
    ("collate", "src/collate", "UTS #10 UCA DUCET binary-comparable `sort_key`, `compare_uca`, `u-kn` numeric sort, open `Tailoring` and `uca_find`."),
]
DECL = re.compile(
    r"^(?:pub(?:\((?:all|open)\))?\s+)?(?:(fn)(?:\[[^\]]*\])?|(let|struct|enum|suberror|trait|type))\s+([A-Za-z_]\w*(?:::[A-Za-z_]\w*)?)"
)
TRAIT_METHODS = re.compile(
    r"::(equal|not_equal|output|to_string|to_repr|hash|hash_combine|compare)\("
)


def sources(folder):
    for path in sorted((ROOT / folder).glob("*.mbt")):
        if not path.name.endswith("_test.mbt") and not path.name.endswith(".g.mbt"):
            yield path.read_text(encoding="utf-8").splitlines()


def docs_of(folder):
    """Doc comments by declared name, and inline `//` notes by `Enum.Variant`."""
    out = {}
    for lines in sources(folder):
        pending, owner = [], None
        for line in lines:
            stripped = line.strip()
            if stripped == "///|":
                pending = []
                continue
            if stripped.startswith("///"):
                pending.append(stripped[3:].strip())
                continue
            if stripped.startswith("#"):
                continue
            m = DECL.match(line)
            if m:
                kind = m.group(1) or m.group(2)
                name = m.group(3)
                if pending:
                    out[name] = "\n".join(pending)
                owner = name if kind == "enum" and line.rstrip().endswith("{") else None
                pending = []
                continue
            if owner:
                if line.startswith("}"):
                    owner = None
                else:
                    v = re.match(r"\s+([A-Z]\w*)\s*(?://\s*(.*))?$", line)
                    if v and v.group(2):
                        out[owner + "." + v.group(1)] = v.group(2)
            pending = []
    return out


def items_of(folder):
    """Declarations from the interface file, in the order it lists them."""
    lines = (ROOT / folder / "pkg.generated.mbti").read_text(encoding="utf-8").splitlines()
    items, block = [], None
    derives = []
    in_import = False
    for line in lines:
        if line == "import {":
            in_import = True
            continue
        if in_import:
            if line == "}":
                in_import = False
            continue
        m = re.match(r"#derive\((.*)\)$", line)
        if m:
            derives = [part.strip().split(".")[-1] for part in m.group(1).split(",")]
            continue
        if block is not None:
            if line.startswith("}"):
                items.append(block)
                block = None
            else:
                block["variants"].append(line.strip())
            continue
        m = re.match(r"pub(?:\((?:all|open)\))?\s+(enum|struct|suberror|trait)\s+(\w+)", line)
        if m:
            block = {
                "kind": m.group(1),
                "name": m.group(2),
                "sig": line.rstrip(" {"),
                "variants": [],
                "derives": derives,
            }
            derives = []
            if not line.rstrip().endswith("{"):
                items.append(block)
                block = None
            continue
        m = re.match(r"(?:pub\s+)?type\s+(\w+)", line)
        if m:
            items.append({"kind": "type", "name": m.group(1), "sig": line, "variants": [], "derives": derives})
            derives = []
            continue
        m = re.match(r"pub let (\w+)\s*:", line)
        if m:
            items.append({"kind": "let", "name": m.group(1), "sig": line})
            continue
        m = re.match(r"pub fn(?:\[[^\]]*\])?\s+(\w+)::(\w+)", line)
        if m:
            items.append({"kind": "method", "name": m.group(1) + "::" + m.group(2), "sig": line, "owner": m.group(1)})
            continue
        m = re.match(r"pub fn(?:\[[^\]]*\])?\s+(\w+)", line)
        if m:
            items.append({"kind": "fn", "name": m.group(1), "sig": line})
            continue
        m = re.match(r"pub impl (\w+) for (\w+)", line)
        if m:
            items.append({"kind": "impl", "name": m.group(1), "sig": line, "owner": m.group(2)})
            continue
        m = re.match(r"pub using\s+@\w+\s+\{type\s+(\w+)\}", line)
        if m:
            items.append({"kind": "type", "name": m.group(1), "sig": line, "variants": [], "derives": []})
    return items


FENCE = re.compile(r"```[^\n`]*\n(.*?)```", re.S)


def inline(text):
    if not text:
        return ""
    text = re.sub(r"`([^`]+)`", r"<code>\1</code>", html.escape(text, quote=False))
    return f"<p>{text}</p>"


def prose(text):
    if not text:
        return ""
    out, pos = [], 0
    for m in FENCE.finditer(text):
        out.append(inline(text[pos : m.start()].strip()))
        code = html.escape(m.group(1).strip("\n"), quote=False)
        out.append(f'<pre class="code">{code}</pre>')
        pos = m.end()
    out.append(inline(text[pos:].strip()))
    return "".join(part for part in out if part)


def sig(text):
    return f'<pre class="sig">{html.escape(text.strip(), quote=False)}</pre>'


def anchor(pkg, name):
    return f"{pkg}-{name}".replace("::", "-").lower()


def declared(folder):
    names, impls = set(), set()
    for line in (ROOT / folder / "pkg.generated.mbti").read_text(encoding="utf-8").splitlines():
        m = re.match(
            r"pub(?:\(all\)|\(open\))?\s+(?:fn(?:\[[^\]]*\])?|let|struct|enum|suberror|trait|type|typealias)\s+([A-Za-z_]\w*(?:::[A-Za-z_]\w*)?)",
            line,
        )
        if m:
            names.add(m.group(1))
        m = re.match(r"^type\s+([A-Za-z_]\w*)", line)
        if m:
            names.add(m.group(1))
        m = re.match(r"pub impl \w+ for (\w+)", line)
        if m:
            impls.add(m.group(1))
    return names, impls


def render():
    nav, body = [], []
    for pkg, folder, intro in PACKAGES:
        docs, items = docs_of(folder), items_of(folder)
        declared_names, impls_rendered = declared(folder)
        route = "moonbitstack/moonucd" if pkg == "moonucd" else f"moonbitstack/moonucd/{pkg}"
        types = [i for i in items if i["kind"] in ("enum", "struct", "suberror", "trait", "type")]
        fns = [i for i in items if i["kind"] in ("fn", "let")]
        methods, impls = {}, {}
        for i in items:
            if i["kind"] == "method" and not TRAIT_METHODS.search(i["sig"]):
                methods.setdefault(i["owner"], []).append(i)
            if i["kind"] == "impl":
                impls.setdefault(i["owner"], []).append(i["name"])
        nav.append(f'<li><a href="#{anchor(pkg, "top")}">{pkg}</a><ol class="sub">')
        nav += [f'<li><a href="#{anchor(pkg, i["name"])}">{i["name"]}</a></li>' for i in fns + types]
        nav.append("</ol></li>")
        body.append(f'<section id="{anchor(pkg, "top")}">')
        body.append(f'<div class="band-head"><h2>{pkg}</h2><span class="route">{route}</span></div>')
        body.append(prose(intro))
        for f in fns:
            body.append(f'<div class="entry" id="{anchor(pkg, f["name"])}">')
            body.append(f'<h3><span class="kind">{f["kind"]}</span>{f["name"]}</h3>')
            body.append(sig(f["sig"]) + prose(docs.get(f["name"], "")) + "</div>")
        for t in types:
            body.append(f'<div class="entry" id="{anchor(pkg, t["name"])}">')
            body.append(f'<h3><span class="kind">{t["kind"]}</span>{t["name"]}</h3>')
            body.append(prose(docs.get(t["name"], "")))
            body.append(sig(t["sig"] + (" {" if t["variants"] else "")))
            if t["variants"]:
                chips = []
                for v in t["variants"]:
                    note = docs.get(f'{t["name"]}.{v}', "")
                    chips.append(f"<li>{html.escape(v)}" + (f"<small>{html.escape(note)}</small>" if note else "") + "</li>")
                body.append(f'<ul class="variants">{"".join(chips)}</ul>')
            traits = []
            if impls.get(t["name"]):
                traits.append("implements " + ", ".join(f"`{n}`" for n in impls[t["name"]]))
            if t.get("derives"):
                traits.append("derives " + ", ".join(f"`{n}`" for n in t["derives"]))
            if traits:
                body.append(prose("The type " + ", and ".join(traits) + "."))
            for m in methods.get(t["name"], []):
                body.append(f'<div class="member" id="{anchor(pkg, m["name"])}">{sig(m["sig"])}{prose(docs.get(m["name"], ""))}</div>')
            body.append("</div>")
        body.append("</section>")

        shown = {f["name"] for f in fns} | {t["name"] for t in types}
        shown |= {m["name"] for group in methods.values() for m in group}
        shown |= impls_rendered
        shown_types = {t["name"] for t in types}
        missing = sorted(
            name for name in declared_names
            if name not in shown and name.split("::")[0] not in shown_types
        )
        if missing:
            raise SystemExit(f"{pkg}: the reference leaves out {', '.join(missing)}")
    page = (ROOT / "docs" / "api.template.html").read_text(encoding="utf-8")
    page = page.replace("<!-- nav -->", "\n".join(nav)).replace("<!-- body -->", "\n".join(body))
    (ROOT / "docs" / "api.html").write_text(page, encoding="utf-8", newline="\n")


render()
