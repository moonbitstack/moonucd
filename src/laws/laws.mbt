// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Valid Unicode scalar values exclude UTF-16 surrogates (U+D800..U+DFFF).
pub fn law_scalar_excludes_surrogate(
  cp : Int32,
) -> Bool where {
  proof_require: cp >= 0 && cp <= 0x10FFFF && (cp < 0xD800 || cp > 0xDFFF),
  proof_ensure: res => res == true,
} {
  !(cp >= 0xD800 && cp <= 0xDFFF)
}

///|
/// Every ASCII code point is both a scalar value and inside the BMP.
pub fn law_ascii_is_scalar_bmp(
  cp : Int32,
) -> Bool where {
  proof_require: cp >= 0 && cp <= 0x7F,
  proof_ensure: res => res == true,
} {
  cp <= 0xFFFF && (cp < 0xD800 || cp > 0xDFFF)
}

///|
/// Three-stage `CodePointTrie` shift addressing is strictly in bounds for every
/// code point `0..0x10FFFF`: BMP 2-stage (`bmp_idx` in `0..1023`, `leaf_off` in
/// `0..63`) and supplementary 3-stage (`l1_idx` in `0..255`, `l2_off` in
/// `0..63`, `leaf_off` in `0..63`).
pub fn law_trie_shift_in_bounds(
  cp : Int32,
) -> Bool where {
  proof_require: cp >= 0 && cp <= 0x10FFFF,
  proof_ensure: res => res == true,
} {
  if cp < 0x10000 {
    let bmp_idx = cp / 64
    let leaf_off = cp % 64
    bmp_idx >= 0 && bmp_idx < 1024 && leaf_off >= 0 && leaf_off < 64
  } else {
    let s = cp - 0x10000
    let l1_idx = s / 4096
    let l2_off = s / 64 % 64
    let leaf_off = s % 64
    l1_idx >= 0 &&
    l1_idx < 256 &&
    l2_off >= 0 &&
    l2_off < 64 &&
    leaf_off >= 0 &&
    leaf_off < 64
  }
}

///|
/// UAX #9 BiDi explicit embedding/isolate level transition preserves the
/// `[0, 125]` depth bound, strictly increases depth when below overflow, and
/// enforces parity (`rtl => odd`, `ltr => even`).
pub fn law_bidi_depth_bounded(
  cur_level : Int32,
  want_rtl : Bool,
) -> Bool where {
  proof_require: cur_level >= 0 && cur_level <= 125,
  proof_ensure: res => res == true,
} {
  let candidate = if want_rtl {
    if cur_level % 2 == 0 {
      cur_level + 1
    } else {
      cur_level + 2
    }
  } else if cur_level % 2 == 0 {
    cur_level + 2
  } else {
    cur_level + 1
  }
  let next_level = if candidate <= 125 { candidate } else { cur_level }
  let parity_ok = if candidate <= 125 {
    if want_rtl {
      next_level % 2 == 1
    } else {
      next_level % 2 == 0
    }
  } else {
    next_level == cur_level
  }
  next_level >= 0 && next_level <= 125 && next_level >= cur_level && parity_ok
}

///|
/// Contiguous segmentation span partitioning conserves total UTF-16 length and
/// guarantees non-empty, gap-free adjacent spans `[start, mid)` and `[mid, stop)`.
pub fn law_segment_spans_partition(
  start : Int32,
  mid : Int32,
  stop : Int32,
) -> Bool where {
  proof_require: start >= 0 && start < mid && mid < stop && stop <= 0x3FFFFFFF,
  proof_ensure: res => res == true,
} {
  let left_len = mid - start
  let right_len = stop - mid
  let total = stop - start
  left_len > 0 && right_len > 0 && left_len + right_len == total
}

///|
/// UAX #15 QuickCheck `Yes` fixed-point preservation: when the accumulator is
/// `Yes` (`0`), the incoming character has `QC == Yes` (`0`), and canonical
/// combining order is monotonic (`ccc == 0 || last_ccc <= ccc`), the resulting
/// QuickCheck verdict remains `Yes` (`0`).
pub fn law_quickcheck_yes_fixed_point(
  acc : Int32,
  qc : Int32,
  last_ccc : Int32,
  ccc : Int32,
) -> Bool where {
  proof_require: acc == 0 &&
  qc == 0 &&
  last_ccc >= 0 &&
  last_ccc <= 255 &&
  ccc >= 0 &&
  ccc <= 255 &&
  !(ccc > 0 && last_ccc > ccc),
  proof_ensure: res => res == true,
} {
  let out_of_order = ccc > 0 && last_ccc > ccc
  let next_acc = if out_of_order || qc == 1 {
    1
  } else if qc == 2 {
    2
  } else {
    acc
  }
  next_acc == 0
}
