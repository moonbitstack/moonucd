///|
/// Incremental streaming UAX #15 normalizer that buffers only between safe
/// canonical starter boundaries, guaranteeing bit-identical output to
/// whole-string `normalize(form, s)`.
struct Normalizer {
  form : Form
  compat : Bool
  compose : Bool
  buf : Array[CC]
}

///|
/// Create a streaming `Normalizer` for `form`.
pub fn Normalizer::new(form : Form) -> Normalizer {
  {
    form,
    compat: form == NFKC || form == NFKD,
    compose: form == NFC || form == NFKC,
    buf: [],
  }
}

///|
/// Reset internal buffered state without reallocating.
pub fn Normalizer::reset(self : Normalizer) -> Unit {
  self.buf.clear()
}

///|
fn is_safe_boundary(form : Form, cp : Int32) -> Bool {
  if cp < 0x80 {
    return true
  }
  if ccc_of(cp) != 0 {
    return false
  }
  // Hangul V/T jamo can compose with a preceding L/LV starter in NFC/NFKC.
  if (form == NFC || form == NFKC) &&
    (
      (hangul_vbase <= cp && cp < hangul_vbase + hangul_vcount) ||
      (hangul_tbase < cp && cp < hangul_tbase + hangul_tcount)
    ) {
    return false
  }
  qc_code(form, cp) == 0
}

///|
fn Normalizer::flush_into(self : Normalizer, out : Array[Char]) -> Unit {
  if self.buf.length() == 0 {
    return
  }
  canonical_order(self.buf)
  let done = if self.compose { compose_buf(self.buf) } else { self.buf }
  for item in done {
    out.push(item.cp.unsafe_to_char())
  }
  self.buf.clear()
}

///|
/// Feed one Unicode scalar value `ch` and return all newly finalized
/// normalized characters.
pub fn Normalizer::push(self : Normalizer, ch : Char) -> Array[Char] {
  let cp = ch.to_int()
  let out : Array[Char] = []
  if is_safe_boundary(self.form, cp) {
    self.flush_into(out)
  }
  decompose(cp, self.compat, self.buf)
  out
}

///|
/// Flush all remaining buffered characters at end-of-stream and reset.
pub fn Normalizer::finish(self : Normalizer) -> Array[Char] {
  let out : Array[Char] = []
  self.flush_into(out)
  out
}

///|
/// Lazily normalize a `Char` iterator under `form` using streaming starter
/// segmentation.
pub fn normalize_iter(form : Form, chars : Iter[Char]) -> Iter[Char] {
  let norm = Normalizer::new(form)
  let pending : Array[Char] = []
  let mut idx = 0
  let mut eof = false
  Iter(() => {
    while idx >= pending.length() {
      if eof {
        return None
      }
      pending.clear()
      idx = 0
      match chars.next() {
        Some(ch) => {
          let emitted = norm.push(ch)
          for c in emitted {
            pending.push(c)
          }
        }
        None => {
          eof = true
          let tail = norm.finish()
          for c in tail {
            pending.push(c)
          }
        }
      }
    }
    let ch = pending[idx]
    idx += 1
    Some(ch)
  })
}

///|
/// UAX #15-D4 Stream-Safe Text Format: ensures no run of consecutive
/// non-starters (combining class > 0) after NFD decomposition exceeds 30 by
/// inserting `U+034F` (COMBINING GRAPHEME JOINER) before any character that
/// would overflow the limit.
pub fn stream_safe(s : StringView) -> String {
  let out = StringBuilder(capacity=s.length())
  let mut non_starters : Int32 = 0
  let tmp : Array[CC] = []
  for ch in s {
    let cp = ch.to_int()
    if cp < 0x80 {
      non_starters = 0
      out.write_char(ch)
      continue
    }
    tmp.clear()
    decompose(cp, false, tmp)
    let mut lead : Int32 = 0
    while lead < tmp.length() && tmp[lead].ccc != 0 {
      lead += 1
    }
    let all_non_starter = lead == tmp.length()
    let mut trail : Int32 = 0
    let mut k = tmp.length() - 1
    while k >= 0 && tmp[k].ccc != 0 {
      trail += 1
      k -= 1
    }
    if non_starters + lead > 30 {
      out.write_char('\u{034F}')
      non_starters = 0
    }
    out.write_char(ch)
    if all_non_starter {
      non_starters += trail
    } else {
      non_starters = trail
    }
  }
  out.to_string()
}
