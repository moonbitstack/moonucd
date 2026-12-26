///|
/// Compact read-only `Bytes`-backed three-stage shift trie for Unicode scalar
/// values (`U+0000..U+10FFFF`):
/// - BMP (`0..0xFFFF`): 2-stage shift (`bmp_index[cp >> 6]` -> 64-entry leaf)
/// - Supplementary (`0x10000..0x10FFFF`): 3-stage deduplicated block table
///   (`supp_l1[s >> 12]` -> 64-entry L2 block -> 64-entry leaf block).
pub struct CodePointTrie[T] {
  bmp_index : Bytes
  supp_l1 : Bytes
  supp_l2 : Bytes
  data : Bytes
  width : Int32
  decode : (Int32) -> T
}

///|
/// Construct a typed `CodePointTrie[T]` from compact `Bytes` slabs and a raw
/// integer decoder.
pub fn[T] CodePointTrie::new(
  bmp_index : Bytes,
  supp_l1 : Bytes,
  supp_l2 : Bytes,
  data : Bytes,
  width : Int32,
  decode : (Int32) -> T,
) -> CodePointTrie[T] {
  { bmp_index, supp_l1, supp_l2, data, width, decode, }
}

///|
/// Construct an untyped `CodePointTrie[Int32]` returning raw unsigned integer
/// values directly.
pub fn CodePointTrie::raw(
  bmp_index : Bytes,
  supp_l1 : Bytes,
  supp_l2 : Bytes,
  data : Bytes,
  width : Int32,
) -> CodePointTrie[Int32] {
  { bmp_index, supp_l1, supp_l2, data, width, decode: x => x, }
}

///|
/// Look up the raw integer slot value for code point `cp`.
pub fn[T] CodePointTrie::get_raw(self : CodePointTrie[T], cp : Int32) -> Int32 {
  if cp < 0 || cp > 0x10FFFF {
    return 0
  }
  let slot = if cp < 0x10000 {
    let blk = u16_le(self.bmp_index, (cp >> 6) * 2)
    (blk << 6) | (cp & 0x3F)
  } else {
    let s = cp - 0x10000
    let l2_blk = u16_le(self.supp_l1, (s >> 12) * 2)
    let l2_idx = (l2_blk << 6) | ((s >> 6) & 0x3F)
    let leaf_blk = u16_le(self.supp_l2, l2_idx * 2)
    (leaf_blk << 6) | (s & 0x3F)
  }
  read_elem(self.data, self.width, slot)
}

///|
/// Look up the decoded value for code point `cp`.
pub fn[T] CodePointTrie::get_cp(self : CodePointTrie[T], cp : Int32) -> T {
  (self.decode)(self.get_raw(cp))
}

///|
/// Look up the decoded value for scalar character `ch`.
pub fn[T] CodePointTrie::get(self : CodePointTrie[T], ch : Char) -> T {
  self.get_cp(ch.to_int())
}

///|
fn read_elem(data : Bytes, width : Int32, slot : Int32) -> Int32 {
  let off = slot * width
  match width {
    1 => data[off].to_int()
    2 => u16_le(data, off)
    3 => u24_le(data, off)
    _ => u32_le(data, off)
  }
}

///|
/// Read a little-endian unsigned 16-bit integer at byte offset `off`.
pub fn u16_le(slab : Bytes, off : Int32) -> Int32 {
  slab[off].to_int() | (slab[off + 1].to_int() << 8)
}

///|
/// Read a little-endian unsigned 24-bit integer at byte offset `off`.
pub fn u24_le(slab : Bytes, off : Int32) -> Int32 {
  slab[off].to_int() |
  (slab[off + 1].to_int() << 8) |
  (slab[off + 2].to_int() << 16)
}

///|
/// Read a little-endian 32-bit integer at byte offset `off`.
pub fn u32_le(slab : Bytes, off : Int32) -> Int32 {
  slab[off].to_int() |
  (slab[off + 1].to_int() << 8) |
  (slab[off + 2].to_int() << 16) |
  (slab[off + 3].to_int() << 24)
}

///|
/// Decode an unsigned LEB128 varint starting at `off`, returning
/// `(value, next_off)`.
pub fn read_varint(slab : Bytes, off : Int32) -> (Int32, Int32) {
  let mut pos = off
  let mut val : Int32 = 0
  let mut shift : Int32 = 0
  while true {
    let b = slab[pos].to_int()
    pos += 1
    val = val | ((b & 0x7F) << shift)
    if (b & 0x80) == 0 {
      break
    }
    shift += 7
  }
  (val, pos)
}

///|
/// Decode delta-varint encoded inclusive `(start, end)` ranges from
/// `slab[start..end]`. Each range stores `gap = start - prev_end - 1` (or
/// `start` for the first range) and `span = end - start`.
pub fn decode_ranges(
  slab : Bytes,
  start : Int32,
  end : Int32,
) -> Array[(Int32, Int32)] {
  let out : Array[(Int32, Int32)] = []
  let mut pos = start
  let mut prev : Int32 = -1
  while pos < end {
    let (gap, p1) = read_varint(slab, pos)
    let (span, p2) = read_varint(slab, p1)
    let lo = prev + 1 + gap
    let hi = lo + span
    out.push((lo, hi))
    prev = hi
    pos = p2
  }
  out
}

///|
/// Binary search a sorted array of `count` 3-byte little-endian code points.
pub fn find_u24(slab : Bytes, count : Int32, key : Int32) -> Int32? {
  let mut a : Int32 = 0
  let mut b = count
  while a < b {
    let mid = (a + b) / 2
    let v = u24_le(slab, mid * 3)
    if v < key {
      a = mid + 1
    } else if v > key {
      b = mid
    } else {
      return Some(mid)
    }
  }
  None
}

///|
/// Binary search sorted disjoint inclusive ranges packed as 3-byte LE arrays.
pub fn find_u24_range(
  starts : Bytes,
  ends : Bytes,
  count : Int32,
  cp : Int32,
) -> Int32? {
  let mut a : Int32 = 0
  let mut b = count
  while a < b {
    let mid = (a + b) / 2
    if u24_le(ends, mid * 3) < cp {
      a = mid + 1
    } else {
      b = mid
    }
  }
  if a < count && u24_le(starts, a * 3) <= cp {
    Some(a)
  } else {
    None
  }
}

///|
/// Locate `cp` inside a block-indexed delta-varint sorted code-point table.
/// `block_cps` stores the first code point of each block (3-byte LE),
/// `block_offsets` stores the byte offset into `deltas` (3-byte LE), and
/// `deltas` stores `block_size - 1` positive gaps (`cp[k] - cp[k - 1]`) per
/// block as ULEB128.
pub fn find_delta_cp(
  block_cps : Bytes,
  block_offsets : Bytes,
  deltas : Bytes,
  block_size : Int32,
  count : Int32,
  cp : Int32,
) -> Int32? {
  if count <= 0 {
    return None
  }
  let blocks = (count + block_size - 1) / block_size
  let mut a : Int32 = 0
  let mut b = blocks
  while a < b {
    let mid = (a + b) / 2
    if u24_le(block_cps, mid * 3) <= cp {
      a = mid + 1
    } else {
      b = mid
    }
  }
  if a == 0 {
    return None
  }
  let blk = a - 1
  let base_idx = blk * block_size
  let mut cur = u24_le(block_cps, blk * 3)
  if cur == cp {
    return Some(base_idx)
  }
  let limit = if base_idx + block_size < count {
    block_size
  } else {
    count - base_idx
  }
  let mut pos = u24_le(block_offsets, blk * 3)
  for k in 1..<limit {
    let (delta, next_pos) = read_varint(deltas, pos)
    pos = next_pos
    cur += delta
    if cur == cp {
      return Some(base_idx + k)
    }
    if cur > cp {
      return None
    }
  }
  None
}

///|
/// Read the code point at `index` inside a block-indexed delta-varint table.
pub fn get_delta_cp(
  block_cps : Bytes,
  block_offsets : Bytes,
  deltas : Bytes,
  block_size : Int32,
  index : Int32,
) -> Int32 {
  let blk = index / block_size
  let rem = index % block_size
  let mut cur = u24_le(block_cps, blk * 3)
  let mut pos = u24_le(block_offsets, blk * 3)
  for _ in 0..<rem {
    let (delta, next_pos) = read_varint(deltas, pos)
    pos = next_pos
    cur += delta
  }
  cur
}

///|
/// Front-coded ASCII prefix lexicon grouped into fixed-size blocks for O(1)
/// bounded decoding of character names and large string dictionaries.
pub struct PrefixLexicon {
  block_offsets : Bytes
  entries : Bytes
  block_size : Int32
  count : Int32
}

///|
/// Create a `PrefixLexicon` over front-coded `entries` with 3-byte LE block
/// byte offsets in `block_offsets`.
pub fn PrefixLexicon::new(
  block_offsets : Bytes,
  entries : Bytes,
  block_size : Int32,
  count : Int32,
) -> PrefixLexicon {
  { block_offsets, entries, block_size, count, }
}

///|
/// Number of strings stored in the lexicon.
pub fn PrefixLexicon::length(self : PrefixLexicon) -> Int32 {
  self.count
}

///|
/// Decode entry `index` as an ASCII `String`.
pub fn PrefixLexicon::get(self : PrefixLexicon, index : Int32) -> String {
  if index < 0 || index >= self.count {
    return ""
  }
  let blk = index / self.block_size
  let rem = index % self.block_size
  let mut pos = u24_le(self.block_offsets, blk * 3)
  let buf : Array[Int32] = []
  for _ in 0..<=rem {
    let plen = self.entries[pos].to_int()
    let slen = self.entries[pos + 1].to_int()
    pos += 2
    while buf.length() > plen {
      ignore(buf.pop())
    }
    for j in 0..<slen {
      buf.push(self.entries[pos + j].to_int())
    }
    pos += slen
  }
  let sb = StringBuilder(capacity=buf.length())
  for b in buf {
    sb.write_char(b.unsafe_to_char())
  }
  sb.to_string()
}

///|
/// Concatenate an array of `Bytes` slabs into a single contiguous `Bytes`.
pub fn concat_bytes(parts : Array[Bytes]) -> Bytes {
  let mut total = 0
  for p in parts {
    total += p.length()
  }
  let out = FixedArray::make(total, b'\x00')
  let mut at = 0
  for p in parts {
    for i in 0..<p.length() {
      out[at] = p[i]
      at += 1
    }
  }
  Bytes::from_array(out)
}
