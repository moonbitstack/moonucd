///|
/// A Sentence_Break property value.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum Sb {
  Other
  CR
  LF
  Sep
  Extend
  Format
  Sp
  Lower
  Upper
  OLetter
  Numeric
  ATerm
  STerm
  SContinue
  Close
}

///|
pub extend Sb with Eq::{equal, not_equal}

///|
/// Writes the UCD short name of the Sentence_Break value.
pub impl Show for Sb with fn output(self, logger) {
  match self {
    Other => logger.write_string("Other")
    CR => logger.write_string("CR")
    LF => logger.write_string("LF")
    Sep => logger.write_string("Sep")
    Extend => logger.write_string("Extend")
    Format => logger.write_string("Format")
    Sp => logger.write_string("Sp")
    Lower => logger.write_string("Lower")
    Upper => logger.write_string("Upper")
    OLetter => logger.write_string("OLetter")
    Numeric => logger.write_string("Numeric")
    ATerm => logger.write_string("ATerm")
    STerm => logger.write_string("STerm")
    SContinue => logger.write_string("SContinue")
    Close => logger.write_string("Close")
  }
}

///|
pub extend Sb with Show::{to_string, output}

///|
pub extend Sb with Debug::{to_repr}

///|
fn sb_of_code(code : Int32) -> Sb {
  match code {
    0 => Other
    1 => CR
    2 => LF
    3 => Sep
    4 => Extend
    5 => Format
    6 => Sp
    7 => Lower
    8 => Upper
    9 => OLetter
    10 => Numeric
    11 => ATerm
    12 => STerm
    13 => SContinue
    14 => Close
    _ => Other
  }
}

///|
/// The Sentence_Break property value of a character.
pub fn sb_property(ch : Char) -> Sb {
  sb_of_code(sb_lookup(ch.to_int()))
}

///|
let sb_cr : Int32 = 1

///|
let sb_lf : Int32 = 2

///|
let sb_sep : Int32 = 3

///|
let sb_extend : Int32 = 4

///|
let sb_format : Int32 = 5

///|
let sb_sp : Int32 = 6

///|
let sb_lower : Int32 = 7

///|
let sb_upper : Int32 = 8

///|
let sb_oletter : Int32 = 9

///|
let sb_numeric : Int32 = 10

///|
let sb_aterm : Int32 = 11

///|
let sb_sterm : Int32 = 12

///|
let sb_scontinue : Int32 = 13

///|
let sb_close : Int32 = 14

///|
fn sb_lookup(cp : Int32) -> Int32 {
  sb_trie.get_raw(cp)
}

///|
fn sb_term_index(seq_prop : Array[Int32], j : Int32) -> Int32 {
  let mut k = j - 1
  while k >= 0 && seq_prop[k] == sb_sp {
    k -= 1
  }
  while k >= 0 && seq_prop[k] == sb_close {
    k -= 1
  }
  if k >= 0 && (seq_prop[k] == sb_sterm || seq_prop[k] == sb_aterm) {
    k
  } else {
    -1
  }
}

///|
fn sb_term_index_close(seq_prop : Array[Int32], j : Int32) -> Int32 {
  let mut k = j - 1
  while k >= 0 && seq_prop[k] == sb_close {
    k -= 1
  }
  if k >= 0 && (seq_prop[k] == sb_sterm || seq_prop[k] == sb_aterm) {
    k
  } else {
    -1
  }
}

///|
fn sb_break(
  pv : Array[Int32],
  seq_prop : Array[Int32],
  orig_to_seq : Array[Int32],
  g : Int32,
) -> Bool {
  let pl = pv[g]
  let pr = pv[g + 1]
  if pl == sb_cr && pr == sb_lf {
    return false
  }
  if pl == sb_sep || pl == sb_cr || pl == sb_lf {
    return true
  }
  if pr == sb_extend || pr == sb_format {
    return false
  }
  let j = orig_to_seq[g + 1]
  if j <= 0 {
    return false
  }
  let el = seq_prop[j - 1]
  let er = seq_prop[j]
  if el == sb_aterm && er == sb_numeric {
    return false
  }
  if el == sb_aterm &&
    er == sb_upper &&
    j >= 2 &&
    (seq_prop[j - 2] == sb_upper || seq_prop[j - 2] == sb_lower) {
    return false
  }
  let ti = sb_term_index(seq_prop, j)
  if ti >= 0 {
    let term_prop = seq_prop[ti]
    if term_prop == sb_aterm {
      let mut m = j
      let mut scanning = true
      while scanning && m < seq_prop.length() {
        let p = seq_prop[m]
        if p == sb_oletter ||
          p == sb_upper ||
          p == sb_lower ||
          p == sb_sep ||
          p == sb_cr ||
          p == sb_lf ||
          p == sb_sterm ||
          p == sb_aterm {
          scanning = false
        } else {
          m += 1
        }
      }
      if m < seq_prop.length() && seq_prop[m] == sb_lower {
        return false
      }
    }
    if er == sb_scontinue || er == sb_sterm || er == sb_aterm {
      return false
    }
    if sb_term_index_close(seq_prop, j) >= 0 &&
      (
        er == sb_close ||
        er == sb_sp ||
        er == sb_sep ||
        er == sb_cr ||
        er == sb_lf
      ) {
      return false
    }
    if er == sb_sp || er == sb_sep || er == sb_cr || er == sb_lf {
      return false
    }
    return true
  }
  false
}

///|
/// Sentence boundaries, following UAX #29.
pub fn sentence_boundaries(cps : Array[Int32]) -> Array[Bool] {
  let n = cps.length()
  let pv : Array[Int32] = []
  let seq_prop : Array[Int32] = []
  let orig_to_seq : Array[Int32] = []
  for i = 0; i < n; i = i + 1 {
    let p = sb_lookup(cps[i])
    pv.push(p)
    if p != sb_extend && p != sb_format {
      orig_to_seq.push(seq_prop.length())
      seq_prop.push(p)
    } else {
      orig_to_seq.push(-1)
    }
  }
  let out : Array[Bool] = []
  for g = 0; g + 1 < n; g = g + 1 {
    out.push(sb_break(pv, seq_prop, orig_to_seq, g))
  }
  out
}

///|
/// The sentences of a string.
pub fn sentences(s : StringView) -> Array[String] {
  let cps = cps_of(s)
  split_by(cps, sentence_boundaries(cps))
}

///|
/// Zero-copy iterator over UAX #29 sentence `StringView` slices of `s`.
pub fn sentences_iter(s : StringView) -> Iter[StringView] {
  iter_spans(s, sentence_boundaries)
}
