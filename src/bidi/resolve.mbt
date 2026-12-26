///|
/// UAX #9 X10: construct isolating run sequences from non-X9 level runs and
/// resolve W1–W7, N0–N2, I1–I2 on each sequence.
fn resolve_sequences(
  cps : Array[Int32],
  orig : Array[Int32],
  types : Array[Int32],
  levels : Array[Int32],
  para_level : Int32,
) -> Unit {
  let n = orig.length()
  let run_chars : Array[Array[Int32]] = []
  let run_level : Array[Int32] = []
  for i in 0..<n {
    if is_x9_removed(orig[i]) {
      continue
    }
    let lvl = levels[i]
    if run_chars.length() > 0 && run_level[run_level.length() - 1] == lvl {
      run_chars[run_chars.length() - 1].push(i)
    } else {
      run_chars.push([i])
      run_level.push(lvl)
    }
  }
  let rc = run_chars.length()
  let next_run = Array::make(rc, -1)
  let has_prev = Array::make(rc, false)
  for r in 0..<rc {
    let chars = run_chars[r]
    let last_idx = chars[chars.length() - 1]
    if is_iso_init(orig[last_idx]) {
      let mut depth : Int32 = 1
      for j in (r + 1)..<rc {
        let jchars = run_chars[j]
        for idx in jchars {
          if is_iso_init(orig[idx]) {
            depth += 1
          } else if orig[idx] == bc_pdi {
            depth -= 1
            if depth == 0 {
              if idx == jchars[0] && run_level[j] == run_level[r] {
                next_run[r] = j
                has_prev[j] = true
              }
              break
            }
          }
        }
        if depth == 0 {
          break
        }
      }
    }
  }
  for r in 0..<rc {
    if has_prev[r] {
      continue
    }
    let seq : Array[Int32] = []
    let mut cur = r
    let mut last_run = r
    while cur >= 0 {
      for idx in run_chars[cur] {
        seq.push(idx)
      }
      last_run = cur
      cur = next_run[cur]
    }
    let seq_lvl = run_level[r]
    let prev_lvl = if r > 0 { run_level[r - 1] } else { para_level }
    let last_char = seq[seq.length() - 1]
    let next_lvl = if is_iso_init(orig[last_char]) || last_run + 1 >= rc {
      para_level
    } else {
      run_level[last_run + 1]
    }
    let sos = dir_of(if seq_lvl > prev_lvl { seq_lvl } else { prev_lvl })
    let eos = dir_of(if seq_lvl > next_lvl { seq_lvl } else { next_lvl })
    resolve_weak_neutral_implicit(
      seq, cps, orig, types, levels, seq_lvl, sos, eos,
    )
  }
}

///|
fn resolve_weak_neutral_implicit(
  seq : Array[Int32],
  cps : Array[Int32],
  orig : Array[Int32],
  types : Array[Int32],
  levels : Array[Int32],
  seq_lvl : Int32,
  sos : Int32,
  eos : Int32,
) -> Unit {
  let m = seq.length()
  // W1: NSM
  for k in 0..<m {
    let idx = seq[k]
    if types[idx] == bc_nsm {
      let prev = if k == 0 { sos } else { types[seq[k - 1]] }
      types[idx] = if is_iso_init(prev) || prev == bc_pdi {
        bc_on
      } else {
        prev
      }
    }
  }
  // W2 & W3: EN after AL -> AN, then AL -> R
  let mut strong = sos
  for k in 0..<m {
    let idx = seq[k]
    let t = types[idx]
    if t == bc_l || t == bc_r || t == bc_al {
      strong = t
    } else if t == bc_en && strong == bc_al {
      types[idx] = bc_an
    }
  }
  for k in 0..<m {
    if types[seq[k]] == bc_al {
      types[seq[k]] = bc_r
    }
  }
  // W4: single ES/CS between numbers
  for k in 1..<(m - 1) {
    let idx = seq[k]
    let t = types[idx]
    let lt = types[seq[k - 1]]
    let rt = types[seq[k + 1]]
    if t == bc_es && lt == bc_en && rt == bc_en {
      types[idx] = bc_en
    } else if t == bc_cs &&
      ((lt == bc_en && rt == bc_en) || (lt == bc_an && rt == bc_an)) {
      types[idx] = lt
    }
  }
  // W5: ET adjacent to EN -> EN
  let mut k = 0
  while k < m {
    if types[seq[k]] == bc_et {
      let start = k
      while k < m && types[seq[k]] == bc_et {
        k += 1
      }
      let before_en = start > 0 && types[seq[start - 1]] == bc_en
      let after_en = k < m && types[seq[k]] == bc_en
      if before_en || after_en {
        for j in start..<k {
          types[seq[j]] = bc_en
        }
      }
    } else {
      k += 1
    }
  }
  // W6: remaining ES/ET/CS -> ON
  for i in 0..<m {
    let t = types[seq[i]]
    if t == bc_es || t == bc_et || t == bc_cs {
      types[seq[i]] = bc_on
    }
  }
  // W7: EN after L -> L
  strong = sos
  for i in 0..<m {
    let idx = seq[i]
    let t = types[idx]
    if t == bc_l || t == bc_r {
      strong = t
    } else if t == bc_en && strong == bc_l {
      types[idx] = bc_l
    }
  }
  // N0: Paired brackets
  let e = dir_of(seq_lvl)
  resolve_n0(seq, cps, types, orig, e, sos)
  // N1 & N2: Neutral and isolate resolution
  let mut p = 0
  while p < m {
    if is_ni(types[seq[p]]) {
      let start = p
      while p < m && is_ni(types[seq[p]]) {
        p += 1
      }
      let lraw = if start == 0 { sos } else { types[seq[start - 1]] }
      let rraw = if p == m { eos } else { types[seq[p]] }
      let ldir = if lraw == bc_l { bc_l } else { bc_r }
      let rdir = if rraw == bc_l { bc_l } else { bc_r }
      let fill = if ldir == rdir { ldir } else { e }
      for j in start..<p {
        types[seq[j]] = fill
      }
    } else {
      p += 1
    }
  }
  // I1 & I2: Implicit levels
  for i in 0..<m {
    let idx = seq[i]
    let t = types[idx]
    if seq_lvl % 2 == 0 {
      if t == bc_r {
        levels[idx] = seq_lvl + 1
      } else if t == bc_an || t == bc_en {
        levels[idx] = seq_lvl + 2
      }
    } else if t == bc_l || t == bc_en || t == bc_an {
      levels[idx] = seq_lvl + 1
    }
  }
}
