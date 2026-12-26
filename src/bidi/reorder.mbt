///|
/// A contiguous visual run produced by UAX #9 line reordering (`L1`–`L4`),
/// carrying UTF-16 logical `[start, end)` bounds, resolved embedding level,
/// and direction flag.
#derive(Eq, Debug)
pub(all) struct VisualRun {
  start : Int32
  end : Int32
  level : Int32
  is_rtl : Bool
}

///|
fn is_l1_resettable(c : Int32) -> Bool {
  c == bc_ws || c == bc_fsi || c == bc_lri || c == bc_rli || c == bc_pdi
}

///|
/// UAX #9 Rule L1: reset levels of segment/paragraph separators and trailing
/// whitespace/isolates on a line slice `[c_start, c_end)`.
fn apply_l1(
  orig : Array[Int32],
  levels : Array[Int32],
  para_level : Int32,
  c_start : Int32,
  c_end : Int32,
) -> Array[Int32] {
  let len = c_end - c_start
  let out = Array::make(len, para_level)
  for k in 0..<len {
    out[k] = levels[c_start + k]
  }
  for k in 0..<len {
    let c = orig[c_start + k]
    if c == bc_b || c == bc_s {
      out[k] = para_level
      let mut j = k - 1
      while j >= 0 {
        let jc = orig[c_start + j]
        if is_x9_removed(jc) {
          j -= 1
        } else if is_l1_resettable(jc) {
          out[j] = para_level
          j -= 1
        } else {
          break
        }
      }
    }
  }
  let mut tail = len - 1
  while tail >= 0 {
    let tc = orig[c_start + tail]
    if is_x9_removed(tc) {
      tail -= 1
    } else if is_l1_resettable(tc) {
      out[tail] = para_level
      tail -= 1
    } else {
      break
    }
  }
  out
}

///|
/// UAX #9 Rule L2: compute visual-order indices of non-X9 characters on a line.
fn visual_order(
  orig : Array[Int32],
  line_levels : Array[Int32],
  c_start : Int32,
  c_end : Int32,
) -> Array[Int32] {
  let indices : Array[Int32] = []
  let lvls : Array[Int32] = []
  let mut max_lvl : Int32 = 0
  let mut min_odd : Int32 = 127
  for k in 0..<(c_end - c_start) {
    if is_x9_removed(orig[c_start + k]) {
      continue
    }
    let l = line_levels[k]
    indices.push(k)
    lvls.push(l)
    if l > max_lvl {
      max_lvl = l
    }
    if l % 2 == 1 && l < min_odd {
      min_odd = l
    }
  }
  let m = indices.length()
  if min_odd <= max_lvl {
    let mut lvl = max_lvl
    while lvl >= min_odd {
      let mut i = 0
      while i < m {
        if lvls[i] >= lvl {
          let start = i
          while i < m && lvls[i] >= lvl {
            i += 1
          }
          let mut a = start
          let mut b = i - 1
          while a < b {
            let ti = indices[a]
            indices[a] = indices[b]
            indices[b] = ti
            let tl = lvls[a]
            lvls[a] = lvls[b]
            lvls[b] = tl
            a += 1
            b -= 1
          }
        } else {
          i += 1
        }
      }
      lvl -= 1
    }
  }
  indices
}

///|
/// Reorder a line slice `[start, end)` (in UTF-16 code units; defaults to the
/// entire analyzed text) per UAX #9 Rules L1–L4, returning the visually
/// ordered string (with L4 bracket mirroring applied to RTL runs) and its
/// contiguous `VisualRun` list.
pub fn BidiInfo::reorder_line(
  self : BidiInfo,
  start~ : Int32 = 0,
  end? : Int32,
) -> (String, Array[VisualRun]) {
  let n = self.cps.length()
  let total_u16 = self.char_offsets[n]
  let u_start = if start < 0 {
    0
  } else if start > total_u16 {
    total_u16
  } else {
    start
  }
  let u_end = match end {
    Some(e) =>
      if e < u_start {
        u_start
      } else if e > total_u16 {
        total_u16
      } else {
        e
      }
    None => total_u16
  }
  let mut c_start : Int32 = 0
  while c_start < n && self.char_offsets[c_start] < u_start {
    c_start += 1
  }
  let mut c_end = c_start
  while c_end < n && self.char_offsets[c_end] < u_end {
    c_end += 1
  }
  let line_lvls = apply_l1(
    self.orig,
    self.resolved_levels,
    self.para_level,
    c_start,
    c_end,
  )
  let order = visual_order(self.orig, line_lvls, c_start, c_end)
  // Build L4 visually reordered string.
  let sb = StringBuilder(capacity=order.length())
  for k in order {
    let ch = self.cps[c_start + k].unsafe_to_char()
    let lvl = line_lvls[k]
    if lvl % 2 == 1 {
      match bmg(ch) {
        Some(m) => sb.write_char(m)
        None => sb.write_char(ch)
      }
    } else {
      sb.write_char(ch)
    }
  }
  // Group contiguous logical runs at identical level in visual order.
  let runs : Array[VisualRun] = []
  let m = order.length()
  let mut i = 0
  while i < m {
    let k0 = order[i]
    let lvl = line_lvls[k0]
    let is_rtl = lvl % 2 == 1
    let mut lo = k0
    let mut hi = k0
    let mut j = i + 1
    while j < m {
      let kj = order[j]
      if line_lvls[kj] != lvl {
        break
      }
      if !is_rtl && kj == hi + 1 {
        hi = kj
        j += 1
      } else if is_rtl && kj == lo - 1 {
        lo = kj
        j += 1
      } else {
        break
      }
    }
    runs.push({
      start: self.char_offsets[c_start + lo],
      end: self.char_offsets[c_start + hi + 1],
      level: lvl,
      is_rtl,
    })
    i = j
  }
  (sb.to_string(), runs)
}

///|
/// Return the L1-adjusted levels and L2 visual character indices for a full
/// analyzed paragraph (used by official `BidiCharacterTest.txt` conformance).
pub fn BidiInfo::visual_indices(
  self : BidiInfo,
) -> (Array[Int32], Array[Int32]) {
  let n = self.cps.length()
  let line_lvls = apply_l1(
    self.orig,
    self.resolved_levels,
    self.para_level,
    0,
    n,
  )
  let order = visual_order(self.orig, line_lvls, 0, n)
  (line_lvls, order)
}
