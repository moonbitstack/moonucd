<div align="center">

<h1>moonucd</h1>

<p><b>The Unicode Character Database for MoonBit.</b><br>
Compact three-stage <code>CodePointTrie</code> tables, UAX #44 properties &amp; locale casing, UAX #15 normalization &amp; streaming,
UTS #51 RGI emoji &amp; cluster terminal width, UAX #29/UAX #14 zero-copy &amp; streaming segmentation, UAX #9 BiDi,
UAX #31 identifiers, UTS #39 security, and UTS #10 UCA collation, for every code point of Unicode 17.0.0.</p>

<p>
<a href="https://moonbitstack.github.io/moonucd/">Home</a> ·
<a href="https://moonbitstack.github.io/moonucd/guide.html">Guide</a> ·
<a href="https://moonbitstack.github.io/moonucd/api.html">API</a> ·
<a href="https://mooncakes.io/docs/moonbitstack/moonucd">mooncakes</a>
</p>

</div>

```
moon add moonbitstack/moonucd
```

```moonbit
assert_eq(@moonucd.category('ǅ'), @moonucd.Lt)
assert_eq(@moonucd.upper("straße"), "STRASSE")
assert_true(@moonucd.caseless_eq("Straße", "STRASSE"))
assert_eq(@name.name('中'), Some("CJK UNIFIED IDEOGRAPH-4E2D"))
assert_eq(@width.text_width("Hello 世界 👨‍👩‍👧‍👦"), 13)
assert_eq(@segment.grapheme_clusters("🇨🇳e\u{301}!"), ["🇨🇳", "e\u{301}", "!"])
assert_eq(@linebreak.linebreaks("The quick 中文 fox"), [
  "The ", "quick ", "中", "文 ", "fox",
])
```

## Packages

The root package holds general character properties, case mappings, and `@moonknob` configuration presets. Each subpackage carries its own compact `Bytes`-backed `CodePointTrie` tables so programs link only the packages they import.

<table>
<tr><th>Import</th><th>Answers</th><th>Main calls</th></tr>
<tr><td><code>moonbitstack/moonucd</code></td><td>categories, bidi class, numeric values, 50+ binary properties, full/simple/locale casing, <code>@moonknob</code> configs</td><td><code>category</code> <code>bidi</code> <code>numeric</code> <code>numeric_value</code> <code>has</code> <code>Property::of</code> <code>upper</code> <code>lower</code> <code>title</code> <code>fold</code> <code>upper_with</code> <code>lower_with</code> <code>title_with</code> <code>caseless_eq</code> <code>fold_orbit</code> <code>ranges</code></td></tr>
<tr><td><code>…/moonucd/trie</code></td><td>compact 3-stage shift <code>CodePointTrie[T]</code> and front-coded <code>PrefixLexicon</code></td><td><code>CodePointTrie::raw</code> <code>CodePointTrie::new</code> <code>PrefixLexicon::new</code> <code>decode_ranges</code></td></tr>
<tr><td><code>…/moonucd/age</code></td><td>the version that first assigned a code point</td><td><code>age</code></td></tr>
<tr><td><code>…/moonucd/block</code></td><td>the block of a code point, the range of a block (LM3)</td><td><code>block</code> <code>range</code></td></tr>
<tr><td><code>…/moonucd/name</code></td><td>character name (NR1/NR2 + front-coded lexicon) and LM2 lookup</td><td><code>name</code> <code>lookup</code></td></tr>
<tr><td><code>…/moonucd/script</code></td><td>script, <code>Script_Extensions</code>, <code>Script::of</code>, ranges</td><td><code>script</code> <code>extensions</code> <code>Script::of</code> <code>Script::ranges</code> <code>Script::extended_ranges</code></td></tr>
<tr><td><code>…/moonucd/normalize</code></td><td>UAX #15 NFC/NFD/NFKC/NFKD, <code>QuickCheck</code>, streaming <code>Normalizer</code>, <code>stream_safe</code></td><td><code>normalize</code> <code>quick_check</code> <code>is_normalized</code> <code>Normalizer</code> <code>normalize_iter</code> <code>stream_safe</code> <code>combining</code> <code>decomposition</code></td></tr>
<tr><td><code>…/moonucd/emoji</code></td><td>UTS #51 RGI emoji sequence classification and prefix match</td><td><code>classify_emoji</code> <code>is_rgi_emoji</code> <code>emoji_prefix</code></td></tr>
<tr><td><code>…/moonucd/width</code></td><td>East Asian Width, <code>wcwidth</code>, cluster/emoji terminal width, ANSI stripping</td><td><code>width</code> <code>text_width</code> <code>text_width_with</code> <code>east_asian_width</code></td></tr>
<tr><td><code>…/moonucd/segment</code></td><td>UAX #29 graphemes, words, sentences, zero-copy iterators and chunk streams</td><td><code>grapheme_clusters</code> <code>graphemes_iter</code> <code>words</code> <code>words_iter</code> <code>words_alnum</code> <code>sentences</code> <code>sentences_iter</code> <code>grapheme_at</code> <code>word_at</code> <code>sentence_at</code> <code>prev_grapheme_boundary</code> <code>GraphemeStream</code> <code>WordStream</code> <code>SentenceStream</code></td></tr>
<tr><td><code>…/moonucd/linebreak</code></td><td>UAX #14 line breaks, CSS Text Level 4 styles, open <code>Tailoring</code>, chunk stream</td><td><code>linebreaks</code> <code>breaks</code> <code>breaks_iter</code> <code>breaks_with</code> <code>lb_property</code> <code>LineBreakStream</code> <code>Tailoring</code></td></tr>
<tr><td><code>…/moonucd/bidi</code></td><td>UAX #9 Bidirectional Algorithm, N0 paired brackets, <code>bmg</code>, L1–L4 visual reorder</td><td><code>BidiInfo::analyze</code> <code>BidiInfo::levels</code> <code>BidiInfo::reorder_line</code> <code>bmg</code> <code>analyze_classes</code></td></tr>
<tr><td><code>…/moonucd/ident</code></td><td>UAX #31 fast ASCII/trie identifier and pattern syntax checks</td><td><code>is_xid_start</code> <code>is_xid_continue</code> <code>is_id_start</code> <code>is_id_continue</code> <code>is_pattern_syntax</code> <code>is_pattern_whitespace</code> <code>is_valid_ident</code></td></tr>
<tr><td><code>…/moonucd/security</code></td><td>UTS #39 confusables skeleton, 6-level restriction, CVE-2021-42574 Trojan Source scan</td><td><code>skeleton</code> <code>are_confusable</code> <code>identifier_status</code> <code>identifier_type</code> <code>check_restriction</code> <code>check_mixed_script</code> <code>detect_bidi_trojan</code> <code>check_security</code></td></tr>
<tr><td><code>…/moonucd/collate</code></td><td>UTS #10 UCA DUCET binary-comparable sort keys, <code>u-kn</code> numeric, open <code>Tailoring</code>, fuzzy search</td><td><code>sort_key</code> <code>compare_uca</code> <code>uca_find</code> <code>Tailoring</code></td></tr>
</table>

Every function is pure and runs on native, wasm, wasm-gc and js. Offsets into strings are UTF-16 code units, the index MoonBit strings use.

## A few more

```moonbit
assert_true(@moonucd.has('_', XidContinue))
assert_eq(@moonucd.Property::of("WSpace"), Some(@moonucd.WhiteSpace))
assert_eq(@moonucd.lower("ΣΟΦΟΣ ΣΟΦΟΣ"), "σοφος σοφος")
assert_eq(@moonucd.upper_with(Turkic, "istanbul"), "\u{0130}STANBUL")
assert_eq(@moonucd.title_with(Dutch, "ijsland"), "IJsland")
assert_eq(@moonucd.numeric_value('½'), Some(0.5))
assert_eq(@moonucd.numeric_value('五'), Some(5))
assert_eq(@age.age('€'), Some((2, 1)))
assert_eq(@block.range("Greek"), Some(('\u{370}', '\u{3FF}')))
assert_eq(@name.lookup("copyright sign"), Some('©'))
assert_eq(@script.extensions('ー'), [@script.Hiragana, @script.Katakana])
assert_eq(@normalize.quick_check(NFC, "hello"), @normalize.Yes)
assert_eq(@normalize.normalize(NFKC, "ｈｅｌｌｏ"), "hello")
assert_eq(@emoji.classify_emoji("👨‍👩‍👧‍👦"), Some(@emoji.ZwjSeq))
assert_eq(@width.width('α', ambiguous=2), 2)
assert_eq(@segment.word_at("hello, world", 9), (7, 12))
assert_eq(@linebreak.breaks("one two\nthree"), [(4, false), (8, true)])
assert_eq(@bidi.bmg('('), Some(')'))
assert_true(@ident.is_valid_ident("变量名"))
assert_true(@security.are_confusable("p\u{0430}ypal", "paypal"))
assert_eq(@security.detect_bidi_trojan("if (\u{202E}admin)"), [4])
assert_true(@collate.compare_uca("v2", "v10", numeric=true) < 0)
assert_eq(
  @collate.uca_find("Hello Café World", "cafe", strength=Primary),
  Some((6, 10)),
)
```

The [guide](https://moonbitstack.github.io/moonucd/guide.html) walks through every package; the [API reference](https://moonbitstack.github.io/moonucd/api.html) lists every function and type.

## Ranges and simple folding

A set of characters is easier to work with as intervals than as a predicate: a pattern engine, a
tokenizer or a character map all keep `(start, end)` pairs. Every category, every binary property
and every script answers with its ranges — closed, ascending, neighbours already joined, so two
sets meet by walking them once.

```moonbit
assert_eq(@moonucd.Nd.ranges()[0], (0x30, 0x39))
assert_eq(@moonucd.Dash.ranges().length(), 24)
assert_eq(@moonucd.simple_fold('ς'), 'σ')
assert_eq(@moonucd.fold_orbit('K'), ['K', 'k', '\u{212A}'])
assert_eq(@script.Greek.ranges()[0], (0x370, 0x373))
assert_eq(@script.Katakana.extended_ranges().length(), 22)
```

## Examples

| Example | Shows |
|:--:|:--|
| `01-tour` | category, numeric type, binary properties, case, ranges |
| `02-scripts` | `script`, `extensions`, `Script::of` |
| `03-width` | `width`, `east_asian_width`, `text_width` |
| `04-normalize` | `normalize`, `is_normalized`, `decomposition` |
| `05-segment` | `grapheme_clusters`, `words`, `sentences` |
| `06-linebreak` | `linebreaks`, `lb_property` |
| `07-terminal` | wrapping and truncating text by terminal cells |

```
moon run src/examples/07-terminal
```

## Conformance

The algorithms are replayed against the official Unicode 17.0.0 test suites on every build, backed by 6 Z3 formal invariants in `src/laws` (`moon prove src/laws`).

<!-- conformance -->
| File | Cases |
|:--|--:|
| `GraphemeBreakTest.txt` | 766 |
| `SentenceBreakTest.txt` | 512 |
| `WordBreakTest.txt` | 1,944 |
| `LineBreakTest.txt` | 19,338 |
| `NormalizationTest.txt` | 20,034 |
| `emoji-test.txt` | 3,944 |
| `BidiCharacterTest.txt` | 91,707 |
| `BidiTest.txt` | 490,846 |
| `CollationTest_NON_IGNORABLE_SHORT.txt` | 208,070 |
| `CollationTest_SHIFTED_SHORT.txt` | 229,860 |
<!-- /conformance -->

The properties with no test file of their own — the block, the script, the
numeric values, the case forms — are compared code point by code point with two
independent implementations of the same Unicode version, all 1,112,064 of them (`src/tools/dump`).

## Tables

Every table is generated from the Unicode Character Database by the scripts in `scripts/tables` into compact `Bytes`-slab `data.g.mbt` files. Every package reports the version in `version()`, and a new Unicode version is a regeneration that leaves the interfaces as they are.

## Licence

Apache-2.0.
