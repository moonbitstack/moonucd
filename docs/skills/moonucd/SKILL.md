---
name: moonucd
description: "Answer Unicode questions in MoonBit with moonbitstack/moonucd on Unicode 17.0.0: compact CodePointTrie tables, general category and binary properties, locale-aware case mapping and zero-alloc caseless equality, names, ages, blocks, scripts, UAX #15 normalization with QuickCheck and stream_safe, UTS #51 RGI emoji, cluster-aware terminal width with ANSI stripping, UAX #29/UAX #14 zero-copy and chunk-streaming segmentation/line breaking, UAX #9 BiDi, UAX #31 identifiers, UTS #39 confusables/Trojan Source security, and UTS #10 UCA collation. Use when comparing, normalizing, measuring, segmenting, reordering, validating identifiers/security, or sorting Unicode text."
---

# moonucd

```bash
moon add moonbitstack/moonucd
```

Each package carries its own compact `CodePointTrie` tables, so import only what you use:

```moonbit
// moon.pkg
import {
  "moonbitstack/moonucd",           // categories, properties, case, @moonknob configs
  "moonbitstack/moonucd/normalize", // NFC, NFD, NFKC, NFKD, QuickCheck, Normalizer, stream_safe
  "moonbitstack/moonucd/emoji",     // UTS #51 RGI emoji classification
  "moonbitstack/moonucd/width",     // terminal cells & ANSI-aware text_width_with
  "moonbitstack/moonucd/segment",   // graphemes, words, sentences + streams
  "moonbitstack/moonucd/linebreak", // UAX #14 line breaks, CSS styles, Tailoring, stream
  "moonbitstack/moonucd/bidi",      // UAX #9 BiDi levels, bmg, reorder_line
  "moonbitstack/moonucd/ident",     // UAX #31 fast XID/ID/Pattern checks
  "moonbitstack/moonucd/security",  // UTS #39 skeleton, restriction levels, Trojan Source
  "moonbitstack/moonucd/collate",   // UTS #10 DUCET sort_key, compare_uca, uca_find
}
```

The other packages are `trie`, `age`, `block`, `name`, `script`, and `laws`.

## Compare without case and locale casing

```moonbit
fn same_ignoring_case(a : StringView, b : StringView) -> Bool {
  @moonucd.caseless_eq(a, b) // zero-allocation full case folding: "Straße" == "STRASSE"
}

fn turkish_upper(s : StringView) -> String {
  @moonucd.upper_with(Turkic, s) // "istanbul" -> "İSTANBUL"
}
```

## Normalise, QuickCheck and stream-safe text

```moonbit
fn canonical(text : StringView) -> String {
  match @normalize.quick_check(NFC, text) {
    Yes => text.to_owned()
    _ => @normalize.normalize(NFC, @normalize.stream_safe(text))
  }
}
```

## Fit text into terminal cells (cluster + ANSI aware)

```moonbit
fn cut_to(text : StringView, cells : Int32) -> String {
  let out = StringBuilder()
  let mut used = 0
  for cluster in @segment.graphemes_iter(text) {
    let w = @width.text_width_with(cluster, strip_ansi=true).max(0)
    if used + w > cells {
      break
    }
    out.write_string(cluster.to_owned())
    used = used + w
  }
  out.to_string()
}
```

## BiDi reordering, UAX #31 identifiers, UTS #39 security, and UTS #10 collation

```moonbit
fn visual_line(text : StringView) -> String {
  @bidi.BidiInfo::analyze(text).reorder_line().0
}

fn safe_ident(name : StringView) -> Bool {
  @ident.is_valid_ident(name, profile=NfkcClosed) &&
  @security.check_security(name, level=ModeratelyRestrictive)
}

fn natural_compare(a : StringView, b : StringView) -> Int32 {
  @collate.compare_uca(a, b, numeric=true)
}
```

## Things that catch people out

- Offsets into strings are UTF-16 code units, the index MoonBit strings use: `word_at`, `grapheme_at`, `sentence_at`, `breaks`, `detect_bidi_trojan`, `uca_find`, and all `*Stream::feed` methods answer in them.
- `Bytes::lexical_compare(@collate.sort_key(a), @collate.sort_key(b)) == @collate.compare_uca(a, b)` (note that MoonBit's `Bytes::compare` is shortlex, while `Bytes::lexical_compare` is lexicographic).
- `width` answers -1 for a control character and 0 for a combining mark; use `text_width` / `text_width_with` for cluster-aware emoji/VS15/VS16/ANSI width.
- `WidthConfig`, `LineBreakConfig`, `CollateConfig`, and `SecurityConfig` follow `@moonknob.Merge` (`Preset < Config < Flat`, with `wins~` and `clash~`).
