// jc_rv.j -- the encoder of the RISC-V back end (docs/design/06-riscv-xtensa.md, step R1: RV64 Linux, then RV32 for the chips).
// Every function writes one 32-bit instruction (little endian) with rv_w. Registers are the numbers x0..x31 (zero ra sp gp tp t0-t2 s0 s1 a0-a7 s2-s11 t3-t6).
// The formats: R (register, register), I (a number of 12 bits), S (a store), B (a branch: the offset is a multiple of 2, 13 bits), U (the upper 20 bits), J (a jump: 21 bits).
// Checked against the decoder of capstone (cstool) by tools/rvenc_check.py: every instruction written here is read back as the text that was meant.
// Not here yet: the use by a back end (lowering of the IR), the compressed forms (C), the vector extension (V).
char^ rv_code;              // the bytes written
i64 rv_pos;                 // how many

void rv_w(i64 v) {
    rv_code[rv_pos] = v & 255;
    rv_code[rv_pos + 1] = (v >> 8) & 255;
    rv_code[rv_pos + 2] = (v >> 16) & 255;
    rv_code[rv_pos + 3] = (v >> 24) & 255;
    rv_pos += 4;
}
i64 rv_r(i64 f7, i64 rs2, i64 rs1, i64 f3, i64 rd, i64 op) { return (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op; }
i64 rv_i(i64 imm, i64 rs1, i64 f3, i64 rd, i64 op) { return ((imm & 4095) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op; }
i64 rv_s(i64 imm, i64 rs2, i64 rs1, i64 f3, i64 op) { return (((imm >> 5) & 127) << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | ((imm & 31) << 7) | op; }
i64 rv_b(i64 imm, i64 rs2, i64 rs1, i64 f3, i64 op) {
    return (((imm >> 12) & 1) << 31) | (((imm >> 5) & 63) << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (((imm >> 1) & 15) << 8) | (((imm >> 11) & 1) << 7) | op;
}
i64 rv_u(i64 imm, i64 rd, i64 op) { return ((imm & 1048575) << 12) | (rd << 7) | op; }
i64 rv_j(i64 imm, i64 rd, i64 op) {
    return (((imm >> 20) & 1) << 31) | (((imm >> 1) & 1023) << 21) | (((imm >> 11) & 1) << 20) | (((imm >> 12) & 255) << 12) | (rd << 7) | op;
}
bool rv_fits12(i64 v) { return v >= -2048 && v <= 2047; }

// register-register: add sub sll slt sltu xor srl sra or and, and the M extension mul mulh mulhsu mulhu div divu rem remu; w: the 32-bit forms (addw ...)
void rv_add(i64 rd, i64 a, i64 b)  { rv_w(rv_r(0, b, a, 0, rd, 51)); }
void rv_sub(i64 rd, i64 a, i64 b)  { rv_w(rv_r(32, b, a, 0, rd, 51)); }
void rv_sll(i64 rd, i64 a, i64 b)  { rv_w(rv_r(0, b, a, 1, rd, 51)); }
void rv_slt(i64 rd, i64 a, i64 b)  { rv_w(rv_r(0, b, a, 2, rd, 51)); }
void rv_sltu(i64 rd, i64 a, i64 b) { rv_w(rv_r(0, b, a, 3, rd, 51)); }
void rv_xor(i64 rd, i64 a, i64 b)  { rv_w(rv_r(0, b, a, 4, rd, 51)); }
void rv_srl(i64 rd, i64 a, i64 b)  { rv_w(rv_r(0, b, a, 5, rd, 51)); }
void rv_sra(i64 rd, i64 a, i64 b)  { rv_w(rv_r(32, b, a, 5, rd, 51)); }
void rv_or(i64 rd, i64 a, i64 b)   { rv_w(rv_r(0, b, a, 6, rd, 51)); }
void rv_and(i64 rd, i64 a, i64 b)  { rv_w(rv_r(0, b, a, 7, rd, 51)); }
void rv_mul(i64 rd, i64 a, i64 b)    { rv_w(rv_r(1, b, a, 0, rd, 51)); }
void rv_mulh(i64 rd, i64 a, i64 b)   { rv_w(rv_r(1, b, a, 1, rd, 51)); }
void rv_mulhu(i64 rd, i64 a, i64 b)  { rv_w(rv_r(1, b, a, 3, rd, 51)); }
void rv_div(i64 rd, i64 a, i64 b)    { rv_w(rv_r(1, b, a, 4, rd, 51)); }
void rv_divu(i64 rd, i64 a, i64 b)   { rv_w(rv_r(1, b, a, 5, rd, 51)); }
void rv_rem(i64 rd, i64 a, i64 b)    { rv_w(rv_r(1, b, a, 6, rd, 51)); }
void rv_remu(i64 rd, i64 a, i64 b)   { rv_w(rv_r(1, b, a, 7, rd, 51)); }
void rv_addw(i64 rd, i64 a, i64 b)   { rv_w(rv_r(0, b, a, 0, rd, 59)); }
void rv_subw(i64 rd, i64 a, i64 b)   { rv_w(rv_r(32, b, a, 0, rd, 59)); }
void rv_mulw(i64 rd, i64 a, i64 b)   { rv_w(rv_r(1, b, a, 0, rd, 59)); }
// with a number of 12 bits: addi slti sltiu xori ori andi (and addiw); shifts by a constant (6 bits on RV64): slli srli srai
void rv_addi(i64 rd, i64 a, i64 imm)  { rv_w(rv_i(imm, a, 0, rd, 19)); }
void rv_slti(i64 rd, i64 a, i64 imm)  { rv_w(rv_i(imm, a, 2, rd, 19)); }
void rv_sltiu(i64 rd, i64 a, i64 imm) { rv_w(rv_i(imm, a, 3, rd, 19)); }
void rv_xori(i64 rd, i64 a, i64 imm)  { rv_w(rv_i(imm, a, 4, rd, 19)); }
void rv_ori(i64 rd, i64 a, i64 imm)   { rv_w(rv_i(imm, a, 6, rd, 19)); }
void rv_andi(i64 rd, i64 a, i64 imm)  { rv_w(rv_i(imm, a, 7, rd, 19)); }
void rv_addiw(i64 rd, i64 a, i64 imm) { rv_w(rv_i(imm, a, 0, rd, 27)); }
void rv_slli(i64 rd, i64 a, i64 sh) { rv_w(rv_i(sh, a, 1, rd, 19)); }
void rv_srli(i64 rd, i64 a, i64 sh) { rv_w(rv_i(sh, a, 5, rd, 19)); }
void rv_srai(i64 rd, i64 a, i64 sh) { rv_w(rv_i(1024 | sh, a, 5, rd, 19)); }
// loads: lb lh lw ld lbu lhu lwu  (rd = memory[a + off]); stores: sb sh sw sd  (memory[a + off] = b)
void rv_lb(i64 rd, i64 a, i64 off)  { rv_w(rv_i(off, a, 0, rd, 3)); }
void rv_lh(i64 rd, i64 a, i64 off)  { rv_w(rv_i(off, a, 1, rd, 3)); }
void rv_lw(i64 rd, i64 a, i64 off)  { rv_w(rv_i(off, a, 2, rd, 3)); }
void rv_ld(i64 rd, i64 a, i64 off)  { rv_w(rv_i(off, a, 3, rd, 3)); }
void rv_lbu(i64 rd, i64 a, i64 off) { rv_w(rv_i(off, a, 4, rd, 3)); }
void rv_lhu(i64 rd, i64 a, i64 off) { rv_w(rv_i(off, a, 5, rd, 3)); }
void rv_lwu(i64 rd, i64 a, i64 off) { rv_w(rv_i(off, a, 6, rd, 3)); }
void rv_sb(i64 b, i64 a, i64 off) { rv_w(rv_s(off, b, a, 0, 35)); }
void rv_sh(i64 b, i64 a, i64 off) { rv_w(rv_s(off, b, a, 1, 35)); }
void rv_sw(i64 b, i64 a, i64 off) { rv_w(rv_s(off, b, a, 2, 35)); }
void rv_sd(i64 b, i64 a, i64 off) { rv_w(rv_s(off, b, a, 3, 35)); }
// branches (the offset is counted from this instruction): beq bne blt bge bltu bgeu
void rv_beq(i64 a, i64 b, i64 off)  { rv_w(rv_b(off, b, a, 0, 99)); }
void rv_bne(i64 a, i64 b, i64 off)  { rv_w(rv_b(off, b, a, 1, 99)); }
void rv_blt(i64 a, i64 b, i64 off)  { rv_w(rv_b(off, b, a, 4, 99)); }
void rv_bge(i64 a, i64 b, i64 off)  { rv_w(rv_b(off, b, a, 5, 99)); }
void rv_bltu(i64 a, i64 b, i64 off) { rv_w(rv_b(off, b, a, 6, 99)); }
void rv_bgeu(i64 a, i64 b, i64 off) { rv_w(rv_b(off, b, a, 7, 99)); }
// jumps and the rest
void rv_jal(i64 rd, i64 off)  { rv_w(rv_j(off, rd, 111)); }
void rv_jalr(i64 rd, i64 a, i64 off) { rv_w(rv_i(off, a, 0, rd, 103)); }
void rv_lui(i64 rd, i64 imm20)   { rv_w(rv_u(imm20, rd, 55)); }
void rv_auipc(i64 rd, i64 imm20) { rv_w(rv_u(imm20, rd, 23)); }
void rv_ecall() { rv_w(115); }
void rv_ebreak() { rv_w(1048691); }
void rv_mv(i64 rd, i64 a) { rv_addi(rd, a, 0); }
void rv_ret() { rv_jalr(0, 1, 0); }
// the A extension (atomics): amoswap.d amoadd.d amoand.d amoor.d amoxor.d (aq and rl are 0), lr.d, sc.d
void rv_amo(i64 f5, i64 rd, i64 addr, i64 src, i64 f3) { rv_w(rv_r(f5 << 2, src, addr, f3, rd, 47)); }
void rv_amoswap_d(i64 rd, i64 addr, i64 src) { rv_amo(1, rd, addr, src, 3); }
void rv_amoadd_d(i64 rd, i64 addr, i64 src)  { rv_amo(0, rd, addr, src, 3); }
void rv_amoxor_d(i64 rd, i64 addr, i64 src)  { rv_amo(4, rd, addr, src, 3); }
void rv_amoand_d(i64 rd, i64 addr, i64 src)  { rv_amo(12, rd, addr, src, 3); }
void rv_amoor_d(i64 rd, i64 addr, i64 src)   { rv_amo(8, rd, addr, src, 3); }
void rv_lr_d(i64 rd, i64 addr)  { rv_amo(2, rd, addr, 0, 3); }
void rv_sc_d(i64 rd, i64 addr, i64 src) { rv_amo(3, rd, addr, src, 3); }
// load a number into a register: addi when it fits 12 bits, lui + addiw for 32 bits, else the upper part, a shift and the lower part (up to 8 instructions)
void rv_li(i64 rd, i64 v) {
    if rv_fits12(v) { rv_addi(rd, 0, v); return; }
    if v > 2147483647 && (v & (v + 1)) == 0 {                     // the low n bits: all ones, shifted right
        i64 nb = 0;
        while ((v >> nb) & 1) == 1 && nb < 64 { nb += 1; }
        rv_addi(rd, 0, -1);
        rv_srli(rd, rd, 64 - nb);
        return;
    }
    if v >= -2147483648 && v <= 2147483647 {
        i64 lo = ((v & 4095) xor 2048) - 2048;                 // the lower 12 bits as a signed number
        i64 hi = ((v - lo) >> 12) & 1048575;
        rv_lui(rd, hi);
        if lo != 0 { rv_addiw(rd, rd, lo); }
        return;
    }
    i64 lo2 = ((v & 4095) xor 2048) - 2048;
    rv_li(rd, (v - lo2) >> 12);
    rv_slli(rd, rd, 12);
    if lo2 != 0 { rv_addi(rd, rd, lo2); }
}
// the floating point extensions F and D: f0..f31 are numbered 0..31 too. rm: 7 the mode of the register, 1 towards zero, 2 down, 3 up.
i64 rv_fp(i64 f7, i64 rs2, i64 rs1, i64 rm, i64 rd) { return rv_r(f7, rs2, rs1, rm, rd, 83); }
void rv_fld(i64 fd, i64 a, i64 off) { rv_w(rv_i(off, a, 3, fd, 7)); }
void rv_fsd(i64 fs, i64 a, i64 off) { rv_w(rv_s(off, fs, a, 3, 39)); }
void rv_flw(i64 fd, i64 a, i64 off) { rv_w(rv_i(off, a, 2, fd, 7)); }
void rv_fsw(i64 fs, i64 a, i64 off) { rv_w(rv_s(off, fs, a, 2, 39)); }
void rv_fadd_d(i64 rd, i64 a, i64 b) { rv_w(rv_fp(1, b, a, 7, rd)); }
void rv_fsub_d(i64 rd, i64 a, i64 b) { rv_w(rv_fp(5, b, a, 7, rd)); }
void rv_fmul_d(i64 rd, i64 a, i64 b) { rv_w(rv_fp(9, b, a, 7, rd)); }
void rv_fdiv_d(i64 rd, i64 a, i64 b) { rv_w(rv_fp(13, b, a, 7, rd)); }
void rv_fsqrt_d(i64 rd, i64 a) { rv_w(rv_fp(45, 0, a, 7, rd)); }
void rv_fsgnj_d(i64 rd, i64 a, i64 b) { rv_w(rv_fp(17, b, a, 0, rd)); }
void rv_fsgnjx_d(i64 rd, i64 a, i64 b) { rv_w(rv_fp(17, b, a, 2, rd)); }
void rv_fsgnjn_d(i64 rd, i64 a, i64 b) { rv_w(rv_fp(17, b, a, 1, rd)); }
void rv_feq_d(i64 rd, i64 a, i64 b) { rv_w(rv_fp(81, b, a, 2, rd)); }
void rv_flt_d(i64 rd, i64 a, i64 b) { rv_w(rv_fp(81, b, a, 1, rd)); }
void rv_fle_d(i64 rd, i64 a, i64 b) { rv_w(rv_fp(81, b, a, 0, rd)); }
void rv_fcvt_d_l(i64 fd, i64 rs) { rv_w(rv_fp(105, 2, rs, 7, fd)); }
void rv_fcvt_l_d(i64 rd, i64 fs, i64 rm) { rv_w(rv_fp(97, 2, fs, rm, rd)); }
void rv_fmv_x_d(i64 rd, i64 fs) { rv_w(rv_fp(113, 0, fs, 0, rd)); }
void rv_fmv_d_x(i64 fd, i64 rs) { rv_w(rv_fp(121, 0, rs, 0, fd)); }
void rv_fadd_s(i64 rd, i64 a, i64 b) { rv_w(rv_fp(0, b, a, 7, rd)); }
void rv_fsub_s(i64 rd, i64 a, i64 b) { rv_w(rv_fp(4, b, a, 7, rd)); }
void rv_fmul_s(i64 rd, i64 a, i64 b) { rv_w(rv_fp(8, b, a, 7, rd)); }
void rv_fdiv_s(i64 rd, i64 a, i64 b) { rv_w(rv_fp(12, b, a, 7, rd)); }
void rv_fsqrt_s(i64 rd, i64 a) { rv_w(rv_fp(44, 0, a, 7, rd)); }
void rv_feq_s(i64 rd, i64 a, i64 b) { rv_w(rv_fp(80, b, a, 2, rd)); }
void rv_fcvt_s_d(i64 fd, i64 fs) { rv_w(rv_fp(32, 1, fs, 7, fd)); }
void rv_fcvt_d_s(i64 fd, i64 fs) { rv_w(rv_fp(33, 0, fs, 0, fd)); }
void rv_fcvt_s_l(i64 fd, i64 rs) { rv_w(rv_fp(104, 2, rs, 7, fd)); }
void rv_fcvt_l_s(i64 rd, i64 fs, i64 rm) { rv_w(rv_fp(96, 2, fs, rm, rd)); }
void rv_fmv_x_w(i64 rd, i64 fs) { rv_w(rv_fp(112, 0, fs, 0, rd)); }
void rv_fmv_w_x(i64 fd, i64 rs) { rv_w(rv_fp(120, 0, rs, 0, fd)); }
void rv_fence() { rv_w(53477391); }                                       // fence rw, rw
