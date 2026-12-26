///|
fn boundaries_with(
  cps : Array[Int32],
  cfg : @moonucd.LineBreakConfig,
  tailoring : &Tailoring?,
) -> Array[Bool] {
  let n = cps.length()
  let lb : Array[Int32] = []
  let gc : Array[Int32] = []
  for i = 0; i < n; i = i + 1 {
    let cp = cps[i]
    let mut c = apply_style_class(cp, lb_lookup(cp), cfg)
    match tailoring {
      Some(t) =>
        c = code_of_lb(t.resolve_class(cp.unsafe_to_char(), lb_of_code(c)))
      None => ()
    }
    lb.push(c)
    gc.push(gc_lookup(cp))
  }
  let (tokens, absorbed) = build_tokens(lb, cps, gc)
  let tok_of_orig = Array::make(n, -1)
  for ti = 0; ti < tokens.length(); ti = ti + 1 {
    tok_of_orig[tokens[ti].idx] = ti
  }
  let result : Array[Bool] = []
  for i = 1; i < n; i = i + 1 {
    let mut brk = if absorbed[i] {
      false
    } else {
      let ti = tok_of_orig[i]
      if ti <= 0 {
        false
      } else {
        let base = break_at(tokens, ti)
        apply_style_break(tokens[ti - 1].cls, tokens[ti].cls, base, cfg)
      }
    }
    match tailoring {
      Some(t) =>
        brk = t.allow_break(
          cps[i - 1].unsafe_to_char(),
          lb_of_code(lb[i - 1]),
          cps[i].unsafe_to_char(),
          lb_of_code(lb[i]),
          brk,
        )
      None => ()
    }
    result.push(brk)
  }
  result
}

///|
/// The line-break boundaries of a code point sequence: `result[i]` is true when
/// a break opportunity falls between `cps[i]` and `cps[i + 1]`, following UAX #14.
pub fn linebreak_boundaries(cps : Array[Int32]) -> Array[Bool] {
  boundaries_with(cps, @moonucd.linebreak_config, None)
}

///|
fn cps_of(s : StringView) -> Array[Int32] {
  let out : Array[Int32] = []
  for ch in s {
    out.push(ch.to_int())
  }
  out
}

///|
/// The line-break opportunities of a string.
pub fn linebreaks(s : StringView) -> Array[String] {
  let cps = cps_of(s)
  let bounds = linebreak_boundaries(cps)
  let out : Array[String] = []
  if cps.length() == 0 {
    return out
  }
  let mut sb = StringBuilder()
  for i = 0; i < cps.length(); i = i + 1 {
    if i > 0 && bounds[i - 1] {
      out.push(sb.to_string())
      sb = StringBuilder()
    }
    sb.write_char(cps[i].unsafe_to_char())
  }
  out.push(sb.to_string())
  out
}

///|
fn is_mandatory_cls(cls : Int32) -> Bool {
  cls == lb_bk || cls == lb_cr || cls == lb_lf || cls == lb_nl
}

///|
/// The break opportunities inside `s`, as the UTF-16 offset each line may
/// end at and whether the line must end there (after a hard line break) or
/// only may.
pub fn breaks(s : StringView) -> Array[(Int32, Bool)] {
  breaks_with(s)
}

///|
/// Lazy iterator of `(utf16_offset, mandatory)` line-break opportunities in `s`.
pub fn breaks_iter(s : StringView) -> Iter[(Int32, Bool)] {
  let cps = cps_of(s)
  let bounds = linebreak_boundaries(cps)
  let n = cps.length()
  let mut i : Int32 = 0
  let mut offset : Int32 = 0
  Iter(() => {
    while i < n {
      let cur = cps[i]
      offset += cur.unsafe_to_char().utf16_len()
      let idx = i
      i += 1
      if idx < bounds.length() && bounds[idx] {
        return Some((offset, is_mandatory_cls(lb_lookup(cur))))
      }
    }
    None
  })
}

///|
/// Line-break opportunities inside `s` configured via `@moonknob.Merge`
/// (`@moonucd.LineBreakConfig` with CSS Text Level 4 `Strict`/`Normal`/`Loose`,
/// `break_all`, `keep_all`) and optional open `Tailoring`.
#callsite(autofill(loc))
pub fn breaks_with(
  s : StringView,
  config~ : @moonucd.LineBreakConfig = @moonucd.linebreak_config,
  style? : LineBreakStyle,
  break_all? : Bool,
  keep_all? : Bool,
  tailoring? : &Tailoring,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[@moonucd.LineBreakConfig] = Ignore,
  loc~ : SourceLoc,
) -> Array[(Int32, Bool)] {
  let cfg = @moonucd.resolve_linebreak_config(
    config~,
    style?,
    break_all?,
    keep_all?,
    wins~,
    clash~,
    loc~,
  )
  let cps = cps_of(s)
  let bounds = boundaries_with(cps, cfg, tailoring)
  let out : Array[(Int32, Bool)] = []
  let mut offset : Int32 = 0
  for i in 0..<cps.length() {
    offset += cps[i].unsafe_to_char().utf16_len()
    if i < bounds.length() && bounds[i] {
      out.push((offset, is_mandatory_cls(lb_lookup(cps[i]))))
    }
  }
  out
}

///|
/// Incremental chunk-streaming UAX #14 line breaker. Buffers only the minimal
/// lookahead required by LB9/LB15/LB19a/LB25/LB28a and compacts on hard breaks,
/// yielding break offsets bit-identical to whole-string `breaks(s)` under
/// arbitrary chunk splits.
struct LineBreakStream {
  cfg : @moonucd.LineBreakConfig
  cps : Array[Int32]
  ends : Array[Int32]
  mut emitted : Int32
  mut total_utf16 : Int32
}

///|
/// Create a fresh `LineBreakStream` with optional `LineBreakConfig`.
pub fn LineBreakStream::new(
  config~ : @moonucd.LineBreakConfig = @moonucd.linebreak_config,
) -> LineBreakStream {
  { cfg: config, cps: [], ends: [], emitted: 0, total_utf16: 0, }
}

///|
/// Reset internal buffered state to empty.
pub fn LineBreakStream::reset(self : LineBreakStream) -> Unit {
  self.cps.clear()
  self.ends.clear()
  self.emitted = 0
  self.total_utf16 = 0
}

///|
/// Feed a `chunk` of text and return newly confirmed `(utf16_offset, mandatory)`
/// line-break opportunities. Pass `eof=true` on the final chunk.
pub fn LineBreakStream::feed_breaks(
  self : LineBreakStream,
  chunk : StringView,
  eof~ : Bool = false,
) -> Array[(Int32, Bool)] {
  for ch in chunk {
    self.cps.push(ch.to_int())
    self.total_utf16 += ch.utf16_len()
    self.ends.push(self.total_utf16)
  }
  let n = self.cps.length()
  let out : Array[(Int32, Bool)] = []
  if n < 2 {
    if eof {
      self.cps.clear()
      self.ends.clear()
      self.emitted = 0
    }
    return out
  }
  let bounds = boundaries_with(self.cps, self.cfg, None)
  // Determine safe frontier: unless `eof`, keep a tail with at least 4
  // non-CM/ZWJ/SP code points so LB9/LB15/LB19a/LB25/LB28a lookaheads are final.
  let safe_end = if eof {
    n - 1
  } else {
    let mut non_space = 0
    let mut k = n - 1
    while k > 0 && non_space < 4 {
      let c = lb_lookup(self.cps[k])
      if c != lb_cm && c != lb_zwj && c != lb_sp {
        non_space += 1
      }
      k -= 1
    }
    if non_space < 4 {
      0
    } else {
      k
    }
  }
  let mut compact_at : Int32 = -1
  for i = self.emitted; i < safe_end; i = i + 1 {
    if bounds[i] {
      let cls = lb_lookup(self.cps[i])
      let mand = is_mandatory_cls(cls)
      out.push((self.ends[i], mand))
      if mand {
        compact_at = i + 1
      }
    }
  }
  if safe_end > self.emitted {
    self.emitted = safe_end
  }
  if compact_at > 0 && !eof {
    let rem = n - compact_at
    for k in 0..<rem {
      self.cps[k] = self.cps[compact_at + k]
      self.ends[k] = self.ends[compact_at + k]
    }
    for _ in 0..<compact_at {
      ignore(self.cps.pop())
      ignore(self.ends.pop())
    }
    self.emitted -= compact_at
  }
  if eof {
    self.cps.clear()
    self.ends.clear()
    self.emitted = 0
  }
  out
}

///|
/// Feed a `chunk` of text and return newly confirmed UTF-16 line-break offsets.
/// Pass `eof=true` on the final chunk.
pub fn LineBreakStream::feed(
  self : LineBreakStream,
  chunk : StringView,
  eof~ : Bool = false,
) -> Array[Int32] {
  self.feed_breaks(chunk, eof~).map(p => p.0)
}
