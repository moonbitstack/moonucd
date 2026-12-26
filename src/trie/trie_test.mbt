///|
test "u16_le, u24_le, u32_le and read_varint" {
  let slab : Bytes = b"\x34\x12\x56\x78\x80\x01\xFF\x01"
  assert_eq(@trie.u16_le(slab, 0), 0x1234)
  assert_eq(@trie.u24_le(slab, 0), 0x561234)
  assert_eq(@trie.u32_le(slab, 0), 0x78561234)
  assert_eq(@trie.read_varint(slab, 4), (128, 6))
  assert_eq(@trie.read_varint(slab, 6), (255, 8))
}

///|
test "decode_ranges decodes delta-varint intervals" {
  // [0x30..0x39] -> gap=0x30, span=9; [0x41..0x5A] -> gap=0x41-0x39-1=7, span=25
  let slab : Bytes = b"\x30\x09\x07\x19"
  assert_eq(@trie.decode_ranges(slab, 0, slab.length()), [
    (0x30, 0x39),
    (0x41, 0x5A),
  ])
}

///|
test "CodePointTrie BMP and supplementary lookup" {
  // Minimal 1-byte-width trie with 2 leaf blocks (blk 0 all 0, blk 1 has 42 at idx 1, 99 at idx 5)
  let bmp = FixedArray::make(2048, b'\x00')
  // BMP block 1 covers 0x0040..0x007F; point it to leaf block 1.
  bmp[2] = b'\x01'
  let supp_l1 = FixedArray::make(512, b'\x00')
  // Supp plane 1 (0x10000..0x10FFF): l1 idx 0 -> l2 blk 0
  let supp_l2 = FixedArray::make(128, b'\x00')
  // Supp 0x10000..0x1003F -> leaf blk 1
  supp_l2[0] = b'\x01'
  let data = FixedArray::make(128, b'\x00')
  data[64 + 1] = b'\x2A' // 42 -> U+0041 ('A') and U+10001
  data[64 + 5] = b'\x63' // 99 -> U+0045 ('E') and U+10005
  let trie = @trie.CodePointTrie::raw(
    Bytes::from_array(bmp),
    Bytes::from_array(supp_l1),
    Bytes::from_array(supp_l2),
    Bytes::from_array(data),
    1,
  )
  assert_eq(trie.get('A'), 42)
  assert_eq(trie.get('E'), 99)
  assert_eq(trie.get('B'), 0)
  assert_eq(trie.get_cp(0x10001), 42)
  assert_eq(trie.get_cp(0x10005), 99)
  assert_eq(trie.get_cp(0x10002), 0)
  assert_eq(trie.get_cp(0x10FFFF), 0)
  assert_eq(trie.get_cp(-1), 0)
}

///|
test "PrefixLexicon decodes front-coded strings" {
  // Block 0 (size 4): "LATIN A", "LATIN B", "LATIN SMALL A"
  let entries : Bytes = b"\x00\x07LATIN A\x06\x01B\x06\x07SMALL A"
  let offsets : Bytes = b"\x00\x00\x00"
  let lex = @trie.PrefixLexicon::new(offsets, entries, 4, 3)
  assert_eq(lex.length(), 3)
  assert_eq(lex.get(0), "LATIN A")
  assert_eq(lex.get(1), "LATIN B")
  assert_eq(lex.get(2), "LATIN SMALL A")
}

///|
test "find_delta_cp locates sorted code points" {
  // Block 0 (size 4): [0x41, 0x42, 0x45, 0x100] -> deltas: 1, 3, 187 (0xBB = \xBB\x01)
  let block_cps : Bytes = b"\x41\x00\x00"
  let block_offsets : Bytes = b"\x00\x00\x00"
  let deltas : Bytes = b"\x01\x03\xBB\x01"
  assert_eq(
    @trie.find_delta_cp(block_cps, block_offsets, deltas, 4, 4, 0x41),
    Some(0),
  )
  assert_eq(
    @trie.find_delta_cp(block_cps, block_offsets, deltas, 4, 4, 0x42),
    Some(1),
  )
  assert_eq(
    @trie.find_delta_cp(block_cps, block_offsets, deltas, 4, 4, 0x45),
    Some(2),
  )
  assert_eq(
    @trie.find_delta_cp(block_cps, block_offsets, deltas, 4, 4, 0x100),
    Some(3),
  )
  assert_eq(
    @trie.find_delta_cp(block_cps, block_offsets, deltas, 4, 4, 0x43),
    None,
  )
  assert_eq(@trie.get_delta_cp(block_cps, block_offsets, deltas, 4, 0), 0x41)
  assert_eq(@trie.get_delta_cp(block_cps, block_offsets, deltas, 4, 3), 0x100)
}
