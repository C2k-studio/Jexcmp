// jc_x64.j -- the encoder of the x86-64 back end (design 41, step X1): the bytes of the instructions that the back end uses.
//
// A register is a number: 0 rax, 1 rcx, 2 rdx, 3 rbx, 4 rsp, 5 rbp, 6 rsi, 7 rdi, 8 .. 15 r8 .. r15 (and 0 .. 15 xmm0 .. xmm15 for the SSE registers).
// The size of an operation is in bytes: 1, 2, 4 or 8. A memory operand is built first (x64_m_base ...) and is used by the next instruction:
//     base register (or -1 none, or X64_RIP), index register (-1 none) and its scale 1 2 4 8, and a displacement.
// Everything goes to x64_code at x64_pos. The same functions are checked in the suite: a table of instructions in text (the test file
// test/x64enc.txt) is read by `jexcmp -x64enc FILE` (jc_x64t.j), and its bytes are compared with the bytes that llvm-mc writes.

char^ x64_code;
i64 x64_pos;                      // bytes of code so far

#define X64_RAX 0
#define X64_RCX 1
#define X64_RDX 2
#define X64_RBX 3
#define X64_RSP 4
#define X64_RBP 5
#define X64_RSI 6
#define X64_RDI 7
#define X64_RIP 100               // the base of a memory operand: relative to the next instruction (the displacement is a 32-bit number)

// the conditions (the 4 bits after 0F 80, 0F 90, 0F 40, 70)
#define X64_O 0
#define X64_NO 1
#define X64_B 2
#define X64_AE 3
#define X64_E 4
#define X64_NE 5
#define X64_BE 6
#define X64_A 7
#define X64_S 8
#define X64_NS 9
#define X64_P 10
#define X64_NP 11
#define X64_L 12
#define X64_GE 13
#define X64_LE 14
#define X64_G 15

// the arithmetic and logic group (the number is the "op" of x64_alu_*)
#define X64_ADD 0
#define X64_OR 1
#define X64_ADC 2
#define X64_SBB 3
#define X64_AND 4
#define X64_SUB 5
#define X64_XOR 6
#define X64_CMP 7

// the shifts (the "op" of x64_shift_*)
#define X64_ROL 0
#define X64_ROR 1
#define X64_SHL 4
#define X64_SHR 5
#define X64_SAR 7

// the memory operand of the next instruction
i64 x64_m_base;
i64 x64_m_index;
i64 x64_m_scale;
i64 x64_m_disp;

void x64_b(i64 v) { x64_code[x64_pos] = v & 255; x64_pos += 1; }
void x64_d(i64 v) { x64_b(v); x64_b(v >> 8); x64_b(v >> 16); x64_b(v >> 24); }
void x64_q(i64 v) { x64_d(v); x64_d(v >> 32); }

// a place in the code: the 32-bit number written at `at` (for a jump that was made before its target was known)
void x64_set32(i64 at, i64 v) {
    x64_code[at] = v & 255;
    x64_code[at + 1] = (v >> 8) & 255;
    x64_code[at + 2] = (v >> 16) & 255;
    x64_code[at + 3] = (v >> 24) & 255;
}

void x64_mem(i64 base, i64 index, i64 scale, i64 disp) {
    x64_m_base = base;
    x64_m_index = index;
    x64_m_scale = scale;
    x64_m_disp = disp;
}

// [base + disp]
void x64_mem_b(i64 base, i64 disp) { x64_mem(base, -1, 1, disp); }

// 1 for the size 8 (the W bit of the REX prefix), else 0
i64 x64_w(i64 sz) { if sz == 8 { return 1; } return 0; }

bool x64_fits8(i64 v) { return v >= -128 && v <= 127; }
bool x64_fits32(i64 v) { return v >= -2147483648 && v <= 2147483647; }

// the REX prefix: w the 64-bit size, reg the number of the register of ModRM.reg, index and base the numbers of the registers of SIB / ModRM.rm.
// `force`: the prefix is needed also when no bit is set (the byte registers spl bpl sil dil)
void x64_rex(i64 w, i64 reg, i64 index, i64 base, bool force) {
    i64 r = 0x40;
    if w != 0 { r = r | 8; }
    if reg >= 8 { r = r | 4; }
    if index >= 8 { r = r | 2; }
    if base >= 8 { r = r | 1; }
    if r != 0x40 || force { x64_b(r); }
}

// the REX prefix for the register-memory forms (the registers of the memory operand are in x64_m_*)
void x64_rex_m(i64 w, i64 reg, bool force) {
    i64 b = x64_m_base;
    if b == X64_RIP { b = 0; }
    if b < 0 { b = 0; }
    i64 x = x64_m_index;
    if x < 0 { x = 0; }
    x64_rex(w, reg, x, b, force);
}

// the byte registers 4..7 are spl bpl sil dil only with a REX prefix (without it they are ah ch dh bh)
bool x64_byte_rex(i64 sz, i64 reg) { return sz == 1 && reg >= 4 && reg < 8; }

// the ModRM byte (and the SIB and displacement) for a register and the memory operand in x64_m_*
void x64_modrm_mem(i64 reg) {
    i64 r = (reg & 7) << 3;
    i64 base = x64_m_base;
    i64 index = x64_m_index;
    i64 disp = x64_m_disp;
    if base == X64_RIP {                                     // [rip + disp32]
        x64_b(r | 5);
        x64_d(disp);
        return;
    }
    if base < 0 {                                            // [index*scale + disp32] or [disp32]: always a SIB with no base
        if index < 0 { x64_b(r | 4); x64_b(0x25); x64_d(disp); return; }
        x64_b(r | 4);
        i64 ss = 0;
        if x64_m_scale == 2 { ss = 1; } else if x64_m_scale == 4 { ss = 2; } else if x64_m_scale == 8 { ss = 3; }
        x64_b((ss << 6) | ((index & 7) << 3) | 5);
        x64_d(disp);
        return;
    }
    i64 mod = 2;                                             // the size of the displacement: none, 8 bits, 32 bits
    if disp == 0 && (base & 7) != 5 { mod = 0; }             // [rbp] and [r13] need a displacement
    else if x64_fits8(disp) { mod = 1; }
    bool sib = index >= 0 || (base & 7) == 4;                // rsp and r12 as a base need a SIB
    if sib {
        x64_b((mod << 6) | r | 4);
        i64 ss = 0;
        if x64_m_scale == 2 { ss = 1; } else if x64_m_scale == 4 { ss = 2; } else if x64_m_scale == 8 { ss = 3; }
        i64 ix = 4;                                          // no index: the code 4 (rsp cannot be an index)
        if index >= 0 { ix = index & 7; }
        x64_b((ss << 6) | (ix << 3) | (base & 7));
    } else {
        x64_b((mod << 6) | r | (base & 7));
    }
    if mod == 1 { x64_b(disp); }
    else if mod == 2 { x64_d(disp); }
}

// ModRM for two registers
void x64_modrm_rr(i64 reg, i64 rm) { x64_b(0xC0 | ((reg & 7) << 3) | (rm & 7)); }

// the prefix of the operand size 16 bits (before REX)
void x64_p16(i64 sz) { if sz == 2 { x64_b(0x66); } }

// ---------------------------------------------------------------- mov
// mov dst, src (registers)
void x64_mov_rr(i64 sz, i64 dst, i64 src) {
    x64_p16(sz);
    x64_rex(x64_w(sz), src, 0, dst, x64_byte_rex(sz, dst) || x64_byte_rex(sz, src));
    if sz == 1 { x64_b(0x88); } else { x64_b(0x89); }
    x64_modrm_rr(src, dst);
}

// mov reg, number: 32 bits (the upper half is cleared), a sign-extended 32-bit number, or the whole 64 bits (movabs)
void x64_mov_ri(i64 sz, i64 dst, i64 imm) {
    if sz == 8 && imm >= 0 && imm <= 4294967295 { sz = 4; }               // mov r32, imm32 clears the upper half: the short form
    if sz == 8 && x64_fits32(imm) {
        x64_rex(1, 0, 0, dst, false);
        x64_b(0xC7);
        x64_modrm_rr(0, dst);
        x64_d(imm);
        return;
    }
    if sz == 8 {
        x64_rex(1, 0, 0, dst, false);
        x64_b(0xB8 + (dst & 7));
        x64_q(imm);
        return;
    }
    x64_p16(sz);
    x64_rex(0, 0, 0, dst, x64_byte_rex(sz, dst));
    if sz == 1 { x64_b(0xB0 + (dst & 7)); x64_b(imm); return; }
    x64_b(0xB8 + (dst & 7));
    if sz == 2 { x64_b(imm); x64_b(imm >> 8); } else { x64_d(imm); }
}

// mov reg, [mem]
void x64_mov_rm(i64 sz, i64 dst) {
    x64_p16(sz);
    x64_rex_m(x64_w(sz), dst, x64_byte_rex(sz, dst));
    if sz == 1 { x64_b(0x8A); } else { x64_b(0x8B); }
    x64_modrm_mem(dst);
}

// mov [mem], reg
void x64_mov_mr(i64 sz, i64 src) {
    x64_p16(sz);
    x64_rex_m(x64_w(sz), src, x64_byte_rex(sz, src));
    if sz == 1 { x64_b(0x88); } else { x64_b(0x89); }
    x64_modrm_mem(src);
}

// mov [mem], number (a 32-bit number, sign-extended for the size 8)
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_mov_mi(i64 sz, i64 imm) {
    x64_p16(sz);
    x64_rex_m(x64_w(sz), 0, false);
    if sz == 1 { x64_b(0xC6); } else { x64_b(0xC7); }
    x64_modrm_mem(0);
    if sz == 1 { x64_b(imm); } else if sz == 2 { x64_b(imm); x64_b(imm >> 8); } else { x64_d(imm); }
}

// movzx dst, src: the source is 1 or 2 bytes (the destination 4 or 8; the 32-bit form clears the upper half too)
void x64_movzx_rr(i64 dsz, i64 dst, i64 ssz, i64 src) {
    x64_rex(x64_w(dsz), dst, 0, src, x64_byte_rex(ssz, src));
    x64_b(0x0F);
    if ssz == 1 { x64_b(0xB6); } else { x64_b(0xB7); }
    x64_modrm_rr(dst, src);
}
void x64_movzx_rm(i64 dsz, i64 dst, i64 ssz) {
    x64_rex_m(x64_w(dsz), dst, false);
    x64_b(0x0F);
    if ssz == 1 { x64_b(0xB6); } else { x64_b(0xB7); }
    x64_modrm_mem(dst);
}

// movsx dst, src (1 or 2 bytes) and movsxd dst, src (4 bytes, to 8)
void x64_movsx_rr(i64 dsz, i64 dst, i64 ssz, i64 src) {
    if ssz == 4 {
        x64_rex(1, dst, 0, src, false);
        x64_b(0x63);
        x64_modrm_rr(dst, src);
        return;
    }
    x64_p16(dsz);
    x64_rex(x64_w(dsz), dst, 0, src, x64_byte_rex(ssz, src));
    x64_b(0x0F);
    if ssz == 1 { x64_b(0xBE); } else { x64_b(0xBF); }
    x64_modrm_rr(dst, src);
}
void x64_movsx_rm(i64 dsz, i64 dst, i64 ssz) {
    if ssz == 4 {
        x64_rex_m(1, dst, false);
        x64_b(0x63);
        x64_modrm_mem(dst);
        return;
    }
    x64_p16(dsz);
    x64_rex_m(x64_w(dsz), dst, false);
    x64_b(0x0F);
    if ssz == 1 { x64_b(0xBE); } else { x64_b(0xBF); }
    x64_modrm_mem(dst);
}

// lea dst, [mem]
void x64_lea(i64 sz, i64 dst) {
    x64_p16(sz);
    x64_rex_m(x64_w(sz), dst, false);
    x64_b(0x8D);
    x64_modrm_mem(dst);
}

// ---------------------------------------------------------------- the arithmetic and logic group: add or adc sbb and sub xor cmp
// op dst, src (registers)
void x64_alu_rr(i64 op, i64 sz, i64 dst, i64 src) {
    x64_p16(sz);
    x64_rex(x64_w(sz), src, 0, dst, x64_byte_rex(sz, dst) || x64_byte_rex(sz, src));
    if sz == 1 { x64_b(op * 8); } else { x64_b(op * 8 + 1); }
    x64_modrm_rr(src, dst);
}

// op dst, number (8 bits when it fits, else 32 bits, sign-extended for the size 8)
void x64_alu_ri(i64 op, i64 sz, i64 dst, i64 imm) {
    x64_p16(sz);
    x64_rex(x64_w(sz), 0, 0, dst, x64_byte_rex(sz, dst));
    if sz == 1 {
        if dst == 0 { x64_b(op * 8 + 4); x64_b(imm); return; }           // add al, number: the short form
        x64_b(0x80); x64_modrm_rr(op, dst); x64_b(imm); return;
    }
    if x64_fits8(imm) { x64_b(0x83); x64_modrm_rr(op, dst); x64_b(imm); return; }
    if dst == 0 {                                                          // add rax, number: the short form (the accumulator)
        x64_b(op * 8 + 5);
        if sz == 2 { x64_b(imm); x64_b(imm >> 8); } else { x64_d(imm); }
        return;
    }
    x64_b(0x81);
    x64_modrm_rr(op, dst);
    if sz == 2 { x64_b(imm); x64_b(imm >> 8); } else { x64_d(imm); }
}

// op reg, [mem]
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_alu_rm(i64 op, i64 sz, i64 reg) {
    x64_p16(sz);
    x64_rex_m(x64_w(sz), reg, x64_byte_rex(sz, reg));
    if sz == 1 { x64_b(op * 8 + 2); } else { x64_b(op * 8 + 3); }
    x64_modrm_mem(reg);
}

// op [mem], reg
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_alu_mr(i64 op, i64 sz, i64 reg) {
    x64_p16(sz);
    x64_rex_m(x64_w(sz), reg, x64_byte_rex(sz, reg));
    if sz == 1 { x64_b(op * 8); } else { x64_b(op * 8 + 1); }
    x64_modrm_mem(reg);
}

// op [mem], number
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_alu_mi(i64 op, i64 sz, i64 imm) {
    x64_p16(sz);
    x64_rex_m(x64_w(sz), 0, false);
    if sz == 1 { x64_b(0x80); x64_modrm_mem(op); x64_b(imm); return; }
    if x64_fits8(imm) { x64_b(0x83); x64_modrm_mem(op); x64_b(imm); return; }
    x64_b(0x81);
    x64_modrm_mem(op);
    if sz == 2 { x64_b(imm); x64_b(imm >> 8); } else { x64_d(imm); }
}

// test a, b (registers) and test reg, number
void x64_test_rr(i64 sz, i64 a, i64 b) {
    x64_p16(sz);
    x64_rex(x64_w(sz), b, 0, a, x64_byte_rex(sz, a) || x64_byte_rex(sz, b));
    if sz == 1 { x64_b(0x84); } else { x64_b(0x85); }
    x64_modrm_rr(b, a);
}
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_test_ri(i64 sz, i64 reg, i64 imm) {
    x64_p16(sz);
    x64_rex(x64_w(sz), 0, 0, reg, x64_byte_rex(sz, reg));
    if sz == 1 {
        if reg == 0 { x64_b(0xA8); x64_b(imm); return; }
        x64_b(0xF6); x64_modrm_rr(0, reg); x64_b(imm); return;
    }
    if reg == 0 {
        x64_b(0xA9);
        if sz == 2 { x64_b(imm); x64_b(imm >> 8); } else { x64_d(imm); }
        return;
    }
    x64_b(0xF7);
    x64_modrm_rr(0, reg);
    if sz == 2 { x64_b(imm); x64_b(imm >> 8); } else { x64_d(imm); }
}

// ---------------------------------------------------------------- multiply, divide, negate
// imul dst, src
void x64_imul_rr(i64 sz, i64 dst, i64 src) {
    x64_p16(sz);
    x64_rex(x64_w(sz), dst, 0, src, false);
    x64_b(0x0F); x64_b(0xAF);
    x64_modrm_rr(dst, src);
}
// imul dst, src, number
void x64_imul_rri(i64 sz, i64 dst, i64 src, i64 imm) {
    x64_p16(sz);
    x64_rex(x64_w(sz), dst, 0, src, false);
    if x64_fits8(imm) { x64_b(0x6B); x64_modrm_rr(dst, src); x64_b(imm); return; }
    x64_b(0x69);
    x64_modrm_rr(dst, src);
    if sz == 2 { x64_b(imm); x64_b(imm >> 8); } else { x64_d(imm); }
}
// the one-operand forms (rdx:rax): 2 not, 3 neg, 4 mul, 5 imul, 6 div, 7 idiv
void x64_group3(i64 n, i64 sz, i64 reg) {
    x64_p16(sz);
    x64_rex(x64_w(sz), 0, 0, reg, x64_byte_rex(sz, reg));
    if sz == 1 { x64_b(0xF6); } else { x64_b(0xF7); }
    x64_modrm_rr(n, reg);
}
void x64_not(i64 sz, i64 reg) { x64_group3(2, sz, reg); }
void x64_neg(i64 sz, i64 reg) { x64_group3(3, sz, reg); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_mul(i64 sz, i64 reg) { x64_group3(4, sz, reg); }
void x64_imul1(i64 sz, i64 reg) { x64_group3(5, sz, reg); }
void x64_div(i64 sz, i64 reg) { x64_group3(6, sz, reg); }
void x64_idiv(i64 sz, i64 reg) { x64_group3(7, sz, reg); }
void x64_cqo() { x64_b(0x48); x64_b(0x99); }                     // rdx:rax = the sign of rax
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_cdq() { x64_b(0x99); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_cdqe() { x64_b(0x48); x64_b(0x98); }                    // rax = the sign extension of eax

// ---------------------------------------------------------------- shifts and turns: by cl or by a number
void x64_shift_cl(i64 op, i64 sz, i64 reg) {
    x64_p16(sz);
    x64_rex(x64_w(sz), 0, 0, reg, x64_byte_rex(sz, reg));
    if sz == 1 { x64_b(0xD2); } else { x64_b(0xD3); }
    x64_modrm_rr(op, reg);
}
void x64_shift_i(i64 op, i64 sz, i64 reg, i64 n) {
    x64_p16(sz);
    x64_rex(x64_w(sz), 0, 0, reg, x64_byte_rex(sz, reg));
    if n == 1 {                                                            // by one place: the short form
        if sz == 1 { x64_b(0xD0); } else { x64_b(0xD1); }
        x64_modrm_rr(op, reg);
        return;
    }
    if sz == 1 { x64_b(0xC0); } else { x64_b(0xC1); }
    x64_modrm_rr(op, reg);
    x64_b(n);
}

// ---------------------------------------------------------------- conditions, jumps, calls
void x64_setcc(i64 cc, i64 reg) {
    x64_rex(0, 0, 0, reg, x64_byte_rex(1, reg));
    x64_b(0x0F); x64_b(0x90 + cc);
    x64_modrm_rr(0, reg);
}
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_cmov(i64 cc, i64 sz, i64 dst, i64 src) {
    x64_p16(sz);
    x64_rex(x64_w(sz), dst, 0, src, false);
    x64_b(0x0F); x64_b(0x40 + cc);
    x64_modrm_rr(dst, src);
}
// a jump or a call with a 32-bit distance: the place of the number is returned (x64_set32 puts the distance when the target is known;
// the distance is counted from the end of the number: target - (place + 4))
i64 x64_jcc32(i64 cc) { x64_b(0x0F); x64_b(0x80 + cc); i64 at = x64_pos; x64_d(0); return at; }
i64 x64_jmp32() { x64_b(0xE9); i64 at = x64_pos; x64_d(0); return at; }
i64 x64_call32() { x64_b(0xE8); i64 at = x64_pos; x64_d(0); return at; }
// a short jump (the distance is one byte: counted from the end of the byte)
i64 x64_jcc8(i64 cc) { x64_b(0x70 + cc); i64 at = x64_pos; x64_b(0); return at; }
i64 x64_jmp8() { x64_b(0xEB); i64 at = x64_pos; x64_b(0); return at; }
void x64_call_r(i64 reg) { x64_rex(0, 0, 0, reg, false); x64_b(0xFF); x64_modrm_rr(2, reg); }
void x64_jmp_r(i64 reg) { x64_rex(0, 0, 0, reg, false); x64_b(0xFF); x64_modrm_rr(4, reg); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_call_m() { x64_rex_m(0, 0, false); x64_b(0xFF); x64_modrm_mem(2); }
void x64_jmp_m() { x64_rex_m(0, 0, false); x64_b(0xFF); x64_modrm_mem(4); }
void x64_ret() { x64_b(0xC3); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_push(i64 reg) { x64_rex(0, 0, 0, reg, false); x64_b(0x50 + (reg & 7)); }
void x64_pop(i64 reg) { x64_rex(0, 0, 0, reg, false); x64_b(0x58 + (reg & 7)); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_push_i(i64 imm) { if x64_fits8(imm) { x64_b(0x6A); x64_b(imm); } else { x64_b(0x68); x64_d(imm); } }
void x64_syscall() {
    if x_os == 1 {
        // Windows: there is no syscall instruction to use: the call goes to __win_sys (the runtime of the Windows target, jc_x64g.j), same registers
        i64 cs = x64_call32();
        x64g_ref("__win_sys", cs, 0);
    } else { x64_b(0x0F); x64_b(0x05); }
}
void x64_nop() { x64_b(0x90); }
void x64_ud2() { x64_b(0x0F); x64_b(0x0B); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_int3() { x64_b(0xCC); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_cpuid() { x64_b(0x0F); x64_b(0xA2); }

// ---------------------------------------------------------------- bits
void x64_bswap(i64 sz, i64 reg) { x64_rex(x64_w(sz), 0, 0, reg, false); x64_b(0x0F); x64_b(0xC8 + (reg & 7)); }
// popcnt, lzcnt, tzcnt (F3 prefix: the older processors run them as bsf / bsr), bsr, bsf
void x64_bitop(i64 prefix_f3, i64 op2, i64 sz, i64 dst, i64 src) {
    x64_p16(sz);
    if prefix_f3 != 0 { x64_b(0xF3); }
    x64_rex(x64_w(sz), dst, 0, src, false);
    x64_b(0x0F); x64_b(op2);
    x64_modrm_rr(dst, src);
}
void x64_popcnt(i64 sz, i64 dst, i64 src) { x64_bitop(1, 0xB8, sz, dst, src); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_lzcnt(i64 sz, i64 dst, i64 src) { x64_bitop(1, 0xBD, sz, dst, src); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_tzcnt(i64 sz, i64 dst, i64 src) { x64_bitop(1, 0xBC, sz, dst, src); }
void x64_bsr(i64 sz, i64 dst, i64 src) { x64_bitop(0, 0xBD, sz, dst, src); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_bsf(i64 sz, i64 dst, i64 src) { x64_bitop(0, 0xBC, sz, dst, src); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_xchg_rr(i64 sz, i64 a, i64 b) {
    if sz != 1 && (a == 0 || b == 0) {                                     // with the accumulator: the short form (90 + register)
        i64 other = b;
        if a != 0 { other = a; }
        x64_p16(sz);
        x64_rex(x64_w(sz), 0, 0, other, false);
        x64_b(0x90 + (other & 7));
        return;
    }
    x64_p16(sz);
    x64_rex(x64_w(sz), a, 0, b, x64_byte_rex(sz, a) || x64_byte_rex(sz, b));
    if sz == 1 { x64_b(0x86); } else { x64_b(0x87); }
    x64_modrm_rr(a, b);
}

// ---------------------------------------------------------------- SSE and SSE2: scalar and packed
// an instruction of the form  [prefix] [REX] 0F op  xmm, xmm   (prefix 0: none, else 0x66 / 0xF2 / 0xF3)
void x64_sse_rr(i64 prefix, i64 op, i64 w, i64 dst, i64 src) {
    if prefix != 0 { x64_b(prefix); }
    x64_rex(w, dst, 0, src, false);
    x64_b(0x0F); x64_b(op);
    x64_modrm_rr(dst, src);
}
// the same with a memory operand: xmm, [mem] (or [mem], xmm for the store forms: the opcode is the one of the store)
void x64_sse_rm(i64 prefix, i64 op, i64 w, i64 reg) {
    if prefix != 0 { x64_b(prefix); }
    x64_rex_m(w, reg, false);
    x64_b(0x0F); x64_b(op);
    x64_modrm_mem(reg);
}
// the three-byte opcodes (0F 38 xx, 0F 3A xx) with a register: roundsd ...
void x64_sse3_rr(i64 prefix, i64 map, i64 op, i64 dst, i64 src) {
    if prefix != 0 { x64_b(prefix); }
    x64_rex(0, dst, 0, src, false);
    x64_b(0x0F); x64_b(map); x64_b(op);
    x64_modrm_rr(dst, src);
}
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_movsd_rr(i64 dst, i64 src) { x64_sse_rr(0xF2, 0x10, 0, dst, src); }
void x64_movsd_rm(i64 dst) { x64_sse_rm(0xF2, 0x10, 0, dst); }
void x64_movsd_mr(i64 src) { x64_sse_rm(0xF2, 0x11, 0, src); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_movss_rm(i64 dst) { x64_sse_rm(0xF3, 0x10, 0, dst); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_movss_mr(i64 src) { x64_sse_rm(0xF3, 0x11, 0, src); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_addsd(i64 dst, i64 src) { x64_sse_rr(0xF2, 0x58, 0, dst, src); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_mulsd(i64 dst, i64 src) { x64_sse_rr(0xF2, 0x59, 0, dst, src); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_subsd(i64 dst, i64 src) { x64_sse_rr(0xF2, 0x5C, 0, dst, src); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_divsd(i64 dst, i64 src) { x64_sse_rr(0xF2, 0x5E, 0, dst, src); }
void x64_sqrtsd(i64 dst, i64 src) { x64_sse_rr(0xF2, 0x51, 0, dst, src); }
void x64_ucomisd(i64 a, i64 b) { x64_sse_rr(0x66, 0x2E, 0, a, b); }
void x64_cvtsi2sd(i64 dst, i64 src, i64 sz) { x64_sse_rr(0xF2, 0x2A, x64_w(sz), dst, src); }
void x64_cvttsd2si(i64 sz, i64 dst, i64 src) { x64_sse_rr(0xF2, 0x2C, x64_w(sz), dst, src); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_cvtsd2ss(i64 dst, i64 src) { x64_sse_rr(0xF2, 0x5A, 0, dst, src); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_cvtss2sd(i64 dst, i64 src) { x64_sse_rr(0xF3, 0x5A, 0, dst, src); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_movq_xr(i64 xmm, i64 reg) { x64_sse_rr(0x66, 0x6E, 1, xmm, reg); }       // movq xmm, r64
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_movq_rx(i64 reg, i64 xmm) { x64_sse_rr(0x66, 0x7E, 1, xmm, reg); }       // movq r64, xmm
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_xorpd(i64 dst, i64 src) { x64_sse_rr(0x66, 0x57, 0, dst, src); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_andpd(i64 dst, i64 src) { x64_sse_rr(0x66, 0x54, 0, dst, src); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_orpd(i64 dst, i64 src) { x64_sse_rr(0x66, 0x56, 0, dst, src); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_andnpd(i64 dst, i64 src) { x64_sse_rr(0x66, 0x55, 0, dst, src); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_movaps_rr(i64 dst, i64 src) { x64_sse_rr(0, 0x28, 0, dst, src); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_movups_rm(i64 dst) { x64_sse_rm(0, 0x10, 0, dst); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_movups_mr(i64 src) { x64_sse_rm(0, 0x11, 0, src); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_roundsd(i64 dst, i64 src, i64 mode) { x64_sse3_rr(0x66, 0x3A, 0x0B, dst, src); x64_b(mode); }
// not used yet by the back end: only tools/x64enc.jex calls it (the bytes are checked against llvm-mc)
void x64_pxor(i64 dst, i64 src) { x64_sse_rr(0x66, 0xEF, 0, dst, src); }

// the tables of this file (made by tools/tables_to_reserve.py; a program that imports only this file calls it itself)
void tables_init_jc_x64() {
    x64_code = (char^)tbl_get((33554432) * 1);
}
