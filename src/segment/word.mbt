///|
/// A Word_Break property value.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum Wb {
  Other
  CR
  LF
  Newline
  Extend
  ZWJ
  Format
  RegionalIndicator
  Katakana
  ALetter
  HebrewLetter
  MidLetter
  MidNumLet
  MidNum
  Numeric
  ExtendNumLet
  WSegSpace
  DoubleQuote
  SingleQuote
}

///|
pub extend Wb with Eq::{equal, not_equal}

///|
/// Writes the UCD short name of the Word_Break value.
pub impl Show for Wb with fn output(self, logger) {
  match self {
    Other => logger.write_string("Other")
    CR => logger.write_string("CR")
    LF => logger.write_string("LF")
    Newline => logger.write_string("Newline")
    Extend => logger.write_string("Extend")
    ZWJ => logger.write_string("ZWJ")
    Format => logger.write_string("Format")
    RegionalIndicator => logger.write_string("Regional_Indicator")
    Katakana => logger.write_string("Katakana")
    ALetter => logger.write_string("ALetter")
    HebrewLetter => logger.write_string("Hebrew_Letter")
    MidLetter => logger.write_string("MidLetter")
    MidNumLet => logger.write_string("MidNumLet")
    MidNum => logger.write_string("MidNum")
    Numeric => logger.write_string("Numeric")
    ExtendNumLet => logger.write_string("ExtendNumLet")
    WSegSpace => logger.write_string("WSegSpace")
    DoubleQuote => logger.write_string("Double_Quote")
    SingleQuote => logger.write_string("Single_Quote")
  }
}

///|
pub extend Wb with Show::{to_string, output}

///|
pub extend Wb with Debug::{to_repr}

///|
fn wb_of_code(code : Int32) -> Wb {
  match code {
    0 => Other
    1 => CR
    2 => LF
    3 => Newline
    4 => Extend
    5 => ZWJ
    6 => Format
    7 => RegionalIndicator
    8 => Katakana
    9 => ALetter
    10 => HebrewLetter
    11 => MidLetter
    12 => MidNumLet
    13 => MidNum
    14 => Numeric
    15 => ExtendNumLet
    16 => WSegSpace
    17 => DoubleQuote
    18 => SingleQuote
    _ => Other
  }
}

///|
/// The Word_Break property value of a character.
pub fn wb_property(ch : Char) -> Wb {
  wb_of_code(wb_lookup(ch.to_int()))
}

///|
let wb_cr : Int32 = 1

///|
let wb_lf : Int32 = 2

///|
let wb_newline : Int32 = 3

///|
let wb_extend : Int32 = 4

///|
let wb_zwj : Int32 = 5

///|
let wb_format : Int32 = 6

///|
let wb_ri : Int32 = 7

///|
let wb_katakana : Int32 = 8

///|
let wb_aletter : Int32 = 9

///|
let wb_hebrew : Int32 = 10

///|
let wb_midletter : Int32 = 11

///|
let wb_midnumlet : Int32 = 12

///|
let wb_midnum : Int32 = 13

///|
let wb_numeric : Int32 = 14

///|
let wb_extendnumlet : Int32 = 15

///|
let wb_wsegspace : Int32 = 16

///|
let wb_double_quote : Int32 = 17

///|
let wb_single_quote : Int32 = 18

///|
fn wb_lookup(cp : Int32) -> Int32 {
  wb_trie.get_raw(cp)
}

///|
fn wb_is_ah(p : Int32) -> Bool {
  p == wb_aletter || p == wb_hebrew
}

///|
fn wb_is_midq(p : Int32) -> Bool {
  p == wb_midletter || p == wb_midnumlet || p == wb_single_quote
}

///|
fn wb_is_midn(p : Int32) -> Bool {
  p == wb_midnum || p == wb_midnumlet || p == wb_single_quote
}

///|
fn wb_is_group(p : Int32) -> Bool {
  p == wb_aletter ||
  p == wb_hebrew ||
  p == wb_numeric ||
  p == wb_katakana ||
  p == wb_extendnumlet
}

///|
fn wb_is_letterish(p : Int32) -> Bool {
  p == wb_aletter || p == wb_hebrew || p == wb_numeric || p == wb_katakana
}

///|
fn wb_at(seq_prop : Array[Int32], k : Int32) -> Int32 {
  if k >= 0 && k < seq_prop.length() {
    seq_prop[k]
  } else {
    0
  }
}

///|
fn wb_break(
  pv : Array[Int32],
  ev : Array[Bool],
  seq_prop : Array[Int32],
  orig_to_seq : Array[Int32],
  g : Int32,
) -> Bool {
  let pl = pv[g]
  let pr = pv[g + 1]
  if pl == wb_cr && pr == wb_lf {
    return false
  }
  if pl == wb_newline || pl == wb_cr || pl == wb_lf {
    return true
  }
  if pr == wb_newline || pr == wb_cr || pr == wb_lf {
    return true
  }
  if pl == wb_zwj && ev[g + 1] {
    return false
  }
  if pl == wb_wsegspace && pr == wb_wsegspace {
    return false
  }
  if pr == wb_extend || pr == wb_format || pr == wb_zwj {
    return false
  }
  let j = orig_to_seq[g + 1]
  if j <= 0 {
    return true
  }
  let el = seq_prop[j - 1]
  let er = seq_prop[j]
  if wb_is_ah(el) && wb_is_ah(er) {
    return false
  }
  if wb_is_ah(el) && wb_is_midq(er) && wb_is_ah(wb_at(seq_prop, j + 1)) {
    return false
  }
  if wb_is_midq(el) && wb_is_ah(er) && j >= 2 && wb_is_ah(seq_prop[j - 2]) {
    return false
  }
  if el == wb_hebrew && er == wb_single_quote {
    return false
  }
  if el == wb_hebrew &&
    er == wb_double_quote &&
    wb_at(seq_prop, j + 1) == wb_hebrew {
    return false
  }
  if el == wb_double_quote &&
    er == wb_hebrew &&
    j >= 2 &&
    seq_prop[j - 2] == wb_hebrew {
    return false
  }
  if el == wb_numeric && er == wb_numeric {
    return false
  }
  if wb_is_ah(el) && er == wb_numeric {
    return false
  }
  if el == wb_numeric && wb_is_ah(er) {
    return false
  }
  if wb_is_midn(el) &&
    er == wb_numeric &&
    j >= 2 &&
    seq_prop[j - 2] == wb_numeric {
    return false
  }
  if el == wb_numeric && wb_is_midn(er) && wb_at(seq_prop, j + 1) == wb_numeric {
    return false
  }
  if el == wb_katakana && er == wb_katakana {
    return false
  }
  if wb_is_group(el) && er == wb_extendnumlet {
    return false
  }
  if el == wb_extendnumlet && wb_is_letterish(er) {
    return false
  }
  if el == wb_ri && er == wb_ri {
    let mut count = 0
    let mut k = j - 1
    while k >= 0 && seq_prop[k] == wb_ri {
      count += 1
      k -= 1
    }
    if count % 2 == 1 {
      return false
    }
  }
  true
}

///|
/// Word boundaries, following UAX #29.
pub fn word_boundaries(cps : Array[Int32]) -> Array[Bool] {
  let n = cps.length()
  let pv : Array[Int32] = []
  let ev : Array[Bool] = []
  let seq_prop : Array[Int32] = []
  let orig_to_seq : Array[Int32] = []
  for i = 0; i < n; i = i + 1 {
    let p = wb_lookup(cps[i])
    pv.push(p)
    ev.push(is_ext_pict(cps[i]))
    if p != wb_extend && p != wb_format && p != wb_zwj {
      orig_to_seq.push(seq_prop.length())
      seq_prop.push(p)
    } else {
      orig_to_seq.push(-1)
    }
  }
  let out : Array[Bool] = []
  for g = 0; g + 1 < n; g = g + 1 {
    out.push(wb_break(pv, ev, seq_prop, orig_to_seq, g))
  }
  out
}

///|
/// The words of a string.
pub fn words(s : StringView) -> Array[String] {
  let cps = cps_of(s)
  split_by(cps, word_boundaries(cps))
}

///|
/// Zero-copy iterator over UAX #29 word `StringView` slices of `s`.
pub fn words_iter(s : StringView) -> Iter[StringView] {
  iter_spans(s, word_boundaries)
}

///|
/// Zero-copy UAX #29 word slices filtered to keep only alphanumeric / letter /
/// numeric words (dropping pure whitespace and punctuation runs).
pub fn words_alnum(s : StringView) -> Array[StringView] {
  let out : Array[StringView] = []
  for w in words_iter(s) {
    let mut keep = false
    for ch in w {
      if @moonucd.has(ch, Alphabetic) || @moonucd.numeric(ch) is Some(_) {
        keep = true
        break
      }
    }
    if keep {
      out.push(w)
    }
  }
  out
}
