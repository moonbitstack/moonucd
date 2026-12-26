///|
/// The version of the Unicode Character Database the BiDi tables come from.
pub fn version() -> String {
  ucd_version
}

///|
/// UAX #9 `Bidi_Mirroring_Glyph` from `BidiMirroring.txt`: returns the mirrored
/// glyph for characters with a best-fit mirroring counterpart (such as `'(' -> ')'`,
/// `'<' -> '>'`, `'«' -> '»'`), or `None` when none exists.
pub fn bmg(ch : Char) -> Char? {
  match @trie.find_u24(bmg_keys, bmg_count, ch.to_int()) {
    Some(i) => Some(@trie.u24_le(bmg_vals, i * 3).unsafe_to_char())
    None => None
  }
}

///|
fn canonical_bracket(cp : Int32) -> Int32 {
  if cp == 0x2329 {
    0x3008
  } else if cp == 0x232A {
    0x3009
  } else {
    cp
  }
}

///|
/// Look up UAX #9 `BidiBrackets.txt` entry: `(paired_cp, kind)` where `kind` is
/// `1` (opening), `2` (closing), or `0` (not a paired bracket).
fn bracket_info(cp : Int32) -> (Int32, Int32) {
  if cp < 0 {
    return (0, 0)
  }
  match @trie.find_u24(bracket_keys, bracket_count, cp) {
    Some(i) =>
      (
        canonical_bracket(@trie.u24_le(bracket_pairs, i * 3)),
        bracket_kinds[i].to_int(),
      )
    None => (0, 0)
  }
}

///|
fn is_strong_for_n0(t : Int32) -> Int32 {
  if t == bc_l {
    bc_l
  } else if t == bc_r || t == bc_en || t == bc_an {
    bc_r
  } else {
    -1
  }
}

///|
/// UAX #9 Rule N0 (BD16 paired bracket identification and resolution) over one
/// isolating run sequence `seq`.
fn resolve_n0(
  seq : Array[Int32],
  cps : Array[Int32],
  types : Array[Int32],
  orig : Array[Int32],
  e : Int32,
  sos : Int32,
) -> Unit {
  let stack_pos : Array[Int32] = []
  let stack_pair : Array[Int32] = []
  let pairs_open : Array[Int32] = []
  let pairs_close : Array[Int32] = []
  let n = seq.length()
  for k in 0..<n {
    let idx = seq[k]
    if types[idx] != bc_on {
      continue
    }
    let cp = cps[idx]
    let (pair_cp, kind) = bracket_info(cp)
    if kind == 1 {
      // BD16: stop scanning if stack reaches maximum depth 63.
      if stack_pos.length() >= 63 {
        break
      }
      stack_pos.push(k)
      stack_pair.push(pair_cp)
    } else if kind == 2 {
      let canon = canonical_bracket(cp)
      let mut sp = stack_pos.length() - 1
      while sp >= 0 {
        if stack_pair[sp] == canon {
          pairs_open.push(stack_pos[sp])
          pairs_close.push(k)
          while stack_pos.length() > sp {
            ignore(stack_pos.pop())
            ignore(stack_pair.pop())
          }
          break
        }
        sp -= 1
      }
    }
  }
  // Sort pairs by opening sequence position ascending (insertion sort; tiny N).
  let pcount = pairs_open.length()
  for i in 1..<pcount {
    let o = pairs_open[i]
    let c = pairs_close[i]
    let mut j = i - 1
    while j >= 0 && pairs_open[j] > o {
      pairs_open[j + 1] = pairs_open[j]
      pairs_close[j + 1] = pairs_close[j]
      j -= 1
    }
    pairs_open[j + 1] = o
    pairs_close[j + 1] = c
  }
  let opp = if e == bc_l { bc_r } else { bc_l }
  for p in 0..<pcount {
    let op = pairs_open[p]
    let cl = pairs_close[p]
    let mut found_e = false
    let mut found_opp = false
    for m in (op + 1)..<cl {
      let st = is_strong_for_n0(types[seq[m]])
      if st == e {
        found_e = true
        break
      } else if st == opp {
        found_opp = true
      }
    }
    let resolved = if found_e {
      e
    } else if found_opp {
      let mut ctx = sos
      let mut back = op - 1
      while back >= 0 {
        let st = is_strong_for_n0(types[seq[back]])
        if st >= 0 {
          ctx = st
          break
        }
        back -= 1
      }
      ctx
    } else {
      -1
    }
    if resolved >= 0 {
      types[seq[op]] = resolved
      types[seq[cl]] = resolved
      // N0: any following characters originally NSM inherit the bracket's type.
      let mut a = op + 1
      while a < n && orig[seq[a]] == bc_nsm {
        types[seq[a]] = resolved
        a += 1
      }
      let mut b = cl + 1
      while b < n && orig[seq[b]] == bc_nsm {
        types[seq[b]] = resolved
        b += 1
      }
    }
  }
}
