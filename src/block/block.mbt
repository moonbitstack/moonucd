///|
/// The version of the Unicode Character Database the tables come from.
pub fn version() -> String {
  ucd_version
}

///|
/// The block `ch` belongs to, or `None` for the code points that sit in no
/// block at all.
pub fn block(ch : Char) -> String? {
  let id = block_trie.get_raw(ch.to_int())
  if id == 0 {
    None
  } else {
    Some(block_name_lex.get(id - 1))
  }
}

///|
/// The first and last code point of the block called `name`, matched the
/// loose way of UAX #44 (LM3): case, spaces, underscores, hyphens and a
/// leading "is" are ignored. The short aliases of PropertyValueAliases.txt
/// (`ASCII`, `Greek`, `CJK`) name their blocks too.
pub fn range(name : StringView) -> (Char, Char)? {
  match find_key(name) {
    Some(i) => {
      let idx = @trie.u16_le(loose_values, i * 2)
      let a = @trie.u24_le(block_starts, idx * 3)
      let b = @trie.u24_le(block_ends, idx * 3)
      Some((a.unsafe_to_char(), b.unsafe_to_char()))
    }
    None => None
  }
}

///|
/// The loose key of `name`: UAX #44 LM3 without the leading "is", which is
/// only ever stripped from what a caller asks for, never from the table.
fn loose_key(name : StringView) -> String {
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
fn find_key(name : StringView) -> Int32? {
  let key = loose_key(name)
  let n = loose_key_lex.length()
  let mut a : Int32 = 0
  let mut b = n
  while a < b {
    let mid = (a + b) / 2
    if compare_key(loose_key_lex.get(mid), key) < 0 {
      a = mid + 1
    } else {
      b = mid
    }
  }
  if a < n && compare_key(loose_key_lex.get(a), key) == 0 {
    Some(a)
  } else {
    None
  }
}

///|
/// Lexicographic by code unit — the dictionary order the keys are stored in.
/// (String's own Compare is shortlex, which would not match.)
fn compare_key(a : String, b : String) -> Int32 {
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
