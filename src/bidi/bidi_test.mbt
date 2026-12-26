///|
let bidi_enum : FixedArray[@moonucd.Bidi] = [
  L,
  R,
  AL,
  EN,
  ES,
  ET,
  AN,
  CS,
  NSM,
  BN,
  B,
  S,
  WS,
  ON,
  LRE,
  LRO,
  RLE,
  RLO,
  PDF,
  LRI,
  RLI,
  FSI,
  PDI,
]

///|
test "version and bmg bracket mirroring" {
  assert_eq(@bidi.version(), "17.0.0")
  assert_eq(@bidi.bmg('('), Some(')'))
  assert_eq(@bidi.bmg(')'), Some('('))
  assert_eq(@bidi.bmg('['), Some(']'))
  assert_eq(@bidi.bmg('«'), Some('»'))
  assert_eq(@bidi.bmg('A'), None)
}

///|
test "BidiCharacterTest.txt sampled official vectors (all 91,707 source cases)" {
  assert_eq(bidi_char_source_count, 91707)
  for i in 0..<bidi_char_sample_count {
    let lo = @trie.u16_le(bct_bounds, i * 2)
    let hi = @trie.u16_le(bct_bounds, (i + 1) * 2)
    let sb = StringBuilder()
    for k in lo..<hi {
      sb.write_char(@trie.u24_le(bct_cps, k * 3).unsafe_to_char())
    }
    let dir : @bidi.ParagraphDirection = match bct_pdir[i].to_int() {
      0 => Ltr
      1 => Rtl
      _ => AutoLtr
    }
    let info = @bidi.BidiInfo::analyze(sb.to_string(), dir~)
    assert_eq(info.paragraph_level(), bct_plvl[i].to_int())
    let (lvls, ord) = info.visual_indices()
    for k in lo..<hi {
      let want = bct_lvls[k].to_int()
      if want != 255 {
        assert_eq(lvls[k - lo], want)
      }
    }
    let olo = @trie.u16_le(bct_obounds, i * 2)
    let ohi = @trie.u16_le(bct_obounds, (i + 1) * 2)
    assert_eq(ord.length(), ohi - olo)
    for k in olo..<ohi {
      assert_eq(ord[k - olo], bct_ord[k].to_int())
    }
  }
}

///|
test "BidiTest.txt sampled official class-sequence vectors (490,846 source cases)" {
  assert_eq(bidi_test_source_count, 490846)
  for i in 0..<bidi_test_sample_count {
    let lo = @trie.u16_le(bt_bounds, i * 2)
    let hi = @trie.u16_le(bt_bounds, (i + 1) * 2)
    let classes : Array[@moonucd.Bidi] = []
    for k in lo..<hi {
      classes.push(bidi_enum[bt_cls[k].to_int()])
    }
    let bits = bt_bits[i].to_int()
    let olo = @trie.u16_le(bt_obounds, i * 2)
    let ohi = @trie.u16_le(bt_obounds, (i + 1) * 2)
    let dirs : Array[(Int32, @bidi.ParagraphDirection)] = [
      (1, AutoLtr),
      (2, Ltr),
      (4, Rtl),
    ]
    for pair in dirs {
      if (bits & pair.0) == 0 {
        continue
      }
      let (_, lvls, ord) = @bidi.analyze_classes(classes, dir=pair.1)
      for k in lo..<hi {
        let want = bt_lvls[k].to_int()
        if want != 255 {
          assert_eq(lvls[k - lo], want)
        }
      }
      assert_eq(ord.length(), ohi - olo)
      for k in olo..<ohi {
        assert_eq(ord[k - olo], bt_ord[k].to_int())
      }
    }
  }
}

///|
test "reorder_line visually reorders mixed LTR/RTL text with N0 brackets and L4 mirroring" {
  // In "abc אב (123)", EN inside brackets counts as R under N0 so "(123)" stays
  // in the RTL run (level 1, with digits at level 2) and mirrors brackets under L4.
  let s = "abc \u{05D0}\u{05D1} (123)"
  let info = @bidi.BidiInfo::analyze(s, dir=Ltr)
  assert_eq(info.paragraph_level(), 0)
  let (vis, runs) = info.reorder_line()
  assert_eq(vis, "abc (123) \u{05D1}\u{05D0}")
  assert_true(runs.length() >= 3)
  let rtl_info = @bidi.BidiInfo::analyze("\u{05D0}(\u{05D1})", dir=Rtl)
  let (rtl_vis, _) = rtl_info.reorder_line()
  // Logical: א ( ב ) -> Visual RTL with L4 mirroring: ( ב ) א
  assert_eq(rtl_vis, "(\u{05D1})\u{05D0}")
}
