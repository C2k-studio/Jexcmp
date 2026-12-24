// jc_lift.j -- from the assembler text of a function to the IR (jc_ir.j) and back (design: docs/design/03-ir.md).
//
// The compiler writes its code as ARM64 text. This file reads the text of a function ("lifts" it) into a first form of the IR in which the
// virtual registers ARE the registers of the machine: x0..x30 are the vregs 1..31, d0..d31 the vregs 32..63 (the vregs from 64 on are temporaries).
// Every line becomes one or a few IR instructions; the stack temporaries ([sp, #n]) become loads and stores at a fixed place of the frame
// (the depth of the stack is followed while reading); a comparison and the jump that uses it become one IR jump. Only the functions
// that the lifter understands completely are lifted (a function with an unknown instruction is left as it is).
//
// "Lowering" writes the IR back as text. With -irtrip every function that can be lifted is lifted and lowered again, and the program must
// behave as before: this is how the lifter is tested. The next steps (docs/design/03-ir.md) rename the machine registers to real virtual
// registers, run passes on the IR and allocate registers.

char^ lf_why;                 // why the last function could not be lifted
i64 lf_lifted;                    // counts, for -irstat
i64 lf_failed;
i64^ lf_blab;                // the labels of the function: their numbers and the block that each one starts
i64^ lf_blk;
i64 lf_nlab;
i64^ lf_leader;             // 1: the line starts a block (and the number of the block, from 1)
i64^ lf_depth_at;         // the depth of the stack at the start of each block (-1: not known yet)
i64^ lf_args;                  // the arguments of the call that is being made
i64 lf_depth;                     // the depth of the stack now (bytes below the frame pointer)
i64 lf_inbody;                    // 1: the lines are the body of a defer
i64^ lf_isent;            // 1: the block is called locally (a defer body), ARM32 only
i64 lf_cmp_kind;                  // the comparison that is waiting for its jump: 1 whole numbers, 2 doubles, 0 none
i64 lf_cmp_a;
i64 lf_cmp_b;
i64 lf_cmp_bi;
i64 lf_epi_line;                  // the line where the epilogue starts (-1: none, a program that ends with a system call)
i64 lf_epi_len;                   // how many lines the epilogue has
char^ lf_epi_text;           // the epilogue as it was written, to be used again by the lowering
i64 lf_epi_n;
i64 lf_body_start;                // the first line after the prologue
i64 lf_fp;                        // the vreg of the frame pointer (x29)
i64 lf_head_n;                    // the lines before the body (the prologue), as text
char^ lf_head_text;

i64 lf_fail(char^ why) {
    str_copy(lf_why, why, 100);
    return 0;
}

// the same, with the text of the line that was not understood
i64 lf_fail_line(char^ why, i64 idx) {
    str_copy(lf_why, why, 100);
    i64 n = str_len(lf_why);
    if n < 60 {
        lf_why[n] = ':';
        lf_why[n + 1] = ' ';
        i64 k = 0;
        while pt_txt[idx * 64 + k] != 0 && n + 2 + k < 98 {
            lf_why[n + 2 + k] = pt_txt[idx * 64 + k];
            k += 1;
        }
        lf_why[n + 2 + k] = 0;
    }
    return 0;
}

// the vreg of the machine register x<n> / d<n>
i64 lf_x(i64 n) {
    return n + 1;
}

i64 lf_d(i64 n) {
    return 32 + n;
}

// a number written as  #12  12  -12  #-12  at the operand (s, k): lf_val, true if it is one
i64 lf_val;
bool lf_imm(i64 s, i64 k) {
    i64 o = (s * 4 + k) * 40;
    if k >= pt_no[s] { return false; }
    i64 i = 0;
    if pt_o[o] == '#' { i = 1; }
    bool neg = false;
    if pt_o[o + i] == '-' {
        neg = true;
        i += 1;
    }
    if pt_o[o + i] < '0' || pt_o[o + i] > '9' { return false; }
    i64 v = 0;
    while pt_o[o + i] >= '0' && pt_o[o + i] <= '9' {
        v = v * 10 + (pt_o[o + i] - '0');
        i += 1;
    }
    if pt_o[o + i] != 0 { return false; }
    if neg { v = 0 - v; }
    lf_val = v;
    return true;
}

// a memory operand  [xB, #N]  or  [xB]  or  [sp, #N]: lf_mbase (0..30, 31 = sp) and lf_moff
i64 lf_mbase;
i64 lf_moff;
bool lf_mem(i64 s, i64 k) {
    i64 o = (s * 4 + k) * 40;
    if k >= pt_no[s] || pt_o[o] != '[' { return false; }
    i64 i = 1;
    if pt_o[o + i] == 's' && pt_o[o + i + 1] == 'p' {
        lf_mbase = 31;
        i += 2;
    } else if pt_o[o + i] == 'x' && pt_o[o + i + 1] >= '0' && pt_o[o + i + 1] <= '9' {
        i += 1;
        i64 v = 0;
        while pt_o[o + i] >= '0' && pt_o[o + i] <= '9' {
            v = v * 10 + (pt_o[o + i] - '0');
            i += 1;
        }
        lf_mbase = v;
    } else {
        return false;
    }
    lf_moff = 0;
    if pt_o[o + i] == ']' { return pt_o[o + i + 1] == 0; }
    if pt_o[o + i] != ',' { return false; }
    i += 1;
    while pt_o[o + i] == ' ' { i += 1; }
    if pt_o[o + i] == '#' { i += 1; }
    bool neg = false;
    if pt_o[o + i] == '-' {
        neg = true;
        i += 1;
    }
    if pt_o[o + i] < '0' || pt_o[o + i] > '9' { return false; }
    i64 n = 0;
    while pt_o[o + i] >= '0' && pt_o[o + i] <= '9' {
        n = n * 10 + (pt_o[o + i] - '0');
        i += 1;
    }
    if neg { n = 0 - n; }
    if pt_o[o + i] != ']' || pt_o[o + i + 1] != 0 { return false; }
    lf_moff = n;
    return true;
}

// the number of a label "L123" at the operand (s, k), or -1
i64 lf_label_of(i64 s, i64 k) {
    i64 o = (s * 4 + k) * 40;
    if k >= pt_no[s] || pt_o[o] != 'L' { return 0 - 1; }
    i64 i = 1;
    if pt_o[o + i] < '0' || pt_o[o + i] > '9' { return 0 - 1; }
    i64 v = 0;
    while pt_o[o + i] >= '0' && pt_o[o + i] <= '9' {
        v = v * 10 + (pt_o[o + i] - '0');
        i += 1;
    }
    if pt_o[o + i] != 0 { return 0 - 1; }
    return v;
}

// the block that the label number starts, or -1
i64 lf_block_of_label(i64 num) {
    i64 i = 0;
    while i < lf_nlab {
        if lf_blab[i] == num { return lf_blk[i]; }
        i += 1;
    }
    return 0 - 1;
}

// is the line (a parsed slot s) a jump or call that does not return? (the helpers of the runtime that stop the program)
bool lf_noreturn(char^ name) {
    return str_eq(name, "j2k_divzero") || str_eq(name, "j2k_oob") || str_eq(name, "j2k_noret") || str_eq(name, "__panic") || str_eq(name, "j2k_uncaught");
}

// the condition of a b.cc: the IR condition, or -1 (float: the same names, see below)
i64 lf_cc(char^ cc, i64 is_float) {
    if str_eq(cc, "eq") { return IR_EQ; }
    if str_eq(cc, "ne") { return IR_NE; }
    if is_float == 1 {
        if str_eq(cc, "mi") { return IR_LT; }
        if str_eq(cc, "ls") { return IR_LE; }
        if str_eq(cc, "gt") { return IR_GT; }
        if str_eq(cc, "ge") { return IR_GE; }
        return 0 - 1;
    }
    if str_eq(cc, "lt") { return IR_LT; }
    if str_eq(cc, "le") { return IR_LE; }
    if str_eq(cc, "gt") { return IR_GT; }
    if str_eq(cc, "ge") { return IR_GE; }
    if str_eq(cc, "lo") { return IR_ULT; }
    if str_eq(cc, "ls") { return IR_ULE; }
    if str_eq(cc, "hi") { return IR_UGT; }
    if str_eq(cc, "hs") { return IR_UGE; }
    return 0 - 1;
}

// the lines of the function out_buf[st .. en) go to pt_txt (64 bytes each); false if a line is too long
bool lf_load(i64 st, i64 en) {
    i64 n = 0;
    i64 p = st;
    lf_hint_n = 0;
    while p < en {
        i64 e = p;
        while out_buf[e] != 10 { e += 1; }
        if out_buf[p] == ';' && out_buf[p + 1] == 'H' {
            // the hint line (long): kept for the register pass
            i64 hc = p;
            while hc < e && lf_hint_n < 16000 {
                lf_hint_text[lf_hint_n] = out_buf[hc];
                lf_hint_n += 1;
                hc += 1;
            }
            pt_txt[n * 64] = ';';
            pt_txt[n * 64 + 1] = 'H';
            pt_txt[n * 64 + 2] = 0;
            n += 1;
            p = e + 1;
            continue;
        }
        if e - p > 62 || n >= 65000 { return false; }
        i64 c = 0;
        while p + c < e {
            pt_txt[n * 64 + c] = out_buf[p + c];
            c += 1;
        }
        pt_txt[n * 64 + c] = 0;
        n += 1;
        p = e + 1;
    }
    pt_n = n;
    return true;
}

// does the line idx of pt_txt start with the text t?
bool lf_starts(i64 idx, char^ t) {
    i64 b = idx * 64;
    i64 i = 0;
    while t[i] != 0 {
        if pt_txt[b + i] != t[i] { return false; }
        i += 1;
    }
    return true;
}

i64 lf_naked;                     // 1: the function is naked (ARM32: lifted like the others, with no frame; `ret` returns v1)
// a line that holds no instruction: the hint line ";H ...", the markers ";N" ";NB" ";NE" of the low level statements
bool lf_marker(i64 idx) {
    return lf_starts(idx, ";H") || ((x_target == 32 || x_target == 64) && lf_starts(idx, ";N"));          // on ARM64 a function with them stays text (the instructions are the ones written)
}


// is the line a label "L<number>:" ? then the number, else -1
i64 lf_label_line(i64 idx) {
    i64 b = idx * 64;
    if pt_txt[b] != 'L' { return 0 - 1; }
    i64 i = 1;
    if pt_txt[b + i] < '0' || pt_txt[b + i] > '9' { return 0 - 1; }
    i64 v = 0;
    while pt_txt[b + i] >= '0' && pt_txt[b + i] <= '9' {
        v = v * 10 + (pt_txt[b + i] - '0');
        i += 1;
    }
    if pt_txt[b + i] != ':' || pt_txt[b + i + 1] != 0 { return 0 - 1; }
    return v;
}

// the registers that the compare of the line (a, b) uses: is one of them written by the lines between the comparison at idx and the
// jump that uses it? (then the comparison works on copies)
bool lf_cmp_clobbered(i64 idx, i64 ra, i64 rb) {
    i64 j = idx + 1;
    i64 guard = 0;
    while j < pt_n && guard < 6 {
        guard += 1;
        if lf_label_line(j) >= 0 { return false; }
        if !pt_parse(1, j) { return false; }
        if pt_mn(1, "b.eq") || pt_m[16] == 'b' && pt_m[17] == '.' { return false; }
        if pt_no[1] >= 1 && pt_writes_first(1) && pt_isreg(1, 0) {
            i64 w = pt_regno(1, 0, 'x');
            if w == ra || w == rb { return true; }
        }
        j += 1;
    }
    return false;
}

// ---------------------------------------------------------------------------------------------- the lifter

// ---------------------------------------------------------------------------------------------- 128-bit vectors (NEON, class 2)
// A vector register qN / vN of the text is a temporary vreg (class 2) that lives inside one block: lf_qv[N] is the vreg that holds it
// now (0: not written in this block, so a read of it is not understood).
i64^ lf_qv;
i64 lf_varr;                     // after lf_vnum: 1 = .2d, 2 = .4s

void lf_qreset() {
    i64 i = 0;
    while i < 32 {
        lf_qv[i] = 0;
        i += 1;
    }
}

// the number of the vector register at operand (s, k): "q5" (pre 'q') or "v5.2d" / "v5.4s" (pre 'v'); -1 if it is not one
i64 lf_vnum(i64 s, i64 k, char pre) {
    i64 o = (s * 4 + k) * 40;
    if k >= pt_no[s] || pt_o[o] != pre { return 0 - 1; }
    i64 i = 1;
    if pt_o[o + i] < '0' || pt_o[o + i] > '9' { return 0 - 1; }
    i64 v = 0;
    while pt_o[o + i] >= '0' && pt_o[o + i] <= '9' {
        v = v * 10 + (pt_o[o + i] - '0');
        i += 1;
    }
    if v > 31 { return 0 - 1; }
    lf_varr = 0;
    if pre == 'v' {
        if pt_o[o + i] != '.' { return 0 - 1; }
        i += 1;
        if pt_o[o + i] == '2' && pt_o[o + i + 1] == 'd' && pt_o[o + i + 2] == 0 { lf_varr = 1; }
        else if pt_o[o + i] == '4' && pt_o[o + i + 1] == 's' && pt_o[o + i + 2] == 0 { lf_varr = 2; }
        else if pt_o[o + i] == '1' && pt_o[o + i + 1] == '6' && pt_o[o + i + 2] == 'b' && pt_o[o + i + 3] == 0 { lf_varr = 3; }
        else { return 0 - 1; }
    } else if pt_o[o + i] != 0 {
        return 0 - 1;
    }
    return v;
}

// instructions with the vregs of the machine registers
i64 lf_emit(i64 op, i64 d, i64 a, i64 b, i64 bi, i64 k) {
    return ir_add(op, d, a, b, bi, k);
}

// ---- ARM32: an instruction written with Cpu::inst("name", ...) that the lifter has no meaning for becomes a machine word (IR_RAW), assembled here.
// The registers are x0 .. x9 (r0 .. r9 around a run of raw words, see docs/syntax-design.md 84); only the forms that are listed.

// the modified immediate of an ARM instruction (an 8 bit number rotated right by an even amount), or -1
i64 lf_arm_imm(i64 v) {
    i64 u = v & 4294967295;
    i64 r = 0;
    while r < 32 {
        // rotate u left by r: the result must fit in 8 bits
        i64 rot = ((u << r) | (u >> (32 - r))) & 4294967295;
        if r == 0 { rot = u; }
        if rot < 256 {
            return (((32 - r) / 2) % 16) << 8 | rot;
        }
        r += 2;
    }
    return 0 - 1;
}

i64 lf_inst32() {
    i64 n = pt_no[0];
    i64 rd = 0 - 1;
    // data processing: and eor sub rsb add adc sbc rsc tst teq cmp cmn orr mov bic mvn (a trailing s sets the flags)
    i64 dop = 0 - 1;
    bool sflag = false;
    char mn[16];
    i64 mi = 0;
    while pt_m[mi] != 0 && mi < 14 {
        mn[mi] = pt_m[mi];
        mi += 1;
    }
    mn[mi] = 0;
    if mi > 3 && mn[mi - 1] == 's' && !str_eq(@mn, "bics") {
        sflag = true;
    }
    char base[16];
    i64 bi = 0;
    i64 blen = mi;
    if sflag { blen = mi - 1; }
    while bi < blen {
        base[bi] = mn[bi];
        bi += 1;
    }
    base[bi] = 0;
    if str_eq(@base, "and") { dop = 0; } else if str_eq(@base, "eor") { dop = 1; } else if str_eq(@base, "sub") { dop = 2; }
    else if str_eq(@base, "rsb") { dop = 3; } else if str_eq(@base, "add") { dop = 4; } else if str_eq(@base, "adc") { dop = 5; }
    else if str_eq(@base, "sbc") { dop = 6; } else if str_eq(@base, "rsc") { dop = 7; } else if str_eq(@base, "orr") { dop = 12; }
    else if str_eq(@base, "bic") { dop = 14; }
    if dop >= 0 && n == 3 && pt_regno(0, 0, 'x') >= 0 && pt_regno(0, 1, 'x') >= 0 {
        i64 w = 0xE0000000 | (dop << 21) | (pt_regno(0, 0, 'x') << 12) | (pt_regno(0, 1, 'x') << 16);
        if sflag { w = w | 0x00100000; }
        if pt_regno(0, 2, 'x') >= 0 {
            w = w | pt_regno(0, 2, 'x');
        } else if lf_imm(0, 2) && lf_arm_imm(lf_val) >= 0 {
            w = w | 0x02000000 | lf_arm_imm(lf_val);
        } else {
            return 0;
        }
        ir_add(IR_RAW, 0, 0, 0, 0, w);
        return 1;
    }
    if (str_eq(@base, "mov") || str_eq(@base, "mvn")) && n == 2 && pt_regno(0, 0, 'x') >= 0 {
        i64 dm = 13;
        if str_eq(@base, "mvn") { dm = 15; }
        i64 w2 = 0xE0000000 | (dm << 21) | (pt_regno(0, 0, 'x') << 12);
        if sflag { w2 = w2 | 0x00100000; }
        if pt_regno(0, 1, 'x') >= 0 {
            w2 = w2 | pt_regno(0, 1, 'x');
        } else if lf_imm(0, 1) && lf_arm_imm(lf_val) >= 0 {
            w2 = w2 | 0x02000000 | lf_arm_imm(lf_val);
        } else {
            return 0;
        }
        ir_add(IR_RAW, 0, 0, 0, 0, w2);
        return 1;
    }
    if (str_eq(@mn, "tst") || str_eq(@mn, "teq") || str_eq(@mn, "cmn")) && n == 2 && pt_regno(0, 0, 'x') >= 0 {
        i64 cop = 8;
        if str_eq(@mn, "teq") { cop = 9; }
        if str_eq(@mn, "cmn") { cop = 11; }
        i64 w3 = 0xE0100000 | (cop << 21) | (pt_regno(0, 0, 'x') << 16);
        if pt_regno(0, 1, 'x') >= 0 {
            w3 = w3 | pt_regno(0, 1, 'x');
        } else if lf_imm(0, 1) && lf_arm_imm(lf_val) >= 0 {
            w3 = w3 | 0x02000000 | lf_arm_imm(lf_val);
        } else {
            return 0;
        }
        ir_add(IR_RAW, 0, 0, 0, 0, w3);
        return 1;
    }
    // multiply and divide: mul rd, rm, rs   mla rd, rm, rs, ra   umull rdlo, rdhi, rm, rs   smull ...   udiv / sdiv rd, rn, rm
    if str_eq(@mn, "mul") && n == 3 && pt_regno(0, 0, 'x') >= 0 && pt_regno(0, 1, 'x') >= 0 && pt_regno(0, 2, 'x') >= 0 {
        ir_add(IR_RAW, 0, 0, 0, 0, 0xE0000090 | (pt_regno(0, 0, 'x') << 16) | (pt_regno(0, 2, 'x') << 8) | pt_regno(0, 1, 'x'));
        return 1;
    }
    if str_eq(@mn, "mla") && n == 4 && pt_regno(0, 0, 'x') >= 0 && pt_regno(0, 1, 'x') >= 0 && pt_regno(0, 2, 'x') >= 0 && pt_regno(0, 3, 'x') >= 0 {
        ir_add(IR_RAW, 0, 0, 0, 0, 0xE0200090 | (pt_regno(0, 0, 'x') << 16) | (pt_regno(0, 3, 'x') << 12) | (pt_regno(0, 2, 'x') << 8) | pt_regno(0, 1, 'x'));
        return 1;
    }
    if (str_eq(@mn, "umull") || str_eq(@mn, "smull")) && n == 4 && pt_regno(0, 0, 'x') >= 0 && pt_regno(0, 1, 'x') >= 0 && pt_regno(0, 2, 'x') >= 0 && pt_regno(0, 3, 'x') >= 0 {
        i64 mw = 0xE0800090;
        if str_eq(@mn, "smull") { mw = 0xE0C00090; }
        ir_add(IR_RAW, 0, 0, 0, 0, mw | (pt_regno(0, 1, 'x') << 16) | (pt_regno(0, 0, 'x') << 12) | (pt_regno(0, 3, 'x') << 8) | pt_regno(0, 2, 'x'));
        return 1;
    }
    if (str_eq(@mn, "udiv") || str_eq(@mn, "sdiv")) && n == 3 && pt_regno(0, 0, 'x') >= 0 && pt_regno(0, 1, 'x') >= 0 && pt_regno(0, 2, 'x') >= 0 {
        i64 dw = 0xE730F010;
        if str_eq(@mn, "sdiv") { dw = 0xE710F010; }
        ir_add(IR_RAW, 0, 0, 0, 0, dw | (pt_regno(0, 0, 'x') << 16) | (pt_regno(0, 2, 'x') << 8) | pt_regno(0, 1, 'x'));
        return 1;
    }
    // one register to one register: clz rbit rev uxtb uxth sxtb sxth
    if n == 2 && pt_regno(0, 0, 'x') >= 0 && pt_regno(0, 1, 'x') >= 0 {
        i64 base2 = 0;
        if str_eq(@mn, "uxtb") { base2 = 0xE6EF0070; }
        else if str_eq(@mn, "uxth") { base2 = 0xE6FF0070; }
        else if str_eq(@mn, "sxtb") { base2 = 0xE6AF0070; }
        else if str_eq(@mn, "sxth") { base2 = 0xE6BF0070; }
        if base2 != 0 {
            ir_add(IR_RAW, 0, 0, 0, 0, base2 | (pt_regno(0, 0, 'x') << 12) | pt_regno(0, 1, 'x'));
            return 1;
        }
    }
    // bit fields: ubfx / sbfx rd, rn, lsb, width
    if (str_eq(@mn, "ubfx") || str_eq(@mn, "sbfx")) && n == 4 && pt_regno(0, 0, 'x') >= 0 && pt_regno(0, 1, 'x') >= 0 && lf_imm(0, 2) {
        i64 lsb = lf_val;
        if lf_imm(0, 3) && lsb >= 0 && lsb < 32 && lf_val >= 1 && lsb + lf_val <= 32 {
            i64 bw = 0xE7E00050;
            if str_eq(@mn, "sbfx") { bw = 0xE7A00050; }
            ir_add(IR_RAW, 0, 0, 0, 0, bw | ((lf_val - 1) << 16) | (pt_regno(0, 0, 'x') << 12) | (lsb << 7) | pt_regno(0, 1, 'x'));
            return 1;
        }
    }
    // memory: ldr str ldrb strb ldrex rt, [rn, #off]   strex rd, rt, [rn]
    if (str_eq(@mn, "ldr") || str_eq(@mn, "str") || str_eq(@mn, "ldrb") || str_eq(@mn, "strb")) && n == 2 && pt_regno(0, 0, 'x') >= 0 && lf_mem(0, 1) && lf_moff > 0 - 4096 && lf_moff < 4096 {
        i64 mem = 0xE5000000;
        if str_eq(@mn, "ldr") || str_eq(@mn, "ldrb") { mem = mem | 0x00100000; }
        if str_eq(@mn, "strb") || str_eq(@mn, "ldrb") { mem = mem | 0x00400000; }
        i64 off = lf_moff;
        if off >= 0 { mem = mem | 0x00800000; } else { off = 0 - off; }
        ir_add(IR_RAW, 0, 0, 0, 0, mem | (lf_mbase << 16) | (pt_regno(0, 0, 'x') << 12) | off);
        return 1;
    }
    if str_eq(@mn, "ldrex") && n == 2 && pt_regno(0, 0, 'x') >= 0 && lf_mem(0, 1) && lf_moff == 0 {
        ir_add(IR_RAW, 0, 0, 0, 0, 0xE1900F9F | (lf_mbase << 16) | (pt_regno(0, 0, 'x') << 12));
        return 1;
    }
    if str_eq(@mn, "strex") && n == 3 && pt_regno(0, 0, 'x') >= 0 && pt_regno(0, 1, 'x') >= 0 && lf_mem(0, 2) && lf_moff == 0 {
        ir_add(IR_RAW, 0, 0, 0, 0, 0xE1800F90 | (lf_mbase << 16) | (pt_regno(0, 0, 'x') << 12) | pt_regno(0, 1, 'x'));
        return 1;
    }
    rd = 0;
    return 0;
}

// one line of the body; returns 0 if it could not be understood (lf_why says what)
i64 lf_line(i64 idx) {
    if !pt_parse(0, idx) { return 1; }
    i64 fp = lf_fp;
    if pt_no[0] >= 1 && pt_isreg(0, 0) && pt_writes_first(0) {
        i64 wr = pt_regno(0, 0, 'x');
        if wr == 27 || wr == 28 || wr == 29 { return lf_fail("a write to x27, x28 or x29"); }
    }
    // a machine word written by the program (raw<u32>[...]): the ARM32 target puts it in the code as it is
    if x_target == 32 && pt_mn(0, ".word") && pt_no[0] == 1 && lf_imm(0, 0) {
        ir_add(IR_RAW, 0, 0, 0, 0, lf_val & 4294967295);
        return 1;
    }
    // 128-bit vectors: ldr / str qN, [..]; fadd fsub fmul fdiv add sub mul vD.T, vN.T, vM.T; dup vD.T, xN | wN
    if (pt_mn(0, "ldr") || pt_mn(0, "str")) && pt_no[0] == 2 && lf_vnum(0, 0, 'q') >= 0 {
        i64 qn = lf_vnum(0, 0, 'q');
        if !lf_mem(0, 1) { return lf_fail_line("memory access", idx); }
        i64 qbase = 0;
        i64 qoff = lf_moff;
        if lf_mbase == 29 && lf_moff >= lf_frame { return lf_fail("reads an argument that was passed on the stack (more than 8 arguments)"); }
        if lf_mbase == 31 {
            qbase = fp;
            qoff = lf_moff - lf_depth;
        } else {
            qbase = lf_x(lf_mbase);
        }
        if pt_mn(0, "ldr") {
            i64 qv = ir_vreg(2);
            i64 qe = lf_emit(IR_LOAD, qv, qbase, 0, 0, qoff);
            ir_w[qe] = 16;
            lf_qv[qn] = qv;
        } else {
            if lf_qv[qn] == 0 { return lf_fail("a vector register that was not written in this block"); }
            i64 qs = lf_emit(IR_STORE, 0, qbase, lf_qv[qn], 0, qoff);
            ir_w[qs] = 16;
        }
        return 1;
    }
    if pt_mn(0, "sdotz") && pt_no[0] == 3 && lf_vnum(0, 0, 'v') >= 0 {
        // sdotz vD.4s, vN.16b, vM.16b: D = the dot products of the bytes of N and M, four bytes into every 32-bit lane (the assembler makes SDOT of it)
        i64 zd = lf_vnum(0, 0, 'v');
        i64 zn = lf_vnum(0, 1, 'v');
        i64 zm = lf_vnum(0, 2, 'v');
        if zn < 0 || zm < 0 { return lf_fail("a vector instruction that is not understood"); }
        if lf_qv[zn] == 0 || lf_qv[zm] == 0 { return lf_fail("a vector register that was not written in this block"); }
        i64 zres = ir_vreg(2);
        i64 ze = lf_emit(IR_VOP, zres, lf_qv[zn], lf_qv[zm], 0, 11);
        ir_w[ze] = 2;
        lf_qv[zd] = zres;
        return 1;
    }
    if pt_no[0] == 3 && lf_vnum(0, 0, 'v') >= 0 {
        i64 vk = 0 - 1;
        if pt_mn(0, "fadd") { vk = 0; }
        else if pt_mn(0, "fsub") { vk = 1; }
        else if pt_mn(0, "fmul") { vk = 2; }
        else if pt_mn(0, "fdiv") { vk = 3; }
        else if pt_mn(0, "add") { vk = 4; }
        else if pt_mn(0, "sub") { vk = 5; }
        else if pt_mn(0, "mul") { vk = 6; }
        if vk < 0 { return lf_fail("a vector instruction that is not understood"); }
        i64 vd = lf_vnum(0, 0, 'v');
        i64 arr = lf_varr;
        i64 vn = lf_vnum(0, 1, 'v');
        if vn < 0 || lf_varr != arr { return lf_fail("a vector instruction that is not understood"); }
        i64 vm = lf_vnum(0, 2, 'v');
        if vm < 0 || lf_varr != arr { return lf_fail("a vector instruction that is not understood"); }
        if lf_qv[vn] == 0 || lf_qv[vm] == 0 { return lf_fail("a vector register that was not written in this block"); }
        i64 vres = ir_vreg(2);
        i64 ve = lf_emit(IR_VOP, vres, lf_qv[vn], lf_qv[vm], 0, vk);
        ir_w[ve] = arr;
        lf_qv[vd] = vres;
        return 1;
    }
    if pt_mn(0, "dup") && pt_no[0] == 2 && lf_vnum(0, 0, 'v') >= 0 {
        i64 dd = lf_vnum(0, 0, 'v');
        i64 darr = lf_varr;
        i64 sr = 0 - 1;
        if darr == 1 { sr = pt_regno(0, 1, 'x'); } else { sr = pt_regno(0, 1, 'w'); }
        if sr < 0 { return lf_fail("a vector instruction that is not understood"); }
        i64 dres = ir_vreg(2);
        i64 de = lf_emit(IR_VDUP, dres, lf_x(sr), 0, 0, 0);
        ir_w[de] = darr;
        lf_qv[dd] = dres;
        return 1;
    }
    // sub sp, sp, #N / add sp, sp, #N
    // add sp, x29, #0: the early return of `?` drops the pushed temporaries
    if pt_mn(0, "add") && pt_no[0] == 3 && pt_op(0, 0, "sp") && pt_op(0, 1, "x29") && lf_imm(0, 2) && lf_val == 0 {
        lf_depth = 0;
        return 1;
    }
    if (pt_mn(0, "sub") || pt_mn(0, "add")) && pt_no[0] == 3 && pt_op(0, 0, "sp") {
        if !pt_op(0, 1, "sp") || !lf_imm(0, 2) { return lf_fail("a use of sp that is not a push or a pop"); }
        if pt_mn(0, "sub") { lf_depth += lf_val; } else { lf_depth -= lf_val; }
        if lf_depth < 0 { return lf_fail("the stack went above the frame"); }
        return 1;
    }
    if pt_mn(0, "add") && pt_no[0] == 3 && pt_isreg(0, 0) && pt_op(0, 1, "sp") {
        return lf_fail("the address of something on the stack (add xN, sp, #K)");
    }
    if pt_mn(0, "mov") && pt_no[0] == 2 && pt_isreg(0, 0) {
        i64 d = lf_x(pt_regno(0, 0, 'x'));
        if pt_op(0, 1, "sp") { return lf_fail("mov xN, sp"); }
        if pt_isreg(0, 1) {
            lf_emit(IR_COPY, d, lf_x(pt_regno(0, 1, 'x')), 0, 0, 0);
            return 1;
        }
        if lf_imm(0, 1) {
            lf_emit(IR_CONST, d, 0, 0, 0, lf_val);
            return 1;
        }
        return lf_fail_line("mov", idx);
    }
    // the three-operand arithmetic: add sub mul sdiv udiv and orr eor lsl lsr asr (register or number as the last operand)
    i64 op = 0;
    if pt_mn(0, "add") { op = IR_ADD; }
    else if pt_mn(0, "sub") { op = IR_SUB; }
    else if pt_mn(0, "mul") { op = IR_MUL; }
    else if pt_mn(0, "sdiv") { op = IR_SDIV; }
    else if pt_mn(0, "udiv") { op = IR_UDIV; }
    else if pt_mn(0, "and") { op = IR_AND; }
    else if pt_mn(0, "orr") { op = IR_OR; }
    else if pt_mn(0, "eor") { op = IR_XOR; }
    else if pt_mn(0, "lsl") { op = IR_SHL; }
    else if pt_mn(0, "lsr") { op = IR_LSHR; }
    else if pt_mn(0, "asr") { op = IR_ASHR; }
    else if pt_mn(0, "smulh") { op = IR_MULHS; }
    else if pt_mn(0, "ror") { op = IR_ROTR; }
    else if pt_mn(0, "ror32") { op = IR_ROTR32; }
    if op != 0 {
        if pt_no[0] != 3 || !pt_isreg(0, 0) || !pt_isreg(0, 1) { return lf_fail("arithmetic with an operand that is not understood"); }
        i64 dd = lf_x(pt_regno(0, 0, 'x'));
        i64 aa = lf_x(pt_regno(0, 1, 'x'));
        if pt_isreg(0, 2) {
            lf_emit(op, dd, aa, lf_x(pt_regno(0, 2, 'x')), 0, 0);
            return 1;
        }
        if lf_imm(0, 2) && op != IR_MUL && op != IR_SDIV && op != IR_UDIV && op != IR_MULHS {
            lf_emit(op, dd, aa, lf_val, 1, 0);
            return 1;
        }
        return lf_fail("arithmetic with a last operand that is not understood");
    }
    if (pt_mn(0, "msub") || pt_mn(0, "madd")) && pt_no[0] == 4 && pt_isreg(0, 0) && pt_isreg(0, 1) && pt_isreg(0, 2) && pt_isreg(0, 3) {
        // d = a -/+ n * m
        i64 t = ir_vreg(0);
        lf_emit(IR_MUL, t, lf_x(pt_regno(0, 1, 'x')), lf_x(pt_regno(0, 2, 'x')), 0, 0);
        if pt_mn(0, "msub") {
            lf_emit(IR_SUB, lf_x(pt_regno(0, 0, 'x')), lf_x(pt_regno(0, 3, 'x')), t, 0, 0);
        } else {
            lf_emit(IR_ADD, lf_x(pt_regno(0, 0, 'x')), lf_x(pt_regno(0, 3, 'x')), t, 0, 0);
        }
        return 1;
    }
    if (pt_mn(0, "clz") || pt_mn(0, "rbit") || pt_mn(0, "rev") || pt_mn(0, "popcnt")) && pt_no[0] == 2 && pt_isreg(0, 0) && pt_isreg(0, 1) {
        i64 opb = IR_CLZ;
        if pt_mn(0, "rbit") { opb = IR_RBIT; }
        if pt_mn(0, "rev") { opb = IR_BSWAP; }
        if pt_mn(0, "popcnt") { opb = IR_POPCNT; }
        lf_emit(opb, lf_x(pt_regno(0, 0, 'x')), lf_x(pt_regno(0, 1, 'x')), 0, 0, 0);
        return 1;
    }
    if (pt_mn(0, "neg") || pt_mn(0, "mvn")) && pt_no[0] == 2 && pt_isreg(0, 0) && pt_isreg(0, 1) {
        i64 opn = IR_NEG;
        if pt_mn(0, "mvn") { opn = IR_NOT; }
        lf_emit(opn, lf_x(pt_regno(0, 0, 'x')), lf_x(pt_regno(0, 1, 'x')), 0, 0, 0);
        return 1;
    }
    if (pt_mn(0, "sxtb") || pt_mn(0, "sxth") || pt_mn(0, "sxtw") || pt_mn(0, "uxtb") || pt_mn(0, "uxth") || pt_mn(0, "uxtw")) && pt_no[0] == 2 && pt_isreg(0, 0) && pt_isreg(0, 1) {
        i64 bits = 8;
        if pt_m[3] == 'h' { bits = 16; }
        if pt_m[3] == 'w' { bits = 32; }
        i64 e = lf_emit(IR_EXT, lf_x(pt_regno(0, 0, 'x')), lf_x(pt_regno(0, 1, 'x')), 0, 0, bits);
        if pt_m[0] == 's' { ir_w[e] = 1; }
        return 1;
    }
    // x86-64: crc32b/h/w/x and crc32cb/ch/cw/cx wD, wN, xM: the CRC of the bytes of M added to N (IR_ATOMIC codes 48 .. 55: the loop is made by the back end)
    if x_target == 64 && pt_no[0] == 3 && pt_m[0] == 'c' && pt_m[1] == 'r' && pt_m[2] == 'c' && pt_m[3] == '3' && pt_m[4] == '2' {
        i64 cc = 48;
        i64 cp = 5;
        if pt_m[5] == 'c' { cc = 52; cp = 6; }
        char cs = pt_m[cp];
        if cs == 'h' { cc += 1; } else if cs == 'w' { cc += 2; } else if cs == 'x' { cc += 3; }
        else if cs != 'b' { return lf_fail("a crc32 instruction that is not understood"); }
        i64 cr0 = pt_regno(0, 0, 'w'); if cr0 < 0 { cr0 = pt_regno(0, 0, 'x'); }
        i64 cr1 = pt_regno(0, 1, 'w'); if cr1 < 0 { cr1 = pt_regno(0, 1, 'x'); }
        i64 cr2 = pt_regno(0, 2, 'w'); if cr2 < 0 { cr2 = pt_regno(0, 2, 'x'); }
        if cr0 < 0 || cr1 < 0 || cr2 < 0 { return lf_fail("a crc32 instruction with operands that are not understood"); }
        i64 cev = ir_add(IR_ATOMIC, lf_x(cr0), 0, 0, 0, cc);
        lf_args[0] = lf_x(cr1);
        lf_args[1] = lf_x(cr2);
        ir_set_args(cev, 2, lf_args);
        return 1;
    }
    // x86-64: an atomic operation (see lf_atomics): the old value of the word is in x3, x4 (the status of the store) is 0
    if x_target == 64 && pt_mn(0, "atomic") && pt_no[0] == 1 && lf_imm(0, 0) {
        i64 acode = lf_val;
        i64 aev = ir_add(IR_ATOMIC, lf_x(3), 0, 0, 0, acode);
        i64 an = 2;
        if acode == 20 { an = 3; }
        lf_args[0] = lf_x(0);
        lf_args[1] = lf_x(1);
        lf_args[2] = lf_x(2);
        ir_set_args(aev, an, lf_args);
        ir_add(IR_CONST, lf_x(4), 0, 0, 1, 0);
        return 1;
    }
    // memory
    i64 width = 0;
    bool is_load = false;
    if pt_mn(0, "ldr") { width = 8; is_load = true; }
    else if pt_mn(0, "ldrb") { width = 1; is_load = true; }
    else if pt_mn(0, "ldrh") { width = 2; is_load = true; }
    else if pt_mn(0, "ldrw") { width = 4; is_load = true; }
    else if pt_mn(0, "ldrsb") { width = 0 - 1; is_load = true; }
    else if pt_mn(0, "ldrsh") { width = 0 - 2; is_load = true; }
    else if pt_mn(0, "ldrsw") { width = 0 - 4; is_load = true; }
    else if pt_mn(0, "str") { width = 8; }
    else if pt_mn(0, "strb") { width = 1; }
    else if pt_mn(0, "strh") { width = 2; }
    else if pt_mn(0, "strw") { width = 4; }
    // x86-64: a store-release / load-acquire is a plain store / load (the CPU orders stores and loads that way already)
    else if x_target == 64 && pt_mn(0, "stlr") { width = 8; }
    else if x_target == 64 && pt_mn(0, "stlrw") { width = 4; }
    else if x_target == 64 && pt_mn(0, "stlrh") { width = 2; }
    else if x_target == 64 && pt_mn(0, "stlrb") { width = 1; }
    else if x_target == 64 && pt_mn(0, "ldar") { width = 8; is_load = true; }
    else if x_target == 64 && pt_mn(0, "ldarw") { width = 4; is_load = true; }
    else if x_target == 64 && pt_mn(0, "ldarh") { width = 2; is_load = true; }
    else if x_target == 64 && pt_mn(0, "ldarb") { width = 1; is_load = true; }
    if width != 0 {
        if pt_no[0] != 2 || !lf_mem(0, 1) { return lf_fail_line("memory access", idx); }
        i64 vr = 0;
        if pt_isreg(0, 0) {
            vr = lf_x(pt_regno(0, 0, 'x'));
        } else if pt_regno(0, 0, 'd') >= 0 {
            vr = lf_d(pt_regno(0, 0, 'd'));
            if width != 8 { return lf_fail("a double that is not 8 bytes"); }
        } else {
            return lf_fail("a memory access with a register that is not understood");
        }
        i64 base = 0;
        i64 off = lf_moff;
        if lf_mbase == 29 && lf_moff >= lf_frame {
            // an argument 9 or later: the caller pushed every argument in a slot of 16 bytes (the last one is the lowest), the frame of this function is below them
            i64 sn = lf_stack_arg(lf_moff - lf_frame);
            if (x_target != 64 && x_target != 32) || !is_load || width != 8 || !pt_isreg(0, 0) || sn < 8 { return lf_fail("reads an argument that was passed on the stack (more than 8 arguments)"); }
            ir_add(IR_PARAM, vr, 0, 0, 0, sn);
            return 1;
        }
        if lf_mbase == 31 {
            base = fp;
            off = lf_moff - lf_depth;
        } else {
            base = lf_x(lf_mbase);
        }
        if is_load {
            i64 e = lf_emit(IR_LOAD, vr, base, 0, 0, off);
            ir_w[e] = width;
        } else {
            i64 e2 = lf_emit(IR_STORE, 0, base, vr, 0, off);
            ir_w[e2] = width;
        }
        return 1;
    }
    // comparisons: the jump that uses them takes the values
    if pt_mn(0, "cmp") && pt_no[0] == 2 && pt_isreg(0, 0) {
        i64 ra = pt_regno(0, 0, 'x');
        i64 rb = 0 - 1;
        bool bimm = false;
        i64 immv = 0;
        if pt_isreg(0, 1) { rb = pt_regno(0, 1, 'x'); }
        else if lf_imm(0, 1) { bimm = true; immv = lf_val; }
        else { return lf_fail("cmp with an operand that is not understood"); }
        lf_cmp_kind = 1;
        lf_cmp_a = lf_x(ra);
        if lf_cmp_clobbered(idx, ra, rb) {
            i64 ta = ir_vreg(0);
            lf_emit(IR_COPY, ta, lf_x(ra), 0, 0, 0);
            lf_cmp_a = ta;
            if rb >= 0 {
                i64 tb = ir_vreg(0);
                lf_emit(IR_COPY, tb, lf_x(rb), 0, 0, 0);
                lf_cmp_b = tb;
            }
        } else if rb >= 0 {
            lf_cmp_b = lf_x(rb);
        }
        if bimm {
            lf_cmp_bi = 1;
            lf_cmp_b = immv;
        } else {
            lf_cmp_bi = 0;
        }
        return 1;
    }
    if pt_mn(0, "fcmp") && pt_no[0] == 2 && pt_regno(0, 0, 's') >= 0 && pt_regno(0, 1, 's') >= 0 {
        // two floats: compared as doubles (the conversion is exact, so the result is the same)
        i64 sa = ir_vreg(1);
        i64 sb = ir_vreg(1);
        lf_emit(IR_FCVT_SD, sa, lf_d(pt_regno(0, 0, 's')), 0, 0, 0);
        lf_emit(IR_FCVT_SD, sb, lf_d(pt_regno(0, 1, 's')), 0, 0, 0);
        lf_cmp_kind = 2;
        lf_cmp_a = sa;
        lf_cmp_b = sb;
        lf_cmp_bi = 0;
        return 1;
    }
    if pt_mn(0, "fcmp") && pt_no[0] == 2 && pt_regno(0, 0, 'd') >= 0 && pt_regno(0, 1, 'd') >= 0 {
        lf_cmp_kind = 2;
        lf_cmp_a = lf_d(pt_regno(0, 0, 'd'));
        lf_cmp_b = lf_d(pt_regno(0, 1, 'd'));
        lf_cmp_bi = 0;
        // the registers are copied: the lines in between may write them
        i64 fa = ir_vreg(1);
        i64 fb = ir_vreg(1);
        lf_emit(IR_COPY, fa, lf_cmp_a, 0, 0, 0);
        lf_emit(IR_COPY, fb, lf_cmp_b, 0, 0, 0);
        lf_cmp_a = fa;
        lf_cmp_b = fb;
        return 1;
    }
    // doubles
    if pt_mn(0, "fmov") && pt_no[0] == 2 {
        if pt_regno(0, 0, 'd') >= 0 && pt_regno(0, 1, 'd') >= 0 {
            lf_emit(IR_COPY, lf_d(pt_regno(0, 0, 'd')), lf_d(pt_regno(0, 1, 'd')), 0, 0, 0);
            return 1;
        }
        if pt_regno(0, 0, 'd') >= 0 && pt_regno(0, 1, 'x') >= 0 {
            lf_emit(IR_BITS2F, lf_d(pt_regno(0, 0, 'd')), lf_x(pt_regno(0, 1, 'x')), 0, 0, 0);
            return 1;
        }
        if pt_regno(0, 0, 'x') >= 0 && pt_regno(0, 1, 'd') >= 0 {
            lf_emit(IR_F2BITS, lf_x(pt_regno(0, 0, 'x')), lf_d(pt_regno(0, 1, 'd')), 0, 0, 0);
            return 1;
        }
        if pt_regno(0, 0, 's') >= 0 && pt_regno(0, 1, 'w') >= 0 {
            lf_emit(IR_F32IN, lf_d(pt_regno(0, 0, 's')), lf_x(pt_regno(0, 1, 'w')), 0, 0, 0);
            return 1;
        }
        if pt_regno(0, 0, 'w') >= 0 && pt_regno(0, 1, 's') >= 0 {
            lf_emit(IR_F32OUT, lf_x(pt_regno(0, 0, 'w')), lf_d(pt_regno(0, 1, 's')), 0, 0, 0);
            return 1;
        }
        if pt_regno(0, 0, 's') >= 0 && pt_regno(0, 1, 's') >= 0 {
            lf_emit(IR_COPY, lf_d(pt_regno(0, 0, 's')), lf_d(pt_regno(0, 1, 's')), 0, 0, 0);
            return 1;
        }
        return lf_fail("a float of 32 bits (an fmov that is not understood)");
    }
    // floats: the instructions with s registers (the register dN and sN are the same vreg: it holds the float in its low 32 bits)
    i64 lfs = 0;
    if pt_mn(0, "fadd") { lfs = IR_FADD32; }
    else if pt_mn(0, "fsub") { lfs = IR_FSUB32; }
    else if pt_mn(0, "fmul") { lfs = IR_FMUL32; }
    else if pt_mn(0, "fdiv") { lfs = IR_FDIV32; }
    if lfs != 0 && pt_no[0] == 3 && pt_regno(0, 0, 's') >= 0 && pt_regno(0, 1, 's') >= 0 && pt_regno(0, 2, 's') >= 0 {
        lf_emit(lfs, lf_d(pt_regno(0, 0, 's')), lf_d(pt_regno(0, 1, 's')), lf_d(pt_regno(0, 2, 's')), 0, 0);
        return 1;
    }
    i64 lfu = 0 - 1;
    if pt_mn(0, "fneg") { lfu = 0; }
    else if pt_mn(0, "fabs") { lfu = 1; }
    else if pt_mn(0, "fsqrt") { lfu = 2; }
    if lfu >= 0 && pt_no[0] == 2 && pt_regno(0, 0, 's') >= 0 && pt_regno(0, 1, 's') >= 0 {
        lf_emit(IR_FUN32, lf_d(pt_regno(0, 0, 's')), lf_d(pt_regno(0, 1, 's')), 0, 0, lfu);
        return 1;
    }
    if pt_mn(0, "fcvt") && pt_no[0] == 2 {
        if pt_regno(0, 0, 's') >= 0 && pt_regno(0, 1, 'd') >= 0 {
            lf_emit(IR_FCVT_DS, lf_d(pt_regno(0, 0, 's')), lf_d(pt_regno(0, 1, 'd')), 0, 0, 0);
            return 1;
        }
        if pt_regno(0, 0, 'd') >= 0 && pt_regno(0, 1, 's') >= 0 {
            lf_emit(IR_FCVT_SD, lf_d(pt_regno(0, 0, 'd')), lf_d(pt_regno(0, 1, 's')), 0, 0, 0);
            return 1;
        }
        return lf_fail("fcvt with registers that are not understood");
    }
    if pt_mn(0, "scvtf") && pt_no[0] == 2 && pt_regno(0, 0, 's') >= 0 && pt_regno(0, 1, 'x') >= 0 {
        lf_emit(IR_I2F32, lf_d(pt_regno(0, 0, 's')), lf_x(pt_regno(0, 1, 'x')), 0, 0, 0);
        return 1;
    }
    if pt_mn(0, "fcvtzs") && pt_no[0] == 2 && pt_regno(0, 0, 'x') >= 0 && pt_regno(0, 1, 's') >= 0 {
        lf_emit(IR_F32TOI, lf_x(pt_regno(0, 0, 'x')), lf_d(pt_regno(0, 1, 's')), 0, 0, 0);
        return 1;
    }
    i64 lfop = 0;
    if pt_mn(0, "fadd") { lfop = IR_FADD; }
    else if pt_mn(0, "fsub") { lfop = IR_FSUB; }
    else if pt_mn(0, "fmul") { lfop = IR_FMUL; }
    else if pt_mn(0, "fdiv") { lfop = IR_FDIV; }
    if lfop != 0 {
        if pt_no[0] != 3 || pt_regno(0, 0, 'd') < 0 || pt_regno(0, 1, 'd') < 0 || pt_regno(0, 2, 'd') < 0 { return lf_fail("a float of 32 bits"); }
        lf_emit(lfop, lf_d(pt_regno(0, 0, 'd')), lf_d(pt_regno(0, 1, 'd')), lf_d(pt_regno(0, 2, 'd')), 0, 0);
        return 1;
    }
    i64 lfop1 = 0;
    if pt_mn(0, "fsqrt") { lfop1 = IR_FSQRT; }
    else if pt_mn(0, "fneg") { lfop1 = IR_FNEG; }
    else if pt_mn(0, "fabs") { lfop1 = IR_FABS; }
    else if pt_mn(0, "frintm") { lfop1 = IR_FFLOOR; }
    else if pt_mn(0, "frintz") { lfop1 = IR_FTRUNC; }
    else if pt_mn(0, "frintp") { lfop1 = IR_FCEIL; }
    if lfop1 != 0 {
        if pt_no[0] != 2 || pt_regno(0, 0, 'd') < 0 || pt_regno(0, 1, 'd') < 0 { return lf_fail("a float of 32 bits"); }
        lf_emit(lfop1, lf_d(pt_regno(0, 0, 'd')), lf_d(pt_regno(0, 1, 'd')), 0, 0, 0);
        return 1;
    }
    if pt_mn(0, "scvtf") && pt_no[0] == 2 && pt_regno(0, 0, 'd') >= 0 && pt_regno(0, 1, 'x') >= 0 {
        lf_emit(IR_I2F, lf_d(pt_regno(0, 0, 'd')), lf_x(pt_regno(0, 1, 'x')), 0, 0, 0);
        return 1;
    }
    // ucvtf dN, xN (ARM32 only): hi * 2^32 + lo, both halves are exact, so the one rounding is the right one
    if pt_mn(0, "ucvtf") && pt_no[0] == 2 && pt_regno(0, 0, 'd') >= 0 && pt_regno(0, 1, 'x') >= 0 && (x_target == 32 || x_target == 64) {
        i64 uh = ir_vreg(0);
        i64 ul = ir_vreg(0);
        i64 uc = ir_vreg(0);
        i64 fh = ir_vreg(1);
        i64 fl = ir_vreg(1);
        i64 fc = ir_vreg(1);
        i64 fm = ir_vreg(1);
        i64 usrc = lf_x(pt_regno(0, 1, 'x'));
        lf_emit(IR_LSHR, uh, usrc, 32, 1, 0);
        lf_emit(IR_AND, ul, usrc, 4294967295, 1, 0);
        lf_emit(IR_I2F, fh, uh, 0, 0, 0);
        lf_emit(IR_I2F, fl, ul, 0, 0, 0);
        lf_emit(IR_CONST, uc, 0, 0, 0, 4751297606875873280);
        lf_emit(IR_BITS2F, fc, uc, 0, 0, 0);
        lf_emit(IR_FMUL, fm, fh, fc, 0, 0);
        lf_emit(IR_FADD, lf_d(pt_regno(0, 0, 'd')), fm, fl, 0, 0);
        return 1;
    }
    if pt_mn(0, "fcvtzs") && pt_no[0] == 2 && pt_regno(0, 0, 'x') >= 0 && pt_regno(0, 1, 'd') >= 0 {
        lf_emit(IR_F2I, lf_x(pt_regno(0, 0, 'x')), lf_d(pt_regno(0, 1, 'd')), 0, 0, 0);
        return 1;
    }
    // addresses of functions
    if pt_mn(0, "adr") && pt_no[0] == 2 && pt_isreg(0, 0) {
        if lf_label_of(0, 1) >= 0 {
            i64 abk = lf_block_of_label(lf_label_of(0, 1));
            bool abok = (x_target == 32 || x_target == 64) && abk >= 0;
            if abok { abok = lf_isent[abk] == 1; }
            if !abok { return lf_fail("the address of a label inside the function (a defer or a loop body)"); }
            lf_depth_at[abk] = 64;
            i64 abe = lf_emit(IR_ADDR_BLOCK, lf_x(pt_regno(0, 0, 'x')), 0, 0, 0, 0);
            ir_t1[abe] = abk;
            return 1;
        }
        char nm[64];
        i64 o = (0 * 4 + 1) * 40;
        i64 c = 0;
        while pt_o[o + c] != 0 && c < 62 {
            nm[c] = pt_o[o + c];
            c += 1;
        }
        nm[c] = 0;
        lf_emit(IR_ADDR_FUNC, lf_x(pt_regno(0, 0, 'x')), 0, 0, 0, ir_name_index(@nm));
        return 1;
    }
    if x_target == 32 && lf_inst32() == 1 { return 1; }
    return lf_fail_line("not understood", idx);
}

// the arguments of every call: x0..x7 (what the callee reads is not known here)
i64^ lf_xargs;
i64 lf_fi;                              // the index of the function that is lifted (find_func of its name), -1 when it is not known
// the number of the argument that is in the slot at `rel` bytes above the frame of the function that is lifted; -1 when it is not known
i64 lf_stack_arg(i64 rel) {
    if lf_fi < 0 || rel < 0 || rel % 16 != 0 { return 0 - 1; }
    i64 n = fnpar[lf_fi];                   // fnpar counts self already
    if n <= 8 || n > 128 { return 0 - 1; }
    i64 k = n - 1 - rel / 16;
    if k < 8 || k >= n { return 0 - 1; }
    return k;
}

void lf_set_call_args(i64 e) {
    i64 k = 0;
    while k < 8 {
        lf_args[k] = lf_x(k);
        k += 1;
    }
    ir_set_args(e, 8, lf_args);
}

// lift the function that is in pt_txt[0 .. pt_n): 1 if it worked, else 0 and the reason in lf_why
i64 lf_total;                         // the lines of the body end here (the epilogue is not part of it)
i64 lf_nblocks;

// is the label the start of the body of a defer? (sub sp, sp, #16 / str x30, [sp, #0] ... ldr x30, [sp, #0] / add sp, sp, #16 / ret)
i64 lf_is_defer_body(i64 num) {
    i64 li = lf_body_start;
    while li < lf_total {
        if lf_label_line(li) == num {
            i64 lj = li + 1;
            while lj < lf_total && (lf_marker(lj) || lf_label_line(lj) >= 0) { lj += 1; }
            if lj + 1 < lf_total && lf_starts(lj, "sub sp, sp, #16") && lf_starts(lj + 1, "str x30, [sp, #0]") { return 1; }
            return 0;
        }
        li += 1;
    }
    return 0;
}

// the first pass: which lines start a block
i64 lf_find_blocks() {
    lf_nlab = 0;
    i64 i = lf_body_start;
    i64 nblocks = 0;
    bool open = false;                // the block that is being made has an instruction already
    bool need_new = false;            // the line before ended a block
    i64 li = 0;
    while li < pt_n {
        lf_leader[li] = 0;
        li += 1;
    }
    while i < lf_total {
        if lf_marker(i) {
            i += 1;
            continue;
        }
        i64 lab = lf_label_line(i);
        if lab >= 0 {
            if nblocks == 0 || open || need_new {
                nblocks += 1;
                lf_leader[i] = nblocks;
                open = false;
                need_new = false;
            }
            if lf_nlab >= 8190 { return lf_fail("too many labels"); }
            lf_blab[lf_nlab] = lab;
            lf_blk[lf_nlab] = nblocks - 1;
            lf_nlab += 1;
        } else {
            if nblocks == 0 || need_new {
                nblocks += 1;
                lf_leader[i] = nblocks;
                need_new = false;
            }
            open = true;
            if !pt_parse(0, i) { return lf_fail("a line that is not understood"); }
            bool ends = false;
            if pt_m[0] == 'b' && pt_m[1] == '.' { ends = true; }
            if pt_mn(0, "b") || pt_mn(0, "ret") { ends = true; }
            if pt_mn(0, "bl") && pt_no[0] == 1 && lf_noreturn(pt_o) { ends = true; }
            if pt_mn(0, "svc") { ends = true; }
            if ends {
                need_new = true;
                open = false;
            }
        }
        i += 1;
    }
    lf_nblocks = nblocks;
    return 1;
}

// x86-64: the loops of load-exclusive / store-exclusive that the text path writes for __cas, __xchg and __fetch_* become one line "atomic #code"
// (the codes of IR_ATOMIC: 20 cas, 21 xchg, 22 add, 23 sub, 24 and, 25 or, 26 xor); the other lines of the loop become hint lines that are skipped.
void lf_put_line(i64 idx, char^ t) {
    i64 b = idx * 64;
    i64 i = 0;
    while t[i] != 0 && i < 62 {
        pt_txt[b + i] = t[i];
        i += 1;
    }
    pt_txt[b + i] = 0;
}

void lf_atomics() {
    i64 i = 1;
    while i + 8 < pt_n {
        if lf_starts(i, "ldaxr x3, [x0]") && lf_label_line(i - 1) >= 0 {
            i64 code = 0;
            i64 last = 0 - 1;
            if lf_starts(i + 1, "cmp x3, x1") && lf_starts(i + 2, "b.ne L") && lf_starts(i + 3, "stlxr w4, x2, [x0]") && lf_starts(i + 4, "cmp x4, 0") && lf_starts(i + 5, "b.ne L")
               && lf_label_line(i + 6) >= 0 && lf_starts(i + 7, "dmb ish") { code = 20; last = i + 7; }
            else if lf_starts(i + 1, "stlxr w4, x1, [x0]") && lf_starts(i + 2, "cmp x4, 0") && lf_starts(i + 3, "b.ne L") && lf_label_line(i + 4) >= 0 && lf_starts(i + 5, "dmb ish") { code = 21; last = i + 5; }
            else if lf_starts(i + 2, "stlxr w4, x5, [x0]") && lf_starts(i + 3, "cmp x4, 0") && lf_starts(i + 4, "b.ne L") && lf_label_line(i + 5) >= 0 && lf_starts(i + 6, "dmb ish") {
                if lf_starts(i + 1, "add x5, x3, x1") { code = 22; }
                if lf_starts(i + 1, "sub x5, x3, x1") { code = 23; }
                if lf_starts(i + 1, "and x5, x3, x1") { code = 24; }
                if lf_starts(i + 1, "orr x5, x3, x1") { code = 25; }
                if lf_starts(i + 1, "eor x5, x3, x1") { code = 26; }
                last = i + 6;
            }
            if code != 0 {
                if code == 20 { lf_put_line(i - 1, "atomic #20"); }
                else if code == 21 { lf_put_line(i - 1, "atomic #21"); }
                else if code == 22 { lf_put_line(i - 1, "atomic #22"); }
                else if code == 23 { lf_put_line(i - 1, "atomic #23"); }
                else if code == 24 { lf_put_line(i - 1, "atomic #24"); }
                else if code == 25 { lf_put_line(i - 1, "atomic #25"); }
                else { lf_put_line(i - 1, "atomic #26"); }
                i64 q = i;
                while q <= last { lf_put_line(q, ";H"); q += 1; }
                i = last;
            }
        }
        i += 1;
    }
}

i64 lf_function(char^ name) {
    lf_why[0] = 0;
    lf_fi = find_func(name);
    if x_target == 64 { lf_atomics(); }
    lf_naked = 0;
    if (x_target == 32 || x_target == 64) && pt_n >= 3 && lf_starts(1, ";N") { lf_naked = 1; }
    lf_epi_line = 0 - 1;
    if lf_naked == 1 {
        // a naked function (ARM32): no prologue, no epilogue, no frame; the statements are lifted as they are, `ret` returns x0
        lf_body_start = 1;
        lf_frame = 16;                // the place of the saved registers: the ARM32 back end keeps the return address there
        lf_total = pt_n;
    } else {
        // the prologue: name: / sub sp, sp, #N / str x29, [sp, #0] / str x30, [sp, #8] / add x29, sp, #0
        if pt_n < 8 || !lf_starts(1, "sub sp, sp, #") || !lf_starts(2, "str x29, [sp, #0]") || !lf_starts(3, "str x30, [sp, #8]") || !lf_starts(4, "add x29, sp, #0") {
            return lf_fail("the function does not start with the usual prologue");
        }
        lf_body_start = 5;
        lf_frame = 0;
        i64 pi = 13;
        while pt_txt[64 + pi] >= '0' && pt_txt[64 + pi] <= '9' {
            lf_frame = lf_frame * 10 + (pt_txt[64 + pi] - '0');
            pi += 1;
        }
        // the end: the epilogue (ldr x29, ldr x30, add sp, ret) or, in main, the exit call
        i64 last = pt_n - 1;
        while last >= 0 && lf_marker(last) { last -= 1; }
        if lf_starts(last, "ret") && last >= 8 && lf_starts(last - 1, "add sp, sp, #") && lf_starts(last - 2, "ldr x30, [sp, #8]") && lf_starts(last - 3, "ldr x29, [sp, #0]") {
            lf_epi_line = last - 3;
        }
        if lf_epi_line >= 0 { lf_total = lf_epi_line; } else { lf_total = last + 1; }
    }
    if lf_find_blocks() == 0 { return 0; }
    i64 nblocks = lf_nblocks;
    if nblocks == 0 { return lf_fail("no code"); }
    if nblocks > IR_MAXB - 4 { return lf_fail("too many blocks"); }
    i64 ek = 0;
    while ek < nblocks {
        lf_isent[ek] = 0;
        ek += 1;
    }
    if x_target == 32 || x_target == 64 {
        // the blocks that are the target of `bl L` or `adr xN, L` (the bodies of defer)
        i64 ei = lf_body_start;
        while ei < lf_total {
            if !lf_marker(ei) && lf_label_line(ei) < 0 && pt_parse(0, ei) {
                if (pt_mn(0, "bl") && pt_no[0] == 1) || (pt_mn(0, "adr") && pt_no[0] == 2) {
                    i64 ek2 = 1;
                    if pt_mn(0, "bl") { ek2 = 0; }
                    i64 elab = lf_label_of(0, ek2);
                    if elab >= 0 && lf_is_defer_body(elab) == 1 {
                        i64 eb = lf_block_of_label(elab);
                        if eb >= 0 { lf_isent[eb] = 1; }
                    }
                }
            }
            ei += 1;
        }
    }
    if ast_lower_on == 1 {
        // A1b: the tree of the function (the first subset) gives the IR; when it does not, the text is lifted as before.
        // main has no epilogue (it ends with the exit call): the tree makes that too
        char tn[128];
        str_copy(@tn, name, 128);
        i64 tl = str_len(@tn);
        if tl > 0 && tn[tl - 1] == ':' { tn[tl - 1] = 0; }
        i64 tl2 = 0;
        while tn[tl2] != 0 && tn[tl2] != 10 { tl2 += 1; }
        tn[tl2] = 0;
        if tl2 > 0 && tn[tl2 - 1] == ':' { tn[tl2 - 1] = 0; }
        if (lf_epi_line >= 0 || (ast_main_on == 1 && str_eq(@tn, "main"))) && ast_lower(@tn) == 1 { return 1; }
    }
    ir_reset(name);
    ir_nv = 64;
    i64 cv = 1;
    while cv < 32 {
        ir_vcls[cv] = 0;
        cv += 1;
    }
    while cv < 64 {
        ir_vcls[cv] = 1;
        cv += 1;
    }
    lf_fp = lf_x(29);
    lf_depth = 0;
    lf_inbody = 0;
    lf_cmp_kind = 0;
    lf_qreset();
    i64 bi = 0;
    while bi < nblocks {
        lf_depth_at[bi] = 0 - 1;
        if lf_isent[bi] == 1 { lf_depth_at[bi] = 64; }
        bi += 1;
    }
    i64 cur = 0 - 1;
    i64 i = lf_body_start;
    bool fell = true;                     // the flow can come from the line above
    while i < lf_total {
        if lf_marker(i) {
            i += 1;
            continue;
        }
        i64 ldr = lf_leader[i];
        if ldr > 0 {
            i64 nb = ir_nb;
            if nb != ldr - 1 { return lf_fail("internal error: blocks out of order"); }
            if cur >= 0 && fell {
                if lf_depth_at[nb] >= 0 && lf_depth_at[nb] != lf_depth { return lf_fail("the depth of the stack is not the same at a join"); }
                i64 j = ir_add(IR_JMP, 0, 0, 0, 0, 0);
                ir_t1[j] = nb;
            }
            ir_new_block(0 - 1);
            ir_set_block(nb);
            cur = nb;
            if lf_depth_at[nb] >= 0 && !fell { lf_depth = lf_depth_at[nb]; }
            if lf_depth_at[nb] < 0 { lf_depth_at[nb] = lf_depth; }
            if nb == 0 {
                i64 pk = 0;
                while pk < 8 {
                    ir_add(IR_PARAM, lf_x(pk), 0, 0, 0, pk);
                    pk += 1;
                }
                ir_add(IR_ADDR_SLOT, lf_fp, 0, 0, 0, 0);
            }
            if lf_isent[nb] == 1 {
                ir_add(IR_LENTRY, lf_x(30), 0, 0, 0, 0);
                lf_inbody = 1;
            }
            fell = true;
            lf_cmp_kind = 0;
            lf_qreset();
        }
        if lf_label_line(i) >= 0 {
            i += 1;
            continue;
        }
        if cur < 0 { return lf_fail("code before the first block"); }
        if !pt_parse(0, i) { return lf_fail("a line that is not understood"); }
        if pt_m[0] == 'b' && pt_m[1] == '.' {
            if lf_cmp_kind == 0 { return lf_fail("a conditional jump without a comparison"); }
            char cc[8];
            cc[0] = pt_m[2];
            cc[1] = pt_m[3];
            cc[2] = 0;
            i64 ccn = lf_cc(@cc, lf_cmp_kind - 1);
            if ccn < 0 { return lf_fail("a condition that is not understood"); }
            i64 target = lf_label_of(0, 0);
            if target < 0 { return lf_fail("a conditional jump to something that is not a label"); }
            i64 tb = lf_block_of_label(target);
            if tb < 0 { return lf_fail("a jump to a label that was not found"); }
            i64 nxt = cur + 1;
            if nxt >= nblocks { return lf_fail("a conditional jump at the end of the function"); }
            i64 opj = IR_BR;
            if lf_cmp_kind == 2 { opj = IR_FBR; }
            i64 e = ir_add(opj, 0, lf_cmp_a, lf_cmp_b, lf_cmp_bi, ccn);
            ir_t1[e] = tb;
            ir_t2[e] = nxt;
            if lf_depth_at[tb] >= 0 && lf_depth_at[tb] != lf_depth { return lf_fail("the depth of the stack is not the same at a jump"); }
            lf_depth_at[tb] = lf_depth;
            if lf_depth_at[nxt] >= 0 && lf_depth_at[nxt] != lf_depth { return lf_fail("the depth of the stack is not the same at a jump"); }
            lf_depth_at[nxt] = lf_depth;
            fell = false;
            lf_cmp_kind = 0;
            i += 1;
            continue;
        }
        if pt_mn(0, "b") && pt_no[0] == 1 {
            i64 tg = lf_label_of(0, 0);
            if tg < 0 { return lf_fail("a jump to something that is not a label"); }
            i64 tb2 = lf_block_of_label(tg);
            if tb2 < 0 { return lf_fail("a jump to a label that was not found"); }
            i64 e2 = ir_add(IR_JMP, 0, 0, 0, 0, 0);
            ir_t1[e2] = tb2;
            if lf_depth_at[tb2] >= 0 && lf_depth_at[tb2] != lf_depth { return lf_fail("the depth of the stack is not the same at a jump"); }
            lf_depth_at[tb2] = lf_depth;
            fell = false;
            i += 1;
            continue;
        }
        if pt_mn(0, "bl") && pt_no[0] == 1 && lf_label_of(0, 0) >= 0 {
            i64 lcb0 = lf_block_of_label(lf_label_of(0, 0));
            bool lcok = (x_target == 32 || x_target == 64) && lcb0 >= 0;
            if lcok { lcok = lf_isent[lcb0] == 1; }
            if !lcok { return lf_fail("a call of a label inside the function (a defer)"); }
            i64 lcb = lf_block_of_label(lf_label_of(0, 0));
            if lcb < 0 { return lf_fail("a call of a label that was not found"); }
            // the body of a defer works above the stack cells of the caller (the caller may have a value pushed)
            if lf_depth > 64 { return lf_fail("a local call with a deep stack"); }
            lf_depth_at[lcb] = 64;
            i64 lce = ir_add(IR_LCALL, 0, 0, 0, 0, 0);
            ir_t1[lce] = lcb;
            lf_cmp_kind = 0;
            i += 1;
            continue;
        }
        if pt_mn(0, "ret") && lf_naked == 1 {
            ir_add(IR_RET, 0, lf_x(0), 0, 0, 0);
            fell = false;
            lf_cmp_kind = 0;
            i += 1;
            continue;
        }
        if pt_mn(0, "b") && pt_no[0] == 1 && lf_naked == 1 && lf_label_of(0, 0) < 0 {
            // `tail name`: the call, then the return of its result
            char tfn[64];
            i64 tc = 0;
            while pt_o[tc] != 0 && tc < 62 {
                tfn[tc] = pt_o[tc];
                tc += 1;
            }
            tfn[tc] = 0;
            i64 tce = ir_add(IR_CALL, lf_x(0), 0, 0, 0, ir_name_index(@tfn));
            lf_set_call_args(tce);
            ir_add(IR_RET, 0, lf_x(0), 0, 0, 0);
            fell = false;
            lf_cmp_kind = 0;
            i += 1;
            continue;
        }
        if pt_mn(0, "ret") && (x_target == 32 || x_target == 64) && lf_inbody == 1 {
            lf_inbody = 0;
            ir_add(IR_LRET, 0, lf_x(30), 0, 0, 0);
            fell = false;
            lf_cmp_kind = 0;
            i += 1;
            continue;
        }
        if pt_mn(0, "bl") && pt_no[0] == 1 {
            char fun[64];
            i64 c = 0;
            while pt_o[c] != 0 && c < 62 {
                fun[c] = pt_o[c];
                c += 1;
            }
            fun[c] = 0;
            if i + 1 < lf_total && lf_starts(i + 1, "add sp, sp, #") {
                // the stack is popped after the call: arguments on the stack (more than 8) or only a value that was pushed before? The runtime
                // helpers and the functions with few parameters take everything in registers, so it is a pop.
                bool regs_only = fun[0] == 'j' && fun[1] == '2' && fun[2] == 'k' && fun[3] == '_';
                i64 ff = find_func(@fun);
                if ff >= 0 && fnpar[ff] + fself[ff] <= 5 && farr[ff] == 0 { regs_only = true; }
                if !regs_only && (x_target == 64 || x_target == 32) && ff >= 0 && farr[ff] == 0 && fnpar[ff] > 8 && fnpar[ff] <= 128 { regs_only = true; }          // x86-64: the extra arguments are made call arguments below
                if !regs_only { return lf_fail("a call with arguments on the stack (more than 8)"); }
            }
            i64 nstack = 0;
            if x_target == 64 || x_target == 32 {
                i64 fsa = find_func(@fun);
                if fsa >= 0 && farr[fsa] == 0 && fnpar[fsa] > 8 && fnpar[fsa] <= 128 && i + 1 < lf_total && lf_starts(i + 1, "add sp, sp, #") {
                    // the arguments 9 and later are in the slots that were pushed (slot 16 * (n - 1 - k) above sp): they are read before the call and become call arguments
                    i64 na = fnpar[fsa];
                    i64 ka = 8;
                    while ka < na {
                        i64 av = ir_vreg(0);
                        i64 le = lf_emit(IR_LOAD, av, lf_fp, 0, 0, 16 * (na - 1 - ka) - lf_depth);
                        ir_w[le] = 8;
                        lf_xargs[ka] = av;
                        ka += 1;
                    }
                    nstack = na;
                }
            }
            i64 ce = ir_add(IR_CALL, lf_x(0), 0, 0, 0, ir_name_index(@fun));
            lf_set_call_args(ce);
            if nstack > 0 {
                i64 ka2 = 8;
                while ka2 < nstack { lf_args[ka2] = lf_xargs[ka2]; ka2 += 1; }
                ir_set_args(ce, nstack, lf_args);
            }
            // the registers that the callee does not read are no arguments (so a dead set-up of x2 .. x7 before the call is dead code):
            // __flush reads none, a function reads its parameters, self and the hidden address of a struct result (-irdbg 4611686018427387904: all eight)
            if x_target != 32 && (ir_opt & 4611686018427387904) == 0 && nstack == 0 {
                i64 nac = 8;
                if str_eq(@fun, "__flush") { nac = 0; }
                else {
                    i64 ffa = find_func(@fun);
                    if ffa >= 0 && farr[ffa] == 0 && fnpar[ffa] + fself[ffa] + 1 < 8 { nac = fnpar[ffa] + fself[ffa] + 1; }
                }
                ir_ac[ce] = nac;
            }
            if lf_noreturn(@fun) {
                ir_add(IR_TRAP, 0, 0, 0, 0, 0);
                fell = false;
            }
            lf_cmp_kind = 0;
            i += 1;
            continue;
        }
        if pt_mn(0, "blr") && pt_no[0] == 1 && pt_isreg(0, 0) {
            i64 ce2 = ir_add(IR_CALLIND, lf_x(0), lf_x(pt_regno(0, 0, 'x')), 0, 0, 0);
            lf_set_call_args(ce2);
            lf_cmp_kind = 0;
            i += 1;
            continue;
        }
        if pt_mn(0, "svc") {
            i64 se = ir_add(IR_SYSCALL, lf_x(0), lf_x(8), 0, 0, 0);
            lf_set_call_args(se);
            // exit / exit_group (the number is a constant made in this block): only x0 is an argument; the others must not stay alive for it
            i64 sj = se - 1;
            while sj >= ir_bs[ir_cur] {
                if ir_d[sj] == lf_x(8) || (ir_op[sj] == IR_CALL || ir_op[sj] == IR_CALLIND || ir_op[sj] == IR_SYSCALL) {
                    if ir_op[sj] == IR_CONST && ir_d[sj] == lf_x(8) && (ir_k[sj] == 93 || ir_k[sj] == 94) { ir_ac[se] = 1; }
                    sj = 0 - 1;
                }
                sj -= 1;
            }
            if i + 1 >= lf_total && lf_epi_line < 0 {
                ir_add(IR_TRAP, 0, 0, 0, 0, 0);
                fell = false;
            }
            lf_cmp_kind = 0;
            i += 1;
            continue;
        }
        if lf_line(i) == 0 { return 0; }
        i += 1;
    }
    // the end: the epilogue is a return of x0 (the flow that falls off the body goes there)
    if lf_epi_line >= 0 {
        if cur < 0 { return lf_fail("no code"); }
        if lf_depth != 0 && fell { return lf_fail("the stack is not empty at the end"); }
        ir_set_block(ir_nb - 1);
        if fell || ir_be[ir_nb - 1] == ir_bs[ir_nb - 1] {
            ir_add(IR_RET, 0, lf_x(0), 0, 0, 0);
        }
    } else {
        if fell { return lf_fail("the function does not end"); }
    }
    if ir_check() == 0 { return lf_fail(ir_err); }
    ir_lastb = ir_nb - 1;
    return 1;
}


// ---------------------------------------------------------------------------------------------- the lowering (IR -> text)

i64^ lw_lab;              // the label number of each block in the new text
i64 lw_tmp_i;                     // the temporaries (vregs from 64 on) get the scratch registers x15, x16 / d30, d31 in turn
i64^ lw_tmp_reg;
i64^ lw_need;             // 1: some jump goes to the block, so it needs a label
i64 lw_maxq;                      // the deepest stack cell that the function used (bytes below the frame pointer)
i64^ lw_cells;                // the frame offsets that the stack cells got (for the hint line)
i64 lw_ncells;

// the name of the register of a vreg: x5 / d3; a temporary gets a scratch register when it is written
void lw_reg(i64 v) {
    if v >= 1 && v <= 31 {
        rg_text("x");
        rg_int(v - 1);
    } else if v >= 32 && v <= 63 {
        rg_text("d");
        rg_int(v - 32);
    } else {
        i64 r = lw_tmp_reg[v];
        if ir_vcls[v] == 1 { rg_text("d"); } else if ir_vcls[v] == 2 { rg_text("v"); } else { rg_text("x"); }
        rg_int(r);
    }
}

// the single-precision name (sN) of a double register vreg
void lw_sreg(i64 v) {
    rg_text("s");
    if v >= 32 && v <= 63 { rg_int(v - 32); } else { rg_int(lw_tmp_reg[v]); }
}

// the same as lw_reg for a whole-number register, written as a 32-bit one (wN)
void lw_wreg(i64 v) {
    if v >= 1 && v <= 31 {
        rg_text("w");
        rg_int(v - 1);
    } else {
        rg_text("w");
        rg_int(lw_tmp_reg[v]);
    }
}

// a temporary that is written now gets the next scratch register
// (the one of the two that does not hold a temporary that is still to be read; none free: lw_ovf, the function stays as it was)
i64 lw_cur;                       // the instruction being lowered
i64^ lw_last;             // the last instruction of its block that reads a temporary
i64^ lw_occ;                   // the temporary that sits in the scratch register r (0: none), valid inside one block
i64 lw_ovf;

void lw_def(i64 v) {
    if v >= 64 {
        lw_tmp_i += 1;
        if ir_vcls[v] == 2 { return; }                           // the vector registers were given by vr_run
        i64 base = 15;
        if ir_vcls[v] == 1 { base = 30; }
        // an instruction that writes its result in its last step (one machine instruction) may reuse the register of an operand
        // whose last read it is; `-irdbg 576460752303423488` switches that off
        i64 lim = lw_cur;
        i64 opc = ir_op[lw_cur];
        if (ir_opt & 576460752303423488) == 0 && (opc == IR_ADD || opc == IR_SUB || opc == IR_MUL || opc == IR_SHL || opc == IR_ASHR || opc == IR_LSHR || opc == IR_AND || opc == IR_OR || opc == IR_XOR || opc == IR_COPY) { lim = lw_cur + 1; }
        i64 r = base + lw_tmp_i % 2;
        i64 o = lw_occ[r];
        if o != 0 && o != v && lw_last[o] >= lim {
            r = base + 1 - lw_tmp_i % 2;
            o = lw_occ[r];
            if o != 0 && o != v && lw_last[o] >= lim { lw_ovf = 1; }
        }
        lw_tmp_reg[v] = r;
        lw_occ[r] = v;
    }
}

// the last reads of the temporaries of the block b
void lw_scan(i64 b) {
    i64 r = 0;
    while r < 64 { lw_occ[r] = 0; r += 1; }
    i64 k = ir_bs[b];
    while k < ir_be[b] {
        i64 op = ir_op[k];
        if ir_a[k] >= 64 { lw_last[ir_a[k]] = k; }
        if ir_uses_b(op) && ir_bi[k] == 0 && ir_b[k] >= 64 { lw_last[ir_b[k]] = k; }
        if op == IR_CALL || op == IR_CALLIND || op == IR_SYSCALL {
            i64 a = 0;
            while a < ir_ac[k] {
                if ir_args[ir_as[k] + a] >= 64 { lw_last[ir_args[ir_as[k] + a]] = k; }
                a += 1;
            }
        }
        if ir_d[k] >= 64 { lw_last[ir_d[k]] = k; }
        k += 1;
    }
}

// the second operand of an instruction: a register or a number
void lw_b(i64 i) {
    if ir_bi[i] == 1 {
        rg_text("#");
        rg_int(ir_b[i]);
    } else {
        lw_reg(ir_b[i]);
    }
}

// the offset of a memory access: a stack cell (negative, from the frame pointer) goes into the extra room after the frame
i64 lw_offset(i64 base, i64 off) {
    if base == 30 && off < 0 {
        lw_note_cell(lf_frame + lw_maxq + off);
        return lf_frame + lw_maxq + off;
    }
    return off;
}

// the text of the condition for b.cc
char^ lw_cc(i64 cc, i64 is_float) {
    if cc == IR_EQ { return "eq"; }
    if cc == IR_NE { return "ne"; }
    if is_float == 1 {
        if cc == IR_LT { return "mi"; }
        if cc == IR_LE { return "ls"; }
        if cc == IR_GT { return "gt"; }
        return "ge";
    }
    if cc == IR_LT { return "lt"; }
    if cc == IR_LE { return "le"; }
    if cc == IR_GT { return "gt"; }
    if cc == IR_GE { return "ge"; }
    if cc == IR_ULT { return "lo"; }
    if cc == IR_ULE { return "ls"; }
    if cc == IR_UGT { return "hi"; }
    return "hs";
}

// the opposite condition of a b.cc (also for the double compares: a not-a-number makes both "less than" and "not less than" true for the second)
char^ lw_inv(char^ cc) {
    if str_eq(cc, "eq") { return "ne"; }
    if str_eq(cc, "ne") { return "eq"; }
    if str_eq(cc, "lt") { return "ge"; }
    if str_eq(cc, "ge") { return "lt"; }
    if str_eq(cc, "le") { return "gt"; }
    if str_eq(cc, "gt") { return "le"; }
    if str_eq(cc, "lo") { return "hs"; }
    if str_eq(cc, "hs") { return "lo"; }
    if str_eq(cc, "ls") { return "hi"; }
    if str_eq(cc, "hi") { return "ls"; }
    if str_eq(cc, "mi") { return "pl"; }
    return "mi";
}

void lw_label(i64 b) {
    rg_text("L");
    rg_int(lw_lab[b]);
}

// does the instruction j read the vreg v (as its first or second operand or as an argument of a call)?
bool lw_reads(i64 j, i64 v) {
    if ir_a[j] == v { return true; }
    if ir_uses_b(ir_op[j]) && ir_bi[j] == 0 && ir_b[j] == v { return true; }
    if ir_op[j] == IR_CALL || ir_op[j] == IR_CALLIND || ir_op[j] == IR_SYSCALL {
        i64 a = 0;
        while a < ir_ac[j] {
            if ir_args[ir_as[j] + a] == v { return true; }
            a += 1;
        }
    }
    return false;
}

// a product in a temporary that the next instruction adds or subtracts (and nobody reads again) is one madd / msub
bool lw_fuse(i64 k, i64 b) {
    if ir_op[k] != IR_MUL || ir_bi[k] == 1 || k + 1 >= ir_be[b] { return false; }
    i64 t = ir_d[k];
    if t < 1 || ir_vcls[t] != 0 || (t >= 16 && t < 64) { return false; }
    i64 n = k + 1;
    i64 op = ir_op[n];
    if ir_bi[n] == 1 || ir_vcls[ir_d[n]] != 0 { return false; }
    char^ nm = null;
    i64 other = 0;
    if op == IR_SUB && ir_b[n] == t && ir_a[n] != t { nm = "msub"; other = ir_a[n]; }
    else if op == IR_ADD && ir_a[n] == t && ir_b[n] != t { nm = "madd"; other = ir_b[n]; }
    else if op == IR_ADD && ir_b[n] == t && ir_a[n] != t { nm = "madd"; other = ir_a[n]; }
    if nm == null { return false; }
    // nobody reads the product afterwards
    bool gone = ir_d[n] == t;
    i64 j = n + 1;
    while j < ir_be[b] && !gone {
        if lw_reads(j, t) { return false; }
        if ir_d[j] == t { gone = true; }
        if t < 20 && (ir_op[j] == IR_CALL || ir_op[j] == IR_CALLIND) { gone = true; }
        j += 1;
    }
    if t < 64 && (ir_opt & 512) != 0 { return false; }
    if t < 64 && !gone && ir_opt != 0 && (op_lo[b] & (1 << t)) != 0 { return false; }
    if t < 64 && !gone && ir_opt == 0 { return false; }
    i64 d = ir_d[n];
    lw_def(d);
    rg_text(nm);
    rg_text(" ");
    lw_reg(d);
    rg_text(", ");
    lw_reg(ir_a[k]);
    rg_text(", ");
    lw_reg(ir_b[k]);
    rg_text(", ");
    lw_reg(other);
    rg_put(10);
    return true;
}

// a float product that the next instruction adds to something (or takes away from something) and nobody reads again is one fmadd / fmsub (the same fusing
// that C compilers do by default: x += v * dt is one rounding). -irdbg 1125899906842624 (2^50) switches it off.
i64 lw_nofma;
bool lw_fuse_fma(i64 k, i64 b) {
    if ir_op[k] != IR_FMUL32 || lw_nofma != 0 || k + 1 >= ir_be[b] { return false; }
    i64 t = ir_d[k];
    if t < 32 || t > 63 { return false; }
    i64 n = k + 1;
    i64 op = ir_op[n];
    char^ nm = null;
    i64 other = 0;
    if op == IR_FADD32 && ir_a[n] == t && ir_b[n] != t { nm = "fmadd"; other = ir_b[n]; }
    else if op == IR_FADD32 && ir_b[n] == t && ir_a[n] != t { nm = "fmadd"; other = ir_a[n]; }
    else if op == IR_FSUB32 && ir_b[n] == t && ir_a[n] != t { nm = "fmsub"; other = ir_a[n]; }
    if nm == null { return false; }
    // nobody reads the product afterwards
    bool gone = ir_d[n] == t;
    i64 j = n + 1;
    while j < ir_be[b] && !gone {
        if lw_reads(j, t) { return false; }
        if ir_d[j] == t { gone = true; }
        i64 oj = ir_op[j];
        if oj == IR_CALL || oj == IR_CALLIND || oj == IR_SYSCALL { gone = true; }
        j += 1;
    }
    if !gone && (ir_opt == 0 || (op_lo[b] & (1 << t)) != 0) { return false; }
    lw_def(ir_d[n]);
    rg_text(nm);
    rg_text(" ");
    lw_sreg(ir_d[n]);
    rg_text(", ");
    lw_sreg(ir_a[k]);
    rg_text(", ");
    lw_sreg(ir_b[k]);
    rg_text(", ");
    lw_sreg(other);
    rg_put(10);
    return true;
}

// the block that is written after the block b (the last block of the function is written at the end)
i64^ lw_ord;              // the order in which the blocks are written
i64^ lw_pos;
i64 lw_nord;

i64 lw_next(i64 b) {
    i64 p = lw_pos[b];
    if p < 0 || p + 1 >= lw_nord { return 0 - 1; }
    return lw_ord[p + 1];
}

// the order of the blocks: a block is followed by the block it goes to when that has not been written yet (the false side of a branch
// first), the last block of the function (the exit) is written at the end
// can the flow get from the block s back to the block target without passing the exit block (a few blocks are looked at)? Used to
// find the side of a branch that is the body of a loop: it is written next to the test, not the exit
i64^ lw_seen;
i64 lw_seen_stamp;
i64^ lw_stack;

bool lw_reaches(i64 s, i64 target) {
    lw_seen_stamp += 1;
    i64 sp = 0;
    i64 visited = 0;
    lw_stack[sp] = s;
    sp += 1;
    while sp > 0 && visited < 48 {
        sp -= 1;
        i64 cur = lw_stack[sp];
        if cur == target { return true; }
        if cur == ir_lastb || lw_seen[cur] == lw_seen_stamp { continue; }
        lw_seen[cur] = lw_seen_stamp;
        visited += 1;
        i64 t = ir_be[cur] - 1;
        i64 tk = ir_op[t];
        if tk == IR_JMP {
            if sp < 250 { lw_stack[sp] = ir_t1[t]; sp += 1; }
        } else if tk == IR_BR || tk == IR_FBR {
            if sp < 249 {
                lw_stack[sp] = ir_t1[t];
                sp += 1;
                lw_stack[sp] = ir_t2[t];
                sp += 1;
            }
        }
    }
    return false;
}

void lw_layout() {
    i64 b = 0;
    while b < ir_nb {
        lw_pos[b] = 0 - 1;
        b += 1;
    }
    lw_nord = 0;
    b = 0;
    while b < ir_nb {
        if b != ir_lastb && lw_pos[b] < 0 && (ir_opt == 0 || op_po[b] >= 0) {
            i64 cur = b;
            while cur >= 0 && cur != ir_lastb && lw_pos[cur] < 0 {
                lw_pos[cur] = lw_nord;
                lw_ord[lw_nord] = cur;
                lw_nord += 1;
                i64 t = ir_be[cur] - 1;
                i64 tk = ir_op[t];
                i64 nx = 0 - 1;
                if ir_opt != 0 {
                    if tk == IR_JMP { nx = ir_t1[t]; }
                    else if tk == IR_BR || tk == IR_FBR {
                        nx = ir_t2[t];
                        // the side that comes back to this block is the body of a loop: it follows the test (the exit is written later)
                        i64 tb = ir_t1[t];
                        if tb != nx && lw_pos[tb] < 0 && tb != ir_lastb && lw_pos[nx] < 0 && lw_reaches(tb, cur) && !lw_reaches(nx, cur) { nx = tb; }
                        // a block that only goes back to a loop that is written already (the end of a loop body: the step and the jump back) is written after the other side, the code that does the work
                        if opt_rotate == 1 && nx != tb && lw_pos[nx] < 0 && lw_pos[tb] < 0 && tb != ir_lastb && nx != ir_lastb {
                            i64 nt = ir_be[nx] - 1;
                            if ir_op[nt] == IR_JMP && lw_pos[ir_t1[nt]] >= 0 && !lw_reaches(tb, cur) { nx = tb; }
                        }
                        if nx == ir_lastb || lw_pos[nx] >= 0 { nx = ir_t1[t]; }
                    }
                }
                cur = nx;
            }
        }
        b += 1;
    }
    lw_pos[ir_lastb] = lw_nord;
    lw_ord[lw_nord] = ir_lastb;
    lw_nord += 1;
}
// the 8-bit number of a double that "fmov dN, #imm" can make (sign, 4 bits of fraction, exponent from -3 to 4), or -1
i64 lw_fpimm(i64 bits) {
    i64 low = bits & 281474976710655;                  // the lower 48 bits of the fraction must be 0
    if low != 0 { return 0 - 1; }
    i64 e = (bits >> 52) & 2047;
    i64 sign = (bits >> 63) & 1;
    i64 f = (bits >> 48) & 15;
    i64 bb = 0;
    i64 cd = 0;
    if e >= 1024 && e <= 1027 { bb = 0; cd = e - 1024; }
    else if e >= 1020 && e <= 1023 { bb = 1; cd = e - 1020; }
    else { return 0 - 1; }
    return sign * 128 + bb * 64 + cd * 16 + f;
}

// one instruction as text; the block b is the one that it is in (for the fall through of jumps)
// a comparison of two floats: the two conversions to double (fcvt dA, sA / fcvt dB, sB) and the compare are one group, ARM64 only (the ARM32 back end
// compares doubles): the compare is written on the floats themselves (fcmp sA, sB; the flags are the same, the conversion is exact) and the two
// conversions are not written. The two registers are scratch of the group (f32, f33: nothing reads them after the branch)
bool lw_fcmp_pair(i64 k, i64 b) {
    if k < ir_bs[b] || k + 2 > ir_be[b] - 1 { return false; }
    if ir_op[k] != IR_FCVT_SD || ir_op[k + 1] != IR_FCVT_SD || ir_op[k + 2] != IR_FBR { return false; }
    if ir_d[k] == ir_d[k + 1] || ir_a[k] == ir_d[k + 1] || ir_a[k + 1] == ir_d[k] { return false; }          // the conversions may read other registers than they write (a copy that was joined)
    if ir_bi[k + 2] != 0 || ir_a[k + 2] != ir_d[k] || ir_b[k + 2] != ir_d[k + 1] { return false; }
    if (ir_opt & 140737488355328) != 0 { return false; }
    return true;
}
i64 lw_fsingle;                  // 1: the compare that is written now is on floats (fcmp sA, sB)
i64 lw_fsa;                      // the registers that hold the floats of that compare
i64 lw_fsb;
char^ lw_skipf;          // 1: this F32IN was written already, by the load before it (ldr sF, [..])

// a float that is read from memory:  ldrsw xT, [..]  ...  fmov sF, wT   becomes   ldr sF, [..]  (ARM64 only; the F32IN is not written).
// What stands between the two does not touch sF, and nobody reads xT afterwards.
bool lw_fuse_f32ld(i64 k, i64 b) {
    if ir_op[k] != IR_LOAD || (ir_w[k] != 0 - 4 && ir_w[k] != 4) || (ir_opt & 140737488355328) != 0 { return false; }
    i64 t = ir_d[k];
    if t < 1 || ir_vcls[t] != 0 || (t >= 16 && t < 64) || ir_a[k] == t { return false; }
    i64 j = k + 1;
    while j < ir_be[b] && !lw_reads(j, t) {
        i64 o = ir_op[j];
        if o == IR_CALL || o == IR_CALLIND || o == IR_SYSCALL || o == IR_JMP || o == IR_BR || o == IR_FBR || o == IR_RET || o == IR_TRAP || o == IR_LRET { return false; }
        if ir_d[j] == t { return false; }
        j += 1;
    }
    if j >= ir_be[b] || ir_op[j] != IR_F32IN || ir_a[j] != t || ir_d[j] < 32 || ir_d[j] > 63 { return false; }
    i64 f = ir_d[j];
    i64 m = k + 1;
    while m < j {
        if ir_d[m] == f || lw_reads(m, f) || ir_op[m] == IR_STORE && ir_a[m] == f { return false; }
        if ir_op[m] >= IR_F32IN && ir_op[m] <= IR_F32TOI && (ir_a[m] == f || ir_b[m] == f) { return false; }
        if ir_op[m] == IR_FCVT_SD || ir_op[m] == IR_FBR { return false; }
        m += 1;
    }
    // nobody reads xT after the F32IN (it is a named register: the end of the block and the next blocks too)
    bool gone = false;
    i64 q = j + 1;
    while q < ir_be[b] && !gone {
        if lw_reads(q, t) { return false; }
        if ir_d[q] == t { gone = true; }
        q += 1;
    }
    if !gone && (ir_opt == 0 || (op_lo[b] & (1 << t)) != 0) { return false; }
    lw_skipf[j] = 1;
    lw_def(f);
    rg_text("ldr ");
    lw_sreg(f);
    rg_text(", [");
    lw_reg(ir_a[k]);
    rg_text(", #");
    rg_int(lw_offset(ir_a[k], ir_k[k]));
    rg_text("]\n");
    return true;
}

i64 lw_lastmark;
bool lw_instr(i64 i, i64 b) {
    if x_lines != null && ir_line[i] != lw_lastmark && ir_op[i] != IR_NOP && ir_op[i] != IR_PARAM {
        lw_lastmark = ir_line[i];
        rg_text(".line ");                               // a mark 0 ends the range of the last statement
        rg_int(lw_lastmark % 1048576);
        rg_put(32);
        rg_int(lw_lastmark / 1048576);
        rg_put(10);
    }
    i64 op = ir_op[i];
    i64 d = ir_d[i];
    if op == IR_F32IN && lw_skipf[i] == 1 { lw_skipf[i] = 0; return true; }
    if op == IR_LOAD && lw_fuse_f32ld(i, b) { return true; }
    if op == IR_FCVT_SD && (lw_fcmp_pair(i, b) || lw_fcmp_pair(i - 1, b)) { return true; }          // the conversions of a float compare are not written
    lw_fsingle = 0;
    if op == IR_FBR && lw_fcmp_pair(i - 2, b) { lw_fsingle = 1; lw_fsa = ir_a[i - 2]; lw_fsb = ir_a[i - 1]; }
    if op == IR_PARAM {
        return true;                                     // the arguments are in x0..x7 already
    }
    if op == IR_NOP { return true; }
    if op == IR_ADDR_SLOT {
        if d == 30 { return true; }                      // the frame pointer is x29 already
        rg_text("add ");
        lw_reg(d);
        rg_text(", x29, #");
        rg_int(ir_k[i]);
        rg_put(10);
        return true;
    }
    if op == IR_CONST {
        lw_def(d);
        rg_text("mov ");
        lw_reg(d);
        rg_text(", ");
        rg_int(ir_k[i]);
        rg_put(10);
        return true;
    }
    if op == IR_FCONST {
        lw_def(d);
        i64 imm8 = lw_fpimm(ir_k[i]);
        if imm8 >= 0 {
            rg_text("fmovi ");
            lw_reg(d);
            rg_text(", ");
            rg_int(imm8);
            rg_put(10);
        } else {
            rg_text("mov x17, ");
            rg_int(ir_k[i]);
            rg_text("\nfmov ");
            lw_reg(d);
            rg_text(", x17\n");
        }
        return true;
    }
    if op >= IR_F32IN && op <= IR_F32TOI {
        lw_def(d);
        if op == IR_F32IN {
            rg_text("fmov "); lw_sreg(d); rg_text(", "); lw_wreg(ir_a[i]);
        } else if op == IR_F32OUT {
            rg_text("fmov "); lw_wreg(d); rg_text(", "); lw_sreg(ir_a[i]);
        } else if op >= IR_FADD32 && op <= IR_FDIV32 {
            if op == IR_FADD32 { rg_text("fadd "); }
            else if op == IR_FSUB32 { rg_text("fsub "); }
            else if op == IR_FMUL32 { rg_text("fmul "); }
            else { rg_text("fdiv "); }
            lw_sreg(d); rg_text(", "); lw_sreg(ir_a[i]); rg_text(", "); lw_sreg(ir_b[i]);
        } else if op == IR_FUN32 {
            if ir_k[i] == 0 { rg_text("fneg "); } else if ir_k[i] == 1 { rg_text("fabs "); } else { rg_text("fsqrt "); }
            lw_sreg(d); rg_text(", "); lw_sreg(ir_a[i]);
        } else if op == IR_FCVT_DS {
            rg_text("fcvt "); lw_sreg(d); rg_text(", "); lw_reg(ir_a[i]);
        } else if op == IR_FCVT_SD {
            rg_text("fcvt "); lw_reg(d); rg_text(", "); lw_sreg(ir_a[i]);
        } else if op == IR_I2F32 {
            rg_text("scvtf "); lw_sreg(d); rg_text(", "); lw_reg(ir_a[i]);
        } else {
            rg_text("fcvtzs "); lw_reg(d); rg_text(", "); lw_sreg(ir_a[i]);
        }
        rg_put(10);
        return true;
    }
    if op == IR_VLANE {
        lw_def(d);
        i64 vl = ir_k[i];
        i64 vw = ir_w[i];
        if ir_vcls[d] == 1 {
            rg_text("dup ");
            lw_reg(d);
            rg_text(", v");
            rg_int(lw_tmp_reg[ir_a[i]]);
            rg_text(".d[");
            rg_int(vl / 8);
            rg_text("]\n");
        } else if vw == 8 {
            rg_text("umov ");
            lw_reg(d);
            rg_text(", v");
            rg_int(lw_tmp_reg[ir_a[i]]);
            rg_text(".d[");
            rg_int(vl / 8);
            rg_text("]\n");
        } else {
            if vw < 0 { rg_text("smov "); lw_reg(d); } else { rg_text("umov "); lw_wreg(d); }
            rg_text(", v");
            rg_int(lw_tmp_reg[ir_a[i]]);
            rg_text(".s[");
            rg_int(vl / 4);
            rg_text("]\n");
        }
        return true;
    }
    if op == IR_VINS {
        lw_def(d);
        if lw_tmp_reg[d] != lw_tmp_reg[ir_a[i]] && !(ir_vcls[ir_a[i]] != 2) {
            rg_text("mov v");
            rg_int(lw_tmp_reg[d]);
            rg_text(".16b, v");
            rg_int(lw_tmp_reg[ir_a[i]]);
            rg_text(".16b\n");
        }
        i64 il = ir_k[i];
        rg_text("ins v");
        rg_int(lw_tmp_reg[d]);
        if ir_w[i] == 8 {
            rg_text(".d[");
            rg_int(il / 8);
            rg_text("], ");
            if ir_vcls[ir_b[i]] == 1 {
                rg_text("v");
                if ir_b[i] >= 32 && ir_b[i] < 64 { rg_int(ir_b[i] - 32); } else { rg_int(lw_tmp_reg[ir_b[i]]); }
                rg_text(".d[0]\n");
            } else {
                lw_reg(ir_b[i]);
                rg_put(10);
            }
        } else {
            rg_text(".s[");
            rg_int(il / 4);
            rg_text("], ");
            lw_wreg(ir_b[i]);
            rg_put(10);
        }
        return true;
    }
    if op == IR_VOP || op == IR_VDUP {
        lw_def(d);
        if op == IR_VDUP {
            rg_text("dup v");
            rg_int(lw_tmp_reg[d]);
            if ir_w[i] == 1 { rg_text(".2d, "); lw_reg(ir_a[i]); }
            else if ir_w[i] == 3 { rg_text(".16b, "); lw_wreg(ir_a[i]); }
            else { rg_text(".4s, "); lw_wreg(ir_a[i]); }
            rg_put(10);
            return true;
        }
        i64 vk = ir_k[i];
        if vk == 11 {
            rg_text("sdotz v");
            rg_int(lw_tmp_reg[d]);
            rg_text(".4s, v");
            rg_int(lw_tmp_reg[ir_a[i]]);
            rg_text(".16b, v");
            rg_int(lw_tmp_reg[ir_b[i]]);
            rg_text(".16b");
            rg_put(10);
            return true;
        }
        if vk == 0 { rg_text("fadd v"); }
        else if vk == 1 { rg_text("fsub v"); }
        else if vk == 2 { rg_text("fmul v"); }
        else if vk == 3 { rg_text("fdiv v"); }
        else if vk == 4 { rg_text("add v"); }
        else if vk == 5 { rg_text("sub v"); }
        else if vk == 7 { rg_text("and v"); }
        else if vk == 8 { rg_text("orr v"); }
        else if vk == 9 { rg_text("eor v"); }
        else if vk == 10 { rg_text("ushl v"); }
        else if vk == 12 { rg_text("cmeq v"); }
        else if vk == 13 { rg_text("cmgt v"); }
        else if vk == 14 { rg_text("cmge v"); }
        else { rg_text("mul v"); }
        rg_int(lw_tmp_reg[d]);
        char^ ar = ".2d";
        if ir_w[i] == 2 { ar = ".4s"; }
        if ir_w[i] == 3 { ar = ".16b"; }
        rg_text(ar);
        rg_text(", v");
        rg_int(lw_tmp_reg[ir_a[i]]);
        rg_text(ar);
        rg_text(", v");
        rg_int(lw_tmp_reg[ir_b[i]]);
        rg_text(ar);
        rg_put(10);
        return true;
    }
    if op == IR_COPY {
        if d == ir_a[i] && d < 64 { return true; }            // a copy to the same register (the allocator made it)
        lw_def(d);
        if ir_vcls[d] == 2 {
            if lw_tmp_reg[d] == lw_tmp_reg[ir_a[i]] { return true; }
            rg_text("mov v");
            rg_int(lw_tmp_reg[d]);
            rg_text(".16b, v");
            rg_int(lw_tmp_reg[ir_a[i]]);
            rg_text(".16b\n");
            return true;
        }
        if ir_vcls[d] == 1 { rg_text("fmov "); } else { rg_text("mov "); }
        lw_reg(d);
        rg_text(", ");
        lw_reg(ir_a[i]);
        rg_put(10);
        return true;
    }
    char^ nm = null;
    if op == IR_ADD { nm = "add"; }
    else if op == IR_SUB { nm = "sub"; }
    else if op == IR_MUL { nm = "mul"; }
    else if op == IR_SDIV { nm = "sdiv"; }
    else if op == IR_UDIV { nm = "udiv"; }
    else if op == IR_AND { nm = "and"; }
    else if op == IR_OR { nm = "orr"; }
    else if op == IR_XOR { nm = "eor"; }
    else if op == IR_SHL { nm = "lsl"; }
    else if op == IR_LSHR { nm = "lsr"; }
    else if op == IR_ASHR { nm = "asr"; }
    else if op == IR_MULHS { nm = "smulh"; }
    else if op == IR_ROTR { nm = "ror"; }
    else if op == IR_ROTR32 { nm = "ror32"; }
    else if op == IR_FADD { nm = "fadd"; }
    else if op == IR_FSUB { nm = "fsub"; }
    else if op == IR_FMUL { nm = "fmul"; }
    else if op == IR_FDIV { nm = "fdiv"; }
    if nm != null {
        lw_def(d);
        rg_text(nm);
        rg_text(" ");
        lw_reg(d);
        rg_text(", ");
        lw_reg(ir_a[i]);
        rg_text(", ");
        lw_b(i);
        rg_put(10);
        return true;
    }
    char^ n1 = null;
    if op == IR_NEG { n1 = "neg"; }
    else if op == IR_CLZ { n1 = "clz"; }
    else if op == IR_RBIT { n1 = "rbit"; }
    else if op == IR_BSWAP { n1 = "rev"; }
    else if op == IR_POPCNT { n1 = "popcnt"; }
    else if op == IR_NOT { n1 = "mvn"; }
    else if op == IR_FSQRT { n1 = "fsqrt"; }
    else if op == IR_FNEG { n1 = "fneg"; }
    else if op == IR_FABS { n1 = "fabs"; }
    else if op == IR_FFLOOR { n1 = "frintm"; }
    else if op == IR_FTRUNC { n1 = "frintz"; }
    else if op == IR_FCEIL { n1 = "frintp"; }
    else if op == IR_I2F { n1 = "scvtf"; }
    else if op == IR_F2I { n1 = "fcvtzs"; }
    else if op == IR_BITS2F || op == IR_F2BITS { n1 = "fmov"; }
    if n1 != null {
        lw_def(d);
        rg_text(n1);
        rg_text(" ");
        lw_reg(d);
        rg_text(", ");
        lw_reg(ir_a[i]);
        rg_put(10);
        return true;
    }
    if op == IR_EXT {
        lw_def(d);
        if ir_w[i] == 1 {
            if ir_k[i] == 8 { rg_text("sxtb "); } else if ir_k[i] == 16 { rg_text("sxth "); } else { rg_text("sxtw "); }
        } else {
            if ir_k[i] == 8 { rg_text("uxtb "); } else if ir_k[i] == 16 { rg_text("uxth "); } else { rg_text("uxtw "); }
        }
        lw_reg(d);
        rg_text(", ");
        lw_reg(ir_a[i]);
        rg_put(10);
        return true;
    }
    if (op == IR_LOAD || op == IR_STORE) && ir_w[i] == 16 {
        i64 qo = lw_offset(ir_a[i], ir_k[i]);
        bool qfar = qo < 0 || qo % 16 != 0 || qo > 65520;
        if qfar {
            // the offset of ldr q is a multiple of 16: the address is made in x17 first
            rg_text("add x17, ");
            lw_reg(ir_a[i]);
            rg_text(", #");
            rg_int(qo);
            rg_put(10);
        }
        if op == IR_LOAD {
            lw_def(d);
            rg_text("ldr q");
            rg_int(lw_tmp_reg[d]);
        } else {
            rg_text("str q");
            rg_int(lw_tmp_reg[ir_b[i]]);
        }
        if qfar {
            rg_text(", [x17]\n");
        } else {
            rg_text(", [");
            lw_reg(ir_a[i]);
            rg_text(", #");
            rg_int(qo);
            rg_text("]\n");
        }
        return true;
    }
    if op == IR_LOAD || op == IR_STORE {
        i64 w = ir_w[i];
        if op == IR_LOAD {
            lw_def(d);
            if d >= 32 && d < 64 && w == 4 {
                rg_text("ldr ");                         // a float read from memory straight into a float register (ldr sD, [..])
                lw_sreg(d);
            } else {
                if w == 8 { rg_text("ldr "); }
                else if w == 1 { rg_text("ldrb "); }
                else if w == 2 { rg_text("ldrh "); }
                else if w == 4 { rg_text("ldrw "); }
                else if w == 0 - 1 { rg_text("ldrsb "); }
                else if w == 0 - 2 { rg_text("ldrsh "); }
                else { rg_text("ldrsw "); }
                lw_reg(d);
            }
        } else {
            if ir_b[i] >= 32 && ir_b[i] < 64 && w == 4 {
                rg_text("str ");                         // a float written to memory from a float register (str sS, [..])
                lw_sreg(ir_b[i]);
            } else {
                if w == 8 { rg_text("str "); }
                else if w == 1 { rg_text("strb "); }
                else if w == 2 { rg_text("strh "); }
                else { rg_text("strw "); }
                lw_reg(ir_b[i]);
            }
        }
        rg_text(", [");
        lw_reg(ir_a[i]);
        rg_text(", #");
        rg_int(lw_offset(ir_a[i], ir_k[i]));
        rg_text("]\n");
        return true;
    }
    if op == IR_ADDR_FUNC {
        lw_def(d);
        rg_text("adr ");
        lw_reg(d);
        rg_text(", ");
        rg_text(ir_name + ir_k[i] * 64);
        rg_put(10);
        return true;
    }
    if op == IR_CALL || op == IR_CALLIND {
        if op == IR_CALL {
            rg_text("bl ");
            rg_text(ir_name + ir_k[i] * 64);
        } else {
            rg_text("blr ");
            lw_reg(ir_a[i]);
        }
        rg_put(10);
        return true;
    }
    if op == IR_SYSCALL {
        rg_text("svc 0\n");
        return true;
    }
    if op == IR_JMP {
        if ir_t1[i] != lw_next(b) {
            rg_text("b ");
            lw_label(ir_t1[i]);
            rg_put(10);
        }
        return true;
    }
    if op == IR_BR || op == IR_FBR {
        if op == IR_BR {
            rg_text("cmp ");
        } else {
            rg_text("fcmp ");
        }
        if lw_fsingle == 1 { lw_sreg(lw_fsa); } else { lw_reg(ir_a[i]); }
        rg_text(", ");
        if ir_bi[i] == 1 { rg_int(ir_b[i]); } else if lw_fsingle == 1 { lw_sreg(lw_fsb); } else { lw_reg(ir_b[i]); }
        rg_put(10);
        rg_text("b.");
        char^ ccs = lw_cc(ir_k[i], 0);
        if op == IR_FBR { ccs = lw_cc(ir_k[i], 1); }
        if ir_t1[i] == lw_next(b) && ir_t2[i] != lw_next(b) {
            // the true branch is the next block: jump on the opposite condition to the other one
            rg_text(lw_inv(ccs));
            rg_text(" ");
            lw_label(ir_t2[i]);
            rg_put(10);
            return true;
        }
        rg_text(ccs);
        rg_text(" ");
        lw_label(ir_t1[i]);
        rg_put(10);
        if ir_t2[i] != lw_next(b) {
            rg_text("b ");
            lw_label(ir_t2[i]);
            rg_put(10);
        }
        return true;
    }
    if op == IR_SETCC {
        // d = (a cc b) ? 1 : 0 as a value (before this a comparison that is kept in a variable could only be made by the text path): cmp, cset
        rg_text("cmp ");
        lw_reg(ir_a[i]);
        rg_text(", ");
        if ir_bi[i] == 1 { rg_int(ir_b[i]); } else { lw_reg(ir_b[i]); }
        rg_put(10);
        rg_text("cset ");
        lw_reg(ir_d[i]);
        rg_text(", ");
        rg_text(lw_cc(ir_k[i], 0));
        rg_put(10);
        return true;
    }
    if op == IR_RET {
        return true;                                     // the epilogue follows the last block (a return is a jump to it, below)
    }
    if op == IR_TRAP {
        return true;
    }
    return false;
}

// the function that was lifted goes to regs_buf as text; the frame is as large as the stack cells need (the head and the epilogue say it)
// the hint line for the register pass: the old hints and the stack cells (plain 8-byte values)
void lw_hint() {
    i64 hl = 0;
    if lf_hint_n > 0 {
        while hl < lf_hint_n {
            rg_put(lf_hint_text[hl]);
            hl += 1;
        }
    } else {
        rg_text(";H");
    }
    i64 ci = 0;
    while ci < lw_ncells {
        rg_text(" ");
        rg_int(lw_cells[ci]);
        rg_text(":8:1");
        ci += 1;
    }
    rg_put(10);
}

// Loop rotation at the end: a jump back to a small test block (a few instructions that end in a conditional branch) is written as a copy of that
// test: the loop then costs one branch a turn (the test at the bottom jumps to the body) instead of a jump and a branch. The copy does exactly
// what jumping to the test and running it does, so nothing else has to change; -norotate switches it off.
i64^ lw_rotdec;
i64 lw_rotn;
i64^ lw_back;             // 1: a block that a jump from a block written after it (or from itself) goes to: the head of a loop

bool lw_rot_ok(i64 b, i64 h) {
    if opt_rotate != 1 || ir_opt == 0 || h == b || h < 0 || h >= ir_nb { return false; }
    if op_po[h] < 0 || lw_pos[h] < 0 || lw_pos[b] < 0 || lw_pos[h] > lw_pos[b] { return false; }
    i64 t = ir_be[h] - 1;
    if t < ir_bs[h] || ir_op[t] != IR_BR { return false; }
    if ir_t1[t] < 0 || ir_t2[t] < 0 { return false; }
    i64 n = 0;
    i64 k = ir_bs[h];
    while k < t {
        i64 op = ir_op[k];
        if op != IR_NOP {
            if op == IR_CALL || op == IR_CALLIND || op == IR_SYSCALL || op == IR_PARAM || op == IR_JMP || op == IR_BR || op == IR_FBR || op == IR_RET || op == IR_TRAP || op == IR_LCALL || op == IR_ADDR_BLOCK { return false; }
            n += 1;
            if n > 4 { return false; }
        }
        k += 1;
    }
    if lw_rotdec[b] == 0 {
        lw_rotn += 1;
        lw_rotdec[b] = 1;
        if opt_rotmax >= 0 && lw_rotn > opt_rotmax { lw_rotdec[b] = 2; }
    }
    return lw_rotdec[b] == 1;
}

bool lw_dup_test(i64 h, i64 b) {
    i64 k = ir_bs[h];
    lw_scan(h);
    while k < ir_be[h] {
        lw_cur = k;
        if !lw_instr(k, b) { return false; }
        if lw_ovf == 1 { if (ir_opt & 4194304) != 0 { write_err("lw: ovf\n"); } return false; }
        k += 1;
    }
    return true;
}

bool lw_function() {
    lw_ovf = 0;
    i64 zk = 0;
    while zk < ir_n { lw_skipf[zk] = 0; zk += 1; }          // the flags of the function before are gone
    lw_tmp_i = 0;                // the choice of x15 / x16 must not depend on the functions lowered before (the cache of the back end)
    // the deepest stack cell
    lw_maxq = 0;
    i64 i = 0;
    while i < ir_n {
        if (ir_op[i] == IR_LOAD || ir_op[i] == IR_STORE) && ir_a[i] == 30 && ir_k[i] < 0 {
            i64 q = 0 - ir_k[i];
            if q > lw_maxq { lw_maxq = q; }
        }
        i += 1;
    }
    i64 nframe = (lf_frame + lw_maxq + 15) / 16 * 16;     // sp stays a multiple of 16
    // the head: the name, the frame size, the saves of x29 / x30
    char hn[64];
    i64 c = 0;
    while pt_txt[c] != 0 && c < 62 {
        hn[c] = pt_txt[c];
        c += 1;
    }
    hn[c] = 0;
    rg_text(@hn);
    rg_put(10);
    rg_text("sub sp, sp, #");
    i64 nn = nframe;
    char dd[8];
    i64 dk = 0;
    while dk < 7 {
        dd[6 - dk] = '0' + nn % 10;
        nn = nn / 10;
        dk += 1;
    }
    dk = 0;
    while dk < 7 {
        rg_put(dd[dk]);
        dk += 1;
    }
    rg_put(10);
    rg_text("str x29, [sp, #0]\nstr x30, [sp, #8]\nadd x29, sp, #0\n");
    // blocks
    i64 epi_label = new_label();
    i64 b = 0;
    while b < ir_nb {
        lw_lab[b] = new_label();
        b += 1;
    }
    lw_ncells = 0;
    i = 0;
    while i < ir_n {
        if (ir_op[i] == IR_LOAD || ir_op[i] == IR_STORE) && ir_a[i] == 30 && ir_k[i] < 0 { lw_note_cell(lf_frame + lw_maxq + ir_k[i]); }
        i += 1;
    }
    lw_rotn = 0;
    if ir_opt != 0 { op_webs(); }
    if !vr_run() { if (ir_opt & 4194304) != 0 { write_err("lw: vr_run failed\n"); } return false; }
    lw_layout();
    // the blocks that a jump goes to get a label; the others do not
    b = 0;
    while b < ir_nb {
        lw_need[b] = 0;
        lw_back[b] = 0;
        lw_rotdec[b] = 0;
        b += 1;
    }
    b = 0;
    while b < ir_nb {
        if ir_opt == 0 || op_po[b] >= 0 || b == ir_lastb {
            i64 tm = ir_be[b] - 1;
            i64 tk = ir_op[tm];
            i64 nx = lw_next(b);
            if tk == IR_JMP && lw_rot_ok(b, ir_t1[tm]) {
                i64 ht = ir_be[ir_t1[tm]] - 1;
                lw_need[ir_t1[ht]] = 1;
                lw_need[ir_t2[ht]] = 1;
                if lw_pos[ir_t1[ht]] >= 0 && lw_pos[ir_t1[ht]] <= lw_pos[b] { lw_back[ir_t1[ht]] = 1; }
                if lw_pos[ir_t2[ht]] >= 0 && lw_pos[ir_t2[ht]] <= lw_pos[b] { lw_back[ir_t2[ht]] = 1; }
            } else if tk == IR_JMP && ir_t1[tm] != nx {
                lw_need[ir_t1[tm]] = 1;
                if lw_pos[ir_t1[tm]] >= 0 && lw_pos[ir_t1[tm]] <= lw_pos[b] { lw_back[ir_t1[tm]] = 1; }
            }
            if tk == IR_BR || tk == IR_FBR {
                if lw_pos[ir_t1[tm]] >= 0 && lw_pos[ir_t1[tm]] <= lw_pos[b] { lw_back[ir_t1[tm]] = 1; }
                if lw_pos[ir_t2[tm]] >= 0 && lw_pos[ir_t2[tm]] <= lw_pos[b] { lw_back[ir_t2[tm]] = 1; }
            }
            if tk == IR_BR || tk == IR_FBR {
                if ir_t1[tm] == nx && ir_t2[tm] != nx { lw_need[ir_t2[tm]] = 1; }
                else {
                    lw_need[ir_t1[tm]] = 1;
                    if ir_t2[tm] != nx { lw_need[ir_t2[tm]] = 1; }
                }
            }
        }
        b += 1;
    }
    i64 ord = 0;
    while ord < lw_nord {
        b = lw_ord[ord];
        ord += 1;
        if b == ir_lastb && lf_epi_line < 0 { lw_hint(); }
        if lw_back[b] == 1 && opt_loopalign == 1 && ir_opt != 0 { rg_text(".align 16\n"); }
        if lw_need[b] == 1 || ir_opt == 0 || (ir_opt & 1024) != 0 {
            rg_text("L");
            rg_int(lw_lab[b]);
            rg_text(":\n");
        }
        i64 k = ir_bs[b];
        lw_scan(b);
        while k < ir_be[b] {
            lw_cur = k;
            if lw_fuse_fma(k, b) {
                k += 2;
                continue;
            }
            if lw_fuse(k, b) {
                k += 2;
                continue;
            }
            if ir_op[k] == IR_JMP && k == ir_be[b] - 1 && lw_rot_ok(b, ir_t1[k]) {
                if !lw_dup_test(ir_t1[k], b) { return false; }
                k += 1;
                continue;
            }
            if !lw_instr(k, b) { if (ir_opt & 4194304) != 0 { write_err("lw: instr "); write_err_int(ir_op[k]); write_err("\n"); } return false; }
            if lw_ovf == 1 { if (ir_opt & 4194304) != 0 { write_err("lw: ovf in block "); write_err_int(b); write_err("\n"); } return false; }
            if ir_op[k] == IR_RET && b != ir_lastb {
                rg_text("b L");
                rg_int(epi_label);
                rg_put(10);
            }
            k += 1;
        }
    }
    if lw_ovf == 1 { return false; }
    if lf_epi_line >= 0 { lw_hint(); }
    // the epilogue
    if lf_epi_line >= 0 {
        rg_text("L");
        rg_int(epi_label);
        rg_text(":\nldr x29, [sp, #0]\nldr x30, [sp, #8]\nadd sp, sp, #");
        dk = 0;
        nn = nframe;
        while dk < 7 {
            dd[6 - dk] = '0' + nn % 10;
            nn = nn / 10;
            dk += 1;
        }
        dk = 0;
        while dk < 7 {
            rg_put(dd[dk]);
            dk += 1;
        }
        rg_text("\nret\n");
    }
    return true;
}

// the cell was used: remember its offset for the hint line
void lw_note_cell(i64 off) {
    i64 i = 0;
    while i < lw_ncells {
        if lw_cells[i] == off { return; }
        i += 1;
    }
    if lw_ncells < 512 {
        lw_cells[lw_ncells] = off;
        lw_ncells += 1;
    }
}

// ---------------------------------------------------------------------------------------------- the driver

i64 ir_max = 1000000;             // -irmax N: only the first N functions that can be lifted are lowered again (to find a fault)
i64 ir_min;                       // -irmin N: not the first N
char^ ir_stat_fn;

void ir_say(char^ a, char^ b, char^ c) {
    write_err(a);
    write_err(b);
    write_err(c);
    write_err("\n");
}

// the passes that every function gets (the same for the functions that are kept for inlining and the others)
void ir_passes_basic() {
    i64 cf0 = cf_changes;
    if (ir_opt & 4) != 0 && opt_nullchk == 1 {
        op_nullchk();
        if nc_changes > 0 { op_clean_run(); }
    }
    if (ir_opt & 4096) != 0 { op_copy_inline(); }
    if (ir_opt & 128) != 0 { op_thread(); }
    op_merge_blocks();
    if (ir_opt & 32768) != 0 {
        i64 dt0 = dt_changes;
        op_dead_temps();
        if dt_changes != dt0 && (ir_opt & 4) != 0 { op_clean_run(); }
        op_sroa();
        // the loads through the addresses are loads of the frame now: the stores of the addresses into the cells have no reader
        i64 dt1 = dt_changes;
        op_dead_temps();
        if dt_changes != dt1 {
            if (ir_opt & 4) != 0 { op_clean_run(); }
            op_sroa();
        }
    }
    if (ir_opt & 8) != 0 && (ir_opt & 70368744177664) == 0 { op_slotconst(); }
    if (ir_opt & 8) != 0 { op_cse_run(); }
    if (ir_opt & 8) != 0 { op_cell_fwd(); }
    if (ir_opt & 8) != 0 { op_vfwd(); }
    if (ir_opt & 8) != 0 {
        // a cell that holds a number makes the next numbers known (a size, a class, an address): again until nothing changes
        i64 ccr = 0;
        while ccr < 5 {
            i64 cc0 = cc_changes;
            op_const_cells();
            if cc_changes == cc0 { break; }
            if (ir_opt & 4) != 0 { op_clean_run(); }
            ccr += 1;
        }
    }
    if (ir_opt & 8) != 0 { op_dead_cells(); }
    if (ir_opt & 4) != 0 { op_clean_run(); }
    if (ir_opt & 32768) != 0 && (ir_opt & 16777216) == 0 && cf_changes != cf0 {
        // stack cells went away: struct temporaries that were passed through them may be plain words now
        op_dead_temps();
        if (ir_opt & 4) != 0 { op_clean_run(); }
        op_sroa();
        if (ir_opt & 8) != 0 { op_cse_run(); }
        if (ir_opt & 8) != 0 { op_dead_cells(); }
        if (ir_opt & 4) != 0 { op_clean_run(); }
    }
    if (ir_opt & 32768) != 0 && (ir_opt & 16777216) == 0 && (ir_opt & 2147483648) == 0 && (ir_opt & 2199023255552) == 0 {      // -irdbg 2199023255552: not
        // the cells and slots that went dead only now (a pointer that was passed through a cell, then through a slot) free the next ones: until nothing changes
        i64 fx = 0;
        while fx < 4 {
            i64 fc0 = dc_changes + dt_changes;
            op_dead_cells();
            op_dead_temps();
            if fx > 0 && dc_changes + dt_changes == fc0 { break; }
            if (ir_opt & 4) != 0 { op_clean_run(); }
            op_sroa();
            if (ir_opt & 8) != 0 { op_cse_run(); }
            if (ir_opt & 4) != 0 { op_clean_run(); }
            fx += 1;
        }
    }
    if (ir_opt & 67108864) != 0 {
        op_range_run();
        if rn_changes > 0 && (ir_opt & 4) != 0 { op_clean_run(); }
    }
    if (ir_opt & 134217728) != 0 { op_counted_loops(); }
    if (ir_opt & 128) != 0 { op_thread(); }
    if (ir_opt & 32) != 0 {
        i64 fs0 = fs_changes;
        op_fslots();
        if fs_changes != fs0 && (ir_opt & 4) != 0 { op_clean_run(); }
        op_bits_run();
    }
}

// lift the small functions first and keep them, so that the calls to them can be replaced by their bodies
void ir_collect() {
    is_count = 0;
    is_ti = 0; is_tb = 0; is_ta = 0; is_tn = 0; is_th = 0; is_tv = 0;
    i64 i = 0;
    while i < out_len {
        i64 en = rg_end(i);
        if rg_is_func(i) {
            i64 p = i;
            bool done = false;
            bool seen_epi = false;
            bool seen_exit = false;
            bool is_main = rg_has(i, "main:\n");
            i64 cnt = 0;
            while p < out_len && !done {
                i64 pe = rg_end(p);
                if p != i && rg_is_func(p) { break; }
                cnt += 1;
                if rg_has(p, "ldr x29, [sp, #0]") { seen_epi = true; }
                if seen_epi && rg_has(p, "ret\n") { done = true; }
                if is_main && rg_has(p, "mov x8, 94\n") { seen_exit = true; }
                if is_main && seen_exit && rg_has(p, "svc 0\n") { done = true; }
                p = pe + 1;
            }
            if done && !is_main && cnt < 160 {
                i64 nl = 0;
                while i + nl < en - 1 && nl < 120 {
                    ir_stat_fn[nl] = out_buf[i + nl];
                    nl += 1;
                }
                ir_stat_fn[nl] = 0;
                if lf_load(i, p) {
                    if lf_function(ir_stat_fn) == 1 {
                        ir_passes_basic();
                        is_save(ir_stat_fn);
                    }
                }
            }
            if p == i { p = en + 1; }
            i = p;
        } else {
            i = en + 1;
        }
    }
    if (ir_opt & 16384) != 0 {
        write_err("kept for inlining: ");
        write_err_int(is_count);
        write_err("\n");
        i64 f = 0;
        while f < is_count {
            write_err("    ");
            write_err(is_fname + f * 64);
            write_err("  ");
            write_err_int(is_size[f]);
            write_err("\n");
            f += 1;
        }
    }
}

// the passes on the IR of one function (the lifted code is in the ir_ arrays); op_changed says whether the text has to be made again
i64^ rp_h;
i64^ rp_a;
i64 rp_pass;

void rp_stage(i64 k) {
    if x_repeat != 1 { return; }
    rp_h[k] = ir_text_hash();
}

// does the function read the header of a heap array ([ptr + 16])? (the vectoriser and the array hoist expect its loads where they are)
bool lf_has_heap() {
    i64 i = 0;
    while i < ir_n {
        if ir_op[i] == IR_LOAD && ir_a[i] != 30 && ir_w[i] == 8 && ir_k[i] == 16 && ir_bi[i] == 0 { return true; }
        i += 1;
    }
    return false;
}

void ir_pipeline(char^ name_) {
    if ir_off != 0 { ir_opt = ir_opt xor (ir_opt & ir_off); ir_off = 0; }          // -iroff N
            i64 h0 = op_hoisted;
            i64 c0 = op_ra_changes;
            i64 vh0 = vn_cellhits;
            i64 cnt0 = 0;
            if (ir_opt & 64) == 0 { cnt0 = op_count(); }
            i64 bt0 = bt_changes;
            i64 ci0 = ci_changes;
            if (ir_opt & 8192) != 0 && is_count > 0 && opt_debug == 0 { op_inline(name_); }
            rp_stage(1);
            ir_passes_basic();
            rp_stage(2);
            i64 lc0 = lc_moved;
            if (ir_opt & 1) != 0 { op_run(); }
            rp_stage(3);
            i64 vz0 = vz_count;
            i64 ss0 = ss_total;
            if (ir_opt & 8388608) == 0 && (ir_opt & 268435456) != 0 && !lf_has_heap() { op_licm_exprs(); }      // the invariant parts of the addresses go into cells before the vectoriser looks (a[(y + 1) * w + x])
            if (ir_opt & 549755813888) != 0 { ir_print(); cos_write(2, ir_pbuf, ir_plen); }      // -irdbg 549755813888: the IR that the vectoriser sees (and again after the cells were promoted)
            if (ir_opt & 268435456) != 0 {
                op_vectorize();
                rp_stage(4);
                op_arrhoist();
                if (ir_opt & 1073741824) != 0 { op_ssr(); }
                rp_stage(5);
                if vz_count != vz0 || ss_total != ss0 {
                    // the addresses of the vector body were computed once for each access: value numbering and cleaning again
                    if (ir_opt & 8) != 0 { op_cse_run(); }
                    if (ir_opt & 8) != 0 { op_cell_fwd(); }
                    if (ir_opt & 8) != 0 { op_vfwd(); }
                    if (ir_opt & 8) != 0 { op_dead_cells(); }
                    if (ir_opt & 4) != 0 { op_clean_run(); }
                    if (ir_opt & 8) != 0 { op_cse_run(); }
                    if (ir_opt & 4) != 0 { op_clean_run(); }
                }
            }
            if (ir_opt & 8388608) == 0 { op_licm_exprs(); }
            if (ir_opt & 8) != 0 && (ir_opt & 18014398509481984) == 0 {
                i64 mf0 = mf_changes;
                op_memfwd();
                if mf_changes != mf0 && (ir_opt & 4) != 0 { op_clean_run(); }
            }
            // the cells of a block are kept in registers after the loops were looked at (a counter that is a copy is no counter for the vectoriser)
            if (ir_opt & 8) != 0 {
                i64 cp0 = cp_changes;
                op_cell_promote();
                if cp_changes != cp0 {
                    op_dead_cells();
                    if (ir_opt & 4) != 0 { op_clean_run(); }
                }
            }
            if (ir_opt & 549755813888) != 0 { ir_print(); cos_write(2, ir_pbuf, ir_plen); }      // -irdbg 549755813888: the IR after the cells were promoted
            if (ir_opt & 8) != 0 && (ir_opt & 281474976710656) == 0 {
                // floats that went through a whole number register for no reason (jc_opt.j op_f32fwd): after the copies and the nops were cleaned
                i64 ff0 = ff_changes;
                op_f32fwd();
                if ff_changes != ff0 && (ir_opt & 4) != 0 { op_clean_run(); }
            }
            rp_stage(6);
            if (ir_opt & 2) != 0 { op_ra_run(); }
            rp_stage(7);
            if op_hoisted == h0 && op_ra_changes == c0 && (vn_cellhits == vh0 || (ir_opt & 64) != 0 || op_count() >= cnt0) && bt_changes == bt0 && ci_changes == ci0 && lc_moved == lc0 && vz_count == vz0 && ss_total == ss0 && (ir_opt & 64) == 0 { op_changed = 0; }
}

// -xrepeat: the passes are run a second time on the same function; if the result is not the same, a pass remembers something from the
// functions it saw before (this is what makes the result of a function depend on the others; docs/design/16-separate-compilation.md)
i64 ir_text_hash() {
    ir_print();
    i64 h = 1469598103934665603;
    i64 k = 0;
    while k < ir_plen {
        h = (h xor ir_pbuf[k]) * 1099511628211;
        k += 1;
    }
    return h;
}

void ir_repeat_check(i64 i, i64 p) {
    i64 h1 = ir_text_hash();
    i64 sk = 0;
    while sk < 16 { rp_a[sk] = rp_h[sk]; sk += 1; }
    if lf_load(i, p) {
        if lf_function(ir_stat_fn) == 1 {
            ir_pipeline(ir_stat_fn);
            i64 h2 = ir_text_hash();
            if h1 != h2 {
                write_err("repeat: the passes give another result the second time: ");
                write_err(ir_stat_fn);
                write_err("  first different stage: ");
                i64 st = 1;
                while st < 8 && rp_a[st] == rp_h[st] { st += 1; }
                write_err_int(st);
                write_err("\n");
            }
        }
    }
}

// every function that can be lifted is lifted (and lowered again in mode 2)
void ir_run() {
    regs_len = 0;
    lf_lifted = 0;
    lf_failed = 0;
    if (ir_opt & 8192) != 0 && opt_debug == 0 && ir_mode == 2 && inl_off == 0 { ir_collect(); }
    if cc_dir != null { cc_cut(); }
    par_pass(0);                                             // the loop over the functions, on many cores when the program is big (jc_par.j)
}

void ir_run_loop() {
    i64 i = 0;
    while i < out_len {
        i64 en = rg_end(i);
        if par_open >= 0 && !rg_is_func(i) { par_close_open(); }
        if (x_target == 32 || x_target == 64) && !rg_is_func(i) && rg_is_naked(i) {
            // a naked function (the low level of the language): lifted with no frame
            i64 pn = en + 1;
            while pn < out_len {
                if rg_has(pn, ".align") || rg_is_func(pn) || rg_is_naked(pn) { break; }
                pn = rg_end(pn) + 1;
            }
            i64 nn2 = 0;
            while i + nn2 < en - 1 && nn2 < 120 {
                ir_stat_fn[nn2] = out_buf[i + nn2];
                nn2 += 1;
            }
            ir_stat_fn[nn2] = 0;
            if lf_load(i, pn) && lf_function(ir_stat_fn) == 1 {
                if x_target == 32 { a32_function(); } else if x_rv == 1 { rv_function(); } else { x64_function(); }
            } else {
                if x_target == 32 { a32_unlifted(ir_stat_fn, lf_why); } else { x64g_unlifted(ir_stat_fn, lf_why); }
            }
            i = pn;
            continue;
        }
        if rg_is_func(i) {
            bool par_skip = par_skip_function();
            // the end of the function: the epilogue (ret) or, in main, the exit call
            i64 p = i;
            bool done = false;
            bool seen_epi = false;
            bool seen_exit = false;
            bool is_main = rg_has(i, "main:\n");
            i64 cnt = 0;
            while p < out_len && !done {
                i64 pe = rg_end(p);
                if p != i && rg_is_func(p) { break; }
                cnt += 1;
                if rg_has(p, "ldr x29, [sp, #0]") { seen_epi = true; }
                if seen_epi && rg_has(p, "ret\n") { done = true; }
                if is_main && rg_has(p, "mov x8, 94\n") { seen_exit = true; }
                if is_main && seen_exit && rg_has(p, "svc 0\n") { done = true; }
                p = pe + 1;
            }
            // the name
            i64 nl = 0;
            while i + nl < en - 1 && nl < 120 {
                ir_stat_fn[nl] = out_buf[i + nl];
                nl += 1;
            }
            ir_stat_fn[nl] = 0;
            bool ok = false;
            if done && cnt < 60000 && !par_skip {
                if lf_load(i, p) {
                    if lf_function(ir_stat_fn) == 1 {
                        ok = true;
                    } else {
                        lf_failed += 1;
                        if ir_mode == 1 { ir_say("not lifted: ", ir_stat_fn, ""); ir_say("    ", lf_why, ""); }
                    }
                } else {
                    lf_failed += 1;
                    if ir_mode == 1 { ir_say("not lifted: ", ir_stat_fn, ""); ir_say("    ", "a line is too long", ""); }
                }
            }
            if ok && (x_target == 32 || x_target == 64) {
                lf_lifted += 1;
                // the passes do not know the atomic operations and the local calls of the ARM32 target: such a function is left as it is
                bool a32_plain = true;
                i64 a32i = 0;
                while a32i < ir_n {
                    i64 a32o = ir_op[a32i];
                    if a32o == IR_RAW || a32o == IR_ATOMIC || a32o == IR_LCALL || a32o == IR_LRET || a32o == IR_LENTRY || a32o == IR_ADDR_BLOCK { a32_plain = false; }
                    if a32o == IR_CALL && str_eq(ir_name + ir_k[a32i] * 64, "__Mt__run") { a32_plain = false; }          // the frame is shared with the threads of the loop
                    a32i += 1;
                }
                if ir_opt > 0 && a32_plain && lf_lifted > ir_min && lf_lifted <= ir_max {
                    if x_target == 64 { pm_why = 0; op_promote(); if pm_fn_n == pm_fn_max && pm_nprom > 0 { write_err("promote debug: function "); write_err(ir_stat_fn); write_err("\n"); } }
                    ir_pipeline(ir_stat_fn);
                    if ir_max < 1000000 && ir_max == lf_lifted { ir_say("passes on ", ir_stat_fn, ""); }
                }
                if (ir_opt & 2097152) != 0 {
                    ir_print();
                    cos_write(2, ir_pbuf, ir_plen);
                }
                if x_target == 32 { a32_function(); } else if x_rv == 1 { rv_function(); } else { x64_function(); }
                i = p;
                continue;
            }
            if x_target == 32 {
                // the function cannot be lifted to the IR: it is known, not made (said when something that is made calls it)
                if done { a32_unlifted(ir_stat_fn, lf_why); } else { a32_unlifted(ir_stat_fn, "its end was not found"); }
            }
            if x_target == 64 {
                if done { x64g_unlifted(ir_stat_fn, lf_why); } else { x64g_unlifted(ir_stat_fn, "its end was not found"); }
            }
            if ok {
                lf_lifted += 1;
                op_changed = 1;
                if ir_mode == 1 { op_webs(); }
                if ir_opt > 0 {
                    ir_pipeline(ir_stat_fn);
                    if x_repeat == 1 { ir_repeat_check(i, p); }
                }
                if ir_mode == 3 || (ir_opt & 2097152) != 0 {
                    ir_print();
                    cos_write(2, ir_pbuf, ir_plen);
                }
                if ir_mode == 2 && op_changed == 1 && lf_lifted > ir_min && lf_lifted <= ir_max {
                    if ir_max < 1000000 { ir_say("lowering ", ir_stat_fn, ""); }
                    i64 mark = regs_len;
                    if lw_function() {
                        i = p;
                        continue;
                    }
                    regs_len = mark;
                    lf_failed += 1;
                }
            }
            // as it was
            i64 q = i;
            while q < p {
                i64 qe = rg_end(q);
                rg_copy(q, qe);
                q = qe + 1;
            }
            if p == i {
                rg_copy(i, en);
                p = en + 1;
            }
            i = p;
        } else {
            rg_copy(i, en);
            i = en + 1;
        }
    }
    if ir_mode == 1 {
        write_err("functions lifted: ");
        write_err_int(lf_lifted);
        write_err(", not lifted: ");
        write_err_int(lf_failed);
        write_err("\n");
        write_err("definitions of machine registers: ");
        write_err_int(op_tot_defs);
        write_err(", webs: ");
        write_err_int(op_tot_webs);
        write_err("\n");
    }
    if ir_mode == 2 || ir_mode == 3 {
        i64 t = 0;
        while t < regs_len {
            out_buf[t] = regs_buf[t];
            t += 1;
        }
        out_len = regs_len;
    }
}

// the tables of this file (made by tools/tables_to_reserve.py; a program that imports only this file calls it itself)
void tables_init_jc_lift() {
    lf_why = (char^)tbl_get((100) * 1);
    lf_blab = (i64^)tbl_get((8192) * 8);
    lf_blk = (i64^)tbl_get((8192) * 8);
    lf_leader = (i64^)tbl_get((65536) * 8);
    lf_depth_at = (i64^)tbl_get((IR_MAXB) * 8);
    lf_args = (i64^)tbl_get((128) * 8);
    lf_isent = (i64^)tbl_get((IR_MAXB) * 8);
    lf_epi_text = (char^)tbl_get((1024) * 1);
    lf_head_text = (char^)tbl_get((512) * 1);
    lf_qv = (i64^)tbl_get((32) * 8);
    lf_xargs = (i64^)tbl_get((128) * 8);
    lw_lab = (i64^)tbl_get((IR_MAXB) * 8);
    lw_tmp_reg = (i64^)tbl_get((IR_MAXV) * 8);
    lw_need = (i64^)tbl_get((IR_MAXB) * 8);
    lw_cells = (i64^)tbl_get((512) * 8);
    lw_last = (i64^)tbl_get((IR_MAXV) * 8);
    lw_occ = (i64^)tbl_get((64) * 8);
    lw_ord = (i64^)tbl_get((IR_MAXB) * 8);
    lw_pos = (i64^)tbl_get((IR_MAXB) * 8);
    lw_seen = (i64^)tbl_get((IR_MAXB) * 8);
    lw_stack = (i64^)tbl_get((256) * 8);
    lw_skipf = (char^)tbl_get((IR_MAXI) * 1);
    lw_rotdec = (i64^)tbl_get((IR_MAXB) * 8);
    lw_back = (i64^)tbl_get((IR_MAXB) * 8);
    ir_stat_fn = (char^)tbl_get((128) * 1);
    rp_h = (i64^)tbl_get((16) * 8);
    rp_a = (i64^)tbl_get((16) * 8);
}
