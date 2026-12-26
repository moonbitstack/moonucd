///|
/// General_Category.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum Category {
  Lu
  Ll
  Lt
  Lm
  Lo
  Mn
  Mc
  Me
  Nd
  Nl
  No
  Pc
  Pd
  Ps
  Pe
  Pi
  Pf
  Po
  Sm
  Sc
  Sk
  So
  Zs
  Zl
  Zp
  Cc
  Cf
  Cs
  Co
  Cn
}

///|
pub extend Category with Eq::{equal, not_equal}

///|
pub extend Category with Show::{output, to_string}

///|
pub extend Category with Debug::{to_repr}

///|
let categories : FixedArray[Category] = [
  Lu,
  Ll,
  Lt,
  Lm,
  Lo,
  Mn,
  Mc,
  Me,
  Nd,
  Nl,
  No,
  Pc,
  Pd,
  Ps,
  Pe,
  Pi,
  Pf,
  Po,
  Sm,
  Sc,
  Sk,
  So,
  Zs,
  Zl,
  Zp,
  Cc,
  Cf,
  Cs,
  Co,
  Cn,
]

///|
let category_names : FixedArray[String] = [
  "Lu", "Ll", "Lt", "Lm", "Lo", "Mn", "Mc", "Me", "Nd", "Nl", "No", "Pc", "Pd", "Ps",
  "Pe", "Pi", "Pf", "Po", "Sm", "Sc", "Sk", "So", "Zs", "Zl", "Zp", "Cc", "Cf", "Cs",
  "Co", "Cn",
]

///|
/// The two-letter abbreviation, as the UCD writes it.
pub impl Show for Category with fn output(self, logger) {
  for i, c in categories {
    if c == self {
      logger.write_string(category_names[i])
      return
    }
  }
}

///|
/// The category of `ch`; unassigned code points are `Cn`.
pub fn category(ch : Char) -> Category {
  categories[cat_trie.get_raw(ch.to_int())]
}

///|
/// Bidi_Class.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum Bidi {
  L
  R
  AL
  EN
  ES
  ET
  AN
  CS
  NSM
  BN
  B
  S
  WS
  ON
  LRE
  LRO
  RLE
  RLO
  PDF
  LRI
  RLI
  FSI
  PDI
}

///|
pub extend Bidi with Eq::{equal, not_equal}

///|
pub extend Bidi with Show::{to_string, output}

///|
pub extend Bidi with Debug::{to_repr}

///|
let bidi_names : FixedArray[String] = [
  "L", "R", "AL", "EN", "ES", "ET", "AN", "CS", "NSM", "BN", "B", "S", "WS", "ON",
  "LRE", "LRO", "RLE", "RLO", "PDF", "LRI", "RLI", "FSI", "PDI",
]

///|
let bidis : FixedArray[Bidi] = [
  L,
  R,
  AL,
  EN,
  ES,
  ET,
  AN,
  CS,
  NSM,
  BN,
  B,
  S,
  WS,
  ON,
  LRE,
  LRO,
  RLE,
  RLO,
  PDF,
  LRI,
  RLI,
  FSI,
  PDI,
]

///|
pub impl Show for Bidi with fn output(self, logger) {
  for i, b in bidis {
    if b == self {
      logger.write_string(bidi_names[i])
      return
    }
  }
}

///|
/// The bidirectional class of `ch`, with the defaults the UCD assigns to
/// unassigned code points.
pub fn bidi(ch : Char) -> Bidi {
  bidis[bidi_trie.get_raw(ch.to_int())]
}

///|
/// Numeric_Type, for characters that have one.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum Numeric {
  Decimal
  Digit
  Numeric
}

///|
pub extend Numeric with Eq::{equal, not_equal}

///|
pub extend Numeric with Debug::{to_repr}

///|
/// The numeric type of `ch`; `None` for characters without a numeric value.
pub fn numeric(ch : Char) -> Numeric? {
  match num_trie.get_raw(ch.to_int()) {
    1 => Some(Decimal)
    2 => Some(Digit)
    3 => Some(Numeric)
    _ => None
  }
}

///|
/// The numeric value of `ch`: `7` for `'7'`, `0.5` for `'½'`, `100` for
/// `'佰'`; `None` for characters that count nothing.
pub fn numeric_value(ch : Char) -> Double? {
  match @trie.find_u24(nv_keys, nv_count, ch.to_int()) {
    Some(i) => Some(nv_values[i])
    None => None
  }
}

///|
/// A binary property from PropList, DerivedCoreProperties and emoji-data.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum Property {
  Alphabetic
  Lowercase
  Uppercase
  Cased
  CaseIgnorable
  ChangesWhenLowercased
  ChangesWhenUppercased
  ChangesWhenTitlecased
  ChangesWhenCasefolded
  ChangesWhenCasemapped
  IdStart
  IdContinue
  XidStart
  XidContinue
  DefaultIgnorableCodePoint
  GraphemeExtend
  GraphemeBase
  Math
  WhiteSpace
  BidiControl
  JoinControl
  Dash
  Hyphen
  QuotationMark
  TerminalPunctuation
  HexDigit
  AsciiHexDigit
  Ideographic
  Diacritic
  Extender
  NoncharacterCodePoint
  IdsBinaryOperator
  IdsTrinaryOperator
  Radical
  UnifiedIdeograph
  Deprecated
  SoftDotted
  LogicalOrderException
  SentenceTerminal
  VariationSelector
  PatternWhiteSpace
  PatternSyntax
  PrependedConcatenationMark
  RegionalIndicator
  Emoji
  EmojiPresentation
  EmojiModifier
  EmojiModifierBase
  EmojiComponent
  ExtendedPictographic
}

///|
pub extend Property with Eq::{equal, not_equal}

///|
pub extend Property with Debug::{to_repr}

///|
let properties : FixedArray[Property] = [
  Alphabetic,
  Lowercase,
  Uppercase,
  Cased,
  CaseIgnorable,
  ChangesWhenLowercased,
  ChangesWhenUppercased,
  ChangesWhenTitlecased,
  ChangesWhenCasefolded,
  ChangesWhenCasemapped,
  IdStart,
  IdContinue,
  XidStart,
  XidContinue,
  DefaultIgnorableCodePoint,
  GraphemeExtend,
  GraphemeBase,
  Math,
  WhiteSpace,
  BidiControl,
  JoinControl,
  Dash,
  Hyphen,
  QuotationMark,
  TerminalPunctuation,
  HexDigit,
  AsciiHexDigit,
  Ideographic,
  Diacritic,
  Extender,
  NoncharacterCodePoint,
  IdsBinaryOperator,
  IdsTrinaryOperator,
  Radical,
  UnifiedIdeograph,
  Deprecated,
  SoftDotted,
  LogicalOrderException,
  SentenceTerminal,
  VariationSelector,
  PatternWhiteSpace,
  PatternSyntax,
  PrependedConcatenationMark,
  RegionalIndicator,
  Emoji,
  EmojiPresentation,
  EmojiModifier,
  EmojiModifierBase,
  EmojiComponent,
  ExtendedPictographic,
]

///|
fn prop_bit(ch : Char, bit : Int32) -> Bool {
  let sid = prop_trie.get_raw(ch.to_int())
  let byte_val = prop_masks[sid * 7 + (bit >> 3)].to_int()
  ((byte_val >> (bit & 7)) & 1) != 0
}

///|
/// Whether `ch` has `property`.
pub fn has(ch : Char, property : Property) -> Bool {
  let mut idx = 0
  while properties[idx] != property {
    idx += 1
  }
  prop_bit(ch, idx)
}
