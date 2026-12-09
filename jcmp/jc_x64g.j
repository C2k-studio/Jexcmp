// jc_x64g.j -- the x86-64 back end (design 41, step X2): the function in the IR (ir_*) becomes x86-64 code.
//
// The first form is the plainest one: no register allocation. Every virtual register has a cell on the stack; an instruction loads its
// operands into rax / rcx / rdx, works, and stores the result. (ARM32 began the same way, jc_a32.j.) The frame of a function, from rsp up:
//     [0 .. outb)            the arguments of the calls that the function makes (8 bytes each)
//     [outb .. vbase)        the frame of the lifted function (lf_frame bytes, and maxq for the negative offsets): the register v30 is its address
//     [vbase .. total)       the cells of the virtual registers
//     [total]                the return address; the arguments of the function are at [total + 8 + 8 * k]
// A call puts the arguments at [rsp + 8 * k] and uses `call`; the result is in rax. rsp is 16 bytes aligned at the call (total = 16 n + 8).
// The global area is at the fixed address X64G_GLOBAL (a segment of the file with no content, zero at the start): v29 is its address.
// A system call is `syscall` with the number of the x86-64 table (x64g_sysno: the numbers of the ARM64 table, in which the runtime is written,
// are translated); the arguments rdi rsi rdx r10 r8 r9.

#import "jc_x64"
#import "jc_x64sys"

#define X64G_GLOBAL 268435456
#define X64G_MAXF 4096
#define X64G_MAXC 65536
#define X64G_MAXJ 16384

char x64g_fname[262144];          // 64 bytes for each function
i64 x64g_foff[X64G_MAXF];         // where its code starts (x64_pos)
i64 x64g_fok[X64G_MAXF];          // 1: made, 0: not made
char x64g_fwhy[524288];           // 128 bytes: why not
i64 x64g_nf;
char x64g_thn[4096];                // the routines that run a defer body for the unwinder (names), and the block of each
i64 x64g_thblk[64];
i64 x64g_nth;
i64 x64g_thg;                      // counts all of them (the names)
i64 x64g_cur;

char x64g_cname[4194304];         // the calls and the addresses of functions that wait for their target: 64 bytes for each
i64 x64g_cat[X64G_MAXC];          // the place of the 32-bit number in the code
i64 x64g_cfn[X64G_MAXC];          // the function that holds it
i64 x64g_ckind[X64G_MAXC];        // 0: call (a number relative to the next instruction), 1: the address of a function (lea rip + n)
i64 x64g_nc;

i64 x64g_boff[IR_MAXB];           // where each block starts
i64 x64g_jat[X64G_MAXJ];          // the jumps of this function to patch
i64 x64g_jblk[X64G_MAXJ];
i64 x64g_nj;

i64 x64g_vmap[IR_MAXV];           // the cell of each virtual register (-1: none yet)
i64 x64g_nvc;
i64 x64g_outb;
i64 x64g_vbase;
i64 x64g_total;
i64 x64g_bad;
char x64g_why[128];

void x64g_fail(char^ why) {
    if x64g_bad == 0 { str_copy(@x64g_why, why, 128); }
    x64g_bad = 1;
}

// a function that the lifter could not read: known by name, not made
void x64g_unlifted(char^ name, char^ why) {
    if x64g_nf >= X64G_MAXF { die("the x86-64 back end: too many functions"); }
    str_copy(@x64g_fname + x64g_nf * 64, name, 64);
    x64g_foff[x64g_nf] = x64_pos;
    x64g_fok[x64g_nf] = 0;
    str_copy(@x64g_fwhy + x64g_nf * 128, why, 128);
    x64g_nf += 1;
}

// the cell of a virtual register (rsp + n)
// registers for the most used virtual registers: rbx, rbp, r12, r13, r14 (saved by the function that uses them).
// the counting run counts the uses by x64g_load / x64g_store; a vreg whose cell is used in any other way stays in memory.
i64 x64g_use[IR_MAXV];
i64 x64g_mem[IR_MAXV];
i64 x64g_vreg[IR_MAXV];          // the register of the vreg + 1, 0: in its cell
i64 x64g_weight;                 // what a use counts now (more inside a loop)
i64 x64g_nsave;                  // how many of the five registers this function saves
i64 x64g_saveat;                 // where: an offset from rsp

i64 x64g_saved_reg(i64 k) {
    if k == 0 { return X64_RBX; }
    if k == 1 { return X64_RBP; }
    return 10 + k;                                          // 12, 13, 14
}

i64 x64g_slot(i64 v) {
    if v <= 0 || v >= IR_MAXV { x64g_fail("a virtual register that is out of range"); return x64g_vbase; }
    if x64g_vmap[v] < 0 {
        x64g_vmap[v] = x64g_nvc;
        x64g_nvc += 1;
        if ir_vcls[v] == 2 { x64g_nvc += 1; }
    }
    return x64g_vbase + x64g_vmap[v] * 8;
}

// the cell of v for a use that needs it in memory
i64 x64g_cell(i64 v) {
    if v > 0 && v < IR_MAXV { x64g_mem[v] = 1; }
    return x64g_slot(v);
}

// reg = the virtual register v (a 64-bit whole number)
void x64g_load(i64 reg, i64 v) {
    if v == 0 { x64_mov_ri(4, reg, 0); return; }
    if v == 28 { x64_mov_rr(8, reg, 15); return; }          // v28 (x27) is the block of the thread: it lives in r15 in every function
    if v == 30 {                                             // the register v30 is the address of the frame of the lifted function
        x64_mem_b(X64_RSP, x64g_frame_off(0));
        x64_lea(8, reg);
        return;
    }
    if v > 0 && v < IR_MAXV {
        if x64g_vreg[v] != 0 { x64_mov_rr(8, reg, x64g_vreg[v] - 1); return; }
        x64g_use[v] += x64g_weight;
    }
    x64_mem_b(X64_RSP, x64g_slot(v));
    x64_mov_rm(8, reg);
}

// the virtual register v = reg
void x64g_store(i64 reg, i64 v) {
    if v == 28 { x64_mov_rr(8, 15, reg); return; }
    if v > 0 && v < IR_MAXV {
        if x64g_vreg[v] != 0 { x64_mov_rr(8, x64g_vreg[v] - 1, reg); return; }
        x64g_use[v] += x64g_weight;
    }
    x64_mem_b(X64_RSP, x64g_slot(v));
    x64_mov_mr(8, reg);
}

// reg = the number n (the shortest form)
void x64g_const(i64 reg, i64 n) {
    x64_mov_ri(8, reg, n);
}

// the offset of the byte k of the frame of the lifted function (the register v30 + k): from rsp
// "__x64_defer_N"
void x64g_thname(char^ dst, i64 n) {
    str_copy(dst, "__x64_defer_", 64);
    char dg[12];
    i64 nd = 0;
    i64 m = n;
    if m == 0 { dg[0] = '0'; nd = 1; }
    while m > 0 {
        dg[nd] = '0' + m % 10;
        m = m / 10;
        nd += 1;
    }
    i64 at = 12;
    while nd > 0 {
        nd -= 1;
        dst[at] = dg[nd];
        at += 1;
    }
    dst[at] = 0;
}

i64 x64g_frame_off(i64 k) {
    if k >= 0 { return x64g_outb + k; }
    return x64g_vbase + k;
}

// the condition codes of the IR (jc_ir.j) as the codes of x86-64
i64 x64g_cc(i64 cc) {
    if cc == IR_EQ { return X64_E; }
    if cc == IR_NE { return X64_NE; }
    if cc == IR_LT { return 12; }
    if cc == IR_LE { return 14; }
    if cc == IR_GT { return 15; }
    if cc == IR_GE { return 13; }
    if cc == IR_ULT { return X64_B; }
    if cc == IR_ULE { return X64_BE; }
    if cc == IR_UGT { return X64_A; }
    return X64_AE;
}

// cmp rax, (b or the number); the condition code of the result
void x64g_compare(i64 a, i64 b, i64 bi) {
    x64g_load(X64_RAX, a);
    if bi == 1 {
        if x64_fits32(b) { x64_alu_ri(7, 8, X64_RAX, b); }
        else { x64g_const(X64_RCX, b); x64_alu_rr(7, 8, X64_RAX, X64_RCX); }
    } else {
        x64g_load(X64_RCX, b);
        x64_alu_rr(7, 8, X64_RAX, X64_RCX);
    }
}

// a jump to the block t with the condition cc (-1: always); the place is filled in at the end of the function
void x64g_jump(i64 cc, i64 t) {
    if x64g_nj >= X64G_MAXJ { x64g_fail("too many jumps in one function"); return; }
    if cc < 0 { x64g_jat[x64g_nj] = x64_jmp32(); } else { x64g_jat[x64g_nj] = x64_jcc32(cc); }
    x64g_jblk[x64g_nj] = t;
    x64g_nj += 1;
}

// a call (kind 0) or the address of a function (kind 1) of the function that is named: the number is written at the end
void x64g_ref(char^ name, i64 at, i64 kind) {
    if x64g_nc >= X64G_MAXC { die("the x86-64 back end: too many calls"); }
    str_copy(@x64g_cname + x64g_nc * 64, name, 64);
    x64g_cat[x64g_nc] = at;
    x64g_cfn[x64g_nc] = x64g_cur;
    x64g_ckind[x64g_nc] = kind;
    x64g_nc += 1;
}

void x64g_epilogue() {
    i64 s = 0;
    while s < x64g_nsave {
        x64_mem_b(X64_RSP, x64g_saveat + 8 * s);
        x64_mov_rm(8, x64g_saved_reg(s));
        s += 1;
    }
    x64_alu_ri(0, 8, X64_RSP, x64g_total);                  // add rsp, total
    x64_ret();
}

// the register that holds the address a + k of a load or a store (rcx); the displacement
i64 x64g_addr_reg(i64 a, i64 k) {
    x64g_load(X64_RCX, a);
    return X64_RCX;
}

// the instructions for the atomic operations (a memory operand is built first with x64_mem_b)
void x64g_cmpxchg_m(i64 reg) { x64_b(0xF0); x64_rex_m(1, reg, false); x64_b(0x0F); x64_b(0xB1); x64_modrm_mem(reg); }       // lock cmpxchg [mem], reg
void x64g_xadd_m(i64 reg) { x64_b(0xF0); x64_rex_m(1, reg, false); x64_b(0x0F); x64_b(0xC1); x64_modrm_mem(reg); }          // lock xadd [mem], reg
void x64g_xchg_m(i64 reg) { x64_rex_m(1, reg, false); x64_b(0x87); x64_modrm_mem(reg); }                                      // xchg [mem], reg (locked by itself)
void x64g_mfence() { x64_b(0x0F); x64_b(0xAE); x64_b(0xF0); }
void x64g_lfence() { x64_b(0x0F); x64_b(0xAE); x64_b(0xE8); }
void x64g_pause() { x64_b(0xF3); x64_b(0x90); }
void x64g_prefetch_m() { x64_rex_m(0, 1, false); x64_b(0x0F); x64_b(0x18); x64_modrm_mem(1); }          // prefetcht0 [mem]
void x64g_rdtsc() { x64_b(0x0F); x64_b(0x31); }

bool x64g_instr(i64 i, i64 b) {
    i64 op = ir_op[i];
    i64 d = ir_d[i];
    if op == IR_NOP { return true; }
    if op == IR_VLANE {
        // the lane of a vector that is in its cell: a load of 8 or 4 bytes at the byte k of the cell
        i64 lc = x64g_cell(ir_a[i]) + ir_k[i];
        x64_mem_b(X64_RSP, lc);
        if ir_w[i] == 8 { x64_mov_rm(8, X64_RAX); }
        else if ir_w[i] < 0 { x64_movsx_rm(8, X64_RAX, 4); }
        else { x64_mov_rm(4, X64_RAX); }
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_VINS {
        if ir_a[i] != d {
            x64_mem_b(X64_RSP, x64g_cell(ir_a[i]));
            x64_sse_rm(0xF3, 0x6F, 0, 0);
            x64_mem_b(X64_RSP, x64g_cell(d));
            x64_sse_rm(0xF3, 0x7F, 0, 0);
        }
        x64g_load(X64_RAX, ir_b[i]);
        x64_mem_b(X64_RSP, x64g_cell(d) + ir_k[i]);
        if ir_w[i] == 8 { x64_mov_mr(8, X64_RAX); } else { x64_mov_mr(4, X64_RAX); }
        return true;
    }
    if (op == IR_LOAD || op == IR_STORE) && ir_w[i] == 16 {
        // a vector of 16 bytes: movdqu through xmm0; the cell of a vector has 16 bytes
        i64 vk = ir_k[i];
        if op == IR_STORE {
            x64_mem_b(X64_RSP, x64g_cell(ir_b[i]));
            x64_sse_rm(0xF3, 0x6F, 0, 0);                 // movdqu xmm0, [cell]
        }
        if ir_a[i] == 30 {
            x64_mem_b(X64_RSP, x64g_frame_off(vk));
        } else {
            x64g_load(X64_RCX, ir_a[i]);
            x64_mem_b(X64_RCX, vk);
        }
        if op == IR_LOAD {
            x64_sse_rm(0xF3, 0x6F, 0, 0);                 // movdqu xmm0, [address]
            x64_mem_b(X64_RSP, x64g_cell(d));
            x64_sse_rm(0xF3, 0x7F, 0, 0);                 // movdqu [cell], xmm0
        } else {
            x64_sse_rm(0xF3, 0x7F, 0, 0);                 // movdqu [address], xmm0
        }
        return true;
    }
    if op == IR_COPY && d > 0 && ir_vcls[d] == 2 {
        x64_mem_b(X64_RSP, x64g_cell(ir_a[i]));
        x64_sse_rm(0xF3, 0x6F, 0, 0);
        x64_mem_b(X64_RSP, x64g_cell(d));
        x64_sse_rm(0xF3, 0x7F, 0, 0);
        return true;
    }
    if op == IR_VOP {
        // a vector operation: xmm0 = a, xmm1 = b, xmm0 = xmm0 op xmm1, then the cell of d (ir_w: 1 = 2 lanes of 64 bits, 2 = 4 of 32, 3 = 16 of 8)
        i64 vk = ir_k[i];
        i64 vw = ir_w[i];
        if vk == 10 && (vw == 1 || vw == 2) {
            // ushl: every lane of a is shifted by the signed byte at the start of the same lane of b (left when it is positive, right when negative, 0 for 32 / 64 and more)
            i64 lw = 4;
            if vw == 1 { lw = 8; }
            i64 bits = lw * 8;
            i64 lane = 0;
            while lane < 16 / lw {
                x64_mem_b(X64_RSP, x64g_cell(ir_b[i]) + lane * lw);
                x64_movsx_rm(4, X64_RCX, 1);                                   // ecx = the shift (a signed byte)
                x64_mem_b(X64_RSP, x64g_cell(ir_a[i]) + lane * lw);
                x64_mov_rm(lw, X64_RAX);
                x64_test_rr(4, X64_RCX, X64_RCX);
                i64 jpos = x64_jcc8(X64_NS);
                x64_neg(4, X64_RCX);
                x64_alu_ri(7, 4, X64_RCX, bits);
                i64 jz1 = x64_jcc8(X64_AE);
                x64_shift_cl(5, lw, X64_RAX);                                 // shr
                i64 jd1 = x64_jmp8();
                x64g_here8(jpos);
                x64_alu_ri(7, 4, X64_RCX, bits);
                i64 jz2 = x64_jcc8(X64_AE);
                x64_shift_cl(4, lw, X64_RAX);                                 // shl
                i64 jd2 = x64_jmp8();
                x64g_here8(jz1);
                x64g_here8(jz2);
                x64_mov_ri(4, X64_RAX, 0);
                x64g_here8(jd1);
                x64g_here8(jd2);
                x64_mem_b(X64_RSP, x64g_cell(d) + lane * lw);
                x64_mov_mr(lw, X64_RAX);
                lane += 1;
            }
            return true;
        }
        i64 pre = 0x66;
        i64 oc = 0;
        i64 map = 0;
        bool swap = false;
        if vk == 0 || vk == 1 || vk == 2 || vk == 3 {
            // the floating point lanes: addps/addpd, subps, mulps, divps
            if vw == 2 { pre = 0; }
            if vk == 0 { oc = 0x58; } else if vk == 1 { oc = 0x5C; } else if vk == 2 { oc = 0x59; } else { oc = 0x5E; }
        } else if vk == 4 {
            if vw == 1 { oc = 0xD4; } else if vw == 2 { oc = 0xFE; } else { oc = 0xFC; }
        } else if vk == 5 {
            if vw == 1 { oc = 0xFB; } else if vw == 2 { oc = 0xFA; } else { oc = 0xF8; }
        } else if vk == 7 { oc = 0xDB; }
        else if vk == 8 { oc = 0xEB; }
        else if vk == 9 { oc = 0xEF; }
        else if vk == 6 && vw == 2 { oc = 0x40; map = 0x38; }                          // pmulld
        else if vk == 12 { if vw == 3 { oc = 0x74; } else if vw == 2 { oc = 0x76; } else { oc = 0x29; map = 0x38; } }   // pcmpeqb / pcmpeqd / pcmpeqq
        else if vk == 13 { if vw == 3 { oc = 0x64; } else if vw == 2 { oc = 0x66; } else { oc = 0x37; map = 0x38; } }   // pcmpgtb / pcmpgtd / pcmpgtq
        else if vk == 14 { swap = true; if vw == 3 { oc = 0x64; } else if vw == 2 { oc = 0x66; } else { oc = 0x37; map = 0x38; } }   // a >= b is not (b > a)
        else if vk == 11 { oc = 1; }                                                      // sdot: below
        else { x64g_fail("a vector operation of this kind is not made for x86-64 yet"); return false; }
        x64_mem_b(X64_RSP, x64g_cell(ir_a[i]));
        x64_sse_rm(0xF3, 0x6F, 0, 0);                      // movdqu xmm0, [a]
        x64_mem_b(X64_RSP, x64g_cell(ir_b[i]));
        x64_sse_rm(0xF3, 0x6F, 0, 1);                      // movdqu xmm1, [b]
        if vk == 11 {
            // the dot products of four bytes at a time into 32-bit lanes (signed bytes): widen to 16 bits, multiply and add pairs (pmaddwd), then add the pairs (phaddd)
            x64_sse3_rr(0x66, 0x38, 0x20, 2, 0);           // pmovsxbw xmm2, xmm0 (the low 8 bytes)
            x64_sse3_rr(0x66, 0x38, 0x20, 3, 1);           // pmovsxbw xmm3, xmm1
            x64_sse_rr(0x66, 0xF5, 0, 2, 3);               // pmaddwd xmm2, xmm3: pairs of the bytes 0..7
            x64_sse_rr(0x66, 0x73, 0, 3, 0); x64_b(8);     // psrldq xmm0, 8
            x64_sse_rr(0x66, 0x73, 0, 3, 1); x64_b(8);     // psrldq xmm1, 8
            x64_sse3_rr(0x66, 0x38, 0x20, 4, 0);           // pmovsxbw xmm4, xmm0 (the high 8 bytes)
            x64_sse3_rr(0x66, 0x38, 0x20, 5, 1);           // pmovsxbw xmm5, xmm1
            x64_sse_rr(0x66, 0xF5, 0, 4, 5);               // pmaddwd xmm4, xmm5
            x64_sse3_rr(0x66, 0x38, 0x02, 2, 4);           // phaddd xmm2, xmm4
            x64_mem_b(X64_RSP, x64g_cell(d));
            x64_sse_rm(0xF3, 0x7F, 0, 2);                  // movdqu [d], xmm2
            return true;
        }
        if swap {
            x64_sse_rr(pre, oc, 0, 1, 0);                  // xmm1 = (b > a)
            x64_sse_rr(0x66, 0x76, 0, 2, 2);               // pcmpeqd xmm2, xmm2: all ones
            x64_sse_rr(0x66, 0xEF, 0, 1, 2);               // pxor xmm1, xmm2: not
            x64_sse_rr(0x66, 0x6F, 0, 0, 1);               // movdqa xmm0, xmm1
        } else if map != 0 {
            x64_sse3_rr(pre, map, oc, 0, 1);
        } else {
            x64_sse_rr(pre, oc, 0, 0, 1);
        }
        x64_mem_b(X64_RSP, x64g_cell(d));
        x64_sse_rm(0xF3, 0x7F, 0, 0);                      // movdqu [d], xmm0
        return true;
    }
    if op == IR_VDUP {
        // the whole number a in every lane
        x64g_load(X64_RAX, ir_a[i]);
        if ir_w[i] == 1 {
            x64_sse_rr(0x66, 0x6E, 1, 0, X64_RAX);          // movq xmm0, rax
            x64_sse_rr(0x66, 0x6C, 0, 0, 0);                // punpcklqdq xmm0, xmm0
        } else {
            x64_sse_rr(0x66, 0x6E, 0, 0, X64_RAX);          // movd xmm0, eax
            if ir_w[i] != 2 {
                x64_sse_rr(0x66, 0x60, 0, 0, 0);            // punpcklbw
                x64_sse_rr(0x66, 0x61, 0, 0, 0);            // punpcklwd
            }
            x64_sse_rr(0x66, 0x70, 0, 0, 0);                // pshufd xmm0, xmm0, 0
            x64_b(0);
        }
        x64_mem_b(X64_RSP, x64g_cell(d));
        x64_sse_rm(0xF3, 0x7F, 0, 0);
        return true;
    }
    if op == IR_F32IN || op == IR_F32OUT {
        x64g_load(X64_RAX, ir_a[i]);
        x64_mov_rr(4, X64_RAX, X64_RAX);
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_FADD32 || op == IR_FSUB32 || op == IR_FMUL32 || op == IR_FDIV32 {
        // floats live in the cells as 32 bits (the upper half is 0): the scalar instructions with s
        x64_mem_b(X64_RSP, x64g_cell(ir_a[i]));
        x64_sse_rm(0xF3, 0x10, 0, 0);                              // movss xmm0, [a]
        x64_mem_b(X64_RSP, x64g_cell(ir_b[i]));
        i64 so = 0x58;
        if op == IR_FSUB32 { so = 0x5C; }
        if op == IR_FMUL32 { so = 0x59; }
        if op == IR_FDIV32 { so = 0x5E; }
        x64_sse_rm(0xF3, so, 0, 0);
        x64_sse_rr(0x66, 0x7E, 0, 0, X64_RAX);                     // movd eax, xmm0
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_FUN32 {
        x64g_load(X64_RAX, ir_a[i]);
        if ir_k[i] == 0 { x64_alu_ri(6, 4, X64_RAX, 0 - 2147483648); }               // negated: xor eax, 0x80000000
        else if ir_k[i] == 1 { x64_alu_ri(4, 4, X64_RAX, 2147483647); }               // absolute: and eax, 0x7fffffff
        else {
            x64_mem_b(X64_RSP, x64g_cell(ir_a[i]));
            x64_sse_rm(0xF3, 0x10, 0, 0);
            x64_sse_rr(0xF3, 0x51, 0, 0, 0);                       // sqrtss xmm0, xmm0
            x64_sse_rr(0x66, 0x7E, 0, 0, X64_RAX);
        }
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_FCVT_DS {                                          // a double to a float
        x64_mem_b(X64_RSP, x64g_cell(ir_a[i]));
        x64_sse_rm(0xF2, 0x5A, 0, 0);                              // cvtsd2ss xmm0, [a]
        x64_sse_rr(0x66, 0x7E, 0, 0, X64_RAX);
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_FCVT_SD {                                          // a float to a double
        x64_mem_b(X64_RSP, x64g_cell(ir_a[i]));
        x64_sse_rm(0xF3, 0x5A, 0, 0);                              // cvtss2sd xmm0, [a]
        x64_mem_b(X64_RSP, x64g_cell(d));
        x64_movsd_mr(0);
        return true;
    }
    if op == IR_I2F32 {
        x64g_load(X64_RAX, ir_a[i]);
        x64_sse_rr(0xF3, 0x2A, 1, 0, X64_RAX);                     // cvtsi2ss xmm0, rax
        x64_sse_rr(0x66, 0x7E, 0, 0, X64_RAX);
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_F32TOI {
        x64_mem_b(X64_RSP, x64g_cell(ir_a[i]));
        x64_sse_rm(0xF3, 0x10, 0, 0);
        x64_sse_rr(0xF3, 0x2C, 1, X64_RAX, 0);                     // cvttss2si rax, xmm0
        x64g_const(X64_RCX, 0 - 9223372036854775807 - 1);
        x64_alu_rr(7, 8, X64_RAX, X64_RCX);
        i64 jne2 = x64_jcc8(X64_NE);
        x64_sse_rr(0, 0x2E, 0, 0, 0);                              // ucomiss xmm0, xmm0
        i64 jnan2 = x64_jcc8(10);
        x64_sse_rr(0x66, 0x57, 0, 1, 1);                           // xorpd xmm1, xmm1
        x64_sse_rr(0, 0x2E, 0, 0, 1);                              // ucomiss xmm0, xmm1
        i64 jneg2 = x64_jcc8(X64_BE);
        x64g_const(X64_RAX, 9223372036854775807);
        i64 jend2 = x64_jmp8();
        x64g_here8(jnan2);
        x64_mov_ri(4, X64_RAX, 0);
        x64g_here8(jne2);
        x64g_here8(jneg2);
        x64g_here8(jend2);
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_CLZ || op == IR_BSWAP || op == IR_POPCNT || op == IR_RBIT {
        x64g_load(X64_RAX, ir_a[i]);
        if op == IR_BSWAP { x64_bswap(8, X64_RAX); }
        else if op == IR_POPCNT { x64_popcnt(8, X64_RAX, X64_RAX); }
        else if op == IR_CLZ {
            x64_mov_rr(8, X64_RCX, X64_RAX);
            x64_mov_ri(4, X64_RAX, 64);
            x64_test_rr(8, X64_RCX, X64_RCX);
            i64 jz2 = x64_jcc8(X64_E);
            x64_bsr(8, X64_RAX, X64_RCX);
            x64_alu_ri(6, 8, X64_RAX, 63);
            x64g_here8(jz2);
        } else {
            // the bits in the other order: the bytes, then the nibbles, the pairs and the single bits
            x64_bswap(8, X64_RAX);
            i64 stage = 0;
            while stage < 3 {
                i64 sh = 4;
                if stage == 1 { sh = 2; }
                if stage == 2 { sh = 1; }
                i64 mask = 1085102592571150095;                    // 0x0F0F0F0F0F0F0F0F
                if stage == 1 { mask = 3689348814741910323; }      // 0x3333333333333333
                if stage == 2 { mask = 6148914691236517205; }      // 0x5555555555555555
                x64g_const(X64_RDX, mask);
                x64_mov_rr(8, X64_RCX, X64_RAX);
                x64_shift_i(5, 8, X64_RCX, sh);
                x64_alu_rr(4, 8, X64_RCX, X64_RDX);
                x64_alu_rr(4, 8, X64_RAX, X64_RDX);
                x64_shift_i(4, 8, X64_RAX, sh);
                x64_alu_rr(1, 8, X64_RAX, X64_RCX);
                stage += 1;
            }
        }
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_ROTR || op == IR_ROTR32 {
        x64g_load(X64_RAX, ir_a[i]);
        i64 rsz = 8;
        if op == IR_ROTR32 { rsz = 4; }
        if ir_bi[i] == 1 { x64_shift_i(1, rsz, X64_RAX, ir_b[i] & (rsz * 8 - 1)); }
        else { x64g_load(X64_RCX, ir_b[i]); x64_shift_cl(1, rsz, X64_RAX); }
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_FADD || op == IR_FSUB || op == IR_FMUL || op == IR_FDIV {
        // doubles live in their cells as bits: movsd xmm0, [a]; op xmm0, [b]; movsd [d], xmm0
        x64_mem_b(X64_RSP, x64g_cell(ir_a[i]));
        x64_movsd_rm(0);
        x64_mem_b(X64_RSP, x64g_cell(ir_b[i]));
        i64 fo = 0x58;
        if op == IR_FSUB { fo = 0x5C; }
        if op == IR_FMUL { fo = 0x59; }
        if op == IR_FDIV { fo = 0x5E; }
        x64_sse_rm(0xF2, fo, 0, 0);
        x64_mem_b(X64_RSP, x64g_cell(d));
        x64_movsd_mr(0);
        return true;
    }
    if op == IR_FSQRT || op == IR_FFLOOR || op == IR_FCEIL || op == IR_FTRUNC {
        x64_mem_b(X64_RSP, x64g_cell(ir_a[i]));
        x64_movsd_rm(0);
        if op == IR_FSQRT { x64_sqrtsd(0, 0); }
        else {
            x64_sse3_rr(0x66, 0x3A, 0x0B, 0, 0);                  // roundsd xmm0, xmm0, mode
            if op == IR_FFLOOR { x64_b(9); } else if op == IR_FCEIL { x64_b(10); } else { x64_b(11); }
        }
        x64_mem_b(X64_RSP, x64g_cell(d));
        x64_movsd_mr(0);
        return true;
    }
    if op == IR_FNEG || op == IR_FABS {
        x64g_load(X64_RAX, ir_a[i]);
        if op == IR_FNEG { x64g_const(X64_RCX, 0 - 9223372036854775807 - 1); x64_alu_rr(6, 8, X64_RAX, X64_RCX); }
        else { x64g_const(X64_RCX, 9223372036854775807); x64_alu_rr(4, 8, X64_RAX, X64_RCX); }
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_FCONST || op == IR_BITS2F || op == IR_F2BITS {
        if op == IR_FCONST { x64g_const(X64_RAX, ir_k[i]); } else { x64g_load(X64_RAX, ir_a[i]); }
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_I2F {
        x64g_load(X64_RAX, ir_a[i]);
        x64_cvtsi2sd(0, X64_RAX, 8);
        x64_mem_b(X64_RSP, x64g_cell(d));
        x64_movsd_mr(0);
        return true;
    }
    if op == IR_F2I {
        // towards 0, as on ARM64: a number that does not fit gives the nearest limit, not a number gives 0 (x86 gives the lowest number for both)
        x64_mem_b(X64_RSP, x64g_cell(ir_a[i]));
        x64_movsd_rm(0);
        x64_cvttsd2si(8, X64_RAX, 0);
        x64g_const(X64_RCX, 0 - 9223372036854775807 - 1);
        x64_alu_rr(7, 8, X64_RAX, X64_RCX);
        i64 jne = x64_jcc8(X64_NE);                              // the usual result: done
        x64_ucomisd(0, 0);
        i64 jnan = x64_jcc8(10);                                 // jp: a number that is not a number
        x64_sse_rr(0x66, 0x57, 0, 1, 1);                         // xorpd xmm1, xmm1
        x64_ucomisd(0, 1);
        i64 jneg = x64_jcc8(X64_BE);                             // not above zero: the lowest number stays
        x64g_const(X64_RAX, 9223372036854775807);
        i64 jend = x64_jmp8();
        x64_code[jnan] = x64_pos - (jnan + 1);
        x64_mov_ri(4, X64_RAX, 0);
        x64_code[jne] = x64_pos - (jne + 1);
        x64_code[jneg] = x64_pos - (jneg + 1);
        x64_code[jend] = x64_pos - (jend + 1);
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_FSETCC || op == IR_FBR {
        // ARM64 gives false for a number that is not a number, except for "not equal" (true): the "above" conditions of ucomisd are false for it
        i64 fcc = ir_k[i];
        i64 ca = ir_a[i];
        i64 cb = ir_b[i];
        if fcc == IR_LT || fcc == IR_LE { ca = ir_b[i]; cb = ir_a[i]; }                  // a < b is b > a
        x64_mem_b(X64_RSP, x64g_cell(ca));
        x64_movsd_rm(0);
        x64_mem_b(X64_RSP, x64g_cell(cb));
        x64_sse_rm(0x66, 0x2E, 0, 0);                                                    // ucomisd xmm0, [b]
        if fcc == IR_GT || fcc == IR_LT { x64_setcc(X64_A, X64_RAX); }
        else if fcc == IR_GE || fcc == IR_LE { x64_setcc(X64_AE, X64_RAX); }
        else if fcc == IR_EQ { x64_setcc(X64_E, X64_RAX); x64_setcc(11, X64_RCX); x64_alu_rr(4, 1, X64_RAX, X64_RCX); }      // equal and not unordered (setnp)
        else { x64_setcc(X64_NE, X64_RAX); x64_setcc(10, X64_RCX); x64_alu_rr(1, 1, X64_RAX, X64_RCX); }                   // different or unordered (setp)
        x64_movzx_rr(4, X64_RAX, 1, X64_RAX);
        if op == IR_FSETCC {
            x64g_store(X64_RAX, d);
        } else {
            x64_test_rr(4, X64_RAX, X64_RAX);
            x64g_jump(X64_NE, ir_t1[i]);
            if ir_t2[i] != b + 1 { x64g_jump(0 - 1, ir_t2[i]); }
        }
        return true;
    }
    if ir_vcls[d] == 1 && (op == IR_LOAD || op == IR_COPY || op == IR_PARAM || op == IR_CONST) { }
    else if ir_vcls[d] != 0 && d > 0 && op != IR_CALL && op != IR_CALLIND {
        x64g_fail("a double or a vector (not made yet)");
        str_copy(@x64g_why, "a double or a vector (not made yet): the instruction ", 128);
        str_copy(@x64g_why + str_len(@x64g_why), ir_opname(op), 40);
        return false;
    }
    if op == IR_CONST {
        x64g_const(X64_RAX, ir_k[i]);
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_COPY {
        x64g_load(X64_RAX, ir_a[i]);
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_ADD || op == IR_SUB || op == IR_AND || op == IR_OR || op == IR_XOR {
        i64 aop = 0;                                          // the number of the operation in the encoder: add 0, or 1, and 4, sub 5, xor 6, cmp 7
        if op == IR_OR { aop = 1; }
        if op == IR_AND { aop = 4; }
        if op == IR_SUB { aop = 5; }
        if op == IR_XOR { aop = 6; }
        x64g_load(X64_RAX, ir_a[i]);
        if ir_bi[i] == 1 && x64_fits32(ir_b[i]) {
            x64_alu_ri(aop, 8, X64_RAX, ir_b[i]);
        } else {
            if ir_bi[i] == 1 { x64g_const(X64_RCX, ir_b[i]); } else { x64g_load(X64_RCX, ir_b[i]); }
            x64_alu_rr(aop, 8, X64_RAX, X64_RCX);
        }
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_MUL {
        x64g_load(X64_RAX, ir_a[i]);
        if ir_bi[i] == 1 { x64g_const(X64_RCX, ir_b[i]); } else { x64g_load(X64_RCX, ir_b[i]); }
        x64_imul_rr(8, X64_RAX, X64_RCX);
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_MULHS {
        x64g_load(X64_RAX, ir_a[i]);
        if ir_bi[i] == 1 { x64g_const(X64_RCX, ir_b[i]); } else { x64g_load(X64_RCX, ir_b[i]); }
        x64_imul1(8, X64_RCX);
        x64g_store(X64_RDX, d);
        return true;
    }
    if op == IR_SDIV || op == IR_UDIV {
        // ARM64 gives 0 for a division by zero (x86-64 stops with a trap): the divisor 0 gives 0 here too
        x64g_load(X64_RAX, ir_a[i]);
        if ir_bi[i] == 1 { x64g_const(X64_RCX, ir_b[i]); } else { x64g_load(X64_RCX, ir_b[i]); }
        x64_test_rr(8, X64_RCX, X64_RCX);
        i64 jz = x64_jcc8(X64_E);
        if op == IR_SDIV { x64_cqo(); x64_idiv(8, X64_RCX); }
        else { x64_alu_rr(6, 4, X64_RDX, X64_RDX); x64_div(8, X64_RCX); }
        i64 jend = x64_jmp8();
        x64_code[jz] = x64_pos - (jz + 1);
        x64_alu_rr(6, 4, X64_RAX, X64_RAX);
        x64_code[jend] = x64_pos - (jend + 1);
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_SHL || op == IR_LSHR || op == IR_ASHR {
        i64 sop = 4;                                          // the group 2 of the encoder: shl 4, shr 5, sar 7
        if op == IR_LSHR { sop = 5; }
        if op == IR_ASHR { sop = 7; }
        x64g_load(X64_RAX, ir_a[i]);
        if ir_bi[i] == 1 {
            x64_shift_i(sop, 8, X64_RAX, ir_b[i] & 63);
        } else {
            x64g_load(X64_RCX, ir_b[i]);
            x64_shift_cl(sop, 8, X64_RAX);
        }
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_NEG {
        x64g_load(X64_RAX, ir_a[i]);
        x64_neg(8, X64_RAX);
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_NOT {
        x64g_load(X64_RAX, ir_a[i]);
        x64_not(8, X64_RAX);
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_EXT {
        x64g_load(X64_RAX, ir_a[i]);
        i64 eb = ir_k[i] / 8;
        if ir_w[i] == 1 { x64_movsx_rr(8, X64_RAX, eb, X64_RAX); }
        else if eb == 4 { x64_mov_rr(4, X64_RAX, X64_RAX); }
        else { x64_movzx_rr(8, X64_RAX, eb, X64_RAX); }
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_SETCC {
        x64g_compare(ir_a[i], ir_b[i], ir_bi[i]);
        x64_setcc(x64g_cc(ir_k[i]), X64_RAX);
        x64_movzx_rr(4, X64_RAX, 1, X64_RAX);
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_LOAD || op == IR_STORE {
        i64 w = ir_w[i];
        i64 aw = w;
        if aw < 0 { aw = 0 - aw; }
        if aw != 8 && aw != 4 && aw != 2 && aw != 1 { x64g_fail("a load or a store of this width"); return false; }
        if op == IR_STORE { x64g_load(X64_RAX, ir_b[i]); }
        i64 off = ir_k[i];
        if ir_a[i] == 30 {
            x64_mem_b(X64_RSP, x64g_frame_off(off));
        } else {
            x64g_load(X64_RCX, ir_a[i]);
            if !x64_fits32(off) { x64g_fail("an offset that is too big"); return false; }
            x64_mem_b(X64_RCX, off);
        }
        if op == IR_STORE {
            x64_mov_mr(aw, X64_RAX);
        } else if w < 0 && aw < 8 {
            x64_movsx_rm(8, X64_RAX, aw);
            x64g_store(X64_RAX, d);
        } else if aw == 8 {
            x64_mov_rm(8, X64_RAX);
            x64g_store(X64_RAX, d);
        } else if aw == 4 {
            x64_mov_rm(4, X64_RAX);
            x64g_store(X64_RAX, d);
        } else {
            x64_movzx_rm(8, X64_RAX, aw);
            x64g_store(X64_RAX, d);
        }
        return true;
    }
    if op == IR_ADDR_SLOT {
        x64_mem_b(X64_RSP, x64g_frame_off(0));
        x64_lea(8, X64_RAX);
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_ADDR_GLOBAL {
        x64g_const(X64_RAX, X64G_GLOBAL + ir_k[i]);
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_ADDR_FUNC {
        x64_mem(X64_RIP, 0 - 1, 1, 0);
        x64_lea(8, X64_RAX);
        x64g_ref(@ir_name + ir_k[i] * 64, x64_pos - 4, 1);
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_PARAM {
        x64_mem_b(X64_RSP, x64g_total + 8 + 8 * ir_k[i]);
        x64_mov_rm(8, X64_RAX);
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_CALL || op == IR_CALLIND {
        i64 n = ir_ac[i];
        i64 k = 0;
        while k < n {
            x64g_load(X64_RAX, ir_args[ir_as[i] + k]);
            x64_mem_b(X64_RSP, 8 * k);
            x64_mov_mr(8, X64_RAX);
            k += 1;
        }
        if op == IR_CALL {
            i64 at = x64_call32();
            x64g_ref(@ir_name + ir_k[i] * 64, at, 0);
        } else {
            x64g_load(X64_RAX, ir_a[i]);
            x64_call_r(X64_RAX);
        }
        if d != 0 { x64g_store(X64_RAX, d); }
        return true;
    }
    if op == IR_SYSCALL {
        if ir_k[i] != 0 { x64g_fail("a system call of this kind"); return false; }
        // the number is the virtual register a: a number of the ARM64 table when it was made by a constant in the same block; here it is
        // translated at run time with the same table (a short search: the numbers that the runtime uses)
        i64 n = ir_ac[i];
        i64 q = 0;
        while q < n && q < 6 {
            i64 reg = X64_RDI;
            if q == 1 { reg = X64_RSI; }
            if q == 2 { reg = X64_RDX; }
            if q == 3 { reg = 10; }
            if q == 4 { reg = 8; }
            if q == 5 { reg = 9; }
            x64g_load(reg, ir_args[ir_as[i] + q]);
            q += 1;
        }
        i64 cn = x64g_const_of(ir_a[i], i, ir_bs[b]);
        if cn == 134 {                                        // rt_sigaction: x86-64 wants SA_RESTORER and a routine that returns from the handler
            i64 cf = x64_call32();
            x64g_ref("__x64_sigfix", cf, 0);
        }
        if cn >= 0 {
            x64g_const(X64_RAX, x64g_sysno(cn));              // a constant number: translated now
        } else {
            x64g_load(X64_RAX, ir_a[i]);
            i64 cs = x64_call32();                            // not a constant: the routine __x64_sysno translates it now
            x64g_ref("__x64_sysno", cs, 0);
        }
        x64_syscall();
        if d != 0 { x64g_store(X64_RAX, d); }
        return true;
    }
    if op == IR_ATOMIC {
        i64 code = ir_k[i];
        if code >= 31 {
            // the instructions of the CPU (std/rt_hw.j)
            if code >= 31 && code <= 34 { x64g_mfence(); }
            else if code == 35 || code == 38 { x64g_pause(); }
            else if code == 36 || code == 37 || code == 39 || code == 40 || code == 44 || code == 45 { x64_nop(); }
            else if code == 46 { x64g_load(X64_RDX, ir_args[ir_as[i]]); x64_mem_b(X64_RDX, 0); x64g_prefetch_m(); }
            else if code == 47 { x64g_mfence(); x64g_lfence(); }
            else if code >= 48 && code <= 55 {
                // crc32 / crc32c of 1, 2, 4 or 8 bytes: acc = args[0] (32 bits), data = args[1]; bit by bit (x86 has only the Castagnoli polynomial, and ARM crc32 uses 0xEDB88320)
                i64 nb = 1;
                if (code & 3) == 1 { nb = 2; } else if (code & 3) == 2 { nb = 4; } else if (code & 3) == 3 { nb = 8; }
                x64g_load(X64_RAX, ir_args[ir_as[i]]);
                x64_mov_rr(4, X64_RAX, X64_RAX);
                x64g_load(X64_RDX, ir_args[ir_as[i] + 1]);
                if code >= 52 { x64_mov_ri(4, 8, 2197175160); } else { x64_mov_ri(4, 8, 3988292384); }         // r8d = 0x82F63B78 / 0xEDB88320
                x64_mov_ri(4, X64_RSI, nb);
                i64 topb = x64_pos;
                x64_movzx_rr(4, X64_RCX, 1, X64_RDX);
                x64_alu_rr(6, 4, X64_RAX, X64_RCX);                            // eax = eax xor the byte
                x64_shift_i(5, 8, X64_RDX, 8);                                 // the next byte
                x64_mov_ri(4, X64_RDI, 8);
                i64 topi = x64_pos;
                x64_mov_rr(4, X64_RCX, X64_RAX);
                x64_alu_ri(4, 4, X64_RCX, 1);                                  // ecx = the lowest bit
                x64_neg(4, X64_RCX);
                x64_alu_rr(4, 4, X64_RCX, 8);                                  // ecx = the polynomial or 0
                x64_shift_i(5, 4, X64_RAX, 1);
                x64_alu_rr(6, 4, X64_RAX, X64_RCX);
                x64_alu_ri(5, 4, X64_RDI, 1);
                i64 jb = x64_jcc8(X64_NE);
                x64_code[jb] = topi - (jb + 1);
                x64_alu_ri(5, 4, X64_RSI, 1);
                i64 jbyte = x64_jcc8(X64_NE);
                x64_code[jbyte] = topb - (jbyte + 1);
                if d != 0 { x64g_store(X64_RAX, d); }
            }
            else if code == 41 {
                x64g_rdtsc();
                x64_shift_i(4, 8, X64_RDX, 32);
                x64_alu_rr(1, 8, X64_RAX, X64_RDX);
                if d != 0 { x64g_store(X64_RAX, d); }
            } else if code == 42 {                                       // the frequency of the counter: measured (x86 does not tell it): see __x64_cpufreq
                i64 cf2 = x64_call32();
                x64g_ref("__x64_cpufreq", cf2, 0);
                if d != 0 { x64g_store(X64_RAX, d); }
            } else if code == 43 {                                       // the core number: getcpu(&cpu, 0, 0)
                x64_alu_ri(5, 8, X64_RSP, 16);
                x64_mov_ri(4, X64_RAX, 309);
                x64_mem_b(X64_RSP, 0); x64_lea(8, X64_RDI);
                x64_mov_ri(4, X64_RSI, 0);
                x64_mov_ri(4, X64_RDX, 0);
                x64_syscall();
                x64_mem_b(X64_RSP, 0); x64_mov_rm(4, X64_RAX);
                x64_alu_ri(0, 8, X64_RSP, 16);
                if d != 0 { x64g_store(X64_RAX, d); }
            } else { x64g_fail("this instruction of the CPU is not made for x86-64 yet"); return false; }
            return true;
        }
        x64g_load(X64_RDX, ir_args[ir_as[i]]);                  // the address
        if code == 27 {                                          // load
            x64_mem_b(X64_RDX, 0);
            x64_mov_rm(8, X64_RAX);
        } else if code == 28 {                                   // store
            x64g_load(X64_RCX, ir_args[ir_as[i] + 1]);
            x64_mem_b(X64_RDX, 0);
            x64g_xchg_m(X64_RCX);
            x64_mov_rr(8, X64_RAX, X64_RCX);
        } else if code == 20 {                                   // cas(address, expected, new): the value that was there
            x64g_load(X64_RAX, ir_args[ir_as[i] + 1]);
            x64g_load(X64_RCX, ir_args[ir_as[i] + 2]);
            x64_mem_b(X64_RDX, 0);
            x64g_cmpxchg_m(X64_RCX);
        } else if code == 21 {                                   // xchg
            x64g_load(X64_RAX, ir_args[ir_as[i] + 1]);
            x64_mem_b(X64_RDX, 0);
            x64g_xchg_m(X64_RAX);
        } else if code == 22 || code == 23 {                     // fetch add / sub
            x64g_load(X64_RAX, ir_args[ir_as[i] + 1]);
            if code == 23 { x64_neg(8, X64_RAX); }
            x64_mem_b(X64_RDX, 0);
            x64g_xadd_m(X64_RAX);
        } else if code >= 24 && code <= 26 {                     // fetch and / or / xor: a loop with cmpxchg
            x64g_load(X64_RCX, ir_args[ir_as[i] + 1]);
            i64 top = x64_pos;
            x64_mem_b(X64_RDX, 0);
            x64_mov_rm(8, X64_RAX);
            x64_mov_rr(8, 8, X64_RAX);                           // r8 = the old value
            i64 lop = 4;
            if code == 25 { lop = 1; }
            if code == 26 { lop = 6; }
            x64_alu_rr(lop, 8, 8, X64_RCX);
            x64_mem_b(X64_RDX, 0);
            x64g_cmpxchg_m(8);
            i64 jr = x64_jcc8(X64_NE);
            x64_code[jr] = top - (jr + 1);
        } else {
            x64g_fail("an atomic operation of this kind");
            return false;
        }
        if d != 0 { x64g_store(X64_RAX, d); }
        return true;
    }
    if op == IR_ADDR_BLOCK {                                     // the address of a routine (made after the code of the function) that runs the block on the frame of this function
        if x64g_nth >= 64 { x64g_fail("too many defer bodies"); return false; }
        char tn[64];
        x64g_thname(@tn, x64g_thg);
        x64g_thg += 1;
        str_copy(@x64g_thn + x64g_nth * 64, @tn, 64);
        x64g_thblk[x64g_nth] = ir_t1[i];
        x64g_nth += 1;
        x64_mem(X64_RIP, 0 - 1, 1, 0);
        x64_lea(8, X64_RAX);
        x64g_ref(@tn, x64_pos - 4, 1);
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_LCALL {                                          // a local call (the body of a defer): the machine call pushes the return address, the body takes it off again
        if x64g_nj >= X64G_MAXJ { x64g_fail("too many jumps in one function"); return false; }
        x64g_jat[x64g_nj] = x64_call32();
        x64g_jblk[x64g_nj] = ir_t1[i];
        x64g_nj += 1;
        return true;
    }
    if op == IR_LENTRY {
        x64_pop(X64_RAX);
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_LRET {
        x64g_load(X64_RAX, ir_a[i]);
        x64_jmp_r(X64_RAX);
        return true;
    }
    if op == IR_JMP {
        if ir_t1[i] != b + 1 { x64g_jump(0 - 1, ir_t1[i]); }
        return true;
    }
    if op == IR_BR {
        x64g_compare(ir_a[i], ir_b[i], ir_bi[i]);
        x64g_jump(x64g_cc(ir_k[i]), ir_t1[i]);
        if ir_t2[i] != b + 1 { x64g_jump(0 - 1, ir_t2[i]); }
        return true;
    }
    if op == IR_RET {
        if ir_a[i] != 0 { x64g_load(X64_RAX, ir_a[i]); }
        x64g_epilogue();
        return true;
    }
    if op == IR_TRAP {
        x64_ud2();
        return true;
    }
    x64g_fail("an IR instruction that is not made yet");
    str_copy(@x64g_why, "the IR instruction ", 128);
    str_copy(@x64g_why + str_len(@x64g_why), ir_opname(op), 40);
    return false;
}

// rax holds a system call number of the ARM64 table: it becomes the number of x86-64 (a chain of compares for the numbers that are known;
// an unknown number stays: the system answers "no such call")
// __x64_sysno: rax = a number of the ARM64 table (the library is written with them) becomes the number of x86-64 (a chain of compares; used only for a
// call whose number is not a constant: the calls with a constant number get their x86-64 number at the build)
void x64g_emit_sysno() {
    x64g_xfunc("__x64_sysno");
    i64 k = 0;
    while x64g_known(k) != 0 {
        x64_alu_ri(7, 4, X64_RAX, x64g_known(k));              // cmp eax, number
        i64 skip = x64_jcc8(X64_NE);
        x64_mov_ri(4, X64_RAX, x64g_sysno(x64g_known(k)));
        x64_ret();
        x64g_here8(skip);
        k += 1;
    }
    x64_ret();
}

// __x64_restorer: what a signal handler returns to (the kernel of x86-64 does not make it): rt_sigreturn.
// __x64_sigfix: rsi = the sigaction that the program made (handler, flags, restorer, mask): the flag SA_RESTORER and the address of __x64_restorer are put in.
void x64g_emit_sigfix() {
    i64 tab = X64G_GLOBAL + (gl_bytes + 15) / 16 * 16;                 // behind the global area: the handler of each signal (8 bytes each)
    x64g_xfunc("__x64_restorer");
    x64_mov_ri(4, X64_RAX, 15);
    x64_syscall();
    // __x64_sigtramp: the kernel calls a handler with the number of the signal in rdi (the information in rsi, the state in rdx); our functions take
    // their arguments from the stack: this routine puts them there and calls the handler that the program set
    x64g_xfunc("__x64_sigtramp");
    x64g_const(X64_RAX, tab);
    x64_mem(X64_RAX, X64_RDI, 8, 0); x64_mov_rm(8, X64_RAX);
    x64_alu_ri(5, 8, X64_RSP, 40);
    x64_mem_b(X64_RSP, 0); x64_mov_mr(8, X64_RDI);
    x64_mem_b(X64_RSP, 8); x64_mov_mr(8, X64_RSI);
    x64_mem_b(X64_RSP, 16); x64_mov_mr(8, X64_RDX);
    x64_call_r(X64_RAX);
    x64_alu_ri(0, 8, X64_RSP, 40);
    x64_ret();
    // __x64_sigfix: rdi = the signal, rsi = the sigaction that the program made (handler, flags, restorer, mask): the handler is kept in the table and
    // the handler of the kernel is __x64_sigtramp; the flag SA_RESTORER and the address of __x64_restorer are put in
    x64g_xfunc("__x64_sigfix");
    x64_test_rr(8, X64_RSI, X64_RSI);
    i64 jn = x64_jcc8(X64_E);
    x64_mem_b(X64_RSI, 0); x64_mov_rm(8, X64_RAX);
    x64_alu_ri(7, 8, X64_RAX, 1);
    i64 jd = x64_jcc8(X64_BE);                                          // 0 (the usual) and 1 (ignore) stay as they are
    x64g_const(X64_RCX, tab);
    x64_mem(X64_RCX, X64_RDI, 8, 0); x64_mov_mr(8, X64_RAX);
    x64_mem(X64_RIP, 0 - 1, 1, 0); x64_lea(8, X64_RCX);
    x64g_ref("__x64_sigtramp", x64_pos - 4, 1);
    x64_mem_b(X64_RSI, 0); x64_mov_mr(8, X64_RCX);
    x64_mem_b(X64_RSI, 8); x64_mov_rm(8, X64_RCX);
    x64_alu_ri(1, 8, X64_RCX, 67108864);                                // or rcx, 0x04000000 (SA_RESTORER)
    x64_mem_b(X64_RSI, 8); x64_mov_mr(8, X64_RCX);
    x64_mem(X64_RIP, 0 - 1, 1, 0); x64_lea(8, X64_RCX);
    x64g_ref("__x64_restorer", x64_pos - 4, 1);
    x64_mem_b(X64_RSI, 16); x64_mov_mr(8, X64_RCX);
    x64g_here8(jd);
    x64g_here8(jn);
    x64_ret();
}

// the constant that the virtual register v holds at the instruction i of the block that starts at bs (-1: not a constant there)
i64 x64g_const_of(i64 v, i64 i, i64 bs) {
    i64 j = i - 1;
    while j >= bs {
        if ir_d[j] == v {
            if ir_op[j] == IR_CONST { return ir_k[j]; }
            return 0 - 1;
        }
        j -= 1;
    }
    return 0 - 1;
}

// the function in the IR (ir_fname) becomes code
void x64_function() {
    if x64g_nf >= X64G_MAXF { die("the x86-64 back end: too many functions"); }
    x64g_cur = x64g_nf;
    x64g_nf += 1;
    str_copy(@x64g_fname + x64g_cur * 64, @ir_fname, 64);
    x64g_foff[x64g_cur] = x64_pos;
    x64g_fok[x64g_cur] = 0;
    x64g_bad = 0;
    x64g_nj = 0;
    i64 mark = x64_pos;
    i64 markc = x64g_nc;
    // the frame: the arguments of the calls, the frame of the lifted function, the cells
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
        v += 1;
    }
    x64g_nvc = 0;
    i64 thg0 = x64g_thg;
    x64g_nth = 0;
    // the cells are counted first (a run that writes nothing that stays), so that the size of the frame is known
    i64 save = x64_pos;
    x64g_total = x64g_vbase + 4096 * 8;
    x64g_nsave = 0;
    // a try block: after a throw the registers hold what a deeper function left there. A defer body runs from the unwinder: the same.
    // Such a function keeps everything in memory; with a try it still saves all five, so that its caller gets them back.
    bool has_try = false;
    bool has_defer = false;
    i64 q2 = 0;
    while q2 < ir_n {
        if ir_op[q2] == IR_CALL && str_eq(@ir_name + ir_k[q2] * 64, "j2k_try_enter") { has_try = true; }
        if ir_op[q2] == IR_ADDR_BLOCK || ir_op[q2] == IR_LCALL || ir_op[q2] == IR_LENTRY { has_defer = true; }
        q2 += 1;
    }
    i64 b = 0;
    while b < ir_nb {
        // the loop depth of the block b: how many jumps from b or later go back to b or earlier
        i64 depth = 0;
        i64 lb = b;
        while lb < ir_nb {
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
        i64 k = ir_bs[b];
        while k < ir_be[b] {
            x64g_instr(k, b);
            k += 1;
        }
        b += 1;
    }
    x64_pos = save;
    x64g_nc = markc;
    x64g_nj = 0;
    x64g_bad = 0;
    if !has_try && !has_defer {
        while x64g_nsave < 5 {
            i64 best = 0;
            i64 bu = 3;                                     // fewer uses than this do not pay for the save and the restore
            i64 w = 1;
            while w < ir_nv && w < IR_MAXV {
                if x64g_use[w] > bu && x64g_mem[w] == 0 && x64g_vreg[w] == 0 && w != 28 && w != 29 && w != 30 && ir_vcls[w] == 0 {
                    best = w;
                    bu = x64g_use[w];
                }
                w += 1;
            }
            if best == 0 { break; }
            x64g_vreg[best] = x64g_saved_reg(x64g_nsave) + 1;
            x64g_nsave += 1;
        }
    }
    if has_try { x64g_nsave = 5; }
    x64g_saveat = x64g_vbase + x64g_nvc * 8;
    x64g_total = (x64g_saveat + x64g_nsave * 8 + 15) / 16 * 16 + 8;
    x64g_nth = 0;                                           // (the counting run made the names: the same ones are made again)
    x64g_thg = thg0;
    // the code
    x64_alu_ri(5, 8, X64_RSP, x64g_total);                  // sub rsp, total
    i64 sv = 0;
    while sv < x64g_nsave {
        x64_mem_b(X64_RSP, x64g_saveat + 8 * sv);
        x64_mov_mr(8, x64g_saved_reg(sv));
        sv += 1;
    }
    if x64g_vmap[29] >= 0 {                                  // v29 (x28) is the address of the global area: the same in every function
        x64g_const(X64_RAX, X64G_GLOBAL);
        x64g_store(X64_RAX, 29);
    }
    b = 0;
    while b < ir_nb && x64g_bad == 0 {
        x64g_boff[b] = x64_pos;
        i64 k2 = ir_bs[b];
        while k2 < ir_be[b] && x64g_bad == 0 {
            if !x64g_instr(k2, b) { x64g_fail("an instruction"); }
            k2 += 1;
        }
        b += 1;
    }
    if x64g_bad == 0 {
        // a function that falls off its end returns
        if ir_nb > 0 { x64g_epilogue(); }
        i64 j = 0;
        while j < x64g_nj {
            x64_set32(x64g_jat[j], x64g_boff[x64g_jblk[j]] - (x64g_jat[j] + 4));
            j += 1;
        }
        // the routines that run a defer body for the unwinder: [rsp + 8] = the frame pointer of the function (the record of the unwinder holds it); rsp becomes the rsp
        // of that function for the body, and comes back
        i64 fcur = x64g_cur;
        i64 tk = 0;
        while tk < x64g_nth {
            x64g_xfunc(@x64g_thn + tk * 64);
            x64_mem_b(X64_RSP, 8); x64_mov_rm(8, X64_RAX);
            x64_mem_b(X64_RSP, 0); x64_mov_rm(8, X64_RCX);              // the body runs on the stack of the function, which is above the unwinder: the body can write over the
            x64_mem_b(15, 776); x64_mov_mr(8, X64_RCX);                 // stack of the unwinder, so the return address and the sp are kept in the thread block
            x64_mem_b(15, 768); x64_mov_mr(8, X64_RSP);
            x64_mem_b(X64_RAX, 0 - x64g_frame_off(0)); x64_lea(8, X64_RSP);
            i64 cl = x64_call32();
            x64_set32(cl, x64g_boff[x64g_thblk[tk]] - (cl + 4));
            x64_mem_b(15, 768); x64_mov_rm(8, X64_RSP);
            x64_mem_b(15, 776); x64_mov_rm(8, X64_RCX);
            x64_mem_b(X64_RSP, 0); x64_mov_mr(8, X64_RCX);              // the return address is put back
            x64_ret();
            tk += 1;
        }
        x64g_cur = fcur;
        x64g_fok[x64g_cur] = 1;
    } else {
        str_copy(@x64g_fwhy + x64g_cur * 128, @x64g_why, 128);
        x64_pos = mark;
        x64g_nc = markc;
    }
}

// the function a call goes to: by its name, else the routine of std/rt_a32.j that replaces the assembly routine j2k_xxx (__a32_xxx; the routines of
// the runtime that are written in Jex for ARM32 serve x86-64 too until std/rt_x64.j has its own); -1: none
i64 x64g_find(char^ name) {
    i64 g = 0 - 1;
    i64 f = 0;
    while f < x64g_nf {
        if str_eq(@x64g_fname + f * 64, name) { g = f; }
        f += 1;
    }
    if (g < 0 || x64g_fok[g] == 0) && name[0] == 'j' && name[1] == '2' && name[2] == 'k' && name[3] == '_' {
        char alt[80];
        str_copy(@alt, "__a32_", 80);
        str_copy(@alt + 6, name + 4, 70);
        f = 0;
        while f < x64g_nf {
            if str_eq(@x64g_fname + f * 64, @alt) && x64g_fok[f] == 1 { g = f; }
            f += 1;
        }
    }
    return g;
}

void x64g_le32(char^ buf, i64 at, i64 v) {
    buf[at] = v & 255;
    buf[at + 1] = (v >> 8) & 255;
    buf[at + 2] = (v >> 16) & 255;
    buf[at + 3] = (v >> 24) & 255;
}

// a routine that is written by hand (it is not made from the IR): it is known by its name from here
void x64g_xfunc(char^ name) {
    if x64g_nf >= X64G_MAXF { die("the x86-64 back end: too many functions"); }
    x64g_cur = x64g_nf;
    x64g_nf += 1;
    str_copy(@x64g_fname + x64g_cur * 64, name, 64);
    x64g_foff[x64g_cur] = x64_pos;
    x64g_fok[x64g_cur] = 1;
}

// the end of a short jump that was made with x64_jcc8 / x64_jmp8: here
void x64g_here8(i64 at) { x64_code[at] = x64_pos - (at + 1); }

// try / catch / throw by hand. The block of the thread is at r15: [0] the thrown value, [8] how many try blocks are open, the try block i at 32 * i:
// the sp after the call of try_enter [+16], the return address [+32], the head of the cleanup chain at that time [+40]; [784] the head of the cleanup chain:
// records {next, the address of the variable, the function, the mode: 0 the value of the variable, 1 its address}.
void x64g_emit_exc() {
    // j2k_try_enter: returns 0; after a throw the program goes on after the call with rax = 1
    x64g_xfunc("j2k_try_enter");
    x64_mem_b(X64_RSP, 0); x64_mov_rm(8, X64_RAX);                  // the return address
    x64_mem_b(X64_RSP, 8); x64_lea(8, X64_RCX);                     // the sp after the return
    x64_mem_b(15, 8); x64_mov_rm(8, X64_RDX);                       // the depth
    x64_alu_ri(7, 8, X64_RDX, 24);
    i64 jbig = x64_jcc8(13);                                        // jge: too many try blocks
    x64_shift_i(4, 8, X64_RDX, 5);
    x64_mem(15, X64_RDX, 1, 0); x64_lea(8, X64_RDX);                // rdx = the block
    x64_mem_b(X64_RDX, 16); x64_mov_mr(8, X64_RCX);
    x64_mem_b(X64_RDX, 32); x64_mov_mr(8, X64_RAX);
    x64_mem_b(15, 784); x64_mov_rm(8, X64_RAX);
    x64_mem_b(X64_RDX, 40); x64_mov_mr(8, X64_RAX);
    x64_mem_b(15, 8); x64_mov_rm(8, X64_RAX);
    x64_alu_ri(0, 8, X64_RAX, 1);
    x64_mem_b(15, 8); x64_mov_mr(8, X64_RAX);
    x64_mov_ri(4, X64_RAX, 0);
    x64_ret();
    x64g_here8(jbig);
    x64_mov_ri(4, X64_RDI, 2);                                      // too many try blocks: exit(2)
    x64_mov_ri(4, X64_RAX, 231);
    x64_syscall();
    // j2k_try_leave
    x64g_xfunc("j2k_try_leave");
    x64_mem_b(15, 8); x64_mov_rm(8, X64_RCX);                       // rax stays: a `return` inside a try leaves with its value
    x64_alu_ri(5, 8, X64_RCX, 1);
    x64_mem_b(15, 8); x64_mov_mr(8, X64_RCX);
    x64_ret();
    // j2k_throw(value): the owners of the frames that are left are freed, sp and the return address are those of the try
    x64g_xfunc("j2k_throw");
    x64_mem_b(X64_RSP, 8); x64_mov_rm(8, X64_RAX);
    x64_mem_b(15, 0); x64_mov_mr(8, X64_RAX);                       // the value
    x64_mem_b(15, 8); x64_mov_rm(8, X64_RCX);
    x64_test_rr(8, X64_RCX, X64_RCX);
    i64 junc = x64_jcc8(X64_E);                                     // no try block: uncaught
    x64_alu_ri(5, 8, X64_RCX, 1);
    x64_mem_b(15, 8); x64_mov_mr(8, X64_RCX);
    x64_shift_i(4, 8, X64_RCX, 5);
    x64_mem(15, X64_RCX, 1, 0); x64_lea(8, 12);                     // r12 = the block
    x64_mem_b(12, 40); x64_mov_rm(8, 13);                           // r13 = the head of the chain when the try began
    x64_alu_ri(5, 8, X64_RSP, 40);
    i64 loop = x64_pos;
    x64_mem_b(15, 784); x64_mov_rm(8, 8);                           // r8 = the head now
    x64_alu_rr(7, 8, 8, 13);
    i64 jdone1 = x64_jcc8(X64_E);
    x64_test_rr(8, 8, 8);
    i64 jdone2 = x64_jcc8(X64_E);
    x64_mem_b(8, 0); x64_mov_rm(8, X64_RAX);
    x64_mem_b(15, 784); x64_mov_mr(8, X64_RAX);                     // the next record is the head
    x64_mem_b(8, 8); x64_mov_rm(8, X64_RCX);                        // the variable
    x64_mem_b(8, 16); x64_mov_rm(8, 9);                             // the function
    x64_mem_b(8, 24); x64_mov_rm(8, 10);                            // the mode
    x64_mov_rr(8, X64_RAX, X64_RCX);
    x64_test_rr(8, 10, 10);
    i64 jaddr = x64_jcc8(X64_NE);
    x64_mem_b(X64_RCX, 0); x64_mov_rm(8, X64_RAX);                  // mode 0: the value of the variable
    x64g_here8(jaddr);
    x64_mem_b(X64_RSP, 0); x64_mov_mr(8, X64_RAX);
    x64_call_r(9);
    i64 jl = x64_jmp8();
    x64_code[jl] = loop - (jl + 1);
    x64g_here8(jdone1);
    x64g_here8(jdone2);
    x64_mem_b(12, 16); x64_mov_rm(8, X64_RSP);                      // the sp of the try
    x64_mov_ri(4, X64_RAX, 1);
    x64_mem_b(12, 32); x64_jmp_m();                                 // back to the place after the call of try_enter
    x64g_here8(junc);
    x64_alu_ri(5, 8, X64_RSP, 24);
    x64_mem_b(15, 0); x64_mov_rm(8, X64_RAX);
    x64_mem_b(X64_RSP, 0); x64_mov_mr(8, X64_RAX);
    i64 cu = x64_call32();
    x64g_ref("__a32_uncaught", cu, 0);
    x64_ud2();
}

// j2k_thread_start(function, argument, top of the new stack, the id word, the block of the thread): clone; the new thread calls the function
void x64g_emit_thread() {
    x64g_xfunc("j2k_thread_start");
    x64_mem_b(X64_RSP, 24); x64_mov_rm(8, X64_RSI);                // the top of the new stack
    x64_alu_ri(5, 8, X64_RSI, 32);
    x64_mem_b(X64_RSP, 8); x64_mov_rm(8, X64_RAX);
    x64_mem_b(X64_RSI, 0); x64_mov_mr(8, X64_RAX);                 // [stack + 0] = the function
    x64_mem_b(X64_RSP, 16); x64_mov_rm(8, X64_RAX);
    x64_mem_b(X64_RSI, 8); x64_mov_mr(8, X64_RAX);                 // [stack + 8] = the argument
    x64_mem_b(X64_RSP, 40); x64_mov_rm(8, X64_RAX);
    x64_mem_b(X64_RSI, 16); x64_mov_mr(8, X64_RAX);                // [stack + 16] = the block of the thread
    x64_mem_b(X64_RSP, 32); x64_mov_rm(8, X64_RDX);                // the id word: the parent id and the child clear id
    x64_mov_rr(8, 10, X64_RDX);
    x64_mov_ri(4, X64_RDI, 3477248);
    x64_mov_ri(4, 8, 0);
    x64_mov_ri(4, X64_RAX, 56);
    x64_syscall();
    x64_test_rr(8, X64_RAX, X64_RAX);
    i64 jp = x64_jcc8(X64_NE);
    x64_mem_b(X64_RSP, 16); x64_mov_rm(8, 15);                     // the child: the block of its own
    x64_mem_b(X64_RSP, 0); x64_mov_rm(8, X64_RAX);
    x64_mem_b(X64_RSP, 8); x64_mov_rm(8, X64_RCX);
    x64_alu_ri(5, 8, X64_RSP, 16);
    x64_mem_b(X64_RSP, 0); x64_mov_mr(8, X64_RCX);
    x64_call_r(X64_RAX);
    x64_mov_ri(4, X64_RDI, 0);
    x64_mov_ri(4, X64_RAX, 60);                                    // exit (this thread)
    x64_syscall();
    x64g_here8(jp);
    x64_ret();
}

// __x64_cpufreq: the ticks of the counter (rdtsc) in a second, measured in 20 milliseconds (the CPU does not say it in a way that is the same on every machine)
void x64g_emit_cpufreq() {
    x64g_xfunc("__x64_cpufreq");
    x64g_rdtsc();
    x64_shift_i(4, 8, X64_RDX, 32);
    x64_alu_rr(1, 8, X64_RAX, X64_RDX);
    x64_mov_rr(8, 8, X64_RAX);
    x64_alu_ri(5, 8, X64_RSP, 32);
    x64_mov_ri(4, X64_RAX, 0);
    x64_mem_b(X64_RSP, 0); x64_mov_mr(8, X64_RAX);
    x64_mov_ri(4, X64_RAX, 20000000);
    x64_mem_b(X64_RSP, 8); x64_mov_mr(8, X64_RAX);
    x64_mov_ri(4, X64_RAX, 35);                                    // nanosleep
    x64_mem_b(X64_RSP, 0); x64_lea(8, X64_RDI);
    x64_mov_ri(4, X64_RSI, 0);
    x64_syscall();
    x64g_rdtsc();
    x64_shift_i(4, 8, X64_RDX, 32);
    x64_alu_rr(1, 8, X64_RAX, X64_RDX);
    x64_alu_rr(5, 8, X64_RAX, 8);
    x64_imul_rri(8, X64_RAX, X64_RAX, 50);
    x64_alu_ri(0, 8, X64_RSP, 32);
    x64_ret();
}

// SIGSEGV on a Linux program with the runtime: say it and end with 139, as the ARM64 target does (design 41). The handler has its own stack, so it
// also speaks when the stack ran out (on the first thread; other threads have no such stack).
void x64g_bytes(char^ hex) {                              // machine code written as pairs of hex digits
    i64 i = 0;
    while hex[i] != 0 {
        i64 hi = hex[i];
        i64 lo = hex[i + 1];
        if hi > '9' { hi = hi - 'A' + 10; } else { hi = hi - '0'; }
        if lo > '9' { lo = lo - 'A' + 10; } else { lo = lo - '0'; }
        x64_b(hi * 16 + lo);
        i += 2;
    }
}

void x64g_emit_segv() {
    i64 over = x64_pos; x64_b(0xE9); x64_d(0);            // jmp over the handler
    i64 handler = x64_pos;
    i64 fl = x64g_find("__flush");                        // what the program printed comes first
    if fl >= 0 && x64g_fok[fl] == 1 { i64 at = x64_call32(); x64_set32(at, x64g_foff[fl] - (at + 4)); }
    char msg[128];
    str_copy(@msg, "runtime error: segmentation fault (null pointer, stack overflow, or a write to read-only data)
", 128);
    i64 n = str_len(@msg);
    x64g_bytes("B801000000BF02000000488D35"); i64 lm = x64_pos; x64_d(0);          // write(2, msg, n)
    x64_b(0xBA); x64_d(n); x64_syscall();
    x64g_bytes("B8E7000000BF8B000000"); x64_syscall(); x64_ud2();                  // exit_group(139)
    x64_set32(lm, x64_pos - (lm + 4));
    i64 i = 0;
    while i < n { x64_b(msg[i]); i += 1; }
    x64_set32(over + 1, x64_pos - (over + 5));
    // mmap 64 KB for the stack of the handler
    x64g_bytes("B80900000031FFBE00000100BA0300000041BA2200000049C7C0FFFFFFFF4531C9"); x64_syscall();
    // sigaltstack({rax, 0, 65536}, 0)
    x64g_bytes("4883EC304889042448C74424080000000048C7442410000001004889E731F6B883000000"); x64_syscall();
    // rt_sigaction(11, {handler, SA_SIGINFO | SA_ONSTACK | SA_RESTORER, handler, 0}, 0, 8); the handler never returns
    x64g_bytes("488D05"); x64_d(handler - (x64_pos + 4));
    x64g_bytes("48890424B80400000C48894424084889442410");
    x64g_bytes("488D05"); x64_d(handler - (x64_pos + 4));
    x64g_bytes("488944241048C744241800000000BF0B0000004889E631D241BA08000000B80D000000"); x64_syscall();
    x64g_bytes("4883C430");
}

// the file: the entry, the functions that main can reach, the calls, the ELF headers
void x64_finish(char^ path) {
    x64g_emit_exc();
    x64g_emit_sysno();
    x64g_emit_thread();
    x64g_emit_cpufreq();
    x64g_emit_sigfix();
    i64 zero_off = x64_pos;                                  // j2k_fntab (the names of the functions for the trace of a panic): no names on this target, an empty table
    x64_q(0);
    i64 main_fn = x64g_find("main");
    if main_fn >= 0 && x64g_fok[main_fn] == 0 {
        write_err("jexcmp: the x86-64 back end cannot make main: ");
        write_err(@x64g_fwhy + main_fn * 128);
        write_err("\n");
        syscall(93, 1);
    }
    if main_fn < 0 { die("the x86-64 back end: there is no main"); }
    char reach[4096];
    i64 f = 0;
    while f < x64g_nf { reach[f] = 0; f += 1; }
    reach[main_fn] = 1;
    bool more = true;
    while more {
        more = false;
        i64 c = 0;
        while c < x64g_nc {
            if reach[x64g_cfn[c]] == 1 {
                i64 g = x64g_find(@x64g_cname + c * 64);
                if g < 0 && str_eq(@x64g_cname + c * 64, "j2k_fntab") { g = main_fn; }
                if g < 0 {
                    write_err("jexcmp: the x86-64 back end: the function '");
                    write_err(@x64g_cname + c * 64);
                    write_err("' is called but not made (the runtime of the x86-64 target is not written yet)\n");
                    syscall(93, 1);
                }
                if reach[g] == 0 { reach[g] = 1; more = true; }
            }
            c += 1;
        }
    }
    f = 0;
    while f < x64g_nf {
        if reach[f] == 1 && x64g_fok[f] == 0 {
            write_err("jexcmp: the x86-64 back end cannot make the function '");
            write_err(@x64g_fname + f * 64);
            write_err("': ");
            write_err(@x64g_fwhy + f * 128);
            write_err("\n");
            syscall(93, 1);
        }
        f += 1;
    }
    // the calls and the addresses of functions
    i64 c2 = 0;
    while c2 < x64g_nc {
        if reach[x64g_cfn[c2]] == 1 {
            i64 g2 = x64g_find(@x64g_cname + c2 * 64);
            if g2 < 0 { x64_set32(x64g_cat[c2], zero_off - (x64g_cat[c2] + 4)); }
            else { x64_set32(x64g_cat[c2], x64g_foff[g2] - (x64g_cat[c2] + 4)); }
        }
        c2 += 1;
    }
    // the entry: call main, then the exit with its result (main normally ends the program itself)
    i64 entry = x64_pos;
    x64g_const(X64_RAX, X64G_GLOBAL);
    x64_mem_b(X64_RAX, 0);
    x64_mov_mr(8, X64_RSP);                                  // the first word of the global area: the stack at the start (argc, argv, envp: arg(i) reads them)
    x64g_const(15, X64G_GLOBAL + 72);                        // r15: the block of the thread (x27 of ARM64)
    if x_nostd == 0 && tg_on == 0 { x64g_emit_segv(); }
    i64 cat = x64_call32();
    x64_set32(cat, x64g_foff[main_fn] - (cat + 4));
    x64_mov_rr(4, X64_RDI, X64_RAX);
    x64_mov_ri(4, X64_RAX, 231);
    x64_syscall();
    x64_ud2();
    // the start values of the global area (the ARM64 target stores them at the start; here they are the content of the segment of the global area)
    i64 maxoff = 0;
    i64 dsz = (gl_bytes + 1024 + 4095) / 4096 * 4096;                // the image of the global area: pages that are touched only where there is a value
    char^ x64g_data = (char^)syscall(222, 0, dsz, 3, 34, 0 - 1, 0);
    if (i64)x64g_data < 0 && (i64)x64g_data > 0 - 4096 { die("the x86-64 back end: no memory for the global area"); }
    i64 gi = 0;
    while gi < ginit_count {
        i64 off = ginit_off[gi];
        i64 val = ginit_val[gi];
        if off >= 0 && off + 8 <= dsz {
            i64 bk = 0;
            while bk < 8 { x64g_data[off + bk] = (val >> (8 * bk)) & 255; bk += 1; }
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
            while bk2 < 8 { x64g_data[foff + bk2] = (fbits >> (8 * bk2)) & 255; bk2 += 1; }
            if foff + 8 > maxoff { maxoff = foff + 8; }
        }
        gi += 1;
    }
    // the headers: one segment with the code (read, execute), then the global area (read, write) in several segments. A segment keeps in the file
    // only the pages that hold a start value; the zeros after them are memory only (MemSiz > FileSiz), so a big array of zeros takes no room.
    i64 gsize = (gl_bytes + 1024 + 4095) / 4096 * 4096;
    if gsize < maxoff { gsize = (maxoff + 4095) / 4096 * 4096; }
    i64 seg_at[128];                                                    // where each segment starts in the global area
    i64 seg_len[128];                                                   // how many bytes of it are in the file
    i64 nseg = 0;
    i64 gap = 65536;                                                   // zeros shorter than this stay in the file
    bool fits = false;
    while !fits {
        fits = true;
        nseg = 1;
        seg_at[0] = 0;
        seg_len[0] = 0;
        i64 pg = 0;
        while pg < maxoff && fits {
            bool used = false;
            i64 q = pg;
            while q < pg + 4096 && q < dsz { if x64g_data[q] != 0 { used = true; } q += 1; }
            if used {
                if pg - (seg_at[nseg - 1] + seg_len[nseg - 1]) >= gap {
                    if nseg == 128 { fits = false; } else { seg_at[nseg] = pg; seg_len[nseg] = 0; nseg += 1; }
                }
                if fits { seg_len[nseg - 1] = pg + 4096 - seg_at[nseg - 1]; }
            }
            pg += 4096;
        }
        gap = gap * 2;                                                 // too many pieces: join the nearer ones
    }
    i64 hdr = 64 + (1 + nseg) * 56;
    i64 codeend = hdr + x64_pos;
    i64 dataoff = (codeend + 4095) / 4096 * 4096;
    char h[8192];
    i64 z = 0;
    while z < 8192 { h[z] = 0; z += 1; }
    h[0] = 127; h[1] = 'E'; h[2] = 'L'; h[3] = 'F'; h[4] = 2; h[5] = 1; h[6] = 1;
    h[16] = 2; h[18] = 62; h[20] = 1;                                  // ET_EXEC, x86-64, version
    i64 base = 4194304;
    x64g_le32(@h, 24, base + hdr + entry);
    h[32] = 64;                                                        // the program headers follow the ELF header
    h[52] = 64; h[54] = 56; h[56] = 1 + nseg;
    h[58] = 64;
    // the code
    h[64] = 1; h[68] = 5;                                              // PT_LOAD, R + X
    x64g_le32(@h, 80, base);
    x64g_le32(@h, 88, base);
    x64g_le32(@h, 96, codeend);
    x64g_le32(@h, 104, codeend);
    h[112] = 0; h[113] = 16;                                           // align 4096
    // the global area
    i64 foff = dataoff;
    i64 sg = 0;
    while sg < nseg {
        i64 e = 120 + sg * 56;
        i64 next = gsize;
        if sg + 1 < nseg { next = seg_at[sg + 1]; }
        h[e] = 1; h[e + 4] = 6;                                        // PT_LOAD, R + W
        x64g_le32(@h, e + 8, foff);
        x64g_le32(@h, e + 16, X64G_GLOBAL + seg_at[sg]);
        x64g_le32(@h, e + 24, X64G_GLOBAL + seg_at[sg]);
        x64g_le32(@h, e + 32, seg_len[sg]);
        x64g_le32(@h, e + 40, next - seg_at[sg]);
        h[e + 49] = 16;
        foff += seg_len[sg];
        sg += 1;
    }
    i64 fd = syscall(56, 0 - 100, path, 577, 493);
    if fd < 0 { die("the x86-64 back end: the file cannot be written"); }
    syscall(64, fd, @h, hdr);
    syscall(64, fd, @x64_code, x64_pos);
    char pad[4096];
    i64 pz = 0;
    while pz < 4096 { pad[pz] = 0; pz += 1; }
    syscall(64, fd, @pad, dataoff - codeend);
    sg = 0;
    while sg < nseg {
        if seg_len[sg] > 0 { syscall(64, fd, (char^)((i64)x64g_data + seg_at[sg]), seg_len[sg]); }
        sg += 1;
    }
    syscall(57, fd);
    syscall(93, 0);                                          // the file is written: nothing else (the ARM64 text is not assembled)
}
