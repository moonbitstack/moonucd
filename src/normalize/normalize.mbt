///|
/// The version of the Unicode Character Database the tables come from.
pub fn version() -> String {
  ucd_version
}

///|
/// A Unicode normalization form. NFC and NFKC are the composed forms; NFD and
/// NFKD are the decomposed forms.
#derive(Eq, Compare, Hash, Debug, ToJson, FromJson)
pub(all) enum Form {
  NFC
  NFD
  NFKC
  NFKD
}

///|
pub extend Form with Eq::{equal, not_equal}

///|
pub impl Show for Form with fn output(self, logger) {
  match self {
    NFC => logger.write_string("NFC")
    NFD => logger.write_string("NFD")
    NFKC => logger.write_string("NFKC")
    NFKD => logger.write_string("NFKD")
  }
}

///|
pub extend Form with Show::{to_string, output}

///|
pub extend Form with Debug::{to_repr}

///|
let hangul_sbase : Int32 = 0xAC00

///|
let hangul_lbase : Int32 = 0x1100

///|
let hangul_vbase : Int32 = 0x1161

///|
let hangul_tbase : Int32 = 0x11A7

///|
let hangul_lcount : Int32 = 19

///|
let hangul_vcount : Int32 = 21

///|
let hangul_tcount : Int32 = 28

///|
let hangul_ncount : Int32 = 588

///|
let hangul_scount : Int32 = 11172

///|
priv struct CC {
  cp : Int32
  ccc : Int32
}

///|
/// `s` in `form` — NFC, NFD, NFKC or NFKD — exactly as Unicode defines it:
/// decompose recursively, put the sequence in canonical order, then compose the
/// decomposed form when `form` is a composed one.
pub fn normalize(form : Form, s : StringView) -> String {
  if quick_check(form, s) is Yes {
    return s.to_owned()
  }
  let compat = form == NFKC || form == NFKD
  let buf : Array[CC] = []
  for ch in s {
    decompose(ch.to_int(), compat, buf)
  }
  canonical_order(buf)
  match form {
    NFC | NFKC => buf_to_string(compose_buf(buf))
    NFD | NFKD => buf_to_string(buf)
  }
}

///|
/// Recursively expand `cp` into `(code point, ccc)` pairs, appending to `out`.
fn decompose(cp : Int32, compat : Bool, out : Array[CC]) -> Unit {
  if hangul_sbase <= cp && cp < hangul_sbase + hangul_scount {
    let sindex = cp - hangul_sbase
    let l = hangul_lbase + sindex / hangul_ncount
    let v = hangul_vbase + sindex % hangul_ncount / hangul_tcount
    let t = sindex % hangul_tcount
    out.push(CC::{ cp: l, ccc: 0, })
    out.push(CC::{ cp: v, ccc: 0, })
    if t > 0 {
      out.push(CC::{ cp: hangul_tbase + t, ccc: 0, })
    }
    return
  }
  match find_decomp(cp) {
    None => out.push(CC::{ cp, ccc: ccc_of(cp), })
    Some((tag_idx, start, len)) =>
      if !compat && tag_idx != 0 {
        out.push(CC::{ cp, ccc: ccc_of(cp), })
      } else {
        for i in 0..<len {
          decompose(@trie.u24_le(dec_targets, (start + i) * 3), compat, out)
        }
      }
  }
}

///|
/// Canonical ordering: sort non-starter runs stably by combining class.
fn canonical_order(buf : Array[CC]) -> Unit {
  let n = buf.length()
  let mut changed = true
  while changed {
    changed = false
    for i in 1..<n {
      let a = buf[i - 1]
      let b = buf[i]
      if a.ccc > 0 && b.ccc > 0 && a.ccc > b.ccc {
        buf[i - 1] = b
        buf[i] = a
        changed = true
      }
    }
  }
}

///|
/// Canonical composition over a decomposed, canonically ordered sequence.
fn compose_buf(buf : Array[CC]) -> Array[CC] {
  let out : Array[CC] = []
  let mut starter_idx = -1
  for i in 0..<buf.length() {
    let c = buf[i]
    let mut placed = false
    if starter_idx >= 0 {
      if c.ccc == 0 {
        if out.length() - 1 == starter_idx {
          match compose_pair(out[starter_idx].cp, c.cp) {
            Some(comp) => {
              out[starter_idx] = CC::{ cp: comp, ccc: 0, }
              placed = true
            }
            None => ()
          }
        }
      } else if out[out.length() - 1].ccc < c.ccc {
        match compose_pair(out[starter_idx].cp, c.cp) {
          Some(comp) => {
            out[starter_idx] = CC::{ cp: comp, ccc: 0, }
            placed = true
          }
          None => ()
        }
      }
    }
    if !placed {
      out.push(c)
      if c.ccc == 0 {
        starter_idx = out.length() - 1
      }
    }
  }
  out
}

///|
fn buf_to_string(buf : Array[CC]) -> String {
  let sb = StringBuilder(capacity=buf.length())
  for c in buf {
    sb.write_char(c.cp.unsafe_to_char())
  }
  sb.to_string()
}

///|
fn compose_pair(a : Int32, b : Int32) -> Int32? {
  if hangul_lbase <= a &&
    a < hangul_lbase + hangul_lcount &&
    hangul_vbase <= b &&
    b < hangul_vbase + hangul_vcount {
    let lv = hangul_sbase +
      (a - hangul_lbase) * hangul_ncount +
      (b - hangul_vbase) * hangul_tcount
    return Some(lv)
  }
  if hangul_sbase <= a &&
    a < hangul_sbase + hangul_scount &&
    (a - hangul_sbase) % hangul_tcount == 0 &&
    hangul_tbase < b &&
    b < hangul_tbase + hangul_tcount {
    return Some(a + (b - hangul_tbase))
  }
  find_compose(a, b)
}

///|
fn find_compose(a : Int32, b : Int32) -> Int32? {
  let mut lo : Int32 = 0
  let mut hi = comp_count
  while lo < hi {
    let mid = (lo + hi) / 2
    if @trie.u24_le(comp_a, mid * 3) < a {
      lo = mid + 1
    } else {
      hi = mid
    }
  }
  while lo < comp_count && @trie.u24_le(comp_a, lo * 3) == a {
    if @trie.u24_le(comp_b, lo * 3) == b {
      return Some(@trie.u24_le(comp_c, lo * 3))
    }
    lo += 1
  }
  None
}

///|
/// The Canonical_Combining_Class of `ch` (0 when it has none).
pub fn combining(ch : Char) -> Int32 {
  ccc_of(ch.to_int())
}

///|
/// The first-level decomposition mapping of `ch`, as the UCD lists it: a space
/// separated, upper-case, four-digit-hex sequence, or `""` when `ch` has none.
pub fn decomposition(ch : Char) -> String {
  let cp = ch.to_int()
  match find_decomp(cp) {
    None => ""
    Some((tag_idx, start, len)) => {
      let sb = StringBuilder()
      sb.write_string(dec_tags[tag_idx])
      for i in 0..<len {
        if i > 0 {
          sb.write_char(' ')
        }
        sb.write_string(hex4(@trie.u24_le(dec_targets, (start + i) * 3)))
      }
      sb.to_string()
    }
  }
}

///|
fn hex4(v : Int32) -> String {
  v.to_string(radix=16).to_upper().pad_start(4, '0')
}

///|
fn find_decomp(cp : Int32) -> (Int32, Int32, Int32)? {
  match @trie.find_u24(dec_keys, dec_count, cp) {
    Some(mid) => {
      let start = @trie.u16_le(dec_offsets, mid * 2)
      let end = @trie.u16_le(dec_offsets, (mid + 1) * 2)
      Some((dec_tag[mid].to_int(), start, end - start))
    }
    None => None
  }
}

///|
fn ccc_of(cp : Int32) -> Int32 {
  ccc_trie.get_raw(cp)
}
