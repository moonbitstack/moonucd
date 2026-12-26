///|
/// The version of the Unicode Character Database the tables come from.
pub fn version() -> String {
  ucd_version
}

///|
/// Locale tailoring for Unicode SpecialCasing rules.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum CaseLocale {
  Default
  Turkic
  Lithuanian
  Dutch
}

///|
pub impl Show for CaseLocale with fn output(self, logger) {
  match self {
    Default => logger.write_string("Default")
    Turkic => logger.write_string("Turkic")
    Lithuanian => logger.write_string("Lithuanian")
    Dutch => logger.write_string("Dutch")
  }
}

///|
/// Resolve a binary property name or UCD `PropertyAliases.txt` short alias
/// (such as `"WSpace"`, `"Alpha"`, `"XIDC"`, `"ExtPict"`) under UAX #44 LM3
/// loose matching.
pub fn Property::of(name : StringView) -> Property? {
  let key = prop_loose_key(name)
  let n = prop_alias_lex.length()
  let mut a : Int32 = 0
  let mut b = n
  while a < b {
    let mid = (a + b) / 2
    if prop_cmp(prop_alias_lex.get(mid), key) < 0 {
      a = mid + 1
    } else {
      b = mid
    }
  }
  if a < n && prop_cmp(prop_alias_lex.get(a), key) == 0 {
    Some(properties[prop_alias_vals[a].to_int()])
  } else {
    None
  }
}

///|
fn prop_loose_key(name : StringView) -> String {
  let out = StringBuilder()
  for ch in name {
    if ch != ' ' && ch != '\t' && ch != '_' && ch != '-' {
      out.write_char(ch.to_ascii_lowercase())
    }
  }
  let key = out.to_string()
  if key.has_prefix("is") {
    key[2:].to_owned()
  } else {
    key
  }
}

///|
fn prop_cmp(a : String, b : String) -> Int32 {
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  for i in 0..<n {
    let x = a.unsafe_get(i)
    let y = b.unsafe_get(i)
    if x != y {
      return if x < y { -1 } else { 1 }
    }
  }
  if a.length() < b.length() {
    -1
  } else if a.length() > b.length() {
    1
  } else {
    0
  }
}
