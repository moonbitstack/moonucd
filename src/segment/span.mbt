///|
fn cps_of(s : StringView) -> Array[Int32] {
  let out : Array[Int32] = []
  for ch in s {
    out.push(ch.to_int())
  }
  out
}

///|
fn cps_and_offsets(s : StringView) -> (Array[Int32], Array[Int32]) {
  let cps : Array[Int32] = []
  let offsets : Array[Int32] = []
  let mut offset : Int32 = 0
  for ch in s {
    cps.push(ch.to_int())
    offsets.push(offset)
    offset += ch.utf16_len()
  }
  offsets.push(offset)
  (cps, offsets)
}

///|
fn split_by(cps : Array[Int32], bounds : Array[Bool]) -> Array[String] {
  let out : Array[String] = []
  if cps.length() == 0 {
    return out
  }
  let mut sb = StringBuilder()
  for i = 0; i < cps.length(); i = i + 1 {
    if i > 0 && bounds[i - 1] {
      out.push(sb.to_string())
      sb = StringBuilder()
    }
    sb.write_char(cps[i].unsafe_to_char())
  }
  out.push(sb.to_string())
  out
}

///|
fn iter_spans(
  s : StringView,
  bounds : (Array[Int32]) -> Array[Bool],
) -> Iter[StringView] {
  let (cps, offsets) = cps_and_offsets(s)
  let n = cps.length()
  let breaks = if n > 1 { bounds(cps) } else { [] }
  let mut start : Int32 = 0
  Iter(() => {
    if start >= n {
      return None
    }
    let mut i = start
    while i + 1 < n && !breaks[i] {
      i += 1
    }
    let slice = s.exact_view(start=offsets[start], end=offsets[i + 1])
    start = i + 1
    Some(slice)
  })
}

///|
fn span_at(
  s : StringView,
  at : Int32,
  bounds : (Array[Int32]) -> Array[Bool],
) -> (Int32, Int32) {
  if at < 0 || at >= s.length() {
    return (at, at)
  }
  let (cps, offsets) = cps_and_offsets(s)
  let breaks = bounds(cps)
  let mut start = 0
  for i in 0..<cps.length() {
    let end = if i + 1 < cps.length() && !breaks[i] {
      -1
    } else {
      offsets[i + 1]
    }
    if end < 0 {
      continue
    }
    if at < end {
      return (offsets[start], end)
    }
    start = i + 1
  }
  (at, at)
}

///|
/// The grapheme cluster holding the UTF-16 offset `at`, as `(start, end)`:
/// where a cursor lands when it moves one user-perceived character.
pub fn grapheme_at(s : StringView, at : Int32) -> (Int32, Int32) {
  span_at(s, at, grapheme_boundaries)
}

///|
/// The word, or run of spaces or punctuation, holding the UTF-16 offset
/// `at`, as `(start, end)`: what a double click selects.
pub fn word_at(s : StringView, at : Int32) -> (Int32, Int32) {
  span_at(s, at, word_boundaries)
}

///|
/// The sentence holding the UTF-16 offset `at`, as `(start, end)`.
pub fn sentence_at(s : StringView, at : Int32) -> (Int32, Int32) {
  span_at(s, at, sentence_boundaries)
}
