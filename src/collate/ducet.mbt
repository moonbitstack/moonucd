///|
/// The version of the Unicode Collation Algorithm (DUCET) tables.
pub fn version() -> String {
  ucd_version
}

///|
pub using @moonucd {type CollateStrength, type AlternateHandling}

///|
/// A single UTS #10 collation element `[l1.l2.l3]` with its variable flag.
#derive(Eq, Debug)
pub(all) struct CollationElement {
  l1 : Int32
  l2 : Int32
  l3 : Int32
  variable : Bool
}

///|
/// Open tailoring contract for language-specific UCA ordering (e.g., Nordic
/// letters, Spanish `ch`/`ll`, Chinese pinyin/stroke weights).
pub(open) trait Tailoring {
  /// Override or remap the DUCET collation elements emitted for `ch`.
  fn tailor_ces(Self, Char, Array[CollationElement]) -> Array[CollationElement] = _
}

///|
impl Tailoring with fn tailor_ces(_, _, base) {
  base
}

///|
fn unpack_ce(word : Int32) -> CollationElement {
  {
    l1: word & 0xFFFF,
    l2: (word >> 16) & 0x1FF,
    l3: (word >> 25) & 0x1F,
    variable: ((word >> 30) & 1) != 0,
  }
}

///|
fn push_implicit(cp : Int32, out : Array[CollationElement]) -> Unit {
  if (cp >= 0x17000 && cp <= 0x187FF) || (cp >= 0x18D00 && cp <= 0x18D7F) {
    out.push({ l1: 0xFB00, l2: 0x0020, l3: 0x0002, variable: false, })
    out.push({ l1: (cp - 0x17000) | 0x8000, l2: 0, l3: 0, variable: false, })
    return
  }
  if (cp >= 0x18800 && cp <= 0x18AFF) || (cp >= 0x18D80 && cp <= 0x18DFF) {
    out.push({ l1: 0xFB01, l2: 0x0020, l3: 0x0002, variable: false, })
    out.push({ l1: (cp - 0x18800) | 0x8000, l2: 0, l3: 0, variable: false, })
    return
  }
  if cp >= 0x1B170 && cp <= 0x1B2FF {
    out.push({ l1: 0xFB02, l2: 0x0020, l3: 0x0002, variable: false, })
    out.push({ l1: (cp - 0x1B170) | 0x8000, l2: 0, l3: 0, variable: false, })
    return
  }
  if cp >= 0x18B00 && cp <= 0x18CFF {
    out.push({ l1: 0xFB03, l2: 0x0020, l3: 0x0002, variable: false, })
    out.push({ l1: (cp - 0x18B00) | 0x8000, l2: 0, l3: 0, variable: false, })
    return
  }
  let base_w = if @moonucd.has(cp.unsafe_to_char(), UnifiedIdeograph) {
    if (cp >= 0x4E00 && cp <= 0x9FFF) || (cp >= 0xF900 && cp <= 0xFAFF) {
      0xFB40
    } else {
      0xFB80
    }
  } else {
    0xFBC0
  }
  out.push({ l1: base_w + (cp >> 15), l2: 0x0020, l3: 0x0002, variable: false, })
  out.push({ l1: (cp & 0x7FFF) | 0x8000, l2: 0, l3: 0, variable: false, })
}

///|
fn lookup_single(cp : Int32, out : Array[CollationElement]) -> Bool {
  match
    @trie.find_delta_cp(cp_heads, cp_offs, cp_deltas, 16, single_count, cp) {
    None => false
    Some(idx) => {
      let info = @trie.u32_le(single_info, idx * 4)
      if (info & -2147483648) == 0 {
        out.push(unpack_ce(info))
      } else {
        let len = (info >> 24) & 0x7F
        let off = info & 0xFFFFFF
        for k in 0..<len {
          out.push(unpack_ce(@trie.u32_le(ce_pool, (off + k) * 4)))
        }
      }
      true
    }
  }
}

///|
fn cmp_contr_entry(
  idx : Int32,
  len : Int32,
  c0 : Int32,
  c1 : Int32,
  c2 : Int32,
) -> Int32 {
  let base = idx * 10
  let elen = contr_keys[base].to_int()
  let e0 = @trie.u24_le(contr_keys, base + 1)
  if e0 != c0 {
    return if e0 < c0 { -1 } else { 1 }
  }
  let e1 = @trie.u24_le(contr_keys, base + 4)
  if e1 != c1 {
    return if e1 < c1 { -1 } else { 1 }
  }
  if elen == 2 && len == 2 {
    return 0
  }
  if elen == 2 {
    return -1
  }
  if len == 2 {
    return 1
  }
  let e2 = @trie.u24_le(contr_keys, base + 7)
  if e2 != c2 {
    return if e2 < c2 { -1 } else { 1 }
  }
  0
}

///|
fn find_contraction(len : Int32, c0 : Int32, c1 : Int32, c2 : Int32) -> Int32? {
  let mut a : Int32 = 0
  let mut b = contr_count
  while a < b {
    let mid = (a + b) / 2
    let c = cmp_contr_entry(mid, len, c0, c1, c2)
    if c < 0 {
      a = mid + 1
    } else if c > 0 {
      b = mid
    } else {
      return Some(mid)
    }
  }
  None
}

///|
fn push_contraction(idx : Int32, out : Array[CollationElement]) -> Unit {
  let info = @trie.u32_le(contr_info, idx * 4)
  let len = (info >> 24) & 0x7F
  let off = info & 0xFFFFFF
  for k in 0..<len {
    out.push(unpack_ce(@trie.u32_le(ce_pool, (off + k) * 4)))
  }
}

///|
fn is_ascii_digit(cp : Int32) -> Bool {
  cp >= 0x30 && cp <= 0x39
}

///|
/// Emit natural numeric (`u-kn`) collation elements for a run of ASCII digits,
/// stripping leading zeros and prefixing with digit count so `"v2" < "v10"`.
fn push_numeric_run(
  nfd : Array[Int32],
  start : Int32,
  end : Int32,
  out : Array[CollationElement],
) -> Unit {
  let mut s = start
  while s + 1 < end && nfd[s] == 0x30 {
    s += 1
  }
  let digits = end - s
  // Primary weight marker in the digit range (0x1D00..0x1DFF) encoding length.
  let len_w = if digits < 250 { 0x1D00 + digits } else { 0x1DFA }
  out.push({ l1: len_w, l2: 0x0020, l3: 0x0002, variable: false, })
  for k in s..<end {
    let d = nfd[k] - 0x30
    out.push({ l1: 0x1D00 + d, l2: 0x0020, l3: 0x0002, variable: false, })
  }
}

///|
/// Produce the full UCA collation element array for `nfd_str` (already in NFD).
fn collect_ces(
  nfd_str : String,
  numeric : Bool,
  tailoring : &Tailoring?,
) -> Array[CollationElement] {
  let mut nfd : Array[Int32] = []
  for ch in nfd_str {
    nfd.push(ch.to_int())
  }
  let out : Array[CollationElement] = []
  let mut i : Int32 = 0
  while i < nfd.length() {
    let n = nfd.length()
    if numeric && is_ascii_digit(nfd[i]) {
      let mut j = i + 1
      while j < n && is_ascii_digit(nfd[j]) {
        j += 1
      }
      push_numeric_run(nfd, i, j, out)
      i = j
      continue
    }
    let c0 = nfd[i]
    let may_contr = @trie.find_u24(contr_firsts, contr_first_count, c0)
      is Some(_)
    let mut matched_len : Int32 = 1
    let mut m1 : Int32 = 0
    let mut m2 : Int32 = 0
    let mut contr_idx : Int32 = -1
    let mut end = i + 1
    if may_contr {
      if i + 3 <= n {
        match find_contraction(3, c0, nfd[i + 1], nfd[i + 2]) {
          Some(idx) => {
            matched_len = 3
            m1 = nfd[i + 1]
            m2 = nfd[i + 2]
            contr_idx = idx
            end = i + 3
          }
          None => ()
        }
      }
      if contr_idx < 0 && i + 2 <= n {
        match find_contraction(2, c0, nfd[i + 1], 0xFFFFFF) {
          Some(idx) => {
            matched_len = 2
            m1 = nfd[i + 1]
            contr_idx = idx
            end = i + 2
          }
          None => ()
        }
      }
      // S2.1.1-S2.1.3: Discontiguous non-blocked combining mark contraction.
      if matched_len < 3 {
        let consumed : Array[Int32] = []
        let mut last_ccc : Int32 = -1
        let mut j = end
        while j < n {
          let cc = @normalize.combining(nfd[j].unsafe_to_char())
          if cc == 0 {
            break
          }
          if cc > last_ccc {
            let cand = if matched_len == 1 {
              find_contraction(2, c0, nfd[j], 0xFFFFFF)
            } else {
              find_contraction(3, c0, m1, nfd[j])
            }
            match cand {
              Some(idx) => {
                if matched_len == 1 {
                  m1 = nfd[j]
                  matched_len = 2
                } else {
                  m2 = nfd[j]
                  matched_len = 3
                }
                contr_idx = idx
                consumed.push(j)
                j += 1
                if matched_len == 3 {
                  break
                }
                continue
              }
              None => ()
            }
          }
          last_ccc = cc
          j += 1
        }
        if consumed.length() > 0 {
          let next_nfd : Array[Int32] = []
          for k in 0..<n {
            if !consumed.contains(k) {
              next_nfd.push(nfd[k])
            }
          }
          nfd = next_nfd
        }
      }
    }
    let chunk : Array[CollationElement] = []
    if contr_idx >= 0 {
      push_contraction(contr_idx, chunk)
    } else if !lookup_single(c0, chunk) {
      push_implicit(c0, chunk)
    }
    ignore(m2)
    let final_chunk = match tailoring {
      Some(t) if matched_len == 1 => t.tailor_ces(c0.unsafe_to_char(), chunk)
      _ => chunk
    }
    for ce in final_chunk {
      out.push(ce)
    }
    i = end
  }
  out
}
