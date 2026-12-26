///|
/// The version of the Unicode Emoji standard the tables come from.
pub fn version() -> String {
  ucd_version
}

///|
/// UTS #51 RGI Emoji sequence category.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum EmojiKind {
  Basic
  Keycap
  Flag
  TagFlag
  ModifierSeq
  ZwjSeq
}

///|
pub impl Show for EmojiKind with fn output(self, logger) {
  match self {
    Basic => logger.write_string("Basic")
    Keycap => logger.write_string("Keycap")
    Flag => logger.write_string("Flag")
    TagFlag => logger.write_string("TagFlag")
    ModifierSeq => logger.write_string("ModifierSeq")
    ZwjSeq => logger.write_string("ZwjSeq")
  }
}

///|
fn kind_of(code : Int32) -> EmojiKind? {
  match code {
    1 => Some(Basic)
    2 => Some(Keycap)
    3 => Some(Flag)
    4 => Some(TagFlag)
    5 => Some(ModifierSeq)
    6 => Some(ZwjSeq)
    _ => None
  }
}

///|
fn cmp_seq(idx : Int32, cps : Array[Int32], len : Int32) -> Int32 {
  let lo = @trie.u16_le(seq_offs, idx * 2)
  let hi = @trie.u16_le(seq_offs, (idx + 1) * 2)
  let slen = hi - lo
  let n = if slen < len { slen } else { len }
  for k in 0..<n {
    let a = @trie.u24_le(seq_cps, (lo + k) * 3)
    let b = cps[k]
    if a != b {
      return if a < b { -1 } else { 1 }
    }
  }
  if slen < len {
    -1
  } else if slen > len {
    1
  } else {
    0
  }
}

///|
fn find_multi(cps : Array[Int32], len : Int32) -> EmojiKind? {
  let mut a : Int32 = 0
  let mut b = seq_count
  while a < b {
    let mid = (a + b) / 2
    let c = cmp_seq(mid, cps, len)
    if c < 0 {
      a = mid + 1
    } else if c > 0 {
      b = mid
    } else {
      return kind_of(seq_kinds[mid].to_int())
    }
  }
  None
}

///|
/// Classify an exact RGI emoji sequence per UTS #51 (`emoji-sequences.txt` and
/// `emoji-zwj-sequences.txt`), returning `None` if `s` is not an exact RGI
/// emoji.
pub fn classify_emoji(s : StringView) -> EmojiKind? {
  let cps : Array[Int32] = []
  for ch in s {
    if cps.length() >= max_seq_len {
      return None
    }
    cps.push(ch.to_int())
  }
  let n = cps.length()
  if n == 0 {
    return None
  }
  if n == 1 {
    return kind_of(basic_trie.get_raw(cps[0]))
  }
  find_multi(cps, n)
}

///|
/// True when `s` is an exact Unicode 17.0 RGI (Recommended for General
/// Interchange) emoji sequence.
pub fn is_rgi_emoji(s : StringView) -> Bool {
  classify_emoji(s) is Some(_)
}

///|
/// Longest RGI emoji sequence at the start of `s`, returning its length in
/// UTF-16 code units, or `None` if `s` does not begin with an RGI emoji.
pub fn emoji_prefix(s : StringView) -> Int32? {
  let cps : Array[Int32] = []
  let ends : Array[Int32] = []
  let mut off : Int32 = 0
  for ch in s {
    if cps.length() >= max_seq_len {
      break
    }
    cps.push(ch.to_int())
    off += ch.utf16_len()
    ends.push(off)
  }
  let n = cps.length()
  if n == 0 {
    return None
  }
  let mut len = n
  while len >= 2 {
    if find_multi(cps, len) is Some(_) {
      return Some(ends[len - 1])
    }
    len -= 1
  }
  if basic_trie.get_raw(cps[0]) != 0 {
    return Some(ends[0])
  }
  None
}
