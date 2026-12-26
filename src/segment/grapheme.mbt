///|
/// The version of the Unicode Character Database the tables come from.
pub fn version() -> String {
  ucd_version
}

///|
/// A Grapheme_Cluster_Break property value.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum Gcb {
  Other
  CR
  LF
  Control
  Extend
  ZWJ
  RegionalIndicator
  Prepend
  SpacingMark
  L
  V
  T
  LV
  LVT
}

///|
pub extend Gcb with Eq::{equal, not_equal}

///|
/// Writes the UCD short name of the Grapheme_Cluster_Break value.
pub impl Show for Gcb with fn output(self, logger) {
  match self {
    Other => logger.write_string("Other")
    CR => logger.write_string("CR")
    LF => logger.write_string("LF")
    Control => logger.write_string("Control")
    Extend => logger.write_string("Extend")
    ZWJ => logger.write_string("ZWJ")
    RegionalIndicator => logger.write_string("Regional_Indicator")
    Prepend => logger.write_string("Prepend")
    SpacingMark => logger.write_string("SpacingMark")
    L => logger.write_string("L")
    V => logger.write_string("V")
    T => logger.write_string("T")
    LV => logger.write_string("LV")
    LVT => logger.write_string("LVT")
  }
}

///|
pub extend Gcb with Show::{to_string, output}

///|
pub extend Gcb with Debug::{to_repr}

///|
fn gcb_of_code(code : Int32) -> Gcb {
  match code {
    0 => Other
    1 => CR
    2 => LF
    3 => Control
    4 => Extend
    5 => ZWJ
    6 => RegionalIndicator
    7 => Prepend
    8 => SpacingMark
    9 => L
    10 => V
    11 => T
    12 => LV
    13 => LVT
    _ => Other
  }
}

///|
/// The Grapheme_Cluster_Break property value of a character.
pub fn gcb_property(ch : Char) -> Gcb {
  gcb_of_code(gcb_lookup(ch.to_int()))
}

///|
let gcb_cr : Int32 = 1

///|
let gcb_lf : Int32 = 2

///|
let gcb_control : Int32 = 3

///|
let gcb_extend : Int32 = 4

///|
let gcb_zwj : Int32 = 5

///|
let gcb_ri : Int32 = 6

///|
let gcb_prepend : Int32 = 7

///|
let gcb_spacingmark : Int32 = 8

///|
let gcb_l : Int32 = 9

///|
let gcb_v : Int32 = 10

///|
let gcb_t : Int32 = 11

///|
let gcb_lv : Int32 = 12

///|
let gcb_lvt : Int32 = 13

///|
let incb_consonant : Int32 = 1

///|
let incb_extend : Int32 = 2

///|
let incb_linker : Int32 = 3

///|
fn gcb_lookup(cp : Int32) -> Int32 {
  gcb_trie.get_raw(cp) & 0x0F
}

///|
fn is_ext_pict(cp : Int32) -> Bool {
  ((gcb_trie.get_raw(cp) >> 6) & 1) != 0
}

///|
fn gcb_gb9c(iv : Array[Int32], g : Int32) -> Bool? {
  if iv[g + 1] != incb_consonant {
    None
  } else {
    let mut j = g
    let mut seen_linker = false
    let mut scanning = true
    while scanning && j >= 0 {
      let p = iv[j]
      if p == incb_linker {
        seen_linker = true
        j -= 1
      } else if p == incb_extend {
        j -= 1
      } else {
        scanning = false
      }
    }
    if j >= 0 && iv[j] == incb_consonant && seen_linker {
      Some(false)
    } else {
      None
    }
  }
}

///|
fn gcb_gb11_left(pv : Array[Int32], ev : Array[Bool], g : Int32) -> Bool {
  if g < 1 || pv[g] != gcb_zwj {
    false
  } else {
    let mut j = g - 1
    while j >= 0 && pv[j] == gcb_extend {
      j -= 1
    }
    j >= 0 && ev[j]
  }
}

///|
fn gcb_ri_pair(pv : Array[Int32], g : Int32) -> Bool? {
  if pv[g] != gcb_ri || pv[g + 1] != gcb_ri {
    None
  } else {
    let mut count = 0
    let mut k = g
    while k >= 0 && pv[k] == gcb_ri {
      count += 1
      k -= 1
    }
    if count % 2 == 1 {
      Some(false)
    } else {
      None
    }
  }
}

///|
fn gcb_break(
  pv : Array[Int32],
  iv : Array[Int32],
  ev : Array[Bool],
  g : Int32,
) -> Bool {
  let pl = pv[g]
  let pr = pv[g + 1]
  if pl == gcb_cr && pr == gcb_lf {
    return false
  }
  if pl == gcb_control || pl == gcb_cr || pl == gcb_lf {
    return true
  }
  if pr == gcb_control || pr == gcb_cr || pr == gcb_lf {
    return true
  }
  if pl == gcb_l &&
    (pr == gcb_l || pr == gcb_v || pr == gcb_lv || pr == gcb_lvt) {
    return false
  }
  if (pl == gcb_lv || pl == gcb_v) && (pr == gcb_v || pr == gcb_t) {
    return false
  }
  if (pl == gcb_lvt || pl == gcb_t) && pr == gcb_t {
    return false
  }
  if pr == gcb_extend || pr == gcb_zwj {
    return false
  }
  if pr == gcb_spacingmark {
    return false
  }
  if pl == gcb_prepend {
    return false
  }
  match gcb_gb9c(iv, g) {
    Some(v) => return v
    None => ()
  }
  if ev[g + 1] && gcb_gb11_left(pv, ev, g) {
    return false
  }
  match gcb_ri_pair(pv, g) {
    Some(v) => return v
    None => ()
  }
  true
}

///|
/// Grapheme cluster boundaries: `result[i]` is true when a boundary falls
/// between `cps[i]` and `cps[i + 1]`, following UAX #29.
pub fn grapheme_boundaries(cps : Array[Int32]) -> Array[Bool] {
  let pv : Array[Int32] = []
  let iv : Array[Int32] = []
  let ev : Array[Bool] = []
  for i = 0; i < cps.length(); i = i + 1 {
    let packed = gcb_trie.get_raw(cps[i])
    pv.push(packed & 0x0F)
    iv.push((packed >> 4) & 0x03)
    ev.push(((packed >> 6) & 1) != 0)
  }
  let out : Array[Bool] = []
  for g = 0; g + 1 < cps.length(); g = g + 1 {
    out.push(gcb_break(pv, iv, ev, g))
  }
  out
}

///|
/// The extended grapheme clusters of a string.
pub fn grapheme_clusters(s : StringView) -> Array[String] {
  let cps = cps_of(s)
  split_by(cps, grapheme_boundaries(cps))
}

///|
/// Zero-copy iterator over extended grapheme cluster `StringView` slices of `s`.
pub fn graphemes_iter(s : StringView) -> Iter[StringView] {
  iter_spans(s, grapheme_boundaries)
}

///|
/// Reverse grapheme cursor: returns the UTF-16 offset of the previous grapheme
/// cluster boundary strictly before `at`, or `None` when `at <= 0` or `s` is
/// empty.
pub fn prev_grapheme_boundary(s : StringView, at : Int32) -> Int32? {
  if at <= 0 || s.length() == 0 {
    return None
  }
  let target = if at > s.length() { s.length() } else { at }
  let (cps, offsets) = cps_and_offsets(s)
  let breaks = grapheme_boundaries(cps)
  let mut last_boundary : Int32 = 0
  for i in 0..<cps.length() {
    if i + 1 < cps.length() && breaks[i] {
      let b = offsets[i + 1]
      if b < target {
        last_boundary = b
      } else {
        break
      }
    }
  }
  Some(last_boundary)
}
