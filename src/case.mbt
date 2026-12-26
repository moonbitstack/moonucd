///|
/// `text` in uppercase, with the full mappings: `ß` becomes `SS`.
pub fn upper(text : StringView) -> String {
  let out = StringBuilder()
  for ch in text {
    map_into(out, ch, upper_keys, upper_count, upper_offsets, upper_values)
  }
  out.to_string()
}

///|
/// `text` in lowercase, with the full mappings; a capital sigma at the end
/// of a word becomes `ς`.
pub fn lower(text : StringView) -> String {
  lower_with(Default, text)
}

///|
/// Every character of `text` mapped to its titlecase form. Words are not
/// found here: callers decide which characters start one.
pub fn title(text : StringView) -> String {
  let out = StringBuilder()
  for ch in text {
    map_into(out, ch, title_keys, title_count, title_offsets, title_values)
  }
  out.to_string()
}

///|
/// `text` case-folded with the full foldings, for caseless comparison.
pub fn fold(text : StringView) -> String {
  let out = StringBuilder()
  for ch in text {
    map_into(out, ch, fold_keys, fold_count, fold_offsets, fold_values)
  }
  out.to_string()
}

///|
/// Locale-sensitive uppercase mapping (Turkic `i -> İ`, Lithuanian
/// `After_Soft_Dotted` dot removal).
pub fn upper_with(locale : CaseLocale, text : StringView) -> String {
  if locale is Default || locale is Dutch {
    return upper(text)
  }
  let chars = text.iter().collect()
  let out = StringBuilder()
  for i, ch in chars {
    match locale {
      Turkic if ch == 'i' => out.write_char('\u{0130}')
      Lithuanian if ch == '\u{0307}' && after_soft_dotted(chars, i) => ()
      _ =>
        map_into(out, ch, upper_keys, upper_count, upper_offsets, upper_values)
    }
  }
  out.to_string()
}

///|
/// Locale-sensitive lowercase mapping (Final_Sigma, Turkic `I/İ/U+0307`,
/// Lithuanian `More_Above` and accented I).
pub fn lower_with(locale : CaseLocale, text : StringView) -> String {
  let chars = text.iter().collect()
  let out = StringBuilder()
  for i, ch in chars {
    write_lower_char(out, locale, chars, i, ch)
  }
  out.to_string()
}

///|
/// Locale-sensitive word-initial titlecasing (handles Turkic `i -> İ`,
/// Lithuanian soft-dotted dot removal, and Dutch word-initial `ij -> IJ`).
pub fn title_with(locale : CaseLocale, text : StringView) -> String {
  let chars = text.iter().collect()
  let out = StringBuilder()
  let mut in_word = false
  let mut dutch_ij = false
  for i, ch in chars {
    if has(ch, Cased) {
      if !in_word {
        write_title_char(out, locale, chars, i, ch)
        in_word = true
        dutch_ij = locale is Dutch &&
          (ch == 'i' || ch == 'I' || ch == '\u{00ED}' || ch == '\u{00CD}')
      } else if dutch_ij && (ch == 'j' || ch == 'J') {
        out.write_char('J')
        dutch_ij = false
      } else {
        dutch_ij = false
        write_lower_char(out, locale, chars, i, ch)
      }
    } else {
      if !has(ch, CaseIgnorable) {
        in_word = false
        dutch_ij = false
      }
      if locale is Lithuanian &&
        in_word &&
        ch == '\u{0307}' &&
        after_soft_dotted(chars, i) {
        ()
      } else {
        out.write_char(ch)
      }
    }
  }
  out.to_string()
}

///|
priv struct FoldCursor {
  s : StringView
  mut pos : Int32
  mut q0 : Int32
  mut q1 : Int32
  mut q2 : Int32
  mut len : Int32
  mut idx : Int32
}

///|
fn FoldCursor::next(self : FoldCursor) -> Int32 {
  if self.idx >= self.len {
    if self.pos >= self.s.length() {
      return -1
    }
    let (cp, next_p) = next_cp(self.s, self.pos)
    self.pos = next_p
    let (f0, f1, f2, fl) = fold_cp(cp)
    self.q0 = f0
    self.q1 = f1
    self.q2 = f2
    self.len = fl
    self.idx = 0
  }
  let v = match self.idx {
    0 => self.q0
    1 => self.q1
    _ => self.q2
  }
  self.idx += 1
  v
}

///|
/// Zero-allocation caseless equality using full Unicode case folding
/// (`caseless_eq(a, b) == (fold(a) == fold(b))`).
pub fn caseless_eq(a : StringView, b : StringView) -> Bool {
  let ca : FoldCursor = { s: a, pos: 0, q0: 0, q1: 0, q2: 0, len: 0, idx: 0, }
  let cb : FoldCursor = { s: b, pos: 0, q0: 0, q1: 0, q2: 0, len: 0, idx: 0, }
  while true {
    let x = ca.next()
    let y = cb.next()
    if x != y {
      return false
    }
    if x < 0 {
      return true
    }
  }
  true
}

///|
/// The simple case folding of `ch`: the one character it turns into when case
/// stops counting, from the C and S classes of CaseFolding.txt. A code point
/// that only has a longer fold, `ß` to `ss`, folds to itself, since one
/// character cannot become two.
pub fn simple_fold(ch : Char) -> Char {
  simple_map(ch, simple_fold_keys, simple_fold_count, simple_fold_values)
}

///|
/// The simple uppercase mapping of `ch`: one character in, one character out,
/// as UnicodeData lists it. `ß` stays `ß`, where `upper` writes `SS`; a caller
/// that maps a character in place, a matcher or a keyboard, wants this one.
pub fn simple_upper(ch : Char) -> Char {
  simple_map(ch, simple_upper_keys, simple_upper_count, simple_upper_values)
}

///|
/// The simple lowercase mapping of `ch`: one character in, one character out.
/// `İ` becomes `i` here, where `lower` writes `i` and a combining dot.
pub fn simple_lower(ch : Char) -> Char {
  simple_map(ch, simple_lower_keys, simple_lower_count, simple_lower_values)
}

///|
/// The simple titlecase mapping of `ch`: one character in, one character out.
/// A character with no titlecase mapping of its own takes its uppercase one,
/// which is why `ǆ` becomes `ǅ` or `Ǆ` depending on which call is used.
pub fn simple_title(ch : Char) -> Char {
  simple_map(ch, simple_title_keys, simple_title_count, simple_title_values)
}

///|
/// Every character that folds to or from `ch`, itself included, ascending:
/// the class a caseless match of one character has to cover.
pub fn fold_orbit(ch : Char) -> Array[Char] {
  match @trie.find_u24(fold_orbit_keys, fold_orbit_count, ch.to_int()) {
    Some(i) => {
      let lo = @trie.u16_le(fold_orbit_offsets, i * 2)
      let hi = @trie.u16_le(fold_orbit_offsets, (i + 1) * 2)
      let out = []
      for k in lo..<hi {
        out.push(@trie.u24_le(fold_orbit_values, k * 3).unsafe_to_char())
      }
      out
    }
    None => [ch]
  }
}

///|
fn write_title_char(
  out : StringBuilder,
  locale : CaseLocale,
  chars : Array[Char],
  i : Int32,
  ch : Char,
) -> Unit {
  match locale {
    Turkic if ch == 'i' => out.write_char('\u{0130}')
    Lithuanian if ch == '\u{0307}' && after_soft_dotted(chars, i) => ()
    _ => map_into(out, ch, title_keys, title_count, title_offsets, title_values)
  }
}

///|
fn write_lower_char(
  out : StringBuilder,
  locale : CaseLocale,
  chars : Array[Char],
  i : Int32,
  ch : Char,
) -> Unit {
  if ch == 'Σ' && final_sigma(chars, i) {
    out.write_char('ς')
    return
  }
  match locale {
    Turkic =>
      if ch == '\u{0130}' {
        out.write_char('i')
      } else if ch == '\u{0307}' && after_i(chars, i) {
        ()
      } else if ch == 'I' && !before_dot(chars, i) {
        out.write_char('\u{0131}')
      } else if ch == 'I' {
        out.write_char('i')
      } else {
        map_into(out, ch, lower_keys, lower_count, lower_offsets, lower_values)
      }
    Lithuanian =>
      if ch == '\u{00CC}' {
        out.write_string("i\u{0307}\u{0300}")
      } else if ch == '\u{00CD}' {
        out.write_string("i\u{0307}\u{0301}")
      } else if ch == '\u{0128}' {
        out.write_string("i\u{0307}\u{0303}")
      } else if (ch == 'I' || ch == 'J' || ch == '\u{012E}') &&
        more_above(chars, i) {
        map_into(out, ch, lower_keys, lower_count, lower_offsets, lower_values)
        out.write_char('\u{0307}')
      } else {
        map_into(out, ch, lower_keys, lower_count, lower_offsets, lower_values)
      }
    _ => map_into(out, ch, lower_keys, lower_count, lower_offsets, lower_values)
  }
}

///|
/// The Final_Sigma condition: a cased letter before, skipping case-ignorable
/// ones, and none after.
fn final_sigma(chars : Array[Char], at : Int32) -> Bool {
  let mut i = at - 1
  while i >= 0 && has(chars[i], CaseIgnorable) {
    i -= 1
  }
  if i < 0 || !has(chars[i], Cased) {
    return false
  }
  let mut j = at + 1
  while j < chars.length() && has(chars[j], CaseIgnorable) {
    j += 1
  }
  j >= chars.length() || !has(chars[j], Cased)
}

///|
fn is_non_above_mark(ch : Char) -> Bool {
  prop_bit(ch, 50) && !prop_bit(ch, 51)
}

///|
fn after_i(chars : Array[Char], at : Int32) -> Bool {
  let mut i = at - 1
  while i >= 0 && is_non_above_mark(chars[i]) {
    i -= 1
  }
  i >= 0 && chars[i] == 'I'
}

///|
fn before_dot(chars : Array[Char], at : Int32) -> Bool {
  let mut j = at + 1
  while j < chars.length() && is_non_above_mark(chars[j]) {
    j += 1
  }
  j < chars.length() && chars[j] == '\u{0307}'
}

///|
fn more_above(chars : Array[Char], at : Int32) -> Bool {
  let mut j = at + 1
  while j < chars.length() && is_non_above_mark(chars[j]) {
    j += 1
  }
  j < chars.length() && prop_bit(chars[j], 51)
}

///|
fn after_soft_dotted(chars : Array[Char], at : Int32) -> Bool {
  let mut i = at - 1
  while i >= 0 && is_non_above_mark(chars[i]) {
    i -= 1
  }
  i >= 0 && has(chars[i], SoftDotted)
}

///|
fn next_cp(s : StringView, i : Int32) -> (Int32, Int32) {
  let u = s.unsafe_get(i).to_int()
  if u >= 0xD800 && u <= 0xDBFF && i + 1 < s.length() {
    let lo = s.unsafe_get(i + 1).to_int()
    if lo >= 0xDC00 && lo <= 0xDFFF {
      return (0x10000 + ((u - 0xD800) << 10) + (lo - 0xDC00), i + 2)
    }
  }
  (u, i + 1)
}

///|
fn fold_cp(cp : Int32) -> (Int32, Int32, Int32, Int32) {
  if cp < 0x80 {
    let c = if cp >= 0x41 && cp <= 0x5A { cp + 32 } else { cp }
    return (c, 0, 0, 1)
  }
  match @trie.find_u24(fold_keys, fold_count, cp) {
    Some(idx) => {
      let lo = @trie.u16_le(fold_offsets, idx * 2)
      let hi = @trie.u16_le(fold_offsets, (idx + 1) * 2)
      let len = hi - lo
      let f0 = @trie.u24_le(fold_values, lo * 3)
      let f1 = if len > 1 { @trie.u24_le(fold_values, (lo + 1) * 3) } else { 0 }
      let f2 = if len > 2 { @trie.u24_le(fold_values, (lo + 2) * 3) } else { 0 }
      (f0, f1, f2, len)
    }
    None => (cp, 0, 0, 1)
  }
}

///|
fn map_into(
  out : StringBuilder,
  ch : Char,
  keys : Bytes,
  count : Int32,
  offsets : Bytes,
  values : Bytes,
) -> Unit {
  match @trie.find_u24(keys, count, ch.to_int()) {
    Some(a) => {
      let lo = @trie.u16_le(offsets, a * 2)
      let hi = @trie.u16_le(offsets, (a + 1) * 2)
      for k in lo..<hi {
        out.write_char(@trie.u24_le(values, k * 3).unsafe_to_char())
      }
    }
    None => out.write_char(ch)
  }
}

///|
fn simple_map(ch : Char, keys : Bytes, count : Int32, values : Bytes) -> Char {
  match @trie.find_u24(keys, count, ch.to_int()) {
    Some(i) => @trie.u24_le(values, i * 3).unsafe_to_char()
    None => ch
  }
}
