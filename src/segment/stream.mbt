///|
/// Incremental chunk-streaming extended grapheme cluster segmenter.
/// Emits cumulative UTF-16 end offsets of completed clusters, bit-identical
/// to whole-string `graphemes_iter` under arbitrary chunk splits.
struct GraphemeStream {
  pv : Array[Int32]
  iv : Array[Int32]
  ev : Array[Bool]
  ends : Array[Int32]
  mut cursor : Int32
  mut total_utf16 : Int32
}

///|
/// Create a fresh `GraphemeStream`.
pub fn GraphemeStream::new() -> GraphemeStream {
  { pv: [], iv: [], ev: [], ends: [], cursor: 0, total_utf16: 0, }
}

///|
/// Reset the stream to its initial empty state.
pub fn GraphemeStream::reset(self : GraphemeStream) -> Unit {
  self.pv.clear()
  self.iv.clear()
  self.ev.clear()
  self.ends.clear()
  self.cursor = 0
  self.total_utf16 = 0
}

///|
/// Feed a `chunk` of text; pass `eof=true` on the final chunk to flush the
/// trailing cluster boundary.
pub fn GraphemeStream::feed(
  self : GraphemeStream,
  chunk : StringView,
  eof~ : Bool = false,
) -> Array[Int32] {
  for ch in chunk {
    let cp = ch.to_int()
    let packed = gcb_trie.get_raw(cp)
    self.pv.push(packed & 0x0F)
    self.iv.push((packed >> 4) & 0x03)
    self.ev.push(((packed >> 6) & 1) != 0)
    self.total_utf16 += ch.utf16_len()
    self.ends.push(self.total_utf16)
  }
  let out : Array[Int32] = []
  let mut cut : Int32 = -1
  while self.cursor + 1 < self.pv.length() {
    let g = self.cursor
    self.cursor += 1
    if gcb_break(self.pv, self.iv, self.ev, g) {
      out.push(self.ends[g])
      cut = g + 1
    }
  }
  if cut > 0 {
    let rem = self.pv.length() - cut
    for k in 0..<rem {
      self.pv[k] = self.pv[cut + k]
      self.iv[k] = self.iv[cut + k]
      self.ev[k] = self.ev[cut + k]
      self.ends[k] = self.ends[cut + k]
    }
    for _ in 0..<cut {
      ignore(self.pv.pop())
      ignore(self.iv.pop())
      ignore(self.ev.pop())
      ignore(self.ends.pop())
    }
    self.cursor -= cut
  }
  if eof && self.ends.length() > 0 {
    out.push(self.ends[self.ends.length() - 1])
    self.pv.clear()
    self.iv.clear()
    self.ev.clear()
    self.ends.clear()
    self.cursor = 0
  }
  out
}

///|
/// Incremental chunk-streaming UAX #29 word segmenter.
/// Buffers only the minimal lookahead required by WB6/WB7b/WB12 and emits
/// cumulative UTF-16 end offsets bit-identical to `words_iter`.
struct WordStream {
  pv : Array[Int32]
  ev : Array[Bool]
  ends : Array[Int32]
  mut checked : Int32
  mut total_utf16 : Int32
}

///|
/// Create a fresh `WordStream`.
pub fn WordStream::new() -> WordStream {
  { pv: [], ev: [], ends: [], checked: 0, total_utf16: 0, }
}

///|
/// Reset the stream to its initial empty state.
pub fn WordStream::reset(self : WordStream) -> Unit {
  self.pv.clear()
  self.ev.clear()
  self.ends.clear()
  self.checked = 0
  self.total_utf16 = 0
}

///|
fn wb_is_ignorable(p : Int32) -> Bool {
  p == wb_extend || p == wb_format || p == wb_zwj
}

///|
/// Feed a `chunk` of text; pass `eof=true` on the final chunk to flush all
/// pending word boundaries.
pub fn WordStream::feed(
  self : WordStream,
  chunk : StringView,
  eof~ : Bool = false,
) -> Array[Int32] {
  for ch in chunk {
    let cp = ch.to_int()
    self.pv.push(wb_lookup(cp))
    self.ev.push(is_ext_pict(cp))
    self.total_utf16 += ch.utf16_len()
    self.ends.push(self.total_utf16)
  }
  let n = self.pv.length()
  let seq_prop : Array[Int32] = []
  let orig_to_seq : Array[Int32] = []
  for i = 0; i < n; i = i + 1 {
    let p = self.pv[i]
    if !wb_is_ignorable(p) {
      orig_to_seq.push(seq_prop.length())
      seq_prop.push(p)
    } else {
      orig_to_seq.push(-1)
    }
  }
  // A gap `g` is safe to finalize when either `eof` is true or `g + 1` has at
  // least one subsequent non-ignorable token (for WB6/WB7b/WB12 lookahead).
  let out : Array[Int32] = []
  let mut last_safe_cut : Int32 = -1
  while self.checked + 1 < n {
    let g = self.checked
    if !eof {
      let pr = self.pv[g + 1]
      if wb_is_ignorable(pr) {
        // Need to know if a non-ignorable follows or if WB3c applies; wait until
        // at least 1 more code point arrives so WB3c/WB4 are certain (actually
        // WB3/3a/3b/3c/3d/4 only look at g and g+1!).
        ()
      } else {
        let j = orig_to_seq[g + 1]
        if j + 1 >= seq_prop.length() {
          break
        }
      }
    }
    self.checked += 1
    if wb_break(self.pv, self.ev, seq_prop, orig_to_seq, g) {
      out.push(self.ends[g])
      // Safe to compact before `g + 1` when `pv[g]` is not RI and `pv[g+1]` is
      // not RI/Mid/Quote/Ignorable that looks back 2 non-ignorable tokens.
      if self.pv[g] != wb_ri &&
        self.pv[g + 1] != wb_ri &&
        !wb_is_ignorable(self.pv[g + 1]) {
        last_safe_cut = g + 1
      }
    }
  }
  if last_safe_cut > 0 {
    let rem = n - last_safe_cut
    for k in 0..<rem {
      self.pv[k] = self.pv[last_safe_cut + k]
      self.ev[k] = self.ev[last_safe_cut + k]
      self.ends[k] = self.ends[last_safe_cut + k]
    }
    for _ in 0..<last_safe_cut {
      ignore(self.pv.pop())
      ignore(self.ev.pop())
      ignore(self.ends.pop())
    }
    self.checked -= last_safe_cut
  }
  if eof && self.ends.length() > 0 {
    out.push(self.ends[self.ends.length() - 1])
    self.pv.clear()
    self.ev.clear()
    self.ends.clear()
    self.checked = 0
  }
  out
}

///|
/// Incremental chunk-streaming UAX #29 sentence segmenter.
struct SentenceStream {
  pv : Array[Int32]
  ends : Array[Int32]
  mut checked : Int32
  mut total_utf16 : Int32
}

///|
/// Create a fresh `SentenceStream`.
pub fn SentenceStream::new() -> SentenceStream {
  { pv: [], ends: [], checked: 0, total_utf16: 0, }
}

///|
/// Reset the stream to its initial empty state.
pub fn SentenceStream::reset(self : SentenceStream) -> Unit {
  self.pv.clear()
  self.ends.clear()
  self.checked = 0
  self.total_utf16 = 0
}

///|
fn sb_needs_lookahead(
  pv : Array[Int32],
  seq_prop : Array[Int32],
  orig_to_seq : Array[Int32],
  g : Int32,
) -> Bool {
  let pl = pv[g]
  let pr = pv[g + 1]
  if (pl == sb_cr && pr == sb_lf) ||
    pl == sb_sep ||
    pl == sb_cr ||
    pl == sb_lf ||
    pr == sb_extend ||
    pr == sb_format {
    return false
  }
  let j = orig_to_seq[g + 1]
  if j <= 0 {
    return false
  }
  let ti = sb_term_index(seq_prop, j)
  if ti >= 0 && seq_prop[ti] == sb_aterm {
    let mut m = j
    while m < seq_prop.length() {
      let p = seq_prop[m]
      if p == sb_oletter ||
        p == sb_upper ||
        p == sb_lower ||
        p == sb_sep ||
        p == sb_cr ||
        p == sb_lf ||
        p == sb_sterm ||
        p == sb_aterm {
        return false
      }
      m += 1
    }
    return true
  }
  false
}

///|
/// Feed a `chunk` of text; pass `eof=true` on the final chunk to flush all
/// remaining sentence boundaries.
pub fn SentenceStream::feed(
  self : SentenceStream,
  chunk : StringView,
  eof~ : Bool = false,
) -> Array[Int32] {
  for ch in chunk {
    self.pv.push(sb_lookup(ch.to_int()))
    self.total_utf16 += ch.utf16_len()
    self.ends.push(self.total_utf16)
  }
  let n = self.pv.length()
  let seq_prop : Array[Int32] = []
  let orig_to_seq : Array[Int32] = []
  for i = 0; i < n; i = i + 1 {
    let p = self.pv[i]
    if p != sb_extend && p != sb_format {
      orig_to_seq.push(seq_prop.length())
      seq_prop.push(p)
    } else {
      orig_to_seq.push(-1)
    }
  }
  let out : Array[Int32] = []
  let mut cut : Int32 = -1
  while self.checked + 1 < n {
    let g = self.checked
    if !eof && sb_needs_lookahead(self.pv, seq_prop, orig_to_seq, g) {
      break
    }
    self.checked += 1
    if sb_break(self.pv, seq_prop, orig_to_seq, g) {
      out.push(self.ends[g])
      cut = g + 1
    }
  }
  if cut > 0 {
    let rem = n - cut
    for k in 0..<rem {
      self.pv[k] = self.pv[cut + k]
      self.ends[k] = self.ends[cut + k]
    }
    for _ in 0..<cut {
      ignore(self.pv.pop())
      ignore(self.ends.pop())
    }
    self.checked -= cut
  }
  if eof && self.ends.length() > 0 {
    out.push(self.ends[self.ends.length() - 1])
    self.pv.clear()
    self.ends.clear()
    self.checked = 0
  }
  out
}
