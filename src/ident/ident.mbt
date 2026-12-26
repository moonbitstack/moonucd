///|
/// The version of the Unicode Character Database the tables come from.
pub fn version() -> String {
  ucd_version
}

///|
/// UAX #31 identifier syntax profile.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum IdentProfile {
  Standard
  Medial
  NfkcClosed
}

///|
pub impl Show for IdentProfile with fn output(self, logger) {
  match self {
    Standard => logger.write_string("Standard")
    Medial => logger.write_string("Medial")
    NfkcClosed => logger.write_string("NfkcClosed")
  }
}

///|
fn flags_of(ch : Char) -> Int32 {
  let cp = ch.to_int()
  if cp < 128 {
    ascii_flags[cp].to_int()
  } else {
    ident_trie.get_raw(cp)
  }
}

///|
/// Whether `ch` has the UAX #31 `XID_Start` property (closed under NFKC).
pub fn is_xid_start(ch : Char) -> Bool {
  (flags_of(ch) & 1) != 0
}

///|
/// Whether `ch` has the UAX #31 `XID_Continue` property (closed under NFKC).
pub fn is_xid_continue(ch : Char) -> Bool {
  (flags_of(ch) & 2) != 0
}

///|
/// Whether `ch` has the UAX #31 `ID_Start` property.
pub fn is_id_start(ch : Char) -> Bool {
  (flags_of(ch) & 4) != 0
}

///|
/// Whether `ch` has the UAX #31 `ID_Continue` property.
pub fn is_id_continue(ch : Char) -> Bool {
  (flags_of(ch) & 8) != 0
}

///|
/// Whether `ch` has the UAX #31 `Pattern_Syntax` property.
pub fn is_pattern_syntax(ch : Char) -> Bool {
  (flags_of(ch) & 16) != 0
}

///|
/// Whether `ch` has the UAX #31 `Pattern_White_Space` property.
pub fn is_pattern_whitespace(ch : Char) -> Bool {
  (flags_of(ch) & 32) != 0
}

///|
fn is_medial(ch : Char) -> Bool {
  (flags_of(ch) & 64) != 0
}

///|
/// Validate `s` as a UAX #31 default identifier under `profile`:
/// - `Standard`: `XID_Start XID_Continue*`
/// - `Medial`: `XID_Start (XID_Continue | Medial)*` with no trailing or
///   consecutive medial characters
/// - `NfkcClosed`: `Standard` and already in `NFKC` normal form.
pub fn is_valid_ident(
  s : StringView,
  profile~ : IdentProfile = Standard,
) -> Bool {
  if s.length() == 0 {
    return false
  }
  let mut first = true
  let mut prev_medial = false
  for ch in s {
    if first {
      first = false
      if !is_xid_start(ch) {
        return false
      }
      continue
    }
    if is_xid_continue(ch) {
      prev_medial = false
    } else if profile is Medial && !prev_medial && is_medial(ch) {
      prev_medial = true
    } else {
      return false
    }
  }
  if prev_medial {
    return false
  }
  match profile {
    NfkcClosed => @normalize.is_normalized(NFKC, s)
    _ => true
  }
}
