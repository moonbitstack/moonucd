///|
priv struct LbToken {
  idx : Int32
  cls : Int32
  cp : Int32
  gc : Int32
  pi : Bool
  pf : Bool
  mut zwj : Bool
}

///|
fn build_tokens(
  lb : Array[Int32],
  cps : Array[Int32],
  gc : Array[Int32],
) -> (Array[LbToken], Array[Bool]) {
  let tokens : Array[LbToken] = []
  let absorbed : Array[Bool] = []
  for i = 0; i < cps.length(); i = i + 1 {
    let c = lb[i]
    if c == lb_cm || c == lb_zwj {
      let absorbable = tokens.length() > 0 &&
        ({
          let last = tokens[tokens.length() - 1]
          !(last.cls == lb_bk ||
          last.cls == lb_cr ||
          last.cls == lb_lf ||
          last.cls == lb_nl ||
          last.cls == lb_sp ||
          last.cls == lb_zw ||
          last.cls == lb_zwj)
        })
      if absorbable {
        if c == lb_zwj {
          let t = tokens[tokens.length() - 1]
          t.zwj = true
          tokens[tokens.length() - 1] = t
        }
        absorbed.push(true)
      } else {
        tokens.push({
          idx: i,
          cls: if c == lb_zwj {
            lb_zwj
          } else {
            lb_al
          },
          cp: cps[i],
          gc: gc[i],
          pi: false,
          pf: false,
          zwj: false,
        })
        absorbed.push(false)
      }
    } else {
      let g = gc[i]
      tokens.push({
        idx: i,
        cls: c,
        cp: cps[i],
        gc: g,
        pi: g == gc_pi,
        pf: g == gc_pf,
        zwj: false,
      })
      absorbed.push(false)
    }
  }
  (tokens, absorbed)
}

///|
fn break_at(tokens : Array[LbToken], k : Int32) -> Bool {
  let left = tokens[k - 1]
  let right = tokens[k]
  let lcls = left.cls
  let rcls = right.cls
  let nxt = if k + 1 < tokens.length() { tokens[k + 1].cls } else { -1 }
  if lcls == lb_bk {
    return true
  }
  if lcls == lb_cr && rcls == lb_lf {
    return false
  }
  if lcls == lb_cr || lcls == lb_lf || lcls == lb_nl {
    return true
  }
  if rcls == lb_bk || rcls == lb_cr || rcls == lb_lf || rcls == lb_nl {
    return false
  }
  if rcls == lb_sp || rcls == lb_zw {
    return false
  }
  if lcls == lb_zw {
    return true
  }
  if lcls == lb_sp {
    let j = back_skip_sp(tokens, k - 1)
    if j >= 0 && tokens[j].cls == lb_zw {
      return true
    }
  }
  if lcls == lb_zwj || left.zwj || rcls == lb_wj || lcls == lb_wj {
    return false
  }
  if lcls == lb_gl {
    return false
  }
  if rcls == lb_gl &&
    lcls != lb_sp &&
    lcls != lb_ba &&
    lcls != lb_hy &&
    lcls != lb_hh {
    return false
  }
  if lcls == lb_sp && rcls == lb_is && nxt == lb_nu {
    return true
  }
  if rcls == lb_ex ||
    rcls == lb_cl ||
    rcls == lb_cp ||
    rcls == lb_sy ||
    rcls == lb_is {
    return false
  }
  if lcls == lb_op {
    return false
  }
  if lcls == lb_sp {
    let j = back_skip_sp(tokens, k - 1)
    if j >= 0 && tokens[j].cls == lb_op {
      return false
    }
  }
  if rcls != lb_sp {
    let mut j = k - 1
    while j >= 0 && tokens[j].cls == lb_sp {
      j -= 1
    }
    if j >= 0 && tokens[j].cls == lb_qu && tokens[j].pi {
      let p = j - 1
      if p < 0 || before_quote(tokens[p].cls) {
        return false
      }
    }
  }
  if rcls == lb_qu && right.pf {
    if k + 1 >= tokens.length() || after_close(nxt) {
      return false
    }
  }
  if rcls == lb_ns {
    let j = back_skip_sp(tokens, k - 1)
    if j >= 0 && (tokens[j].cls == lb_cl || tokens[j].cls == lb_cp) {
      return false
    }
  }
  if rcls == lb_b2 {
    let j = back_skip_sp(tokens, k)
    if j >= 0 && tokens[j].cls == lb_b2 {
      return false
    }
  }
  if lcls == lb_sp {
    return true
  }
  if rcls == lb_qu && !right.pi {
    return false
  }
  if lcls == lb_qu && !left.pf {
    return false
  }
  if rcls == lb_qu && !is_ea_char(lcls, left.cp) {
    return false
  }
  if rcls == lb_qu {
    if k + 1 >= tokens.length() ||
      !is_ea_char(tokens[k + 1].cls, tokens[k + 1].cp) {
      return false
    }
  }
  if lcls == lb_qu && !is_ea_char(rcls, right.cp) {
    return false
  }
  if lcls == lb_qu {
    if k - 2 < 0 || !is_ea_char(tokens[k - 2].cls, tokens[k - 2].cp) {
      return false
    }
  }
  if lcls == lb_cb || rcls == lb_cb {
    return true
  }
  if (lcls == lb_hy || lcls == lb_hh) && (rcls == lb_al || rcls == lb_hl) {
    if k - 2 < 0 || ctx_before(tokens[k - 2].cls) {
      return false
    }
  }
  if rcls == lb_ba ||
    rcls == lb_hy ||
    rcls == lb_ns ||
    rcls == lb_hh ||
    lcls == lb_bb {
    return false
  }
  if (lcls == lb_hy || lcls == lb_hh) && rcls != lb_hl {
    let mut p = k - 2
    while p >= 0 && tokens[p].cls == lb_sp {
      p -= 1
    }
    if p >= 0 && tokens[p].cls == lb_hl {
      return false
    }
  }
  if (lcls == lb_sy && rcls == lb_hl) || rcls == lb_in_ {
    return false
  }
  if (lcls == lb_al || lcls == lb_hl) && rcls == lb_nu {
    return false
  }
  if lcls == lb_nu && (rcls == lb_al || rcls == lb_hl) {
    return false
  }
  if lcls == lb_pr && (rcls == lb_id || rcls == lb_eb || rcls == lb_em) {
    return false
  }
  if (lcls == lb_id || lcls == lb_eb || lcls == lb_em) && rcls == lb_po {
    return false
  }
  if (lcls == lb_pr || lcls == lb_po) && (rcls == lb_al || rcls == lb_hl) {
    return false
  }
  if (lcls == lb_al || lcls == lb_hl) && (rcls == lb_pr || rcls == lb_po) {
    return false
  }
  let ctx = num_ctx(tokens, k)
  if (rcls == lb_po || rcls == lb_pr) && (ctx == 1 || ctx == 2 || ctx == 3) {
    return false
  }
  if (lcls == lb_po || lcls == lb_pr) &&
    rcls == lb_op &&
    (op_followed_by_nu(tokens, k) || op_followed_by_is_nu(tokens, k)) {
    return false
  }
  if rcls == lb_nu &&
    (
      ctx == 1 ||
      ctx == 2 ||
      ctx == 3 ||
      lcls == lb_pr ||
      lcls == lb_po ||
      lcls == lb_hy ||
      lcls == lb_is
    ) {
    return false
  }
  if lcls == lb_jl &&
    (rcls == lb_jl || rcls == lb_jv || rcls == lb_h2 || rcls == lb_h3) {
    return false
  }
  if (lcls == lb_jv || lcls == lb_h2) && (rcls == lb_jv || rcls == lb_jt) {
    return false
  }
  if (lcls == lb_jt || lcls == lb_h3) && rcls == lb_jt {
    return false
  }
  if (
      lcls == lb_jl ||
      lcls == lb_jv ||
      lcls == lb_jt ||
      lcls == lb_h2 ||
      lcls == lb_h3
    ) &&
    rcls == lb_po {
    return false
  }
  if lcls == lb_pr &&
    (
      rcls == lb_jl ||
      rcls == lb_jv ||
      rcls == lb_jt ||
      rcls == lb_h2 ||
      rcls == lb_h3
    ) {
    return false
  }
  if (lcls == lb_al || lcls == lb_hl) && (rcls == lb_al || rcls == lb_hl) {
    return false
  }
  if lcls == lb_ap && is_ako(rcls, right.cp) {
    return false
  }
  if is_ako(lcls, left.cp) && (rcls == lb_vf || rcls == lb_vi) {
    return false
  }
  if lcls == lb_vi &&
    is_ako(rcls, right.cp) &&
    k - 2 >= 0 &&
    is_ako(tokens[k - 2].cls, tokens[k - 2].cp) {
    return false
  }
  if is_ako(lcls, left.cp) && is_ako(rcls, right.cp) && nxt == lb_vf {
    return false
  }
  if lcls == lb_is && (rcls == lb_al || rcls == lb_hl) {
    return false
  }
  if (lcls == lb_al || lcls == lb_hl || lcls == lb_nu) &&
    rcls == lb_op &&
    right.cp != 0x2329 &&
    right.cp != 0x232A &&
    !ea_wide(right.cp) {
    return false
  }
  if (rcls == lb_al || rcls == lb_hl || rcls == lb_nu) &&
    lcls == lb_cp &&
    left.cp != 0x2329 &&
    left.cp != 0x232A &&
    !ea_wide(left.cp) {
    return false
  }
  if lcls == lb_ri && rcls == lb_ri {
    let mut count = 0
    for t in 0..<(k - 1) {
      if tokens[t].cls == lb_ri {
        count += 1
      }
    }
    if count % 2 == 0 {
      return false
    }
  }
  if lcls == lb_eb && rcls == lb_em {
    return false
  }
  if rcls == lb_em &&
    (left.gc == gc_cn || left.gc == gc_unassigned) &&
    is_ext_pict(left.cp) {
    return false
  }
  true
}
