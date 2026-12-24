// jc_ir.j -- the intermediate representation (IR) of Jcmp: design in docs/design/03-ir.md (option I1).
//
// A function is a list of basic blocks. A block is a run of instructions (in order, one block after the other in the arrays) and ends
// with exactly one terminator (jmp, br, ret, trap). Instructions are three-address code on virtual registers ("vregs"): a vreg is a
// number, it can be assigned many times (this is not SSA), and has a class: 0 = a 64-bit whole number or pointer, 1 = a double.
// Memory is touched only by load / store with a width. The IR does not know the machine: the back end gives it registers and code.
//
// The arrays below hold ONE function at a time (ir_reset starts a new one).

#define IR_MAXI 65536
#define IR_MAXB 8192
#define IR_MAXV 65536
#define IR_MAXA 262144

// the opcodes
#define IR_CONST 1           // d = k                              (a 64-bit whole number)
#define IR_COPY 2            // d = a
#define IR_ADD 3             // d = a + b|k      (all the arithmetic below: b is a vreg, or the number k when ir_bi is 1)
#define IR_SUB 4
#define IR_MUL 5
#define IR_SDIV 6
#define IR_UDIV 7
#define IR_AND 8
#define IR_OR 9
#define IR_XOR 10
#define IR_SHL 11
#define IR_LSHR 12
#define IR_ASHR 13
#define IR_MULHS 14          // d = the high 64 bits of the signed product a * b
#define IR_NEG 15            // d = -a
#define IR_NOT 16            // d = ~a
#define IR_EXT 17            // d = a extended from k bits (k = 8, 16, 32; ir_w = 1: signed, 0: unsigned)
#define IR_SETCC 18          // d = (a cc b|k) ? 1 : 0           (cc: see below)
#define IR_LOAD 19           // d = memory[a + k]                  (ir_w: bytes 1 2 4 8, negative: signed)
#define IR_STORE 20          // memory[a + k] = b                  (ir_w: bytes 1 2 4 8)
#define IR_FADD 21           // d = a + b   (doubles)
#define IR_FSUB 22
#define IR_FMUL 23
#define IR_FDIV 24
#define IR_FSQRT 25          // d = sqrt(a)
#define IR_FNEG 26
#define IR_FABS 27
#define IR_FFLOOR 28
#define IR_I2F 29            // d (double) = a (whole number)
#define IR_F2I 30            // d (whole number) = a (double), towards 0
#define IR_BITS2F 31         // d (double) = the bits a (whole number)
#define IR_F2BITS 32         // d (whole number) = the bits of a (double)
#define IR_FSETCC 33         // d = (a cc b) ? 1 : 0  (doubles; false if one is not a number)
#define IR_ADDR_SLOT 34      // d = the address of the slot k of the frame (plus ir_b, a number)
#define IR_ADDR_GLOBAL 35    // d = the address of the global area + k
#define IR_ADDR_FUNC 36      // d = the address of the function named ir_name[k]
#define IR_CALL 37           // d = name(args)       (the function is ir_name[k]; the arguments are in ir_args)
#define IR_CALLIND 38        // d = a(args)           (a function pointer)
#define IR_SYSCALL 39        // d = the system call a(args)
#define IR_JMP 40            // go to the block t1
#define IR_BR 41             // if a cc b|k go to the block t1, else to t2
#define IR_FBR 42            // if the doubles a cc b: t1, else t2
#define IR_RET 43            // return a (a = 0: no value)
#define IR_TRAP 44           // the program cannot get here (a call that never returns)
#define IR_PARAM 45          // d = the argument number k of the function (made at the start of the first block)
#define IR_FTRUNC 46         // d = a rounded towards 0 (a double)
#define IR_FCEIL 47          // d = a rounded up (a double)
#define IR_CLZ 48            // d = the number of bits 0 in front of the first bit 1 of a (64 for 0)
#define IR_RBIT 49           // d = the bits of a in the other order (first <-> last)
#define IR_BSWAP 50          // d = the 8 bytes of a in the other order
#define IR_ROTR 51           // d = a turned right by b|k places (modulo 64)
#define IR_POPCNT 52         // d = the number of bits 1 in a
#define IR_NOP 53            // nothing (an instruction that a pass removed)
#define IR_FCONST 54         // d (double) = the double whose bits are k
#define IR_VOP 55            // d (a 128-bit vector, class 2) = a op b (vectors); ir_k: 0 fadd 1 fsub 2 fmul 3 fdiv 4 add 5 sub 6 mul 7 and 8 orr 9 eor 10 ushl (shift left by the lane of b) 12 cmeq 13 cmgt 14 cmge (lanes of all ones / zeros); ir_w: 1 = .2d, 2 = .4s, 3 = .16b
#define IR_VDUP 56           // d (a vector) = the whole number a in every lane (ir_w as for IR_VOP: a 64-bit or a 32-bit lane)
#define IR_F32IN 59          // d (a double register that holds a 32-bit float) = the float whose bits are the low 32 bits of a (fmov sD, wA)
#define IR_F32OUT 60         // d (a whole number) = the 32 bits of the float a, other bits 0 (fmov wD, sA)
#define IR_FADD32 61         // d = a + b  (the floats in the double registers: the instructions with s registers)
#define IR_FSUB32 62
#define IR_FMUL32 63
#define IR_FDIV32 64
#define IR_FUN32 65          // d = a with ir_k: 0 negated, 1 absolute, 2 square root (floats)
#define IR_FCVT_DS 66        // d (float) = a (double) rounded to a float (fcvt sD, dA)
#define IR_FCVT_SD 67        // d (double) = a (float) (fcvt dD, sA)
#define IR_I2F32 68          // d (float) = the whole number a (scvtf sD, xA)
#define IR_F32TOI 69         // d (whole number) = the float a towards 0 (fcvtzs xD, sA)
#define IR_LCALL 72          // call the code of block t1 inside this function (ARM32 only: a defer body; it shares the frame; it returns with IR_LRET)
#define IR_LRET 73           // return from a local call: jump to the address in v31
#define IR_LENTRY 74         // the first instruction of a block that is called locally: v31 = the return address
#define IR_ADDR_BLOCK 75     // d = the address of a routine that runs the block t1 as a local call on the frame of this function (x0 = the frame pointer)
#define IR_RAW 76             // ARM32 only: one machine word that the program wrote itself (raw<u32>[...], ir_k = the word); the registers r0 .. r9 hold x0 .. x9 around a run of them
#define IR_ATOMIC 71         // d = an atomic operation on the word at the address args[0] (ir_k: the code of the built-in, see ast_fop_of 20..28); args[1], args[2] the values
#define IR_ROTR32 70         // d = the low 32 bits of a turned right by b|k places (0..31); the upper half of d is 0 (ror wD, wA, #k)
#define IR_VLANE 57          // d (a whole number or a double) = the lane of the vector a that starts at byte ir_k (ir_w: 8, 4 or -4 = signed)
#define IR_VINS 58           // d (a vector) = a with the lane at byte ir_k replaced by b (ir_w: 8 or 4)

// the conditions (cc) of IR_SETCC and IR_BR
#define IR_EQ 0
#define IR_NE 1
#define IR_LT 2
#define IR_LE 3
#define IR_GT 4
#define IR_GE 5
#define IR_ULT 6
#define IR_ULE 7
#define IR_UGT 8
#define IR_UGE 9

// the instructions
i64^ ir_op;
i64^ ir_d;           // the vreg that gets the result (0 = none)
i64^ ir_a;           // the first operand (a vreg, 0 = none)
i64^ ir_b;           // the second operand (a vreg, or a number when ir_bi is 1)
i64^ ir_bi;          // 1: ir_b is a number
i64^ ir_k;           // a number: the constant, the offset, the condition, the bits of an extension, the index of a name
i64^ ir_w;           // the width of a load / store, the sign of an extension
i64^ ir_t1;          // the blocks that a jump goes to
i64^ ir_t2;
i64^ ir_line;          // -xlines: ln_mark of the statement that made the instruction (0: none)
i64 gl_mark;                    // the mark that the next ir_add gives
i64^ ir_as;          // the arguments of a call: ir_args[ir_as .. ir_as + ir_ac)
i64^ ir_ac;
i64^ ir_args;
i64 ir_nargs;
i64 ir_n;                    // how many instructions

// the blocks
i64^ ir_bs;          // the first instruction of the block
i64^ ir_be;          // one after the last one
i64^ ir_blab;        // the number of the label of the block in the assembler text (for the printer; -1 = none)
i64 ir_nb;
i64 ir_cur;                  // the block that gets the next instruction
i64 ir_lastb;                // the block that is written last by the lowering (the one that falls into the epilogue / makes the exit call)

// the vregs: the class (0 whole number / pointer, 1 double)
i64^ ir_vcls;
i64 ir_nv;

// the slots of the frame: the size in bytes and the place from the frame pointer
i64^ ir_slot_off;
i64^ ir_slot_size;
i64 ir_nslots;

// the names of the functions that the code calls (ir_name[i], 64 characters each)
char^ ir_name;
i64 ir_nnames;
char^ ir_fname;          // the name of the function
i64 ir_nofma_fn;             // the function has a vector loop: no fused multiply-add in its text
char^ nofma_names;     // the names of the functions that have one (64 characters each), for the register pass
i64 nofma_n;

void nofma_add(char^ name) {
    if nofma_n < 256 {
        i64 k = 0;
        while name[k] != 0 && k < 63 {
            nofma_names[nofma_n * 64 + k] = name[k];
            k += 1;
        }
        nofma_names[nofma_n * 64 + k] = 0;
        nofma_n += 1;
    }
}

// is the function whose label line is the text s ("name:") on the list?
bool nofma_has(char^ label) {
    i64 u = 0;
    while u < nofma_n {
        i64 k = 0;
        while nofma_names[u * 64 + k] != 0 && nofma_names[u * 64 + k] == label[k] { k += 1; }
        if nofma_names[u * 64 + k] == 0 && label[k] == ':' { return true; }
        u += 1;
    }
    return false;
}
i64 op_changed;              // 1: the function is written again from the IR
i64 ir_pre = 1;              // the peephole pass runs before the lifting too
i64 ir_off;                       // -iroff N: bits of ir_opt that are switched off after the command line is read
i64 ir_opt = 1409331437;           // the passes: 1 constants out of loops, 2 allocator, 4 cleaning, 8 value numbering, 32 double round trips, 64 always write back
i64 inl_off;                // -noinl: no inlining
i64 ir_mode = 2;            // 0 off (-noir), 1 -irstat, 2 lift and write back, 3 -irdump
i64 lf_frame;                // the size of the frame that the prologue made
i64 lf_hint_n;               // the hint line ";H ..." of the function (kept for the register pass)
char^ lf_hint_text;

void ir_reset(char^ name) {
    str_copy(ir_fname, name, 128);
    ir_n = 0;
    gl_mark = 0;
    ir_nargs = 0;
    ir_nb = 0;
    ir_cur = 0 - 1;
    ir_nv = 1;                                 // the vreg 0 means "none"
    ir_nslots = 0;
    ir_nnames = 0;
    ir_nofma_fn = 0;
}

// a new vreg of the class cls
i64 ir_vreg(i64 cls) {
    if ir_nv >= IR_MAXV { die("the IR has too many virtual registers in one function"); }
    ir_vcls[ir_nv] = cls;
    ir_nv += 1;
    return ir_nv - 1;
}

// a new block (it gets the instructions that follow ir_set_block); label: its number in the assembler text, or -1
i64 ir_new_block(i64 label) {
    if ir_nb >= IR_MAXB { die("the IR has too many blocks in one function"); }
    ir_bs[ir_nb] = ir_n;
    ir_be[ir_nb] = ir_n;
    ir_blab[ir_nb] = label;
    ir_nb += 1;
    return ir_nb - 1;
}

// the instructions of one block are written one after the other: only the last block can get more
void ir_set_block(i64 b) {
    ir_cur = b;
}

// the number of a name of a function (the same text gives the same number)
i64 ir_name_index(char^ name) {
    i64 i = 0;
    while i < ir_nnames {
        if ir_name[i * 64] == name[0] && str_eq(ir_name + i * 64, name) { return i; }
        i += 1;
    }
    if ir_nnames >= 4096 { die("the IR has too many names in one function"); }
    str_copy(ir_name + ir_nnames * 64, name, 64);
    ir_nnames += 1;
    return ir_nnames - 1;
}

// one instruction at the end of the current block; returns its number
i64 ir_add(i64 op, i64 d, i64 a, i64 b, i64 bi, i64 k) {
    if ir_n >= IR_MAXI { die("the IR has too many instructions in one function"); }
    if ir_cur < 0 || ir_cur != ir_nb - 1 { die("internal error: an IR instruction was written into a block that is not the last one"); }
    i64 i = ir_n;
    ir_op[i] = op;
    ir_d[i] = d;
    ir_a[i] = a;
    ir_b[i] = b;
    ir_bi[i] = bi;
    ir_k[i] = k;
    ir_w[i] = 0;
    ir_t1[i] = 0 - 1;
    ir_t2[i] = 0 - 1;
    ir_as[i] = 0;
    ir_line[i] = gl_mark;
    ir_ac[i] = 0;
    ir_n += 1;
    ir_be[ir_cur] = ir_n;
    return i;
}

// the arguments of the call i (the vregs are copied)
void ir_set_args(i64 i, i64 count, i64^ vregs) {
    if ir_nargs + count >= IR_MAXA { die("the IR has too many call arguments in one function"); }
    ir_as[i] = ir_nargs;
    ir_ac[i] = count;
    i64 k = 0;
    while k < count {
        ir_args[ir_nargs] = vregs[k];
        ir_nargs += 1;
        k += 1;
    }
}

bool ir_is_term(i64 op) {
    return op == IR_JMP || op == IR_BR || op == IR_FBR || op == IR_RET || op == IR_TRAP || op == IR_LRET;
}

// ---------------------------------------------------------------------------------------------- the printer

char^ ir_opname(i64 op) {
    if op == IR_CONST { return "const"; }
    if op == IR_COPY { return "copy"; }
    if op == IR_ADD { return "add"; }
    if op == IR_SUB { return "sub"; }
    if op == IR_MUL { return "mul"; }
    if op == IR_SDIV { return "sdiv"; }
    if op == IR_UDIV { return "udiv"; }
    if op == IR_AND { return "and"; }
    if op == IR_OR { return "or"; }
    if op == IR_XOR { return "xor"; }
    if op == IR_SHL { return "shl"; }
    if op == IR_LSHR { return "lshr"; }
    if op == IR_ASHR { return "ashr"; }
    if op == IR_MULHS { return "mulhs"; }
    if op == IR_NEG { return "neg"; }
    if op == IR_NOT { return "not"; }
    if op == IR_EXT { return "ext"; }
    if op == IR_SETCC { return "setcc"; }
    if op == IR_LOAD { return "load"; }
    if op == IR_STORE { return "store"; }
    if op == IR_FADD { return "fadd"; }
    if op == IR_FSUB { return "fsub"; }
    if op == IR_FMUL { return "fmul"; }
    if op == IR_FDIV { return "fdiv"; }
    if op == IR_FSQRT { return "fsqrt"; }
    if op == IR_FNEG { return "fneg"; }
    if op == IR_FABS { return "fabs"; }
    if op == IR_FFLOOR { return "ffloor"; }
    if op == IR_I2F { return "i2f"; }
    if op == IR_F2I { return "f2i"; }
    if op == IR_BITS2F { return "bits2f"; }
    if op == IR_F2BITS { return "f2bits"; }
    if op == IR_FSETCC { return "fsetcc"; }
    if op == IR_ADDR_SLOT { return "addr.slot"; }
    if op == IR_ADDR_GLOBAL { return "addr.global"; }
    if op == IR_ADDR_FUNC { return "addr.func"; }
    if op == IR_CALL { return "call"; }
    if op == IR_CALLIND { return "callind"; }
    if op == IR_ATOMIC { return "atomic"; }
    if op == IR_RAW { return "raw"; }
    if op == IR_LCALL { return "lcall"; }
    if op == IR_LRET { return "lret"; }
    if op == IR_LENTRY { return "lentry"; }
    if op == IR_ADDR_BLOCK { return "addr_block"; }
    if op == IR_SYSCALL { return "syscall"; }
    if op == IR_JMP { return "jmp"; }
    if op == IR_BR { return "br"; }
    if op == IR_FBR { return "fbr"; }
    if op == IR_RET { return "ret"; }
    if op == IR_TRAP { return "trap"; }
    if op == IR_PARAM { return "param"; }
    if op == IR_FTRUNC { return "ftrunc"; }
    if op == IR_FCEIL { return "fceil"; }
    if op == IR_CLZ { return "clz"; }
    if op == IR_RBIT { return "rbit"; }
    if op == IR_BSWAP { return "bswap"; }
    if op == IR_ROTR { return "rotr"; }
    if op == IR_ROTR32 { return "rotr32"; }
    if op == IR_POPCNT { return "popcnt"; }
    if op == IR_NOP { return "nop"; }
    if op == IR_FCONST { return "fconst"; }
    if op == IR_VOP { return "vop"; }
    if op == IR_VDUP { return "vdup"; }
    if op == IR_VLANE { return "vlane"; }
    if op == IR_F32IN { return "f32in"; }
    if op == IR_F32OUT { return "f32out"; }
    if op == IR_FADD32 { return "fadd32"; }
    if op == IR_FSUB32 { return "fsub32"; }
    if op == IR_FMUL32 { return "fmul32"; }
    if op == IR_FDIV32 { return "fdiv32"; }
    if op == IR_FUN32 { return "fun32"; }
    if op == IR_FCVT_DS { return "fcvt.ds"; }
    if op == IR_FCVT_SD { return "fcvt.sd"; }
    if op == IR_I2F32 { return "i2f32"; }
    if op == IR_F32TOI { return "f32toi"; }
    if op == IR_VINS { return "vins"; }
    return "?";
}

char^ ir_ccname(i64 cc) {
    if cc == IR_EQ { return "eq"; }
    if cc == IR_NE { return "ne"; }
    if cc == IR_LT { return "lt"; }
    if cc == IR_LE { return "le"; }
    if cc == IR_GT { return "gt"; }
    if cc == IR_GE { return "ge"; }
    if cc == IR_ULT { return "ult"; }
    if cc == IR_ULE { return "ule"; }
    if cc == IR_UGT { return "ugt"; }
    return "uge";
}

// the text of the IR goes to the output buffer of the printer
char^ ir_pbuf;
i64 ir_plen;

void ir_pc(i64 c) {
    if ir_plen < 1048570 {
        ir_pbuf[ir_plen] = c;
        ir_plen += 1;
    }
}

void ir_ps(char^ s) {
    i64 i = 0;
    while s[i] != 0 {
        ir_pc(s[i]);
        i += 1;
    }
}

void ir_pn(i64 v) {
    if v < 0 {
        ir_pc('-');
        v = 0 - v;
    }
    if v == 0 {
        ir_pc('0');
        return;
    }
    char d[24];
    i64 n = 0;
    while v > 0 {
        d[n] = '0' + v % 10;
        v = v / 10;
        n += 1;
    }
    while n > 0 {
        n -= 1;
        ir_pc(d[n]);
    }
}

void ir_pv(i64 v) {
    if ir_vcls[v] == 1 { ir_pc('f'); } else { ir_pc('v'); }
    ir_pn(v);
}

// the second operand: a vreg or a number
void ir_pb(i64 i) {
    if ir_bi[i] == 1 { ir_pn(ir_b[i]); } else { ir_pv(ir_b[i]); }
}

void ir_print_instr(i64 i) {
    i64 op = ir_op[i];
    ir_ps("    ");
    if ir_d[i] != 0 {
        ir_pv(ir_d[i]);
        ir_ps(" = ");
    }
    ir_ps(ir_opname(op));
    if op == IR_CONST || op == IR_PARAM || op == IR_FCONST {
        ir_pc(' ');
        ir_pn(ir_k[i]);
    } else if op == IR_COPY || op == IR_NEG || op == IR_NOT || op == IR_CLZ || op == IR_RBIT || op == IR_BSWAP || op == IR_POPCNT || op == IR_FSQRT || op == IR_FNEG || op == IR_FABS || op == IR_FFLOOR || op == IR_FTRUNC || op == IR_FCEIL || op == IR_I2F || op == IR_F2I || op == IR_BITS2F || op == IR_F2BITS || op == IR_F32IN || op == IR_F32OUT || op == IR_FUN32 || op == IR_FCVT_DS || op == IR_FCVT_SD || op == IR_I2F32 || op == IR_F32TOI {
        ir_pc(' ');
        ir_pv(ir_a[i]);
    } else if op == IR_VOP {
        ir_pc('.');
        ir_pn(ir_k[i]);
        ir_pc('.');
        ir_pn(ir_w[i]);
        ir_pc(' ');
        ir_pv(ir_a[i]);
        ir_ps(", ");
        ir_pv(ir_b[i]);
    } else if op == IR_VLANE {
        ir_pc('.');
        ir_pn(ir_w[i]);
        ir_pc(' ');
        ir_pv(ir_a[i]);
        ir_ps(" + ");
        ir_pn(ir_k[i]);
    } else if op == IR_VINS {
        ir_pc('.');
        ir_pn(ir_w[i]);
        ir_pc(' ');
        ir_pv(ir_a[i]);
        ir_ps(" + ");
        ir_pn(ir_k[i]);
        ir_ps(", ");
        ir_pv(ir_b[i]);
    } else if op == IR_VDUP {
        ir_pc('.');
        ir_pn(ir_w[i]);
        ir_pc(' ');
        ir_pv(ir_a[i]);
    } else if op == IR_EXT {
        ir_pc(' ');
        ir_pv(ir_a[i]);
        if ir_w[i] == 1 { ir_ps(" signed "); } else { ir_ps(" unsigned "); }
        ir_pn(ir_k[i]);
    } else if op == IR_SETCC || op == IR_FSETCC {
        ir_pc('.');
        ir_ps(ir_ccname(ir_k[i]));
        ir_pc(' ');
        ir_pv(ir_a[i]);
        ir_ps(", ");
        ir_pb(i);
    } else if op == IR_LOAD {
        ir_pc('.');
        ir_pn(ir_w[i]);
        ir_ps(" [");
        ir_pv(ir_a[i]);
        if ir_k[i] != 0 {
            ir_ps(" + ");
            ir_pn(ir_k[i]);
        }
        ir_pc(']');
    } else if op == IR_STORE {
        ir_pc('.');
        ir_pn(ir_w[i]);
        ir_ps(" [");
        ir_pv(ir_a[i]);
        if ir_k[i] != 0 {
            ir_ps(" + ");
            ir_pn(ir_k[i]);
        }
        ir_ps("], ");
        ir_pv(ir_b[i]);
    } else if op == IR_ADDR_SLOT {
        ir_ps(" slot");
        ir_pn(ir_k[i]);
        if ir_b[i] != 0 {
            ir_ps(" + ");
            ir_pn(ir_b[i]);
        }
    } else if op == IR_ADDR_GLOBAL {
        ir_pc(' ');
        ir_pn(ir_k[i]);
    } else if op == IR_ADDR_FUNC {
        ir_pc(' ');
        ir_ps(ir_name + ir_k[i] * 64);
    } else if op == IR_CALL || op == IR_CALLIND || op == IR_SYSCALL {
        ir_pc(' ');
        if op == IR_CALL {
            ir_ps(ir_name + ir_k[i] * 64);
        } else {
            ir_pv(ir_a[i]);
        }
        ir_pc('(');
        i64 k = 0;
        while k < ir_ac[i] {
            if k > 0 { ir_ps(", "); }
            ir_pv(ir_args[ir_as[i] + k]);
            k += 1;
        }
        ir_pc(')');
    } else if op == IR_JMP {
        ir_ps(" B");
        ir_pn(ir_t1[i]);
    } else if op == IR_BR || op == IR_FBR {
        ir_pc('.');
        ir_ps(ir_ccname(ir_k[i]));
        ir_pc(' ');
        ir_pv(ir_a[i]);
        ir_ps(", ");
        ir_pb(i);
        ir_ps(" -> B");
        ir_pn(ir_t1[i]);
        ir_ps(", B");
        ir_pn(ir_t2[i]);
    } else if op == IR_RET {
        if ir_a[i] != 0 {
            ir_pc(' ');
            ir_pv(ir_a[i]);
        }
    } else if op == IR_TRAP || op == IR_LRET || op == IR_LENTRY {
    } else if op == IR_LCALL || op == IR_ADDR_BLOCK {
        ir_ps(" B");
        ir_pn(ir_t1[i]);
    } else {
        // the arithmetic: a, b
        ir_pc(' ');
        ir_pv(ir_a[i]);
        ir_ps(", ");
        ir_pb(i);
    }
    ir_pc(10);
}

// the whole function as text in ir_pbuf (ir_plen bytes)
void ir_print() {
    ir_plen = 0;
    ir_ps("function ");
    ir_ps(ir_fname);
    ir_ps("  (");
    ir_pn(ir_nb);
    ir_ps(" blocks, ");
    ir_pn(ir_n);
    ir_ps(" instructions, ");
    ir_pn(ir_nv - 1);
    ir_ps(" vregs, ");
    ir_pn(ir_nslots);
    ir_ps(" slots)\n");
    i64 b = 0;
    while b < ir_nb {
        ir_ps("  B");
        ir_pn(b);
        if ir_blab[b] >= 0 {
            ir_ps("  (L");
            ir_pn(ir_blab[b]);
            ir_pc(')');
        }
        ir_ps(":\n");
        i64 i = ir_bs[b];
        while i < ir_be[b] {
            ir_print_instr(i);
            i += 1;
        }
        b += 1;
    }
}

// ---------------------------------------------------------------------------------------------- the checker

char^ ir_err;

// does the instruction use the vreg v as an operand? (for the checker)
bool ir_uses_b(i64 op) {
    return op >= IR_ADD && op <= IR_MULHS || op == IR_ROTR || op == IR_ROTR32 || op == IR_SETCC || op == IR_FSETCC || op == IR_BR || op == IR_FBR || op == IR_STORE || (op >= IR_FADD && op <= IR_FDIV) || op == IR_VOP || op == IR_VINS || (op >= IR_FADD32 && op <= IR_FDIV32);
}

// 1 if the function is well made, else 0 and the message in ir_err
i64 ir_check() {
    ir_err[0] = 0;
    if ir_nb == 0 {
        str_copy(ir_err, "no blocks", 200);
        return 0;
    }
    i64 b = 0;
    while b < ir_nb {
        if ir_be[b] <= ir_bs[b] {
            str_copy(ir_err, "a block has no instructions", 200);
            return 0;
        }
        i64 i = ir_bs[b];
        while i < ir_be[b] {
            i64 op = ir_op[i];
            bool last = i == ir_be[b] - 1;
            if ir_is_term(op) && !last {
                str_copy(ir_err, "a jump or return in the middle of a block", 200);
                return 0;
            }
            if !ir_is_term(op) && last {
                str_copy(ir_err, "a block does not end with a jump or a return", 200);
                return 0;
            }
            if ir_d[i] < 0 || ir_d[i] >= ir_nv || ir_a[i] < 0 || ir_a[i] >= ir_nv {
                str_copy(ir_err, "a vreg that does not exist", 200);
                return 0;
            }
            if ir_uses_b(op) && ir_bi[i] == 0 && (ir_b[i] < 0 || ir_b[i] >= ir_nv) {
                str_copy(ir_err, "a vreg that does not exist (second operand)", 200);
                return 0;
            }
            if op == IR_LCALL || op == IR_ADDR_BLOCK {
                if ir_t1[i] < 0 || ir_t1[i] >= ir_nb {
                    str_copy(ir_err, "a local call of a block that does not exist", 200);
                    return 0;
                }
            }
            if op == IR_JMP || op == IR_BR || op == IR_FBR {
                if ir_t1[i] < 0 || ir_t1[i] >= ir_nb {
                    str_copy(ir_err, "a jump to a block that does not exist", 200);
                    return 0;
                }
                if op != IR_JMP && (ir_t2[i] < 0 || ir_t2[i] >= ir_nb) {
                    str_copy(ir_err, "a jump to a block that does not exist", 200);
                    return 0;
                }
            }
            // the class of the operands: a double operation works on doubles, a whole number operation on whole numbers
            i64 ca = ir_vcls[ir_a[i]];
            if ir_a[i] != 0 {
                if ((op >= IR_FADD && op <= IR_FFLOOR || op == IR_FTRUNC || op == IR_FCEIL) && ca != 1) || (op >= IR_ADD && op <= IR_MULHS && ca != 0) {
                    str_copy(ir_err, "an operand of the wrong class", 200);
                    return 0;
                }
            }
            i += 1;
        }
        b += 1;
    }
    return 1;
}

// ---------------------------------------------------------------------------------------------- a self test (jcmp -irtest)

// builds  int sum(int n) { int s = 0; for i = 0 < n; i++ { s = s + i; } return s; }  and a small function with doubles, checks and prints them
void ir_selftest() {
    ir_reset("sum");
    i64 b0 = ir_new_block(0 - 1);
    ir_set_block(b0);
    i64 n = ir_vreg(0);
    i64 s = ir_vreg(0);
    i64 i = ir_vreg(0);
    ir_add(IR_PARAM, n, 0, 0, 0, 0);
    ir_add(IR_CONST, s, 0, 0, 0, 0);
    ir_add(IR_CONST, i, 0, 0, 0, 0);
    i64 j0 = ir_add(IR_JMP, 0, 0, 0, 0, 0);
    i64 b1 = ir_new_block(0 - 1);
    ir_set_block(b1);
    i64 br = ir_add(IR_BR, 0, i, n, 0, IR_LT);
    i64 b2 = ir_new_block(0 - 1);
    ir_set_block(b2);
    ir_add(IR_ADD, s, s, i, 0, 0);
    ir_add(IR_ADD, i, i, 1, 1, 0);
    i64 j2 = ir_add(IR_JMP, 0, 0, 0, 0, 0);
    i64 b3 = ir_new_block(0 - 1);
    ir_set_block(b3);
    ir_add(IR_RET, 0, s, 0, 0, 0);
    ir_t1[j0] = b1;
    ir_t1[br] = b2;
    ir_t2[br] = b3;
    ir_t1[j2] = b1;
    if ir_check() == 0 {
        write_err("irtest: ");
        write_err(ir_err);
        write_err("\n");
        cos_exit(1);
    }
    ir_print();
    cos_write(1, ir_pbuf, ir_plen);
    // double area(ptr p) { return p[0] * p[1]; }   with a call
    ir_reset("area");
    i64 c0 = ir_new_block(0 - 1);
    ir_set_block(c0);
    i64 p = ir_vreg(0);
    i64 x = ir_vreg(1);
    i64 y = ir_vreg(1);
    i64 r = ir_vreg(1);
    i64 q = ir_vreg(0);
    ir_add(IR_PARAM, p, 0, 0, 0, 0);
    i64 ld1 = ir_add(IR_LOAD, x, p, 0, 0, 0);
    ir_w[ld1] = 8;
    i64 ld2 = ir_add(IR_LOAD, y, p, 0, 0, 8);
    ir_w[ld2] = 8;
    ir_add(IR_FMUL, r, x, y, 0, 0);
    ir_add(IR_ADDR_GLOBAL, q, 0, 0, 0, 4096);
    i64 st = ir_add(IR_STORE, 0, q, r, 0, 16);
    ir_w[st] = 8;
    i64 cl = ir_add(IR_CALL, ir_vreg(0), 0, 0, 0, ir_name_index("print_f64"));
    i64 args[2];
    args[0] = r;
    ir_set_args(cl, 1, @args);
    ir_add(IR_RET, 0, r, 0, 0, 0);
    if ir_check() == 0 {
        write_err("irtest: ");
        write_err(ir_err);
        write_err("\n");
        cos_exit(1);
    }
    ir_print();
    cos_write(1, ir_pbuf, ir_plen);
}

// the tables of this file (made by tools/tables_to_reserve.py; a program that imports only this file calls it itself)
void tables_init_jc_ir() {
    ir_op = (i64^)tbl_get((IR_MAXI) * 8);
    ir_d = (i64^)tbl_get((IR_MAXI) * 8);
    ir_a = (i64^)tbl_get((IR_MAXI) * 8);
    ir_b = (i64^)tbl_get((IR_MAXI) * 8);
    ir_bi = (i64^)tbl_get((IR_MAXI) * 8);
    ir_k = (i64^)tbl_get((IR_MAXI) * 8);
    ir_w = (i64^)tbl_get((IR_MAXI) * 8);
    ir_t1 = (i64^)tbl_get((IR_MAXI) * 8);
    ir_t2 = (i64^)tbl_get((IR_MAXI) * 8);
    ir_line = (i64^)tbl_get((IR_MAXI) * 8);
    ir_as = (i64^)tbl_get((IR_MAXI) * 8);
    ir_ac = (i64^)tbl_get((IR_MAXI) * 8);
    ir_args = (i64^)tbl_get((IR_MAXA) * 8);
    ir_bs = (i64^)tbl_get((IR_MAXB) * 8);
    ir_be = (i64^)tbl_get((IR_MAXB) * 8);
    ir_blab = (i64^)tbl_get((IR_MAXB) * 8);
    ir_vcls = (i64^)tbl_get((IR_MAXV) * 8);
    ir_slot_off = (i64^)tbl_get((1024) * 8);
    ir_slot_size = (i64^)tbl_get((1024) * 8);
    ir_name = (char^)tbl_get((262144) * 1);
    ir_fname = (char^)tbl_get((128) * 1);
    nofma_names = (char^)tbl_get((16384) * 1);
    lf_hint_text = (char^)tbl_get((16384) * 1);
    ir_pbuf = (char^)tbl_get((1048576) * 1);
    ir_err = (char^)tbl_get((200) * 1);
}
