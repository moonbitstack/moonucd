///|
/// The ranges the category covers: closed intervals, ascending by their
/// start, neighbours joined, so that a matcher can hold a set of characters
/// as a list instead of a predicate.
pub fn Category::ranges(self : Category) -> Array[(Int32, Int32)] {
  let mut i = 0
  while categories[i] != self {
    i += 1
  }
  @trie.decode_ranges(
    cat_ranges_blob,
    @trie.u24_le(cat_ranges_offs, i * 3),
    @trie.u24_le(cat_ranges_offs, (i + 1) * 3),
  )
}

///|
/// The ranges the binary property covers: closed intervals, ascending by their
/// start, neighbours joined.
pub fn Property::ranges(self : Property) -> Array[(Int32, Int32)] {
  let mut i = 0
  while properties[i] != self {
    i += 1
  }
  @trie.decode_ranges(
    prop_ranges_blob,
    @trie.u24_le(prop_ranges_offs, i * 3),
    @trie.u24_le(prop_ranges_offs, (i + 1) * 3),
  )
}
