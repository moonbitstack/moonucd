///|
/// The version of the Unicode Character Database the width data comes from.
pub fn version() -> String {
  ucd_version
}

///|
/// The East Asian Width of `ch`, the UCD `ea` property: a code point is Wide
/// (W) or Fullwidth (F) in two cells, Narrow (Na) or Halfwidth (H) in one,
/// Ambiguous (A) depends on context, and Neutral (N) defaults to one. Unassigned
/// code points and surrogates are Neutral.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum Eaw {
  A // Ambiguous
  F // Fullwidth
  H // Halfwidth
  N // Neutral (the default)
  Na // Narrow
  W // Wide
}

///|
pub extend Eaw with Eq::{equal, not_equal}

///|
/// Writes the UCD `ea` letter: the property's own short name.
pub impl Show for Eaw with fn output(self, logger) {
  match self {
    A => logger.write_string("A")
    F => logger.write_string("F")
    H => logger.write_string("H")
    N => logger.write_string("N")
    Na => logger.write_string("Na")
    W => logger.write_string("W")
  }
}

///|
pub extend Eaw with Show::{to_string, output}

///|
pub extend Eaw with Debug::{to_repr}

///|
/// The East Asian Width of `ch` (see `Eaw`).
pub fn east_asian_width(ch : Char) -> Eaw {
  match width_trie.get_raw(ch.to_int()) & 0x07 {
    0 => Eaw::A
    1 => Eaw::F
    2 => Eaw::H
    3 => Eaw::N
    4 => Eaw::Na
    _ => Eaw::W
  }
}

///|
/// The number of terminal cells `ch` occupies: -1 for C0 and C1 control
/// characters, 0 for NUL, combining marks and other zero-width code points, 2
/// for Wide and Fullwidth code points, and 1 otherwise.
///
/// `ambiguous` is the width an East Asian Ambiguous character takes where it
/// would otherwise take one cell; a CJK terminal draws them two wide.
pub fn width(ch : Char, ambiguous? : Int32) -> Int32 {
  cells(ch, ambiguous)
}

///|
fn cells(ch : Char, ambiguous : Int32?) -> Int32 {
  let packed = width_trie.get_raw(ch.to_int())
  let w = match (packed >> 3) & 0x03 {
    1 => 0
    2 => 2
    3 => -1
    _ => 1
  }
  match ambiguous {
    Some(a) if w == 1 && (packed & 0x07) == 0 => a
    _ => w
  }
}

///|
fn is_vs16_widen(cp : Int32) -> Bool {
  ((width_trie.get_raw(cp) >> 5) & 1) != 0
}
