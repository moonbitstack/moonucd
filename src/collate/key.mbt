///|
fn push_u16_be(buf : Array[Byte], v : Int32) -> Unit {
  buf.push(((v >> 8) & 0xFF).to_byte())
  buf.push((v & 0xFF).to_byte())
}

///|
fn build_sort_key(
  s : StringView,
  cfg : @moonucd.CollateConfig,
  tailoring : &Tailoring?,
) -> Bytes {
  let nfd = @normalize.normalize(NFD, s)
  let ces = collect_ces(nfd, cfg.numeric, tailoring)
  let l1 : Array[Int32] = []
  let l2 : Array[Int32] = []
  let l3 : Array[Int32] = []
  let l4 : Array[Int32] = []
  let shifted = cfg.alternate is Shifted
  let mut after_var = false
  for ce in ces {
    if shifted {
      if ce.variable && ce.l1 != 0 {
        after_var = true
        l4.push(ce.l1)
        continue
      }
      if ce.l1 == 0 && ce.l2 == 0 && ce.l3 == 0 {
        continue
      }
      if ce.l1 == 0 {
        if after_var {
          continue
        }
        if ce.l2 != 0 {
          l2.push(ce.l2)
        }
        if ce.l3 != 0 {
          l3.push(ce.l3)
        }
        l4.push(0xFFFF)
      } else {
        after_var = false
        l1.push(ce.l1)
        if ce.l2 != 0 {
          l2.push(ce.l2)
        }
        if ce.l3 != 0 {
          l3.push(ce.l3)
        }
        l4.push(0xFFFF)
      }
    } else {
      if ce.l1 != 0 {
        l1.push(ce.l1)
      }
      if ce.l2 != 0 {
        l2.push(ce.l2)
      }
      if ce.l3 != 0 {
        l3.push(ce.l3)
      }
    }
  }
  let max_lvl = match cfg.strength {
    Primary => 1
    Secondary => 2
    Tertiary => 3
    Quaternary => 4
    Identical => 5
  }
  let out : Array[Byte] = []
  for w in l1 {
    push_u16_be(out, w)
  }
  if max_lvl >= 2 {
    push_u16_be(out, 0)
    if cfg.backwards {
      let mut k = l2.length() - 1
      while k >= 0 {
        push_u16_be(out, l2[k])
        k -= 1
      }
    } else {
      for w in l2 {
        push_u16_be(out, w)
      }
    }
  }
  if max_lvl >= 3 {
    push_u16_be(out, 0)
    for w in l3 {
      push_u16_be(out, w)
    }
  }
  if max_lvl >= 4 {
    push_u16_be(out, 0)
    for w in l4 {
      push_u16_be(out, w)
    }
  }
  if max_lvl >= 5 {
    push_u16_be(out, 0)
    for ch in nfd {
      let cp = ch.to_int()
      out.push(((cp >> 16) & 0xFF).to_byte())
      out.push(((cp >> 8) & 0xFF).to_byte())
      out.push((cp & 0xFF).to_byte())
    }
  }
  Bytes::from_array(out)
}

///|
/// Produce a binary-comparable UTS #10 UCA sort key for `s` under `@moonknob`
/// `CollateConfig` and optional open `Tailoring`.
///
/// Invariant: `Bytes::lexical_compare(sort_key(a), sort_key(b)) == compare_uca(a, b)`.
#callsite(autofill(loc))
pub fn sort_key(
  s : StringView,
  config~ : @moonucd.CollateConfig = @moonucd.collate_config,
  strength? : CollateStrength,
  alternate? : AlternateHandling,
  numeric? : Bool,
  backwards? : Bool,
  tailoring? : &Tailoring,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[@moonucd.CollateConfig] = Ignore,
  loc~ : SourceLoc,
) -> Bytes {
  let cfg = @moonucd.resolve_collate_config(
    config~,
    strength?,
    alternate?,
    numeric?,
    backwards?,
    wins~,
    clash~,
    loc~,
  )
  build_sort_key(s, cfg, tailoring)
}

///|
/// Compare two strings under the UTS #10 Unicode Collation Algorithm,
/// returning `-1`, `0`, or `1`, guaranteed equal to
/// `Bytes::lexical_compare(sort_key(a), sort_key(b))`.
#callsite(autofill(loc))
pub fn compare_uca(
  a : StringView,
  b : StringView,
  config~ : @moonucd.CollateConfig = @moonucd.collate_config,
  strength? : CollateStrength,
  alternate? : AlternateHandling,
  numeric? : Bool,
  backwards? : Bool,
  tailoring? : &Tailoring,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[@moonucd.CollateConfig] = Ignore,
  loc~ : SourceLoc,
) -> Int32 {
  let cfg = @moonucd.resolve_collate_config(
    config~,
    strength?,
    alternate?,
    numeric?,
    backwards?,
    wins~,
    clash~,
    loc~,
  )
  let ka = build_sort_key(a, cfg, tailoring)
  let kb = build_sort_key(b, cfg, tailoring)
  ka.lexical_compare(kb)
}
