///|
/// The version of the Unicode Security Mechanisms standard the tables come from.
pub fn version() -> String {
  ucd_version
}

///|
/// UTS #39 §4 confusable skeleton: `NFD(map_confusables(NFD(s)))`.
/// Two strings with identical skeletons are visually confusable under
/// `confusables.txt`.
pub fn skeleton(s : StringView) -> String {
  let nfd1 = @normalize.normalize(NFD, s)
  let mapped = StringBuilder(capacity=nfd1.length())
  for ch in nfd1 {
    let cp = ch.to_int()
    match @trie.find_u24(conf_keys, conf_count, cp) {
      Some(idx) => {
        let lo = @trie.u16_le(conf_offs, idx * 2)
        let hi = @trie.u16_le(conf_offs, (idx + 1) * 2)
        for k in lo..<hi {
          mapped.write_char(@trie.u24_le(conf_vals, k * 3).unsafe_to_char())
        }
      }
      None => mapped.write_char(ch)
    }
  }
  @normalize.normalize(NFD, mapped.to_string())
}

///|
/// True when `a` and `b` have identical UTS #39 visual skeletons (e.g. Latin
/// `"paypal"` and Cyrillic-spoofed `"p\u{0430}ypal"`).
pub fn are_confusable(a : StringView, b : StringView) -> Bool {
  skeleton(a) == skeleton(b)
}
