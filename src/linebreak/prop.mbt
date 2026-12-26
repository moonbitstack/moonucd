///|
/// The version of the Unicode Character Database the tables come from.
pub fn version() -> String {
  ucd_version
}

///|
pub using @moonucd {type LineBreakStyle}

///|
/// A line-break class, after the LB1 resolution the algorithm applies.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum Lb {
  XX
  AI
  AK
  AL
  AP
  AS
  B2
  BA
  BB
  BK
  CB
  CJ
  CL
  CM
  CP
  CR
  EB
  EM
  EX
  GL
  H2
  H3
  HH
  HL
  HY
  ID
  IN
  IS
  JL
  JT
  JV
  LF
  NL
  NS
  NU
  OP
  PO
  PR
  QU
  RI
  SA
  SG
  SP
  SY
  VF
  VI
  WJ
  ZW
  ZWJ
}

///|
pub extend Lb with Eq::{equal, not_equal}

///|
pub impl Show for Lb with fn output(self, logger) {
  match self {
    XX => logger.write_string("XX")
    AI => logger.write_string("AI")
    AK => logger.write_string("AK")
    AL => logger.write_string("AL")
    AP => logger.write_string("AP")
    AS => logger.write_string("AS")
    B2 => logger.write_string("B2")
    BA => logger.write_string("BA")
    BB => logger.write_string("BB")
    BK => logger.write_string("BK")
    CB => logger.write_string("CB")
    CJ => logger.write_string("CJ")
    CL => logger.write_string("CL")
    CM => logger.write_string("CM")
    CP => logger.write_string("CP")
    CR => logger.write_string("CR")
    EB => logger.write_string("EB")
    EM => logger.write_string("EM")
    EX => logger.write_string("EX")
    GL => logger.write_string("GL")
    H2 => logger.write_string("H2")
    H3 => logger.write_string("H3")
    HH => logger.write_string("HH")
    HL => logger.write_string("HL")
    HY => logger.write_string("HY")
    ID => logger.write_string("ID")
    IN => logger.write_string("IN")
    IS => logger.write_string("IS")
    JL => logger.write_string("JL")
    JT => logger.write_string("JT")
    JV => logger.write_string("JV")
    LF => logger.write_string("LF")
    NL => logger.write_string("NL")
    NS => logger.write_string("NS")
    NU => logger.write_string("NU")
    OP => logger.write_string("OP")
    PO => logger.write_string("PO")
    PR => logger.write_string("PR")
    QU => logger.write_string("QU")
    RI => logger.write_string("RI")
    SA => logger.write_string("SA")
    SG => logger.write_string("SG")
    SP => logger.write_string("SP")
    SY => logger.write_string("SY")
    VF => logger.write_string("VF")
    VI => logger.write_string("VI")
    WJ => logger.write_string("WJ")
    ZW => logger.write_string("ZW")
    ZWJ => logger.write_string("ZWJ")
  }
}

///|
pub extend Lb with Show::{to_string, output}

///|
pub extend Lb with Debug::{to_repr}

///|
let lb_list : FixedArray[Lb] = [
  XX,
  AI,
  AK,
  AL,
  AP,
  AS,
  B2,
  BA,
  BB,
  BK,
  CB,
  CJ,
  CL,
  CM,
  CP,
  CR,
  EB,
  EM,
  EX,
  GL,
  H2,
  H3,
  HH,
  HL,
  HY,
  ID,
  IN,
  IS,
  JL,
  JT,
  JV,
  LF,
  NL,
  NS,
  NU,
  OP,
  PO,
  PR,
  QU,
  RI,
  SA,
  SG,
  SP,
  SY,
  VF,
  VI,
  WJ,
  ZW,
  ZWJ,
]

///|
fn lb_of_code(code : Int32) -> Lb {
  if code >= 0 && code < lb_list.length() {
    lb_list[code]
  } else {
    XX
  }
}

///|
fn code_of_lb(lb : Lb) -> Int32 {
  for i, v in lb_list {
    if v == lb {
      return i
    }
  }
  0
}

///|
/// The line-break class of a character.
pub fn lb_property(ch : Char) -> Lb {
  lb_of_code(lb_lookup(ch.to_int()))
}

///|
fn lb_lookup(cp : Int32) -> Int32 {
  lb_trie.get_raw(cp)
}

///|
fn eaw_lookup(cp : Int32) -> Int32 {
  meta_trie.get_raw(cp) & 0x07
}

///|
fn gc_lookup(cp : Int32) -> Int32 {
  (meta_trie.get_raw(cp) >> 3) & 0x07
}

///|
fn is_ext_pict(cp : Int32) -> Bool {
  ((meta_trie.get_raw(cp) >> 6) & 1) != 0
}

///|
fn is_orig_cj(cp : Int32) -> Bool {
  ((meta_trie.get_raw(cp) >> 7) & 1) != 0
}

///|
/// Open tailoring contract for custom UAX #14 line-breaking rules (e.g.,
/// language-specific kinsoku shori, dictionary breaks, or domain-specific
/// class overrides).
pub(open) trait Tailoring {
  /// Optionally remap a character's resolved `Lb` class before LB9–LB31 run.
  fn resolve_class(Self, Char, Lb) -> Lb = _
  /// Optionally override the computed break decision (`true` = break allowed)
  /// between two adjacent characters.
  fn allow_break(Self, Char, Lb, Char, Lb, Bool) -> Bool = _
}

///|
impl Tailoring with fn resolve_class(_, _, cls) {
  cls
}

///|
impl Tailoring with fn allow_break(_, _, _, _, _, base) {
  base
}
