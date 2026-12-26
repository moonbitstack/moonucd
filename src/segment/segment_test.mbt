///|
/// Replay one official break test file against a boundary function.
fn replay(
  name : String,
  text : String,
  bounds : FixedArray[Int32],
  expected : String,
  boundaries : (Array[Int32]) -> Array[Bool],
) -> Unit raise {
  let cps : Array[Int32] = []
  for ch in text {
    cps.push(ch.to_int())
  }
  let exp : Array[Bool] = []
  for ch in expected {
    exp.push(ch == '1')
  }
  let count = bounds.length() - 1
  let mut pos = 0
  for i = 0; i < count; i = i + 1 {
    let case : Array[Int32] = []
    for k = bounds[i]; k < bounds[i + 1]; k = k + 1 {
      case.push(cps[k])
    }
    let got = boundaries(case)
    for k = 0; k < case.length() - 1; k = k + 1 {
      if got[k] != exp[pos + k] {
        fail(
          "\{name} case \{i}, boundary \{k}: got \{got[k]}, want \{exp[pos + k]}",
        )
      }
    }
    pos += case.length() - 1
  }
}

///|
test "grapheme cluster boundaries (GraphemeBreakTest.txt)" {
  replay(
    "grapheme", grapheme_text, grapheme_bounds, grapheme_expected, @segment.grapheme_boundaries,
  )
}

///|
test "word boundaries (WordBreakTest.txt)" {
  replay(
    "word", word_text, word_bounds, word_expected, @segment.word_boundaries,
  )
}

///|
test "sentence boundaries (SentenceBreakTest.txt)" {
  replay(
    "sentence", sentence_text, sentence_bounds, sentence_expected, @segment.sentence_boundaries,
  )
}

///|
test "version" {
  assert_eq(@segment.version(), "17.0.0")
}

///|
test "grapheme clusters" {
  // A combining acute accent stays with the letter it follows.
  assert_eq(@segment.grapheme_clusters("A\u{0301}b"), ["A\u{0301}", "b"])
  // CRLF is a single cluster.
  assert_eq(@segment.grapheme_clusters("a\r\nb"), ["a", "\r\n", "b"])
  // A regional indicator pair is one cluster, so three leave one on its own.
  assert_eq(@segment.grapheme_clusters("\u{1F1E6}\u{1F1E7}\u{1F1E8}"), [
    "\u{1F1E6}\u{1F1E7}", "\u{1F1E8}",
  ])
  assert_eq(@segment.grapheme_clusters("").length(), 0)
}

///|
test "words" {
  assert_eq(@segment.words("Hello, world!"), ["Hello", ",", " ", "world", "!"])
  // A number keeps its internal separator.
  assert_eq(@segment.words("3.14"), ["3.14"])
  // A full stop between letters only joins them when a letter follows directly,
  // so "Mr." splits when a space comes next.
  assert_eq(@segment.words("Mr. Smith"), ["Mr", ".", " ", "Smith"])
  assert_eq(@segment.words("e.g. this"), ["e.g", ".", " ", "this"])
  assert_eq(@segment.words("").length(), 0)
}

///|
test "sentences" {
  assert_eq(@segment.sentences("One. Two!"), ["One. ", "Two!"])
  // A lowercase word after a full stop continues the sentence.
  assert_eq(@segment.sentences("etc. more"), ["etc. more"])
  assert_eq(@segment.sentences("").length(), 0)
}

///|
test "property values" {
  assert_eq(@segment.gcb_property('\u{0301}') == @segment.Extend, true)
  assert_eq(@segment.wb_property('a') == @segment.ALetter, true)
  assert_eq(@segment.sb_property('.') == @segment.ATerm, true)
}

///|
test "the cluster and the word at an offset" {
  let s = "e\u{0301}x 🇯🇵!"
  assert_eq(@segment.grapheme_at(s, 0), (0, 2))
  assert_eq(@segment.grapheme_at(s, 1), (0, 2))
  assert_eq(@segment.grapheme_at(s, 4), (4, 8))
  assert_eq(@segment.grapheme_at(s, 99), (99, 99))
  // An offset outside the string has no piece: the answer is the offset itself.
  assert_eq(@segment.grapheme_at(s, -1), (-1, -1))
  let words = "hello, world"
  assert_eq(@segment.word_at(words, 2), (0, 5))
  assert_eq(@segment.word_at(words, 9), (7, 12))
  assert_eq(@segment.word_at(words, 5), (5, 6))
  assert_eq(@segment.word_at(words, -1), (-1, -1))
}

///|
test "the vectors hold every case the official files have" {
  assert_eq(grapheme_bounds.length() - 1, grapheme_case_count)
  assert_eq(word_bounds.length() - 1, word_case_count)
  assert_eq(sentence_bounds.length() - 1, sentence_case_count)
}

///|
test "zero-copy iterators, words_alnum, sentence_at and prev_grapheme_boundary" {
  let s = "Hello, world! 🇨🇳e\u{0301} 3.14 中文."
  let gs : Array[String] = @segment.graphemes_iter(s)
    .map(v => v.to_owned())
    .collect()
  assert_eq(gs, @segment.grapheme_clusters(s))
  let ws : Array[String] = @segment.words_iter(s)
    .map(v => v.to_owned())
    .collect()
  assert_eq(ws, @segment.words(s))
  let ss : Array[String] = @segment.sentences_iter(s)
    .map(v => v.to_owned())
    .collect()
  assert_eq(ss, @segment.sentences(s))
  let alnum : Array[String] = @segment.words_alnum(s).map(v => v.to_owned())
  assert_eq(alnum, ["Hello", "world", "e\u{0301}", "3.14", "中", "文"])
  assert_eq(@segment.sentence_at("One. Two! Three?", 6), (5, 10))
  assert_eq(@segment.sentence_at("One. Two!", -1), (-1, -1))
  let g = "e\u{0301}x🇯🇵!"
  assert_eq(@segment.prev_grapheme_boundary(g, 0), None)
  assert_eq(@segment.prev_grapheme_boundary(g, 2), Some(0))
  assert_eq(@segment.prev_grapheme_boundary(g, 3), Some(2))
  assert_eq(@segment.prev_grapheme_boundary(g, 7), Some(3))
  assert_eq(@segment.prev_grapheme_boundary(g, 8), Some(7))
}

///|
fn stream_offsets_by_chunks(
  s : String,
  chunk_sizes : Array[Int32],
  kind : Int32,
) -> Array[Int32] {
  let cps : Array[Int32] = []
  let offs : Array[Int32] = []
  let mut off = 0
  for ch in s {
    cps.push(ch.to_int())
    offs.push(off)
    off += ch.utf16_len()
  }
  offs.push(off)
  let gs = @segment.GraphemeStream::new()
  let ws = @segment.WordStream::new()
  let ss = @segment.SentenceStream::new()
  let out : Array[Int32] = []
  let mut i = 0
  let mut ci = 0
  while i < cps.length() {
    let step = chunk_sizes[ci % chunk_sizes.length()]
    ci += 1
    let end_i = if i + step < cps.length() { i + step } else { cps.length() }
    let chunk = s.exact_view(start=offs[i], end=offs[end_i])
    let eof = end_i == cps.length()
    let emitted = match kind {
      0 => gs.feed(chunk, eof~)
      1 => ws.feed(chunk, eof~)
      _ => ss.feed(chunk, eof~)
    }
    for b in emitted {
      out.push(b)
    }
    i = end_i
  }
  if cps.length() == 0 {
    let emitted = match kind {
      0 => gs.feed("", eof=true)
      1 => ws.feed("", eof=true)
      _ => ss.feed("", eof=true)
    }
    for b in emitted {
      out.push(b)
    }
  }
  out
}

///|
test "GraphemeStream, WordStream and SentenceStream match whole-string under arbitrary 1..7 splits" {
  let samples = [
    "", "a", "Hello, world! Mr. Smith paid $3.14.", "🇨🇳🇯🇵🇺🇸👨‍👩‍👧‍👦 e\u{0301}\u{0323} a\r\nb\r\n",
    "One. Two! etc. more? (1) A. B. 'Hi.'", "क्\u{200D}ष Hebrew א'ב\"ג 1,234.56 カタカナ_test",
  ]
  let splits = [[1], [2], [3], [5], [7], [1, 3, 2, 7, 1, 4, 2]]
  for s in samples {
    let want_g : Array[Int32] = []
    let mut off = 0
    for v in @segment.graphemes_iter(s) {
      off += v.length()
      want_g.push(off)
    }
    let want_w : Array[Int32] = []
    off = 0
    for v in @segment.words_iter(s) {
      off += v.length()
      want_w.push(off)
    }
    let want_s : Array[Int32] = []
    off = 0
    for v in @segment.sentences_iter(s) {
      off += v.length()
      want_s.push(off)
    }
    for chunk_sizes in splits {
      assert_eq(stream_offsets_by_chunks(s, chunk_sizes, 0), want_g)
      assert_eq(stream_offsets_by_chunks(s, chunk_sizes, 1), want_w)
      assert_eq(stream_offsets_by_chunks(s, chunk_sizes, 2), want_s)
    }
  }
}
