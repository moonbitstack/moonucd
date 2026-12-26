///|
/// The version of the Unicode Character Database the tables come from.
pub fn version() -> String {
  ucd_version
}

///|
/// When `ch` was first assigned, as the (major, minor) Unicode version —
/// `(1, 1)` for the original repertoire, `(17, 0)` for the newest — or
/// `None` for code points that are still unassigned.
pub fn age(ch : Char) -> (Int32, Int32)? {
  let id = age_trie.get_raw(ch.to_int())
  if id == 0 {
    None
  } else {
    Some((age_major[id].to_int(), age_minor[id].to_int()))
  }
}
