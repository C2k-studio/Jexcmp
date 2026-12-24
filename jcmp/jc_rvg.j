// jc_rvg.j -- the RISC-V (RV64) back end, version 0 (docs/design/06-riscv-xtensa.md, step R1): the function in the IR (ir_*) becomes RV64 code with the encoder of
// jc_rv.j; `-target rv64` writes an ELF for Linux riscv64 that runs on qemu-riscv64. Plain: every virtual register lives in a cell of the frame (the way the first
// x86-64 back end began); no register allocation yet. The tables (function names, calls to fix, jumps) are those of jc_x64g.j.
// Made: the integer core of the IR (constants, arithmetic, compares, loads and stores of 1/2/4/8 bytes, calls, jumps, system calls, the frame, the global area).
// Not made yet (the function that has one is "not made" with the reason, as in jc_x64g.j): doubles and vectors, atomics, bit tricks (clz, rbit ...), try / defer.
// The calling convention is that of jc_x64g.j: the arguments in the outgoing area at sp + 8 * k, the result in a0 (x10), ra (x1) is saved in the frame.
// Registers: t0 t1 t2 = x5 x6 x7 (the work), t6 = x31 (the address of a cell that is far away), s11 = x27 (the block of the thread: v28 of the IR), x28 is not used.

// a number into a register
void rvg_li(i64 rd, i64 v) { rv_li(rd, v); }

// rd = the 64 bits at sp + off (a far cell goes through t6)
void rvg_ld(i64 rd, i64 off) {
    if rv_fits12(off) { rv_ld(rd, 2, off); return; }
    rv_li(31, off);
    rv_add(31, 31, 2);
    rv_ld(rd, 31, 0);
}
void rvg_sd(i64 rs, i64 off) {
    if rv_fits12(off) { rv_sd(rs, 2, off); return; }
    rv_li(31, off);
    rv_add(31, 31, 2);
    rv_sd(rs, 31, 0);
}
// rd = sp + off
void rvg_sp_plus(i64 rd, i64 off) {
    if rv_fits12(off) { rv_addi(rd, 2, off); return; }
    rv_li(rd, off);
    rv_add(rd, rd, 2);
}

// ---- registers for the vregs (the way of x64g_assign: the live intervals of x64g_intervals, made longer over the loops, and a linear scan). x64g_vreg[v] = the
// register + 1 (0: the vreg is in its cell). Whole numbers and doubles alike (a double in an x register: fmv to the f register that works on it).
// The registers: 0 .. 8 = s0, s3 .. s10 (x8, x19 .. x26; kept by the callee: the function saves the ones it uses); 9 .. 19 = a0 .. a7, t3, t4, t5 (x10 .. x17,
// x28 .. x30), only for a vreg that lives over no instruction that may change them (rvg_clobbers). Never: t0 t1 t2 t6 (the work), s1 s2 (j2k_throw), s11 (the thread block).
// The doubles (class 1) get f registers (x64g_xr[v] = the register + 1): 0 .. 11 = fs0 .. fs11 (f8, f9, f18 .. f27, kept by the callee), 12 .. 28 = ft3 .. ft7, fa0 .. fa7,
// ft8 .. ft11 (f3 .. f7, f10 .. f17, f28 .. f31) for the call-free ones; f0 f1 f2 are the work. An f register holds the 64 bits of the cell exactly (moves are fsgnj.d,
// which keeps every bit); a vreg that is read as a float (rvg_flw) stays in its cell.
// A function with a try or a defer keeps everything in its cells (after a throw the registers hold what a deeper function left there); with a try it saves all of them.
i64 rvg_counting;                // 1: the first run, which counts the uses (x64g_use, weighted by the loop depth in x64g_weight)
i64 rvg_nsave;                   // how many of the nine kept registers this function saves (the first n of the list)
i64 rvg_saveat;                  // where: an offset from sp
i64 rvg_nfsave;                  // how many of the twelve kept f registers (after the x registers in the save area)
i64 rvg_haveiv;                  // 1: the live intervals of this function are known (rvg_assign ran): rvg_dead and the copy into the previous result use them
i64 rvg_leaf;                    // 1: nothing in the function changes ra (no call): ra is not saved
i64 rvg_lw_pos;                  // rv_pos right after an instruction whose last machine instruction alone wrote the result rvg_lw_v into its register (rvg_put1); -1: none
i64 rvg_lw_v;
i64 rvg_ga_pos;                  // d = x + v29 was just made from rvg_ga_pos to rvg_ga_end: a load or store at [d + k] that ends d takes it back and uses
i64 rvg_ga_end;                  // lui (the global address + k) + x (rvg_ga_x); -1: none
i64 rvg_ga_v;
i64 rvg_ga_x;
i64 rvg_lwf_pos;                 // the same for an f register (rvg_fput1)
i64 rvg_lwf_v;
i64 rvg_g29;                     // 1: no instruction of the function writes v29 (the address of the global area): it is made by lui where it is read, it has no cell

i64 rvg_reg_of(i64 k) {
    if k == 0 { return 8; }
    if k <= 8 { return 18 + k; }
    if k <= 16 { return 1 + k; }
    return 11 + k;
}
i64 rvg_freg_of(i64 k) {
    if k <= 1 { return 8 + k; }
    if k <= 11 { return 16 + k; }
    if k <= 16 { return k - 9; }
    if k <= 24 { return k - 7; }
    return k + 3;
}

// an instruction after which a0 .. a7, t3 .. t5 may hold something else: a call, a system call, an atomic, the bit operations and the vectors (they work in x10 .. x17)
bool rvg_clobbers(i64 i) {
    i64 op = ir_op[i];
    if (op == IR_LOAD || op == IR_STORE) && ir_w[i] == 16 { return true; }
    if op == IR_COPY && ir_d[i] > 0 && ir_d[i] < IR_MAXV && ir_vcls[ir_d[i]] == 2 { return true; }
    if op >= IR_CONST && op <= IR_ADDR_FUNC { return false; }
    if op >= IR_JMP && op <= IR_FCEIL { return false; }
    if op == IR_NOP || op == IR_FCONST || (op >= IR_F32IN && op <= IR_F32TOI) { return false; }
    return true;
}

// the linear scan for one class: cls 0 (whole numbers: x registers, nkeep = 9 kept + 11 call-free) or 1 (doubles: f registers, 12 + 17)
void rvg_scan(i64 cls) {
    i64 nkeep = 9;
    i64 nall = 20;
    if cls == 1 { nkeep = 12; nall = 29; }
    i64 i = 0;
    while i <= ir_n { x64g_headst[i] = 0 - 1; i += 1; }
    i64 w = 1;
    while w < ir_nv && w < IR_MAXV {
        x64g_nxtst[w] = 0 - 1;
        if x64g_ilo[w] >= 0 && x64g_use[w] >= 2 && x64g_mem[w] == 0 && x64g_vreg[w] == 0 && x64g_xr[w] == 0 && w != 28 && w != 29 && w != 30 && ir_vcls[w] == cls {
            x64g_nxtst[w] = x64g_headst[x64g_ilo[w]];
            x64g_headst[x64g_ilo[w]] = w;
        }
        w += 1;
    }
    i64 regend[32];
    i64 regv[32];
    i64 r = 0;
    while r < 32 { regend[r] = 0 - 1; regv[r] = 0; r += 1; }
    i = 0;
    while i < x64g_np {
        i64 c = x64g_headst[i];
        while c >= 0 {
            i64 nxt = x64g_nxtst[c];
            bool callfree = x64g_cum[x64g_ihi[c] + 1] - x64g_cum[x64g_ilo[c]] == 0;
            i64 pick = 0 - 1;
            i64 weak = 0 - 1;
            if callfree {                                   // a register that no call can change first (nothing to save)
                r = nkeep;
                while r < nall {
                    if regend[r] < i { if pick < 0 { pick = r; } }
                    else if weak < 0 || x64g_use[regv[r]] < x64g_use[regv[weak]] { weak = r; }
                    r += 1;
                }
            }
            if callfree || x64g_use[c] > 3 {                // a kept register costs a save and a restore
                r = 0;
                while r < nkeep {
                    if regend[r] < i { if pick < 0 { pick = r; } }
                    else if weak < 0 || x64g_use[regv[r]] < x64g_use[regv[weak]] { weak = r; }
                    r += 1;
                }
            }
            if pick < 0 && weak >= 0 && x64g_use[regv[weak]] < x64g_use[c] {
                x64g_vreg[regv[weak]] = 0;                  // the weaker one goes back to its cell (a plan: no code was made yet)
                x64g_xr[regv[weak]] = 0;
                pick = weak;
            }
            if pick >= 0 && x64g_dbg_n >= x64g_dbg_max { pick = 0 - 1; }
            if pick >= 0 {
                x64g_dbg_n += 1;
                if cls == 0 { x64g_vreg[c] = rvg_reg_of(pick) + 1; } else { x64g_xr[c] = rvg_freg_of(pick) + 1; }
                regend[pick] = x64g_ihi[c];
                regv[pick] = c;
                if pick < nkeep && cls == 0 && pick + 1 > rvg_nsave { rvg_nsave = pick + 1; }
                if pick < nkeep && cls == 1 && pick + 1 > rvg_nfsave { rvg_nfsave = pick + 1; }
            }
            c = nxt;
        }
        i += 1;
    }
}

void rvg_assign() {
    x64g_dbg_n = 0;
    x64g_intervals();
    x64g_cum[0] = 0;
    i64 i = 0;
    while i < x64g_np {
        x64g_cum[i + 1] = x64g_cum[i];
        if rvg_clobbers(x64g_ord[i]) { x64g_cum[i + 1] += 1; }
        i += 1;
    }
    rvg_nsave = 0;
    rvg_nfsave = 0;
    rvg_scan(0);
    rvg_scan(1);
}

// rd = the virtual register v
void rvg_load(i64 rd, i64 v) {
    if v == 0 { rv_addi(rd, 0, 0); return; }
    if v == 28 { rv_mv(rd, 27); return; }                    // the block of the thread lives in s11
    if v == 30 { rvg_sp_plus(rd, x64g_frame_off(0)); return; }
    if v == 29 && rvg_g29 == 1 { rv_li(rd, X64G_GLOBAL); return; }      // the address of the global area: lui
    if v > 0 && v < IR_MAXV {
        if x64g_vreg[v] != 0 { if x64g_vreg[v] - 1 != rd { rv_mv(rd, x64g_vreg[v] - 1); } return; }
        if x64g_xr[v] != 0 { rv_fmv_x_d(rd, x64g_xr[v] - 1); return; }
        if rvg_counting == 1 { x64g_use[v] += x64g_weight; }
    }
    rvg_ld(rd, x64g_slot(v));
}
// the virtual register v = rs
void rvg_store(i64 rs, i64 v) {
    if v == 28 { rv_mv(27, rs); return; }
    if v > 0 && v < IR_MAXV {
        if x64g_vreg[v] != 0 { if x64g_vreg[v] - 1 != rs { rv_mv(x64g_vreg[v] - 1, rs); } return; }
        if x64g_xr[v] != 0 { rv_fmv_d_x(x64g_xr[v] - 1, rs); return; }
        if rvg_counting == 1 { x64g_use[v] += x64g_weight; }
    }
    rvg_sd(rs, x64g_slot(v));
}
// the register that holds v for a read: its own register, zero for v0, else the scratch register (loaded)
i64 rvg_src(i64 v, i64 scratch) {
    if v == 0 { return 0; }
    if v == 30 && x64g_frame_off(0) == 0 { return 2; }
    if v > 0 && v < IR_MAXV && x64g_vreg[v] != 0 { return x64g_vreg[v] - 1; }
    rvg_load(scratch, v);
    return scratch;
}
// the register a result is made in: the register of d, else t0 (then rvg_put stores it)
i64 rvg_dst(i64 d) {
    if d > 0 && d < IR_MAXV && x64g_vreg[d] != 0 { return x64g_vreg[d] - 1; }
    return 5;
}
void rvg_put(i64 r, i64 d) { if r == 5 { rvg_store(5, d); } }
// the same, and when the result went straight into its register: the last machine instruction (it has an rd field that is r) is kept in mind, so that a copy of d
// that ends d can write that instruction's rd in place of a move. Only for the instructions whose last machine instruction makes the whole value (no branch).
void rvg_put1(i64 r, i64 d) {
    rvg_put(r, d);
    rvg_lw_pos = 0 - 1;
    if r == 5 || rv_pos < 4 { return; }
    i64 w = rv_get32(rv_pos - 4);
    i64 opc = w & 127;
    if (opc == 19 || opc == 51 || opc == 27 || opc == 59 || opc == 3 || opc == 55) && ((w >> 7) & 31) == r { rvg_lw_pos = rv_pos; rvg_lw_v = d; }
}
// does the instruction j read the vreg v (the operands the live intervals know)
bool rvg_reads(i64 j, i64 v) {
    i64 op = ir_op[j];
    if ir_a[j] == v { return true; }
    if ir_uses_b(op) && ir_bi[j] == 0 && ir_b[j] == v { return true; }
    if op == IR_CALL || op == IR_CALLIND || op == IR_SYSCALL || op == IR_ATOMIC {
        i64 q = 0;
        while q < ir_ac[j] { if ir_args[ir_as[j] + q] == v { return true; } q += 1; }
    }
    return false;
}
// is v dead after the instruction i: its last place in the intervals, or it is written again in the same block before any read (a vreg like v1, x0 of ARM64, has one
// interval over the whole function but many short lives)
bool rvg_dead_after(i64 i, i64 b, i64 v) {
    if x64g_ihi[v] == x64g_pos[i] { return true; }
    i64 j = i + 1;
    while j < ir_be[b] && j < i + 64 {
        if rvg_reads(j, v) { return false; }
        i64 jo = ir_op[j];
        if ir_d[j] == v && ((jo >= IR_CONST && jo <= IR_LOAD) || jo == IR_PARAM || jo == IR_ADDR_SLOT || jo == IR_ADDR_GLOBAL || jo == IR_FCONST) { return true; }
        j += 1;
    }
    return false;
}
// an instruction whose result nobody reads (the interval of d is this one instruction, which only writes it) and that does nothing else: no code
bool rvg_dead(i64 i) {
    if rvg_haveiv == 0 { return false; }
    i64 op = ir_op[i];
    i64 d = ir_d[i];
    if d <= 0 || d >= IR_MAXV || d == 28 || d == 29 || d == 30 || ir_vcls[d] > 1 { return false; }
    bool pure = (op >= IR_CONST && op <= IR_SETCC) || op == IR_PARAM || op == IR_ADDR_SLOT || op == IR_ADDR_GLOBAL || op == IR_ADDR_FUNC || op == IR_FCONST;
    if (op >= IR_FADD && op <= IR_FSETCC) || op == IR_FTRUNC || op == IR_FCEIL || (op >= IR_F32IN && op <= IR_F32TOI) { pure = true; }
    if !pure { return false; }
    if op == IR_COPY && ir_a[i] > 0 && ir_a[i] < IR_MAXV && ir_vcls[ir_a[i]] == 2 { return false; }
    i64 p = x64g_pos[i];
    return x64g_ilo[d] == p && x64g_ihi[d] == p && x64g_idef[d] == 1;
}
// the same for the doubles: the f register of v, or the scratch f register (loaded); the f register of d, or f0 (rvg_fput stores it)
i64 rvg_fsrc(i64 v, i64 scratch) {
    i64 vf = rvg_fr(v);
    if vf >= 0 { return vf; }
    rvg_fld(scratch, v);
    return scratch;
}
i64 rvg_fdst(i64 d) {
    i64 vf = rvg_fr(d);
    if vf >= 0 { return vf; }
    return 0;
}
void rvg_fput(i64 fr, i64 d) { if fr == 0 { rvg_fsd(0, d); } }
// the last machine instruction (an operation of the F and D sets that writes an f register, or fld) made d in its f register fr
void rvg_fput1(i64 fr, i64 d) {
    rvg_fput(fr, d);
    rvg_lwf_pos = 0 - 1;
    if fr == 0 || rv_pos < 4 { return; }
    i64 w = rv_get32(rv_pos - 4);
    i64 opc = w & 127;
    i64 f7 = (w >> 25) & 127;
    bool fdest = opc == 7 || (opc == 83 && f7 != 81 && f7 != 80 && f7 != 97 && f7 != 96 && f7 != 113 && f7 != 112);   // not feq/flt/fle, fcvt.l, fmv.x (they write x)
    if fdest && ((w >> 7) & 31) == fr { rvg_lwf_pos = rv_pos; rvg_lwf_v = d; }
}
// the register that holds the second operand: the number k (zero for 0, else t1), or the vreg b
i64 rvg_srcb(i64 b, i64 bi) {
    if bi == 1 {
        if b == 0 { return 0; }
        rv_li(6, b);
        return 6;
    }
    return rvg_src(b, 6);
}

void rvg_fail(char^ why) {
    if x64g_bad == 0 { str_copy(x64g_why, why, 128); }
    x64g_bad = 1;
}

// jal x0 to a block: the place is kept and fixed when the block has its address
void rvg_jump(i64 blk) {
    if x64g_nj >= X64G_MAXJ { die("the RISC-V back end: too many jumps in a function"); }
    x64g_jat[x64g_nj] = rv_pos;
    x64g_jblk[x64g_nj] = blk;
    x64g_nj += 1;
    rv_jal(0, 0);
}

// a branch that is taken when cc holds (the register x against the register y), with the offset off
void rvg_branch(i64 cc, i64 x, i64 y, i64 off) {
    if cc == IR_EQ { rv_beq(x, y, off); }
    else if cc == IR_NE { rv_bne(x, y, off); }
    else if cc == IR_LT { rv_blt(x, y, off); }
    else if cc == IR_GE { rv_bge(x, y, off); }
    else if cc == IR_GT { rv_blt(y, x, off); }
    else if cc == IR_LE { rv_bge(y, x, off); }
    else if cc == IR_ULT { rv_bltu(x, y, off); }
    else if cc == IR_UGE { rv_bgeu(x, y, off); }
    else if cc == IR_UGT { rv_bltu(y, x, off); }
    else { rv_bgeu(y, x, off); }
}
i64 rvg_not_cc(i64 cc) {
    if cc == IR_EQ { return IR_NE; }
    if cc == IR_NE { return IR_EQ; }
    if cc == IR_LT { return IR_GE; }
    if cc == IR_GE { return IR_LT; }
    if cc == IR_GT { return IR_LE; }
    if cc == IR_LE { return IR_GT; }
    if cc == IR_ULT { return IR_UGE; }
    if cc == IR_UGE { return IR_ULT; }
    if cc == IR_UGT { return IR_ULE; }
    return IR_UGT;
}

// a call or the address of a function: auipc t0 / jalr ra (kind 0) or addi (kind 1); the place is fixed at the end
void rvg_ref(char^ name, i64 at, i64 kind) { x64g_ref(name, at, kind); }

// an f register from / to sp + off (a far place goes through t6)
void rvg_fl_sp(i64 fr, i64 off, bool load) {
    i64 base = 2;
    if !rv_fits12(off) { rv_li(31, off); rv_add(31, 31, 2); base = 31; off = 0; }
    if load { rv_fld(fr, base, off); } else { rv_fsd(fr, base, off); }
}
void rvg_epilogue() {
    i64 sv = 0;
    while sv < rvg_nsave { rvg_ld(rvg_reg_of(sv), rvg_saveat + 8 * sv); sv += 1; }
    sv = 0;
    while sv < rvg_nfsave { rvg_fl_sp(rvg_freg_of(sv), rvg_saveat + 8 * (rvg_nsave + sv), true); sv += 1; }
    if rvg_leaf == 0 { rvg_ld(1, x64g_total - 8); }
    if rv_fits12(x64g_total) { rv_addi(2, 2, x64g_total); } else { rv_li(31, x64g_total); rv_add(2, 2, 31); }
    rv_ret();
}

// a double or a float cell into an f register / from it (a double lives in its cell as 64 bits, a float as 32 bits with 0 above)
// the x register of v (x64g_vreg), or 0 when v is in its cell (the use is counted in the first run)
i64 rvg_xreg(i64 v) {
    if v > 0 && v < IR_MAXV {
        if x64g_vreg[v] != 0 { return x64g_vreg[v] - 1; }
        if rvg_counting == 1 { x64g_use[v] += x64g_weight; }
    }
    return 0;
}
// the f register of v, or -1 when it has none
i64 rvg_fr(i64 v) {
    if v > 0 && v < IR_MAXV && x64g_xr[v] != 0 { return x64g_xr[v] - 1; }
    return 0 - 1;
}
void rvg_fld(i64 fr, i64 v) {
    i64 vf = rvg_fr(v);
    if vf >= 0 { if vf != fr { rv_fsgnj_d(fr, vf, vf); } return; }
    i64 xr = rvg_xreg(v);
    if xr != 0 { rv_fmv_d_x(fr, xr); return; }
    i64 off = x64g_slot(v);
    if rv_fits12(off) { rv_fld(fr, 2, off); return; }
    rv_li(31, off); rv_add(31, 31, 2); rv_fld(fr, 31, 0);
}
void rvg_fsd(i64 fr, i64 v) {
    i64 vf = rvg_fr(v);
    if vf >= 0 { if vf != fr { rv_fsgnj_d(vf, fr, fr); } return; }
    i64 xr = rvg_xreg(v);
    if xr != 0 { rv_fmv_x_d(xr, fr); return; }
    i64 off = x64g_slot(v);
    if rv_fits12(off) { rv_fsd(fr, 2, off); return; }
    rv_li(31, off); rv_add(31, 31, 2); rv_fsd(fr, 31, 0);
}
void rvg_flw(i64 fr, i64 v) {
    i64 vf = rvg_fr(v);
    if vf >= 0 { rv_fmv_x_d(31, vf); rv_fmv_w_x(fr, 31); return; }
    if rvg_counting == 1 && v > 0 && v < IR_MAXV && ir_vcls[v] == 1 { x64g_mem[v] = 1; }      // a float: the cell is the cheaper place (flw)
    i64 xr = rvg_xreg(v);
    if xr != 0 { rv_fmv_w_x(fr, xr); return; }                   // the low 32 bits, boxed as a float
    i64 off = x64g_slot(v);
    if rv_fits12(off) { rv_flw(fr, 2, off); return; }
    rv_li(31, off); rv_add(31, 31, 2); rv_flw(fr, 31, 0);
}
// t0 = the 32 bits of f register fr, with 0 above
void rvg_f32_to_t0(i64 fr) {
    rv_fmv_x_w(5, fr);
    rv_slli(5, 5, 32);
    rv_srli(5, 5, 32);
}

// the floating point instructions of the IR (doubles and floats); false when op is not one of them (x64g_bad is set when it is one that is not made)
bool rvg_float_instr(i64 i, i64 b, i64 op, i64 d) {
    if op == IR_FADD || op == IR_FSUB || op == IR_FMUL || op == IR_FDIV {
        i64 fa = rvg_fsrc(ir_a[i], 0);
        i64 fb = rvg_fsrc(ir_b[i], 1);
        i64 fd = rvg_fdst(d);
        if op == IR_FADD { rv_fadd_d(fd, fa, fb); } else if op == IR_FSUB { rv_fsub_d(fd, fa, fb); } else if op == IR_FMUL { rv_fmul_d(fd, fa, fb); } else { rv_fdiv_d(fd, fa, fb); }
        rvg_fput1(fd, d);
        return true;
    }
    if op == IR_FSQRT { i64 fa2 = rvg_fsrc(ir_a[i], 0); i64 fd2 = rvg_fdst(d); rv_fsqrt_d(fd2, fa2); rvg_fput1(fd2, d); return true; }
    if op == IR_FNEG || op == IR_FABS {                                  // the sign bit only (every other bit stays, also of a value that is not a number)
        i64 fa3 = rvg_fsrc(ir_a[i], 0);
        i64 fd3 = rvg_fdst(d);
        if op == IR_FNEG { rv_fsgnjn_d(fd3, fa3, fa3); } else { rv_fsgnjx_d(fd3, fa3, fa3); }
        rvg_fput1(fd3, d);
        return true;
    }
    if op == IR_FFLOOR || op == IR_FCEIL || op == IR_FTRUNC {
        i64 rm = 1;
        if op == IR_FFLOOR { rm = 2; } else if op == IR_FCEIL { rm = 3; }
        rvg_fld(0, ir_a[i]);
        rv_fsgnjx_d(1, 0, 0);                                            // ft1 = |x|
        rv_li(5, 4503599627370496);                                      // 2^52 as a double: 0x4330000000000000
        rv_li(5, 4841369599423283200);
        rv_fmv_d_x(2, 5);
        rv_flt_d(6, 1, 2);                                               // |x| < 2^52 (false for a number that is not a number)
        rv_beq(6, 0, 16);                                                // else: the value stays
        rv_fcvt_l_d(5, 0, rm);
        rv_fcvt_d_l(1, 5);
        rv_fsgnj_d(0, 1, 0);                                             // the sign of x (also for -0)
        rvg_fsd(0, d);
        return true;
    }
    if op == IR_FCONST { rv_li(5, ir_k[i]); rvg_store(5, d); return true; }
    if op == IR_BITS2F || op == IR_F2BITS {
        if rvg_fr(d) >= 0 { i64 pb0 = rv_pos; rvg_fld(rvg_fr(d), ir_a[i]); if rv_pos > pb0 { rvg_fput1(rvg_fr(d), d); } else { rvg_lwf_pos = 0 - 1; } return true; }
        i64 xb = rvg_dst(d); rvg_load(xb, ir_a[i]); rvg_put(xb, d); return true;
    }
    if op == IR_I2F { i64 xi = rvg_src(ir_a[i], 5); i64 fd4 = rvg_fdst(d); rv_fcvt_d_l(fd4, xi); rvg_fput1(fd4, d); return true; }
    if op == IR_F2I {                                                    // towards 0; too big gives the limit (RISC-V does that); not a number gives 0 (RISC-V gives the biggest)
        i64 fa5 = rvg_fsrc(ir_a[i], 0);
        rv_fcvt_l_d(5, fa5, 1);
        rv_feq_d(6, fa5, fa5);
        rv_bne(6, 0, 8);
        rv_addi(5, 0, 0);
        rvg_store(5, d);
        return true;
    }
    if op == IR_FSETCC || op == IR_FBR {
        i64 fcc = ir_k[i];
        i64 fx = rvg_fsrc(ir_a[i], 0);
        i64 fy = rvg_fsrc(ir_b[i], 1);
        if fcc == IR_EQ { rv_feq_d(5, fx, fy); }
        else if fcc == IR_NE { rv_feq_d(5, fx, fy); rv_xori(5, 5, 1); }      // not a number: different (true), as on ARM64
        else if fcc == IR_LT { rv_flt_d(5, fx, fy); }
        else if fcc == IR_LE { rv_fle_d(5, fx, fy); }
        else if fcc == IR_GT { rv_flt_d(5, fy, fx); }
        else { rv_fle_d(5, fy, fx); }
        if op == IR_FSETCC { rvg_store(5, d); return true; }
        if ir_t1[i] == b + 1 && ir_t2[i] != b + 1 { rv_bne(5, 0, 8); rvg_jump(ir_t2[i]); return true; }
        rv_beq(5, 0, 8);
        rvg_jump(ir_t1[i]);
        if ir_t2[i] != b + 1 { rvg_jump(ir_t2[i]); }
        return true;
    }
    if op == IR_F32IN || op == IR_F32OUT { rvg_load(5, ir_a[i]); rv_slli(5, 5, 32); rv_srli(5, 5, 32); rvg_store(5, d); return true; }
    if op == IR_FADD32 || op == IR_FSUB32 || op == IR_FMUL32 || op == IR_FDIV32 {
        rvg_flw(0, ir_a[i]);
        rvg_flw(1, ir_b[i]);
        if op == IR_FADD32 { rv_fadd_s(0, 0, 1); } else if op == IR_FSUB32 { rv_fsub_s(0, 0, 1); } else if op == IR_FMUL32 { rv_fmul_s(0, 0, 1); } else { rv_fdiv_s(0, 0, 1); }
        rvg_f32_to_t0(0);
        rvg_store(5, d);
        return true;
    }
    if op == IR_FUN32 {
        rvg_load(5, ir_a[i]);
        if ir_k[i] == 0 { rv_li(6, 2147483648); rv_xor(5, 5, 6); }
        else if ir_k[i] == 1 { rv_li(6, 2147483647); rv_and(5, 5, 6); }
        else { rvg_flw(0, ir_a[i]); rv_fsqrt_s(0, 0); rvg_f32_to_t0(0); }
        rvg_store(5, d);
        return true;
    }
    if op == IR_FCVT_DS { rvg_fld(0, ir_a[i]); rv_fcvt_s_d(1, 0); rvg_f32_to_t0(1); rvg_store(5, d); return true; }
    if op == IR_FCVT_SD { rvg_flw(0, ir_a[i]); rv_fcvt_d_s(1, 0); rvg_fsd(1, d); return true; }
    if op == IR_I2F32 { rvg_load(5, ir_a[i]); rv_fcvt_s_l(0, 5); rvg_f32_to_t0(0); rvg_store(5, d); return true; }
    if op == IR_F32TOI {
        rvg_flw(0, ir_a[i]);
        rv_fcvt_l_s(5, 0, 1);
        rv_feq_s(6, 0, 0);
        rv_bne(6, 0, 8);
        rv_addi(5, 0, 0);
        rvg_store(5, d);
        return true;
    }
    return false;
}

// the atomic operations (code in ir_k, the same numbers as for x86-64): the A extension; the instructions of the CPU (code >= 31) are fences or nothing
bool rvg_atomic(i64 i, i64 d) {
    i64 code = ir_k[i];
    if code >= 31 {
        if code >= 31 && code <= 34 { rv_fence(); }
        else if code == 47 { rv_fence(); }
        else if code == 35 || code == 36 || code == 37 || code == 38 || code == 39 || code == 40 || code == 44 || code == 45 || code == 46 { rv_addi(0, 0, 0); }
        else if code >= 48 && code <= 55 {
            // crc32 / crc32c of 1, 2, 4 or 8 bytes: acc = args[0] (32 bits), data = args[1]; bit by bit (0xEDB88320, or 0x82F63B78 for crc32c)
            i64 nb = 1;
            if (code & 3) == 1 { nb = 2; } else if (code & 3) == 2 { nb = 4; } else if (code & 3) == 3 { nb = 8; }
            rvg_load(10, ir_args[ir_as[i]]);
            rv_slli(10, 10, 32); rv_srli(10, 10, 32);
            rvg_load(11, ir_args[ir_as[i] + 1]);
            if code >= 52 { rv_li(12, 2197175160); } else { rv_li(12, 3988292384); }
            rv_li(13, nb);
            i64 topb = rv_pos;
            rv_andi(5, 11, 255);
            rv_xor(10, 10, 5);
            rv_srli(11, 11, 8);
            rv_li(14, 8);
            i64 topi = rv_pos;
            rv_andi(5, 10, 1);
            rv_sub(5, 0, 5);
            rv_and(5, 5, 12);
            rv_srli(10, 10, 1);
            rv_xor(10, 10, 5);
            rv_addi(14, 14, -1);
            rv_bne(14, 0, topi - rv_pos);
            rv_addi(13, 13, -1);
            rv_bne(13, 0, topb - rv_pos);
            if d != 0 { rvg_store(10, d); }
        }
        else if code == 41 {                                              // the counter: rdtime (csrrs rd, time, x0)
            rv_w(rv_i(3073, 0, 2, 5, 115));
            if d != 0 { rvg_store(5, d); }
        } else if code == 42 {                                            // the frequency of the counter: RISC-V does not tell it: measured (__rv_cpufreq)
            rvg_ref("__rv_cpufreq", rv_pos, 0);
            rv_auipc(5, 0);
            rv_jalr(1, 5, 0);
            if d != 0 { rvg_store(10, d); }
        } else if code == 43 {                                            // the core number: getcpu(&cpu, 0, 0)
            rv_addi(2, 2, -16);
            rv_mv(10, 2);
            rv_li(11, 0);
            rv_li(12, 0);
            rv_li(17, 168);
            rv_ecall();
            rv_lw(5, 2, 0);
            rv_addi(2, 2, 16);
            if d != 0 { rvg_store(5, d); }
        }
        else { rvg_fail("this instruction of the CPU is not made for RISC-V yet"); return false; }
        return true;
    }
    rvg_load(5, ir_args[ir_as[i]]);                                      // t0 = the address
    if code == 27 { rv_fence(); rv_ld(6, 5, 0); rv_fence(); rvg_store(6, d); return true; }
    if code == 28 { rvg_load(6, ir_args[ir_as[i] + 1]); rv_amoswap_d(7, 5, 6); if d != 0 { rvg_store(7, d); } return true; }
    if code == 21 { rvg_load(6, ir_args[ir_as[i] + 1]); rv_amoswap_d(7, 5, 6); if d != 0 { rvg_store(7, d); } return true; }
    if code == 22 || code == 23 {
        rvg_load(6, ir_args[ir_as[i] + 1]);
        if code == 23 { rv_sub(6, 0, 6); }
        rv_amoadd_d(7, 5, 6);
        if d != 0 { rvg_store(7, d); }
        return true;
    }
    if code >= 24 && code <= 26 {
        rvg_load(6, ir_args[ir_as[i] + 1]);
        if code == 24 { rv_amoand_d(7, 5, 6); } else if code == 25 { rv_amoor_d(7, 5, 6); } else { rv_amoxor_d(7, 5, 6); }
        if d != 0 { rvg_store(7, d); }
        return true;
    }
    if code == 20 {                                                      // cas(address, expected, new): the value that was there
        rvg_load(6, ir_args[ir_as[i] + 1]);
        rvg_load(7, ir_args[ir_as[i] + 2]);
        rv_lr_d(28, 5);                                                  // loop: t3 = old
        rv_bne(28, 6, 12);                                               // different: done
        rv_sc_d(29, 5, 7);                                               // t4 = 0 when stored
        rv_bne(29, 0, 0 - 12);                                           // try again
        if d != 0 { rvg_store(28, d); }
        return true;
    }
    rvg_fail("an atomic operation of this kind");
    return false;
}


// ---------------------------------------------------------------------------------------------- vectors (16 bytes), lane by lane
// A vector is in a cell of 16 bytes (two words, as in jc_x64g.j); there are no vector instructions here: every operation takes the lanes one after the other through the registers x10 ..
// x14 (all the registers hold nothing between two instructions of the IR). The addresses of the cells: x15 = a, x16 = b, x17 = d.
void rvg_lane_ld(i64 rd, i64 base, i64 off, i64 lw, bool sgn) {
    if lw == 1 { if sgn { rv_lb(rd, base, off); } else { rv_lbu(rd, base, off); } }
    else if lw == 2 { if sgn { rv_lh(rd, base, off); } else { rv_lhu(rd, base, off); } }
    else if lw == 4 { if sgn { rv_lw(rd, base, off); } else { rv_lwu(rd, base, off); } }
    else { rv_ld(rd, base, off); }
}
void rvg_lane_st(i64 rs, i64 base, i64 off, i64 lw) {
    if lw == 1 { rv_sb(rs, base, off); } else if lw == 2 { rv_sh(rs, base, off); } else if lw == 4 { rv_sw(rs, base, off); } else { rv_sd(rs, base, off); }
}
// reg = the address of the memory of a vector access: the frame (a = 30) or the register a, plus k
void rvg_vaddr(i64 reg, i64 a, i64 k) {
    if a == 30 { rvg_sp_plus(reg, x64g_frame_off(k)); return; }
    rvg_load(reg, a);
    if k != 0 { if rv_fits12(k) { rv_addi(reg, reg, k); } else { rv_li(31, k); rv_add(reg, reg, 31); } }
}

bool rvg_vec_instr(i64 i, i64 op, i64 d) {
    if op == IR_VLANE {
        rvg_sp_plus(15, x64g_cell(ir_a[i]));
        if ir_w[i] == 8 { rv_ld(5, 15, ir_k[i]); } else if ir_w[i] < 0 { rv_lw(5, 15, ir_k[i]); } else { rv_lwu(5, 15, ir_k[i]); }
        rvg_store(5, d);
        return true;
    }
    if op == IR_VINS {
        rvg_sp_plus(17, x64g_cell(d));
        if ir_a[i] != d {
            rvg_sp_plus(15, x64g_cell(ir_a[i]));
            rv_ld(10, 15, 0); rv_ld(11, 15, 8);
            rv_sd(10, 17, 0); rv_sd(11, 17, 8);
        }
        rvg_load(5, ir_b[i]);
        if ir_w[i] == 8 { rv_sd(5, 17, ir_k[i]); } else { rv_sw(5, 17, ir_k[i]); }
        return true;
    }
    if (op == IR_LOAD || op == IR_STORE) && ir_w[i] == 16 {
        rvg_vaddr(16, ir_a[i], ir_k[i]);
        if op == IR_LOAD {
            rvg_sp_plus(17, x64g_cell(d));
            rv_ld(10, 16, 0); rv_ld(11, 16, 8);
            rv_sd(10, 17, 0); rv_sd(11, 17, 8);
        } else {
            rvg_sp_plus(15, x64g_cell(ir_b[i]));
            rv_ld(10, 15, 0); rv_ld(11, 15, 8);
            rv_sd(10, 16, 0); rv_sd(11, 16, 8);
        }
        return true;
    }
    if op == IR_COPY {
        rvg_sp_plus(15, x64g_cell(ir_a[i]));
        rvg_sp_plus(17, x64g_cell(d));
        rv_ld(10, 15, 0); rv_ld(11, 15, 8);
        rv_sd(10, 17, 0); rv_sd(11, 17, 8);
        return true;
    }
    if op == IR_VDUP {
        // the whole number a in every lane (ir_w: 1 = 2 lanes of 64 bits, 2 = 4 of 32, 3 = 16 of 8)
        i64 lw = 1;
        if ir_w[i] == 1 { lw = 8; } else if ir_w[i] == 2 { lw = 4; }
        rvg_load(5, ir_a[i]);
        rvg_sp_plus(17, x64g_cell(d));
        i64 n = 16 / lw;
        for lane = 0 < n; lane++ { rvg_lane_st(5, 17, lane * lw, lw); }
        return true;
    }
    if op == IR_VOP {
        i64 vk = ir_k[i];
        i64 vw = ir_w[i];
        i64 lw = 1;
        if vw == 1 { lw = 8; } else if vw == 2 { lw = 4; }
        i64 n = 16 / lw;
        rvg_sp_plus(15, x64g_cell(ir_a[i]));
        rvg_sp_plus(16, x64g_cell(ir_b[i]));
        rvg_sp_plus(17, x64g_cell(d));
        if vk == 11 {
            // sdot: lane j (32 bits) = the sum of the products of the signed bytes 4j .. 4j+3
            for j = 0 < 4; j++ {
                rv_addi(12, 0, 0);
                for m = 0 < 4; m++ {
                    rv_lb(10, 15, 4 * j + m); rv_lb(11, 16, 4 * j + m);
                    rv_mul(10, 10, 11);
                    rv_add(12, 12, 10);
                }
                rv_sw(12, 17, 4 * j);
            }
            return true;
        }
        if vk <= 3 {
            // the floating point lanes: add, sub, mul, div (single when the lanes are 32 bits)
            for lane = 0 < n; lane++ {
                if lw == 4 {
                    rv_flw(0, 15, lane * 4); rv_flw(1, 16, lane * 4);
                    if vk == 0 { rv_fadd_s(0, 0, 1); } else if vk == 1 { rv_fsub_s(0, 0, 1); } else if vk == 2 { rv_fmul_s(0, 0, 1); } else { rv_fdiv_s(0, 0, 1); }
                    rv_fsw(0, 17, lane * 4);
                } else {
                    rv_fld(0, 15, lane * 8); rv_fld(1, 16, lane * 8);
                    if vk == 0 { rv_fadd_d(0, 0, 1); } else if vk == 1 { rv_fsub_d(0, 0, 1); } else if vk == 2 { rv_fmul_d(0, 0, 1); } else { rv_fdiv_d(0, 0, 1); }
                    rv_fsd(0, 17, lane * 8);
                }
            }
            return true;
        }
        if vk != 4 && vk != 5 && vk != 6 && vk != 7 && vk != 8 && vk != 9 && vk != 10 && vk != 12 && vk != 13 && vk != 14 {
            rvg_fail("a vector operation of this kind is not made for RISC-V yet");
            return false;
        }
        for lane = 0 < n; lane++ {
            i64 o = lane * lw;
            if vk == 10 {
                // ushl: the signed byte at the start of the lane of b is the shift (left when it is not negative, right when it is; 0 when the amount is the lane's width or more)
                rvg_lane_ld(10, 15, o, lw, false);                     // a, zero extended
                rv_lb(11, 16, o);                                      // s
                rv_sltiu(12, 11, 64); rv_sub(12, 0, 12);                // mask of the left shift: s < 64 (unsigned)
                rv_sll(13, 10, 11); rv_and(13, 13, 12);
                rv_sub(14, 0, 11);                                     // n = -s
                rv_sltiu(12, 14, 64); rv_sub(12, 0, 12);
                rv_srl(14, 10, 14); rv_and(14, 14, 12);
                rv_or(13, 13, 14);
                rvg_lane_st(13, 17, o, lw);
                continue;
            }
            bool sg = vk == 13 || vk == 14;
            rvg_lane_ld(10, 15, o, lw, sg || vk == 12);
            rvg_lane_ld(11, 16, o, lw, sg || vk == 12);
            if vk == 4 { rv_add(12, 10, 11); } else if vk == 5 { rv_sub(12, 10, 11); } else if vk == 6 { rv_mul(12, 10, 11); }
            else if vk == 7 { rv_and(12, 10, 11); } else if vk == 8 { rv_or(12, 10, 11); } else if vk == 9 { rv_xor(12, 10, 11); }
            else if vk == 12 { rv_xor(12, 10, 11); rv_sltiu(12, 12, 1); rv_sub(12, 0, 12); }                  // equal: all ones
            else if vk == 13 { rv_slt(12, 11, 10); rv_sub(12, 0, 12); }                                       // a > b (signed)
            else { rv_slt(12, 10, 11); rv_xori(12, 12, 1); rv_sub(12, 0, 12); }                               // a >= b
            rvg_lane_st(12, 17, o, lw);
        }
        return true;
    }
    return false;
}


// ---------------------------------------------------------------------------------------------- bit operations, rotations, the local call of a defer
// clz, popcnt, bswap, rbit and the rotations have no instruction in the base set: each is a short run of instructions in x10 .. x13 (nothing lives in them between two instructions of the IR)
bool rvg_bits_instr(i64 i, i64 op, i64 d) {
    if op == IR_CLZ {
        rvg_load(10, ir_a[i]);
        rv_addi(11, 0, 0);                                                   // n = 0
        i64 k = 32;
        while k >= 1 {
            i64 lg = 0;
            if k == 32 { lg = 5; } else if k == 16 { lg = 4; } else if k == 8 { lg = 3; } else if k == 4 { lg = 2; } else if k == 2 { lg = 1; }
            rv_srli(12, 10, 64 - k);
            rv_sltiu(12, 12, 1);                                             // 1 when the top k bits are all zero
            rv_slli(12, 12, lg);                                             // the shift: k or 0
            rv_add(11, 11, 12);
            rv_sll(10, 10, 12);
            k = k / 2;
        }
        rv_sltiu(12, 10, 1);                                                 // the number was 0: 63 + 1 = 64
        rv_add(11, 11, 12);
        rvg_store(11, d);
        return true;
    }
    if op == IR_POPCNT {
        rvg_load(10, ir_a[i]);
        rv_li(13, 6148914691236517205);                                      // 0x5555...
        rv_srli(11, 10, 1); rv_and(11, 11, 13); rv_sub(10, 10, 11);
        rv_li(13, 3689348814741910323);                                      // 0x3333...
        rv_and(11, 10, 13); rv_srli(12, 10, 2); rv_and(12, 12, 13); rv_add(10, 11, 12);
        rv_srli(11, 10, 4); rv_add(10, 10, 11);
        rv_li(13, 1085102592571150095);                                      // 0x0F0F...
        rv_and(10, 10, 13);
        rv_li(13, 72340172838076673);                                        // 0x0101...
        rv_mul(10, 10, 13);
        rv_srli(10, 10, 56);
        rvg_store(10, d);
        return true;
    }
    if op == IR_BSWAP || op == IR_RBIT {
        rvg_load(10, ir_a[i]);
        rv_addi(11, 0, 0);
        for q = 0 < 8; q++ {
            rv_srli(12, 10, 8 * q);
            rv_andi(12, 12, 255);
            if 56 - 8 * q > 0 { rv_slli(12, 12, 56 - 8 * q); }
            rv_or(11, 11, 12);
        }
        if op == IR_RBIT {
            for stage = 0 < 3; stage++ {
                i64 sh = 4;
                i64 mask = 1085102592571150095;
                if stage == 1 { sh = 2; mask = 3689348814741910323; }
                if stage == 2 { sh = 1; mask = 6148914691236517205; }
                rv_li(13, mask);
                rv_srli(12, 11, sh); rv_and(12, 12, 13);
                rv_and(11, 11, 13); rv_slli(11, 11, sh);
                rv_or(11, 11, 12);
            }
        }
        rvg_store(11, d);
        return true;
    }
    if op == IR_ROTR || op == IR_ROTR32 {
        i64 w = 64;
        if op == IR_ROTR32 { w = 32; }
        rvg_load(10, ir_a[i]);
        if w == 32 { rv_slli(10, 10, 32); rv_srli(10, 10, 32); }
        if ir_bi[i] == 1 { rv_li(11, ir_b[i] & (w - 1)); } else { rvg_load(11, ir_b[i]); rv_andi(11, 11, w - 1); }
        rv_srl(12, 10, 11);                                                  // a >> n
        rv_li(13, w); rv_sub(13, 13, 11);                                    // w - n
        rv_sll(13, 10, 13);                                                  // a << (w - n)
        rv_or(12, 12, 13);
        if w == 32 { rv_slli(12, 12, 32); rv_srli(12, 12, 32); }
        rvg_store(12, d);
        return true;
    }
    if op == IR_LCALL {                                                      // a local call (the body of a defer): jal ra to the block
        if x64g_nj >= X64G_MAXJ { rvg_fail("too many jumps in one function"); return false; }
        x64g_jat[x64g_nj] = rv_pos;
        x64g_jblk[x64g_nj] = ir_t1[i];
        x64g_nj += 1;
        rv_jal(1, 0);
        return true;
    }
    if op == IR_LENTRY { rvg_store(1, d); return true; }                     // the body keeps the way back
    if op == IR_LRET { rvg_load(5, ir_a[i]); rv_jalr(0, 5, 0); return true; }
    return false;
}

bool rvg_instr(i64 i, i64 b) {
    i64 op = ir_op[i];
    i64 d = ir_d[i];
    if op == IR_NOP { return true; }
    if op == IR_VLANE || op == IR_VINS || op == IR_VOP || op == IR_VDUP || ((op == IR_LOAD || op == IR_STORE) && ir_w[i] == 16) || (op == IR_COPY && d > 0 && ir_vcls[d] == 2) {
        return rvg_vec_instr(i, op, d);
    }
    if ir_vcls[d] == 2 && d > 0 && op != IR_CALL && op != IR_CALLIND && op != IR_CONST && op != IR_COPY && op != IR_LOAD && op != IR_PARAM {
        rvg_fail("a vector (not made yet)");
        return false;
    }
    if op == IR_CLZ || op == IR_POPCNT || op == IR_BSWAP || op == IR_RBIT || op == IR_ROTR || op == IR_ROTR32 || op == IR_LCALL || op == IR_LENTRY || op == IR_LRET { return rvg_bits_instr(i, op, d); }
    if rvg_float_instr(i, b, op, d) { return true; }
    if x64g_bad != 0 { return false; }
    if op == IR_ATOMIC { return rvg_atomic(i, d); }
    if op == IR_CONST { i64 xc = rvg_dst(d); rv_li(xc, ir_k[i]); rvg_put1(xc, d); return true; }
    if op == IR_COPY {
        if rvg_fr(d) >= 0 {                                                // (the 64 bits, whatever the class of a)
            i64 fca = ir_a[i];
            if rvg_haveiv == 1 && rvg_lwf_pos == rv_pos && rvg_lwf_v == fca && rvg_fr(fca) >= 0 && rvg_fr(fca) != rvg_fr(d) && rvg_dead_after(i, b, fca) {
                i64 wf = rv_get32(rv_pos - 4);                            // a ends here and was just made by one instruction: it writes d's register
                rv_set32(rv_pos - 4, (wf & (0 - 3969)) | (rvg_fr(d) << 7));
                rvg_lwf_v = d;
                return true;
            }
            i64 pf0 = rv_pos; rvg_fld(rvg_fr(d), fca);
            if rv_pos > pf0 { rvg_fput1(rvg_fr(d), d); } else { rvg_lwf_pos = 0 - 1; }
            return true;
        }
        i64 ca = ir_a[i];
        if rvg_haveiv == 1 && rvg_lw_pos == rv_pos && rvg_lw_v == ca && ca > 0 && ca < IR_MAXV && x64g_vreg[ca] != 0 && d > 0 && d < IR_MAXV && x64g_vreg[d] != 0 && x64g_vreg[d] != x64g_vreg[ca] && rvg_dead_after(i, b, ca) {
            // a ends here and was just made by one instruction: that instruction writes d's register (no move)
            i64 wl = rv_get32(rv_pos - 4);
            rv_set32(rv_pos - 4, (wl & (0 - 3969)) | ((x64g_vreg[d] - 1) << 7));
            rvg_lw_v = d;
            return true;
        }
        i64 xc2 = rvg_dst(d); i64 pc0 = rv_pos; rvg_load(xc2, ca);
        if rv_pos > pc0 { rvg_put1(xc2, d); } else { rvg_put(xc2, d); rvg_lw_pos = 0 - 1; }
        return true;
    }
    // the operations on registers are one instruction (the operands in their registers, the result in its own); a number of 12 bits is an immediate
    if op == IR_ADD || op == IR_SUB || op == IR_AND || op == IR_OR || op == IR_XOR || op == IR_MUL || op == IR_MULHS {
        i64 add0 = rv_pos;
        i64 kb = ir_b[i];
        if op == IR_ADD && ir_a[i] == 30 && ir_bi[i] == 1 && rv_fits12(kb + x64g_frame_off(0)) {
            i64 xd0 = rvg_dst(d); rv_addi(xd0, 2, kb + x64g_frame_off(0)); rvg_put1(xd0, d); return true;
        }
        i64 xa = rvg_src(ir_a[i], 5);
        i64 xd = rvg_dst(d);
        if ir_bi[i] == 1 && op == IR_AND && kb > 4095 && (kb & (kb + 1)) == 0 {     // a mask of the low n bits: two shifts (no number to make)
            i64 nb = 0;
            while ((kb >> nb) & 1) == 1 && nb < 64 { nb += 1; }
            rv_slli(xd, xa, 64 - nb); rv_srli(xd, xd, 64 - nb);
            rvg_put1(xd, d);
            return true;
        }
        bool imm = ir_bi[i] == 1 && (op == IR_ADD || op == IR_AND || op == IR_OR || op == IR_XOR) && rv_fits12(kb);
        if ir_bi[i] == 1 && op == IR_SUB && rv_fits12(0 - kb) { imm = true; kb = 0 - kb; }
        if imm {
            if op == IR_ADD || op == IR_SUB { rv_addi(xd, xa, kb); }
            else if op == IR_AND { rv_andi(xd, xa, kb); }
            else if op == IR_OR { rv_ori(xd, xa, kb); }
            else { rv_xori(xd, xa, kb); }
        } else {
            i64 xb = rvg_srcb(ir_b[i], ir_bi[i]);
            if op == IR_ADD { rv_add(xd, xa, xb); }
            else if op == IR_SUB { rv_sub(xd, xa, xb); }
            else if op == IR_AND { rv_and(xd, xa, xb); }
            else if op == IR_OR { rv_or(xd, xa, xb); }
            else if op == IR_XOR { rv_xor(xd, xa, xb); }
            else if op == IR_MUL { rv_mul(xd, xa, xb); }
            else { rv_mulh(xd, xa, xb); }
        }
        rvg_put1(xd, d);
        if op == IR_ADD && ir_bi[i] == 0 && rvg_g29 == 1 && rvg_haveiv == 1 && (ir_a[i] == 29) != (ir_b[i] == 29) {
            rvg_ga_pos = add0; rvg_ga_end = rv_pos; rvg_ga_v = d;
            rvg_ga_x = ir_a[i];
            if ir_a[i] == 29 { rvg_ga_x = ir_b[i]; }
        }
        return true;
    }
    if op == IR_SDIV || op == IR_UDIV {                                   // a division by zero gives 0 (ARM64): the hardware of RISC-V gives -1
        i64 xa2 = rvg_src(ir_a[i], 5);
        i64 xb2 = rvg_srcb(ir_b[i], ir_bi[i]);
        i64 xd2 = rvg_dst(d);
        if xd2 == xb2 { xd2 = 5; }                                         // the divisor is tested after the division
        if op == IR_SDIV { rv_div(xd2, xa2, xb2); } else { rv_divu(xd2, xa2, xb2); }
        rv_bne(xb2, 0, 8);
        rv_addi(xd2, 0, 0);
        rvg_put(xd2, d);
        return true;
    }
    if op == IR_SHL || op == IR_LSHR || op == IR_ASHR {
        i64 xa4 = rvg_src(ir_a[i], 5);
        i64 xd4 = rvg_dst(d);
        if ir_bi[i] == 1 {
            i64 sk = ir_b[i] & 63;                                         // (the register forms use the low 6 bits too)
            if op == IR_SHL { rv_slli(xd4, xa4, sk); } else if op == IR_LSHR { rv_srli(xd4, xa4, sk); } else { rv_srai(xd4, xa4, sk); }
        } else {
            i64 xb4 = rvg_src(ir_b[i], 6);
            if op == IR_SHL { rv_sll(xd4, xa4, xb4); } else if op == IR_LSHR { rv_srl(xd4, xa4, xb4); } else { rv_sra(xd4, xa4, xb4); }
        }
        rvg_put1(xd4, d);
        return true;
    }
    if op == IR_NEG { i64 xa5 = rvg_src(ir_a[i], 5); i64 xd5 = rvg_dst(d); rv_sub(xd5, 0, xa5); rvg_put1(xd5, d); return true; }
    if op == IR_NOT { i64 xa6 = rvg_src(ir_a[i], 5); i64 xd6 = rvg_dst(d); rv_xori(xd6, xa6, -1); rvg_put1(xd6, d); return true; }
    if op == IR_EXT {
        i64 xa7 = rvg_src(ir_a[i], 5);
        i64 xd7 = rvg_dst(d);
        i64 eb = ir_k[i] / 8;
        if ir_w[i] == 1 {
            if eb == 4 { rv_addiw(xd7, xa7, 0); }
            else { i64 sh = 64 - eb * 8; rv_slli(xd7, xa7, sh); rv_srai(xd7, xd7, sh); }
        } else {
            if eb == 1 { rv_andi(xd7, xa7, 255); }
            else { i64 sh2 = 64 - eb * 8; rv_slli(xd7, xa7, sh2); rv_srli(xd7, xd7, sh2); }
        }
        rvg_put1(xd7, d);
        return true;
    }
    if op == IR_SETCC {
        i64 xa8 = rvg_src(ir_a[i], 5);
        i64 xd8 = rvg_dst(d);
        i64 cc = ir_k[i];
        i64 kc = ir_b[i];
        if ir_bi[i] == 1 && cc == IR_LT && rv_fits12(kc) { rv_slti(xd8, xa8, kc); }
        else if ir_bi[i] == 1 && cc == IR_ULT && rv_fits12(kc) { rv_sltiu(xd8, xa8, kc); }
        else if ir_bi[i] == 1 && cc == IR_LE && rv_fits12(kc + 1) { rv_slti(xd8, xa8, kc + 1); }
        else if ir_bi[i] == 1 && cc == IR_GE && rv_fits12(kc) { rv_slti(xd8, xa8, kc); rv_xori(xd8, xd8, 1); }
        else if ir_bi[i] == 1 && cc == IR_EQ && rv_fits12(kc) { rv_xori(xd8, xa8, kc); rv_sltiu(xd8, xd8, 1); }
        else if ir_bi[i] == 1 && cc == IR_NE && rv_fits12(kc) { rv_xori(xd8, xa8, kc); rv_sltu(xd8, 0, xd8); }
        else {
            i64 xb8 = rvg_srcb(ir_b[i], ir_bi[i]);
            if cc == IR_EQ { rv_xor(xd8, xa8, xb8); rv_sltiu(xd8, xd8, 1); }
            else if cc == IR_NE { rv_xor(xd8, xa8, xb8); rv_sltu(xd8, 0, xd8); }
            else if cc == IR_LT { rv_slt(xd8, xa8, xb8); }
            else if cc == IR_GT { rv_slt(xd8, xb8, xa8); }
            else if cc == IR_LE { rv_slt(xd8, xb8, xa8); rv_xori(xd8, xd8, 1); }
            else if cc == IR_GE { rv_slt(xd8, xa8, xb8); rv_xori(xd8, xd8, 1); }
            else if cc == IR_ULT { rv_sltu(xd8, xa8, xb8); }
            else if cc == IR_UGT { rv_sltu(xd8, xb8, xa8); }
            else if cc == IR_ULE { rv_sltu(xd8, xb8, xa8); rv_xori(xd8, xd8, 1); }
            else { rv_sltu(xd8, xa8, xb8); rv_xori(xd8, xd8, 1); }
        }
        rvg_put1(xd8, d);
        return true;
    }
    if op == IR_LOAD || op == IR_STORE {
        i64 w = ir_w[i];
        i64 aw = w;
        if aw < 0 { aw = 0 - aw; }
        if aw != 8 && aw != 4 && aw != 2 && aw != 1 { rvg_fail("a load or a store of this width"); return false; }
        i64 gx = 0 - 1;                                                    // the address is x + the global area (rvg_ga_pos): the add is taken back
        if rvg_ga_end == rv_pos && rvg_ga_v == ir_a[i] && ir_a[i] > 0 && ir_a[i] < IR_MAXV && ir_a[i] != 30 && !(op == IR_STORE && ir_b[i] == ir_a[i]) && ((op == IR_LOAD && d == ir_a[i]) || rvg_dead_after(i, b, ir_a[i])) {
            rv_pos = rvg_ga_pos;
            gx = rvg_ga_x;
            rvg_lw_pos = 0 - 1;
            rvg_lwf_pos = 0 - 1;
        }
        rvg_ga_end = 0 - 1;
        i64 xv = 0;                                                        // the value of a store
        i64 fv = 0 - 1;                                                    // or its f register (8 bytes)
        if op == IR_STORE && aw == 8 { fv = rvg_fr(ir_b[i]); }
        if op == IR_LOAD && aw == 8 { fv = rvg_fr(d); }
        if op == IR_STORE && fv < 0 { xv = rvg_src(ir_b[i], 5); }
        i64 off = ir_k[i];
        i64 base = 2;                                                      // sp for a cell of the lifted frame, else the register of the address
        if gx >= 0 {
            i64 gb = X64G_GLOBAL + off;
            i64 gl = ((gb & 4095) xor 2048) - 2048;
            i64 xg = rvg_src(gx, 6);
            rv_li(31, gb - gl);
            rv_add(31, 31, xg);
            base = 31;
            off = gl;
        }
        else if ir_a[i] == 30 { off = x64g_frame_off(off); }
        else if ir_a[i] == 29 && rvg_g29 == 1 {                            // the global area: lui of the upper part, the lower 12 bits in the instruction
            i64 ga = X64G_GLOBAL + off;
            i64 glo = ((ga & 4095) xor 2048) - 2048;
            rv_li(6, ga - glo);
            base = 6;
            off = glo;
        }
        else { base = rvg_src(ir_a[i], 6); }
        if !rv_fits12(off) {
            rv_li(31, off);
            rv_add(31, 31, base);
            base = 31;
            off = 0;
        }
        if fv >= 0 {
            if op == IR_STORE { rv_fsd(fv, base, off); } else { rv_fld(fv, base, off); rvg_fput1(fv, d); }
        } else if op == IR_STORE {
            if aw == 8 { rv_sd(xv, base, off); } else if aw == 4 { rv_sw(xv, base, off); } else if aw == 2 { rv_sh(xv, base, off); } else { rv_sb(xv, base, off); }
        } else {
            i64 xd9 = rvg_dst(d);
            bool sgn = w < 0 && aw < 8;
            if aw == 8 { rv_ld(xd9, base, off); }
            else if aw == 4 { if sgn { rv_lw(xd9, base, off); } else { rv_lwu(xd9, base, off); } }
            else if aw == 2 { if sgn { rv_lh(xd9, base, off); } else { rv_lhu(xd9, base, off); } }
            else { if sgn { rv_lb(xd9, base, off); } else { rv_lbu(xd9, base, off); } }
            rvg_put1(xd9, d);
        }
        return true;
    }
    if op == IR_ADDR_SLOT && d == 30 { return true; }                     // (rvg_load makes v30 from sp)
    if op == IR_ADDR_SLOT { i64 xs1 = rvg_dst(d); rvg_sp_plus(xs1, x64g_frame_off(0)); rvg_put1(xs1, d); return true; }
    if op == IR_ADDR_GLOBAL { i64 xs2 = rvg_dst(d); rv_li(xs2, X64G_GLOBAL + ir_k[i]); rvg_put1(xs2, d); return true; }
    if op == IR_ADDR_FUNC {
        rvg_ref(ir_name + ir_k[i] * 64, rv_pos, 1);
        rv_auipc(5, 0);
        rv_addi(5, 5, 0);
        rvg_store(5, d);
        return true;
    }
    if op == IR_ADDR_BLOCK {                                              // the address of a routine (made after the code of the function) that runs the block of a defer on the frame of this function
        if x64g_nth >= 64 { rvg_fail("too many defer bodies"); return false; }
        char tn[64];
        x64g_thname(@tn, x64g_thg);
        x64g_thg += 1;
        str_copy(x64g_thn + x64g_nth * 64, @tn, 64);
        x64g_thblk[x64g_nth] = ir_t1[i];
        x64g_nth += 1;
        rvg_ref(@tn, rv_pos, 1);
        rv_auipc(5, 0);
        rv_addi(5, 5, 0);
        rvg_store(5, d);
        return true;
    }
    if op == IR_PARAM && rvg_fr(d) >= 0 && rv_fits12(x64g_total + 8 * ir_k[i]) { rv_fld(rvg_fr(d), 2, x64g_total + 8 * ir_k[i]); return true; }
    if op == IR_PARAM { i64 xp = rvg_dst(d); rvg_ld(xp, x64g_total + 8 * ir_k[i]); rvg_put1(xp, d); return true; }
    if op == IR_CALL || op == IR_CALLIND {
        i64 n = ir_ac[i];
        i64 k = 0;
        while k < n {
            rvg_sd(rvg_src(ir_args[ir_as[i] + k], 5), 8 * k);
            k += 1;
        }
        if op == IR_CALL && str_eq(ir_name + ir_k[i] * 64, "j2k_try_leave") { rvg_load(10, 1); }     // x0 (v1) passes through: a `return` inside a try leaves with its value
        if op == IR_CALL {
            rvg_ref(ir_name + ir_k[i] * 64, rv_pos, 0);
            rv_auipc(5, 0);
            rv_jalr(1, 5, 0);
        } else {
            rv_jalr(1, rvg_src(ir_a[i], 5), 0);
        }
        if d != 0 {
            i64 xr0 = rvg_dst(d);
            if xr0 == 5 { rvg_store(10, d); } else { rv_mv(xr0, 10); rvg_put1(xr0, d); }
        }
        return true;
    }
    if op == IR_SYSCALL {
        if ir_k[i] != 0 { rvg_fail("a system call of this kind"); return false; }
        i64 n2 = ir_ac[i];
        i64 q = 0;
        while q < n2 && q < 6 { rvg_load(10 + q, ir_args[ir_as[i] + q]); q += 1; }
        while q < 6 { rv_li(10 + q, 0); q += 1; }                          // the arguments that were not given are 0 (futex reads a timeout from the fourth)
        rvg_load(17, ir_a[i]);                                             // the number: the table of ARM64 is the table of RISC-V Linux
        // except renameat (38): RISC-V Linux has only renameat2 (276) with a fifth argument, the flags
        rv_li(5, 38);
        i64 jren = rv_pos; rv_bne(17, 5, 0);
        rv_li(17, 276);
        rv_li(14, 0);
        i64 hren = rv_pos;
        rv_set32(jren, rv_b(hren - jren, 5, 17, 1, 99));
        rv_ecall();
        if d != 0 { rvg_store(10, d); }
        return true;
    }
    if op == IR_JMP {
        if ir_t1[i] != b + 1 { rvg_jump(ir_t1[i]); }
        return true;
    }
    if op == IR_BR {                                                       // compare and branch: no flag is made
        i64 xa3 = rvg_src(ir_a[i], 5);
        i64 xb3 = rvg_srcb(ir_b[i], ir_bi[i]);
        if ir_t1[i] == b + 1 && ir_t2[i] != b + 1 {                         // the true block is the next one: the condition jumps over the jump to the false one
            rvg_branch(ir_k[i], xa3, xb3, 8);
            rvg_jump(ir_t2[i]);
            return true;
        }
        rvg_branch(rvg_not_cc(ir_k[i]), xa3, xb3, 8);                      // not the condition: over the jump
        rvg_jump(ir_t1[i]);
        if ir_t2[i] != b + 1 { rvg_jump(ir_t2[i]); }
        return true;
    }
    if op == IR_RET {
        if ir_a[i] != 0 { rvg_load(10, ir_a[i]); }
        rvg_epilogue();
        return true;
    }
    if op == IR_TRAP { rv_ebreak(); return true; }
    rvg_fail("the IR instruction ");
    str_copy(x64g_why + str_len(x64g_why), ir_opname(op), 40);
    return false;
}

// the function in the IR (ir_fname) becomes code: a run that counts the cells (its code is thrown away), then the run that stays
void rv_function() {
    if x64g_nf >= X64G_MAXF { die("the RISC-V back end: too many functions"); }
    if rv_code == null { rv_code = x64_code; }
    x64g_cur = x64g_nf;
    x64g_nf += 1;
    str_copy(x64g_fname + x64g_cur * 64, ir_fname, 64);
    x64g_foff[x64g_cur] = rv_pos;
    x64g_fok[x64g_cur] = 0;
    x64g_bad = 0;
    x64g_nj = 0;
    i64 mark = rv_pos;
    i64 markc = x64g_nc;
    i64 maxq = 0;
    i64 maxargs = 0;
    i64 i = 0;
    while i < ir_n {
        if (ir_op[i] == IR_LOAD || ir_op[i] == IR_STORE) && ir_a[i] == 30 && ir_k[i] < 0 {
            i64 q = 0 - ir_k[i];
            if q > maxq { maxq = q; }
        }
        if (ir_op[i] == IR_CALL || ir_op[i] == IR_CALLIND) && ir_ac[i] > maxargs { maxargs = ir_ac[i]; }
        i += 1;
    }
    x64g_outb = maxargs * 8;
    x64g_vbase = x64g_outb + lf_frame + maxq;
    i64 v = 0;
    while v < ir_nv && v < IR_MAXV {
        x64g_vmap[v] = 0 - 1;
        x64g_use[v] = 0;
        x64g_mem[v] = 0;
        x64g_vreg[v] = 0;
        x64g_xr[v] = 0;
        v += 1;
    }
    x64g_nvc = 0;
    x64g_total = x64g_vbase + 4096 * 8 + 16;
    i64 thg0 = x64g_thg;
    x64g_nth = 0;
    bool has_try = false;                                                 // (see rvg_assign)
    bool has_defer = false;
    i64 q2 = 0;
    while q2 < ir_n {
        if ir_op[q2] == IR_CALL && str_eq(ir_name + ir_k[q2] * 64, "j2k_try_enter") { has_try = true; }
        if ir_op[q2] == IR_ADDR_BLOCK || ir_op[q2] == IR_LCALL || ir_op[q2] == IR_LENTRY { has_defer = true; }
        q2 += 1;
    }
    rvg_nsave = 0;
    rvg_nfsave = 0;
    rvg_saveat = 0;
    rvg_g29 = 1;
    rvg_haveiv = 0;
    rvg_lw_pos = 0 - 1;
    rvg_lwf_pos = 0 - 1;
    rvg_ga_end = 0 - 1;
    rvg_leaf = 1;
    q2 = 0;
    while q2 < ir_n {
        i64 lop = ir_op[q2];
        if lop == IR_CALL || lop == IR_CALLIND || lop == IR_ATOMIC || lop == IR_LCALL || lop == IR_LENTRY || lop == IR_LRET || lop == IR_ADDR_BLOCK || lop == IR_SYSCALL { rvg_leaf = 0; }
        q2 += 1;
    }
    q2 = 0;
    while q2 < ir_n { if ir_d[q2] == 29 && ir_op[q2] != IR_NOP { rvg_g29 = 0; } q2 += 1; }
    rvg_counting = 1;
    i64 pass = 0;
    while pass < 2 && x64g_bad == 0 {
        if pass == 1 {
            rv_pos = mark;
            x64g_nc = markc;
            x64g_nj = 0;
            rvg_counting = 0;
            if !has_try && !has_defer { rvg_assign(); rvg_haveiv = 1; }
            if x64g_dbg_map == 1 {                                        // -x64map: the IR and the registers of the vregs
                write_err("rv function "); write_err(ir_fname); write_err("\n");
                ir_print();
                cos_write(2, ir_pbuf, ir_plen);
                i64 mv = 1;
                while mv < ir_nv && mv < IR_MAXV {
                    if x64g_vreg[mv] != 0 || x64g_xr[mv] != 0 {
                        write_err("  v"); write_err_int(mv); write_err(" -> ");
                        if x64g_vreg[mv] != 0 { write_err("x"); write_err_int(x64g_vreg[mv] - 1); } else { write_err("f"); write_err_int(x64g_xr[mv] - 1); }
                        write_err(" ["); write_err_int(x64g_ilo[mv]); write_err(","); write_err_int(x64g_ihi[mv]); write_err("] uses "); write_err_int(x64g_use[mv]); write_err("\n");
                    }
                    mv += 1;
                }
            }
            if has_try { rvg_nsave = 9; rvg_nfsave = 12; }
            rvg_saveat = x64g_vbase + x64g_nvc * 8;
            x64g_total = (rvg_saveat + (rvg_nsave + rvg_nfsave) * 8 + 8 + 15) / 16 * 16;
            x64g_nth = 0;                                                 // (the first run made the names: the same ones are made again)
            x64g_thg = thg0;
        }
        // the prologue
        if rv_fits12(x64g_total) { rv_addi(2, 2, 0 - x64g_total); } else { rv_li(31, x64g_total); rv_sub(2, 2, 31); }
        if rvg_leaf == 0 { rvg_sd(1, x64g_total - 8); }
        i64 sv = 0;
        while sv < rvg_nsave { rvg_sd(rvg_reg_of(sv), rvg_saveat + 8 * sv); sv += 1; }
        sv = 0;
        while sv < rvg_nfsave { rvg_fl_sp(rvg_freg_of(sv), rvg_saveat + 8 * (rvg_nsave + sv), false); sv += 1; }
        if rvg_g29 == 0 { rv_li(5, X64G_GLOBAL); rvg_store(5, 29); }      // v29 (x28) is the address of the global area: the same in every function
        i64 b = 0;
        while b < ir_nb && x64g_bad == 0 {
            // the loop depth of the block b (the weight of a use in the first run): how many jumps from b or later go back to b or earlier
            i64 depth = 0;
            i64 lb = b;
            while lb < ir_nb && pass == 0 {
                if ir_be[lb] > ir_bs[lb] {
                    i64 last = ir_be[lb] - 1;
                    i64 lop = ir_op[last];
                    bool back = false;
                    if lop == IR_JMP && ir_t1[last] <= b { back = true; }
                    if (lop == IR_BR || lop == IR_FBR) && (ir_t1[last] <= b || ir_t2[last] <= b) { back = true; }
                    if back && depth < 3 { depth += 1; }
                }
                lb += 1;
            }
            x64g_weight = 1;
            while depth > 0 { x64g_weight = x64g_weight * 8; depth -= 1; }
            x64g_boff[b] = rv_pos;
            i64 k2 = ir_bs[b];
            rvg_lw_pos = 0 - 1;                                           // a block can be entered from elsewhere
            rvg_lwf_pos = 0 - 1;
            rvg_ga_end = 0 - 1;
            while k2 < ir_be[b] && x64g_bad == 0 {
                if pass == 1 && rvg_dead(k2) { k2 += 1; continue; }
                if !rvg_instr(k2, b) { rvg_fail("an instruction"); }
                k2 += 1;
            }
            b += 1;
        }
        if x64g_bad == 0 && ir_nb > 0 { rvg_epilogue(); }                  // a function that falls off its end returns
        pass += 1;
    }
    if x64g_bad == 0 {
        i64 j = 0;
        while j < x64g_nj {
            rv_patch_jal(x64g_jat[j], x64g_boff[x64g_jblk[j]]);
            j += 1;
        }
        // the routines that run a defer body for the unwinder: a0 = the frame base of the function; sp becomes the sp of that function for the body; the sp and ra of the
        // caller wait in the thread block (the body may write over the stack of the unwinder)
        i64 fcur = x64g_cur;
        i64 tk = 0;
        while tk < x64g_nth {
            rvg_xfunc(x64g_thn + tk * 64);
            rv_sd(1, 27, 776);
            rv_sd(2, 27, 768);
            rv_li(5, x64g_frame_off(0));
            rv_sub(2, 10, 5);
            i64 jc = rv_pos;
            rv_jal(1, x64g_boff[x64g_thblk[tk]] - jc);
            rv_ld(2, 27, 768);
            rv_ld(1, 27, 776);
            rv_ret();
            tk += 1;
        }
        x64g_cur = fcur;
        x64g_fok[x64g_cur] = 1;
    } else {
        str_copy(x64g_fwhy + x64g_cur * 128, x64g_why, 128);
        rv_pos = mark;
        x64g_nc = markc;
    }
}

// the 32 bits at `at` are replaced
void rv_set32(i64 at, i64 v) {
    rv_code[at] = v & 255;
    rv_code[at + 1] = (v >> 8) & 255;
    rv_code[at + 2] = (v >> 16) & 255;
    rv_code[at + 3] = (v >> 24) & 255;
}
i64 rv_get32(i64 at) {
    return (rv_code[at] & 255) | ((rv_code[at + 1] & 255) << 8) | ((rv_code[at + 2] & 255) << 16) | ((rv_code[at + 3] & 255) << 24);
}
// the jal at `at` goes to `target`
void rv_patch_jal(i64 at, i64 target) {
    i64 off = target - at;
    rv_set32(at, (rv_get32(at) & 4095) | (rv_j(off, 0, 111) & 0xFFFFF000));
}
// auipc (at) and the next instruction (jalr or addi) go to `target`
void rv_patch_pair(i64 at, i64 target) {
    i64 off = target - at;
    i64 hi = (off + 2048) >> 12;
    i64 lo = off - (hi << 12);
    rv_set32(at, (rv_get32(at) & 4095) | ((hi & 1048575) << 12));
    rv_set32(at + 4, (rv_get32(at + 4) & 1048575) | ((lo & 4095) << 20));
}

// a routine of the runtime that is written here: known by its name, made
void rvg_xfunc(char^ name) {
    if x64g_nf >= X64G_MAXF { die("the RISC-V back end: too many functions"); }
    x64g_cur = x64g_nf;
    x64g_nf += 1;
    str_copy(x64g_fname + x64g_cur * 64, name, 64);
    x64g_foff[x64g_cur] = rv_pos;
    x64g_fok[x64g_cur] = 1;
}

// try / throw (the same words of the thread block as jc_x64g.j: [s11 + 0] the thrown value, [s11 + 8] the depth, [s11 + 784] the head of the chain of owners; a block of a try
// is at s11 + 32 * depth: [+16] the sp, [+32] the return address, [+40] the head of the chain when the try began). s1 and s2 are never used by the code that is made here,
// so they keep their value over the calls of the functions that free the owners.
void rvg_emit_exc() {
    rvg_xfunc("j2k_try_enter");
    rv_ld(7, 27, 8);                                                  // t2 = the depth
    rv_li(28, 24);
    i64 jbig = rv_pos; rv_bge(7, 28, 0);                              // too many try blocks
    rv_slli(7, 7, 5);
    rv_add(7, 27, 7);                                                 // t2 = the block
    rv_sd(2, 7, 16);
    rv_sd(1, 7, 32);
    rv_ld(28, 27, 784);
    rv_sd(28, 7, 40);
    rv_ld(28, 27, 8);
    rv_addi(28, 28, 1);
    rv_sd(28, 27, 8);
    rv_addi(10, 0, 0);
    rv_ret();
    i64 here = rv_pos;
    rv_set32(jbig, rv_b(here - jbig, 28, 7, 5, 99));                  // bge t2, t3, here
    rv_li(10, 2);                                                     // too many try blocks: exit(2)
    rv_li(17, 93);
    rv_ecall();
    rvg_xfunc("j2k_try_leave");
    rv_ld(28, 27, 8);                                                 // a0 stays: a `return` inside a try leaves with its value
    rv_addi(28, 28, -1);
    rv_sd(28, 27, 8);
    rv_ret();
    rvg_xfunc("j2k_throw");
    rv_ld(5, 2, 0);                                                   // the value
    rv_sd(5, 27, 0);
    rv_ld(6, 27, 8);
    i64 junc = rv_pos; rv_beq(6, 0, 0);                               // no try block: uncaught
    rv_addi(6, 6, -1);
    rv_sd(6, 27, 8);
    rv_slli(28, 6, 5);
    rv_add(9, 27, 28);                                                // s1 = the block
    rv_ld(18, 9, 40);                                                 // s2 = the head of the chain when the try began
    rv_addi(2, 2, -40);
    i64 lp = rv_pos;
    rv_ld(29, 27, 784);                                               // t4 = the head now
    i64 jd1 = rv_pos; rv_beq(29, 18, 0);
    i64 jd2 = rv_pos; rv_beq(29, 0, 0);
    rv_ld(5, 29, 0);
    rv_sd(5, 27, 784);                                                // the next record is the head
    rv_ld(6, 29, 8);                                                  // the variable
    rv_ld(7, 29, 16);                                                 // the function
    rv_ld(31, 29, 24);                                                // the mode
    rv_mv(10, 6);
    rv_bne(31, 0, 8);
    rv_ld(10, 6, 0);                                                  // mode 0: the value of the variable
    rv_sd(10, 2, 0);
    rv_jalr(1, 7, 0);
    rv_jal(0, lp - rv_pos);
    i64 done = rv_pos;
    rv_set32(jd1, rv_b(done - jd1, 18, 29, 0, 99));
    rv_set32(jd2, rv_b(done - jd2, 0, 29, 0, 99));
    rv_ld(2, 9, 16);                                                  // the sp of the try
    rv_addi(10, 0, 1);
    rv_ld(5, 9, 32);
    rv_jalr(0, 5, 0);                                                 // back to the place after the call of try_enter, a0 = 1
    i64 unc = rv_pos;
    rv_set32(junc, rv_b(unc - junc, 0, 6, 0, 99));
    rv_addi(2, 2, -24);
    rv_ld(10, 27, 0);
    rv_sd(10, 2, 0);
    rvg_ref("__a32_uncaught", rv_pos, 0);
    rv_auipc(5, 0);
    rv_jalr(1, 5, 0);
    rv_ebreak();
    // __rv_cpufreq: the ticks of the counter (rdtime) in a second, measured in 20 milliseconds of nanosleep
    rvg_xfunc("__rv_cpufreq");
    rv_addi(2, 2, -32);
    rv_w(rv_i(3073, 0, 2, 5, 115));                                   // t0 = rdtime
    rv_sd(5, 2, 16);
    rv_sd(0, 2, 0);                                                   // the time: 0 seconds
    rv_li(5, 20000000);
    rv_sd(5, 2, 8);                                                   // and 20 000 000 nanoseconds
    rv_mv(10, 2);
    rv_li(11, 0);
    rv_li(17, 101);                                                   // nanosleep
    rv_ecall();
    rv_w(rv_i(3073, 0, 2, 6, 115));                                   // t1 = rdtime
    rv_ld(5, 2, 16);
    rv_sub(6, 6, 5);
    rv_li(7, 50);
    rv_mul(10, 6, 7);                                                 // ticks in 20 ms * 50
    rv_addi(2, 2, 32);
    rv_ret();
    // j2k_thread_start(function, argument, top of the new stack, the id word, the block of the thread) at sp + 0, 8, 16, 24, 32: clone (flags of the other targets); the new thread
    // runs on the new stack with the block of its own in s11, calls the function with the argument and ends the thread
    rvg_xfunc("j2k_thread_start");
    rv_ld(5, 2, 16);
    rv_addi(5, 5, -32);                                               // t0 = the new sp
    rv_ld(6, 2, 0);  rv_sd(6, 5, 0);                                  // [new sp + 0] = the function
    rv_ld(6, 2, 8);  rv_sd(6, 5, 8);                                  // [new sp + 8] = the argument
    rv_ld(6, 2, 32); rv_sd(6, 5, 16);                                 // [new sp + 16] = the block
    rv_ld(12, 2, 24);                                                 // a2 = the id word (parent id)
    rv_mv(14, 12);                                                    // a4 = the id word (child clear id)
    rv_li(10, 3477248);                                               // the flags
    rv_mv(11, 5);
    rv_li(13, 0);
    rv_li(17, 220);                                                   // clone
    rv_ecall();
    i64 jpar = rv_pos; rv_bne(10, 0, 0);                              // a0 != 0: the parent
    rv_ld(27, 2, 16);                                                 // the child: the block of its own
    rv_ld(6, 2, 0);
    rv_ld(10, 2, 8);
    rv_addi(2, 2, -16);
    rv_sd(10, 2, 0);
    rv_jalr(1, 6, 0);
    rv_li(10, 0);
    rv_li(17, 93);                                                    // exit (this thread)
    rv_ecall();
    i64 par = rv_pos;
    rv_set32(jpar, rv_b(par - jpar, 0, 10, 1, 99));
    rv_ret();
}

// the whole program: the functions that main reaches, the calls fixed, the start code, the global area, the ELF file
void rv_finish(char^ path) {
    rvg_emit_exc();
    i64 zero_off = rv_pos;                                   // a call to a function that is not there lands on a trap
    rv_ebreak();
    i64 main_fn = x64g_find("main");
    if main_fn >= 0 && x64g_fok[main_fn] == 0 {
        write_err("jexcmp: the RISC-V back end cannot make main: ");
        write_err(x64g_fwhy + main_fn * 128);
        write_err("\n");
        cos_exit(1);
    }
    if main_fn < 0 { die("the RISC-V back end: there is no main"); }
    char reach[4096];
    i64 f = 0;
    while f < x64g_nf { reach[f] = 0; f += 1; }
    reach[main_fn] = 1;
    i64 flr = x64g_find("__flush");
    if flr >= 0 && x_nostd == 0 { reach[flr] = 1; }
    i64 gsk = 0;                                                      // the init() of the global structs runs before main: the functions are roots
    while gsk < gsi_count {
        char gsn[64];
        str_copy(@gsn, sname + gsi_s[gsk] * 64, 64);
        i64 gsl = 0;
        while gsn[gsl] != 0 { gsl += 1; }
        char^ gss = "__init";
        i64 gsq = 0;
        while gss[gsq] != 0 && gsl + gsq < 62 { gsn[gsl + gsq] = gss[gsq]; gsq += 1; }
        gsn[gsl + gsq] = 0;
        i64 gsf = x64g_find(@gsn);
        if gsf >= 0 { reach[gsf] = 1; }
        gsk += 1;
    }
    bool more = true;
    while more {
        more = false;
        i64 c = 0;
        while c < x64g_nc {
            if reach[x64g_cfn[c]] == 1 {
                i64 g = x64g_find(x64g_cname + c * 64);
                if g < 0 && str_eq(x64g_cname + c * 64, "j2k_fntab") { g = main_fn; }
                if g < 0 {
                    write_err("jexcmp: the RISC-V back end: the function '");
                    write_err(x64g_cname + c * 64);
                    write_err("' is called but not made\n");
                    cos_exit(1);
                }
                if reach[g] == 0 { reach[g] = 1; more = true; }
            }
            c += 1;
        }
    }
    f = 0;
    while f < x64g_nf {
        if reach[f] == 1 && x64g_fok[f] == 0 {
            write_err("jexcmp: the RISC-V back end cannot make the function '");
            write_err(x64g_fname + f * 64);
            write_err("': ");
            write_err(x64g_fwhy + f * 128);
            write_err("\n");
            cos_exit(1);
        }
        f += 1;
    }
    // SIGSEGV on a program with the runtime: say it and end with 139, as the ARM64 target does (design 41): the handler has a stack of its own (sigaltstack), so it
    // speaks when the stack ran out too; what the program printed (the buffer of jout) comes first
    i64 seg_handler = 0 - 1;
    if x_nostd == 0 {
        seg_handler = rv_pos;
        i64 fl = x64g_find("__flush");
        if fl >= 0 && x64g_fok[fl] == 1 {
            i64 fat = rv_pos;
            rv_auipc(5, 0);
            rv_jalr(1, 5, 0);
            rv_patch_pair(fat, x64g_foff[fl]);
        }
        char smsg[128];
        str_copy(@smsg, "runtime error: segmentation fault (null pointer, stack overflow, or a write to read-only data)\n", 128);
        i64 sn = str_len(@smsg);
        i64 mat = rv_pos;
        rv_auipc(11, 0);
        rv_addi(11, 11, 0);                                              // a1 = the text (after the code)
        rv_li(10, 2);
        rv_li(12, sn);
        rv_li(17, 64);                                                   // write(2, text, n)
        rv_ecall();
        rv_li(10, 139);
        rv_li(17, 94);                                                   // exit_group(139)
        rv_ecall();
        rv_ebreak();
        rv_patch_pair(mat, rv_pos);
        i64 si = 0;
        while si < sn { rv_code[rv_pos] = smsg[si]; rv_pos += 1; si += 1; }
        while (rv_pos % 4) != 0 { rv_code[rv_pos] = 0; rv_pos += 1; }
    }
    // the start: the stack at the start into the first word of the global area, the block of the thread in s11, then main, then exit(result)
    i64 entry = rv_pos;
    if seg_handler >= 0 {
        rv_li(10, 0); rv_li(11, 65536); rv_li(12, 3); rv_li(13, 34); rv_li(14, 0 - 1); rv_li(15, 0);
        rv_li(17, 222);                                                  // mmap 64 KB for the stack of the handler
        rv_ecall();
        rv_addi(2, 2, -48);
        rv_sd(10, 2, 0);                                                 // stack_t: the base, the flags, the size
        rv_sd(0, 2, 8);
        rv_li(5, 65536);
        rv_sd(5, 2, 16);
        rv_mv(10, 2);
        rv_li(11, 0);
        rv_li(17, 132);                                                  // sigaltstack
        rv_ecall();
        i64 hat = rv_pos;
        rv_auipc(5, 0);
        rv_addi(5, 5, 0);
        rv_patch_pair(hat, seg_handler);
        rv_sd(5, 2, 24);                                                 // the sigaction: the handler, SA_SIGINFO | SA_ONSTACK, the mask
        rv_li(6, 134217732);
        rv_sd(6, 2, 32);
        rv_sd(0, 2, 40);
        rv_li(10, 11);
        rv_addi(11, 2, 24);
        rv_li(12, 0);
        rv_li(13, 8);
        rv_li(17, 134);                                                  // rt_sigaction(SIGSEGV, ...)
        rv_ecall();
        rv_addi(2, 2, 48);
    }
    rv_li(5, X64G_GLOBAL);
    rv_sd(2, 5, 0);
    rv_li(27, X64G_GLOBAL + 72);
    // #pragma read: the pages of the read-only variables are made not writable (the start values are in the image already)
    i64 ro_i = 0;
    while ro_i < gcount {
        if gro[ro_i] == 1 {
            i64 ro_beg = (X64G_GLOBAL + gro_a[ro_i] + 4095) / 4096 * 4096;
            i64 ro_end = (X64G_GLOBAL + gro_a[ro_i] + gro_s[ro_i]) / 4096 * 4096;
            rv_li(10, ro_beg);
            rv_li(11, ro_end - ro_beg);
            rv_li(12, 1);
            rv_li(17, 226);                                           // mprotect(address, length, PROT_READ)
            rv_ecall();
        }
        ro_i += 1;
    }
    gsk = 0;                                                          // the init() of each global struct, with the address of the struct as the argument
    while gsk < gsi_count {
        char gsn3[64];
        str_copy(@gsn3, sname + gsi_s[gsk] * 64, 64);
        i64 gsl3 = 0;
        while gsn3[gsl3] != 0 { gsl3 += 1; }
        char^ gss3 = "__init";
        i64 gsq3 = 0;
        while gss3[gsq3] != 0 && gsl3 + gsq3 < 62 { gsn3[gsl3 + gsq3] = gss3[gsq3]; gsq3 += 1; }
        gsn3[gsl3 + gsq3] = 0;
        i64 gsg = x64g_find(@gsn3);
        i64 gsn2 = 0;
        while gsn2 < gsi_n[gsk] && gsg >= 0 {
            rv_addi(2, 2, -16);
            rv_li(5, X64G_GLOBAL + gsi_off[gsk] + gsn2 * ssize[gsi_s[gsk]]);
            rv_sd(5, 2, 0);
            i64 gcall = rv_pos;
            rv_auipc(5, 0);
            rv_jalr(1, 5, 0);
            rv_patch_pair(gcall, x64g_foff[gsg]);
            rv_addi(2, 2, 16);
            gsn2 += 1;
        }
        gsk += 1;
    }
    i64 call_main = rv_pos;
    rv_auipc(5, 0);
    rv_jalr(1, 5, 0);
    rv_patch_pair(call_main, x64g_foff[main_fn]);
    rv_li(17, 93);
    rv_ecall();
    rv_ebreak();
    // the calls and the addresses of functions
    i64 c2 = 0;
    while c2 < x64g_nc {
        if reach[x64g_cfn[c2]] == 1 {
            i64 g2 = x64g_find(x64g_cname + c2 * 64);
            if g2 < 0 { rv_patch_pair(x64g_cat[c2], zero_off); } else { rv_patch_pair(x64g_cat[c2], x64g_foff[g2]); }
        }
        c2 += 1;
    }
    // the start values of the global area
    i64 maxoff = 0;
    i64 dsz = (gl_bytes + 1024 + 4095) / 4096 * 4096;
    char^ data = (char^)cos_mem(dsz);
    if (i64)data < 0 && (i64)data > 0 - 4096 { die("the RISC-V back end: no memory for the global area"); }
    i64 gi = 0;
    while gi < ginit_count {
        i64 off = ginit_off[gi];
        i64 val = ginit_val[gi];
        if off >= 0 && off + 8 <= dsz {
            i64 bk = 0;
            while bk < 8 { data[off + bk] = (val >> (8 * bk)) & 255; bk += 1; }
            if off + 8 > maxoff { maxoff = off + 8; }
        }
        gi += 1;
    }
    gi = 0;
    while gi < gfi_count {
        i64 fbits = float_literal_bits(gfi_mant[gi], gfi_exp[gi]);
        if gfi_neg[gi] == 1 { fbits = fbits xor (1 << 63); }
        if gfi_f32[gi] == 1 {
            double fdd[1];
            i64^ fdb = (i64^)@fdd[0];
            fdb[0] = fbits;
            float fff[2];
            fff[0] = (float)fdd[0];
            i32^ ffb = (i32^)@fff[0];
            fbits = ffb[0] & 4294967295;
        }
        i64 foff = gfi_off[gi];
        if foff >= 0 && foff + 8 <= dsz {
            i64 bk2 = 0;
            while bk2 < 8 { data[foff + bk2] = (fbits >> (8 * bk2)) & 255; bk2 += 1; }
            if foff + 8 > maxoff { maxoff = foff + 8; }
        }
        gi += 1;
    }
    // the file: the headers and the code (read, execute), then the global area (read, write; the zeros after the start values are memory only)
    i64 gsize = (gl_bytes + 1024 + 4095) / 4096 * 4096;
    if gsize < maxoff { gsize = (maxoff + 4095) / 4096 * 4096; }
    i64 filelen = (maxoff + 4095) / 4096 * 4096;
    i64 hdr = 64 + 2 * 56;
    i64 codeend = hdr + rv_pos;
    i64 dataoff = (codeend + 4095) / 4096 * 4096;
    char h[512];
    i64 z = 0;
    while z < 512 { h[z] = 0; z += 1; }
    h[0] = 127; h[1] = 'E'; h[2] = 'L'; h[3] = 'F'; h[4] = 2; h[5] = 1; h[6] = 1;
    h[16] = 2; h[18] = 243; h[20] = 1;                                 // ET_EXEC, RISC-V, version
    i64 base = 4194304;
    x64g_le32(@h, 24, base + hdr + entry);
    h[32] = 64;
    h[52] = 64; h[54] = 56; h[56] = 2;
    h[58] = 64;
    h[64] = 1; h[68] = 5;                                              // PT_LOAD, R + X
    x64g_le32(@h, 80, base);
    x64g_le32(@h, 88, base);
    x64g_le32(@h, 96, codeend);
    x64g_le32(@h, 104, codeend);
    h[112] = 0; h[113] = 16;
    h[120] = 1; h[124] = 6;                                            // PT_LOAD, R + W
    x64g_le32(@h, 128, dataoff);
    x64g_le32(@h, 136, X64G_GLOBAL);
    x64g_le32(@h, 144, X64G_GLOBAL);
    x64g_le32(@h, 152, filelen);
    x64g_le32(@h, 160, gsize);
    h[169] = 16;
    i64 fd = cos_open(path, 577, 493);
    if fd < 0 { die("the RISC-V back end: the file cannot be written"); }
    cos_write(fd, @h, hdr);
    cos_write(fd, rv_code, rv_pos);
    char pad[4096];
    i64 pz = 0;
    while pz < 4096 { pad[pz] = 0; pz += 1; }
    cos_write(fd, @pad, dataoff - codeend);
    if filelen > 0 { cos_write(fd, data, filelen); }
    cos_close(fd);
    cos_exit(0);
}
