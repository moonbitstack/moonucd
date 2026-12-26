// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "formal laws hold on runtime samples" {
  assert_true(@laws.law_scalar_excludes_surrogate(0x0041))
  assert_true(@laws.law_scalar_excludes_surrogate(0x10FFFF))
  assert_true(@laws.law_ascii_is_scalar_bmp(0x00))
  assert_true(@laws.law_ascii_is_scalar_bmp(0x7F))
  assert_true(@laws.law_trie_shift_in_bounds(0x0000))
  assert_true(@laws.law_trie_shift_in_bounds(0xFFFF))
  assert_true(@laws.law_trie_shift_in_bounds(0x10000))
  assert_true(@laws.law_trie_shift_in_bounds(0x10FFFF))
  assert_true(@laws.law_bidi_depth_bounded(0, true))
  assert_true(@laws.law_bidi_depth_bounded(0, false))
  assert_true(@laws.law_bidi_depth_bounded(125, true))
  assert_true(@laws.law_bidi_depth_bounded(124, false))
  assert_true(@laws.law_segment_spans_partition(0, 4, 10))
  assert_true(@laws.law_quickcheck_yes_fixed_point(0, 0, 220, 230))
  assert_true(@laws.law_quickcheck_yes_fixed_point(0, 0, 230, 0))
}
