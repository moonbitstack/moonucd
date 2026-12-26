///|
/// The number of terminal cells `s` occupies, or -1 when it holds a control
/// character. A Zero Width Joiner hides the character after it, so an emoji
/// sequence counts once, and a Variation Selector 16 (U+FE0F) after a
/// character that takes an emoji presentation widens it by one cell.
/// `ambiguous` is as for `width`.
pub fn text_width(s : StringView, ambiguous? : Int32) -> Int32 {
  measure(s, ambiguous, false, 0)
}

///|
/// Cluster-aware terminal display width configured via `@moonknob.Merge`
/// (`@moonucd.WidthConfig`): supports `ambiguous` cell width, transparent
/// ANSI CSI/OSC escape sequence skipping (`strip_ansi`), and tab-stop alignment
/// (`tab_width`).
#callsite(autofill(loc))
pub fn text_width_with(
  s : StringView,
  config~ : @moonucd.WidthConfig = @moonucd.width_config,
  ambiguous? : Int32,
  strip_ansi? : Bool,
  tab_width? : Int32,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[@moonucd.WidthConfig] = Ignore,
  loc~ : SourceLoc,
) -> Int32 {
  let cfg = @moonucd.resolve_width_config(
    config~,
    ambiguous?,
    strip_ansi?,
    tab_width?,
    wins~,
    clash~,
    loc~,
  )
  let amb : Int32? = if cfg.ambiguous == 1 { None } else { Some(cfg.ambiguous) }
  measure(s, amb, cfg.strip_ansi, cfg.tab_width)
}

///|
/// Strip ANSI CSI (`ESC [ ... final`) and OSC (`ESC ] ... BEL/ST`) escape
/// sequences so terminal width reflects only visible characters.
fn strip_ansi_escapes(s : StringView) -> String {
  let n = s.length()
  let out = StringBuilder(capacity=n)
  let mut i : Int32 = 0
  while i < n {
    let u = s.unsafe_get(i).to_int()
    if u == 0x1B && i + 1 < n {
      let nxt = s.unsafe_get(i + 1).to_int()
      if nxt == 0x5B {
        // CSI: ESC '[' param(0x30..0x3F)* inter(0x20..0x2F)* final(0x40..0x7E)
        i += 2
        while i < n {
          let c = s.unsafe_get(i).to_int()
          i += 1
          if c >= 0x40 && c <= 0x7E {
            break
          }
        }
        continue
      }
      if nxt == 0x5D {
        // OSC: ESC ']' ... BEL (0x07) or ST (ESC '\')
        i += 2
        while i < n {
          let c = s.unsafe_get(i).to_int()
          if c == 0x07 {
            i += 1
            break
          }
          if c == 0x1B && i + 1 < n && s.unsafe_get(i + 1).to_int() == 0x5C {
            i += 2
            break
          }
          i += 1
        }
        continue
      }
    }
    if u >= 0xD800 && u <= 0xDBFF && i + 1 < n {
      let lo = s.unsafe_get(i + 1).to_int()
      if lo >= 0xDC00 && lo <= 0xDFFF {
        let cp = 0x10000 + ((u - 0xD800) << 10) + (lo - 0xDC00)
        out.write_char(cp.unsafe_to_char())
        i += 2
        continue
      }
    }
    out.write_char(u.unsafe_to_char())
    i += 1
  }
  out.to_string()
}

///|
fn measure(
  raw : StringView,
  ambiguous : Int32?,
  strip_ansi : Bool,
  tab_width : Int32,
) -> Int32 {
  let clean : StringView = if strip_ansi {
    strip_ansi_escapes(raw)[:]
  } else {
    raw
  }
  let mut total : Int32 = 0
  let mut skip_next = false
  for cluster in @segment.graphemes_iter(clean) {
    if skip_next {
      skip_next = false
      // A non-RGI ZWJ at the end of the previous cluster hid the first char here.
      let mut first = true
      let mut last : Int32 = -1
      for ch in cluster {
        let ucs = ch.to_int()
        if first {
          first = false
          continue
        }
        if ucs == 0x200D {
          skip_next = true
          continue
        }
        let w = cells(ch, ambiguous)
        if w < 0 {
          return w
        }
        if w > 0 {
          last = ucs
        }
        total += w
      }
      ignore(last)
      continue
    }
    // Single tab with configured tab_width advances to next tab stop.
    if tab_width > 0 && cluster.length() == 1 && cluster.unsafe_get(0) == 0x09 {
      total += tab_width - total % tab_width
      continue
    }
    let (cw, ends_zwj) = cluster_width(cluster, ambiguous)
    if cw < 0 {
      return cw
    }
    total += cw
    skip_next = ends_zwj
  }
  total
}

///|
/// Measure one extended grapheme cluster. Returns `(cells, trailing_zwj)`.
fn cluster_width(cluster : StringView, ambiguous : Int32?) -> (Int32, Bool) {
  // Fast check: exact RGI emoji sequence (ZWJ family, flag, keycap, skin-tone,
  // tag subflag, or single RGI emoji).
  match @emoji.classify_emoji(cluster) {
    Some(Basic) =>
      // Single basic emoji: respect default wcwidth unless VS16 widens it.
      ()
    Some(_) => return (2, false)
    None => ()
  }
  // Check for RGI emoji prefix followed only by trailing combining marks/VS.
  let cps : Array[Int32] = []
  for ch in cluster {
    cps.push(ch.to_int())
  }
  let n = cps.length()
  if n == 0 {
    return (0, false)
  }
  // Regional Indicator pair (even non-RGI pairs) is 2 cells.
  if n == 2 &&
    cps[0] >= 0x1F1E6 &&
    cps[0] <= 0x1F1FF &&
    cps[1] >= 0x1F1E6 &&
    cps[1] <= 0x1F1FF {
    return (2, false)
  }
  // Explicit VS15 (U+FE0E) text presentation narrows an emoji presentation char to 1.
  let mut has_vs15 = false
  let mut has_vs16 = false
  for cp in cps {
    if cp == 0xFE0E {
      has_vs15 = true
    } else if cp == 0xFE0F {
      has_vs16 = true
    }
  }
  if has_vs15 && !has_vs16 {
    let base = cps[0].unsafe_to_char()
    let bw = cells(base, ambiguous)
    if bw < 0 {
      return (bw, false)
    }
    if bw == 2 && @moonucd.has(base, Emoji) {
      return (1, false)
    }
    return (bw, false)
  }
  // General cluster measurement: handle ZWJ, VS16 widening, and skin-tone modifiers.
  let mut w : Int32 = 0
  let mut last : Int32 = -1
  let mut skip = false
  let mut ended_zwj = false
  for i in 0..<n {
    let ucs = cps[i]
    if skip {
      skip = false
      continue
    }
    if ucs == 0x200D {
      if i + 1 == n {
        ended_zwj = true
      } else {
        skip = true
      }
      continue
    }
    if ucs == 0xFE0F && last >= 0 {
      if is_vs16_widen(last) {
        w += 1
      }
      last = -1
      continue
    }
    // Skin-tone modifier U+1F3FB..U+1F3FF attached to an Emoji_Modifier_Base
    // merges into a single 2-cell emoji.
    if ucs >= 0x1F3FB &&
      ucs <= 0x1F3FF &&
      last >= 0 &&
      @moonucd.has(last.unsafe_to_char(), EmojiModifierBase) {
      if w < 2 {
        w = 2
      }
      continue
    }
    let ch = ucs.unsafe_to_char()
    let cw = cells(ch, ambiguous)
    if cw < 0 {
      return (cw, false)
    }
    if cw > 0 {
      last = ucs
    }
    w += cw
  }
  (w, ended_zwj)
}
