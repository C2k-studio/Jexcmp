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

i64 X64G_GLOBAL = 268435456;                 // the address of the global area (Windows: 0x1400000, set by -target win64: the PE sections must follow each other without a gap)
#define X64G_MAXF 4096
#define X64G_MAXC 65536
#define X64G_MAXJ 16384

char^ x64g_fname;          // 64 bytes for each function
i64^ x64g_foff;         // where its code starts (x64_pos)
i64^ x64g_fok;          // 1: made, 0: not made
char^ x64g_fwhy;           // 128 bytes: why not
i64 x64g_nf;
char^ x64g_thn;                // the routines that run a defer body for the unwinder (names), and the block of each
i64^ x64g_thblk;
i64 x64g_nth;
i64 x64g_thg;                      // counts all of them (the names)
i64 x64g_cur;

char^ x64g_cname;         // the calls and the addresses of functions that wait for their target: 64 bytes for each
i64^ x64g_cat;          // the place of the 32-bit number in the code
i64^ x64g_cfn;          // the function that holds it
i64^ x64g_ckind;        // 0: call (a number relative to the next instruction), 1: the address of a function (lea rip + n)
i64 x64g_nc;

i64^ x64g_boff;           // where each block starts
i64^ x64g_jat;          // the jumps of this function to patch
i64^ x64g_jblk;
i64 x64g_nj;

i64^ x64g_vmap;           // the cell of each virtual register (-1: none yet)
i64 x64g_nvc;
i64 x64g_outb;
i64 x64g_vbase;
i64 x64g_total;
i64 x64g_bad;
char^ x64g_why;

void x64g_fail(char^ why) {
    if x64g_bad == 0 { str_copy(x64g_why, why, 128); }
    x64g_bad = 1;
}

// a function that the lifter could not read: known by name, not made
void x64g_unlifted(char^ name, char^ why) {
    if x64g_nf >= X64G_MAXF { die("the x86-64 back end: too many functions"); }
    str_copy(x64g_fname + x64g_nf * 64, name, 64);
    x64g_foff[x64g_nf] = x64_pos;
    x64g_fok[x64g_nf] = 0;
    str_copy(x64g_fwhy + x64g_nf * 128, why, 128);
    x64g_nf += 1;
}

// the cell of a virtual register (rsp + n)
// registers for the most used virtual registers: rbx, rbp, r12, r13, r14 (saved by the function that uses them).
// the counting run counts the uses by x64g_load / x64g_store; a vreg whose cell is used in any other way stays in memory.
i64^ x64g_use;
i64^ x64g_mem;
i64 x64g_rv;                     // the vreg that rax holds right now (it was just stored from rax) and where the code was then: a load of the same vreg into rax at
i64 x64g_rv_pos;                 // the same place (nothing was emitted since, and no jump comes here) is left out. -1: nothing is known
i64^ x64g_vreg;          // the register of the vreg + 1, 0: in its cell
i64^ x64g_ilo;           // the live interval of a vreg: the first and the last instruction (in the order of the blocks) that has it, made longer over the loops
i64^ x64g_ihi;
i64^ x64g_idef;          // 1: the first instruction that has the vreg only gives it a value (no read): a value made inside a loop is not carried to the next turn
i64^ x64g_nxtst;         // the vregs that start at the same instruction (a list), and the first of each instruction
i64^ x64g_headst;
i64^ x64g_pos;           // the place of the instruction in the order of the CODE (the blocks one after the other by their number; the array order can differ after op_merge_blocks)
i64^ x64g_ord;           // the instruction at a place
i64 x64g_np;             // the number of places
i64^ x64g_cum;           // how many instructions before the instruction k may change rsi, rdi, r8 .. r11 (calls, system calls, atomics ...)
i64^ x64g_regend;        // the last instruction of the interval that holds each of the five registers now
i64^ x64g_regv;          // and which vreg it is
i64^ x64g_xr;            // a double vreg that lives in xmm8 .. xmm13: the number of the register + 1, 0: in its cell (the function saves the ones it uses)
i64 opt_xreg = 1;                // 1: doubles in xmm8 .. xmm13 (no switch yet: set to 0 here to turn it off)
i64 x64g_nxs;                    // how many of the six xmm registers this function saves
i64 x64g_xsaveat;
i64 x64g_weight;                 // what a use counts now (more inside a loop)
i64 x64g_nsave;                  // how many of the five registers this function saves
i64 pe_crypt;                    // 1: the program calls crypt32 (syscall 65536 + 81 .. 83: the certificate store of Windows)
i64 pe_gui;                      // 1: the program calls USER32 / GDI32 (syscall 65536 + 59 .. 76): only then are the two DLLs imported
i64^ x64g_ftpos;   // -d: the places in the code of the table of the names (addresses to fix when the base of the code is known)
i64^ x64g_ftval;   // and what they hold: an offset in the code
i64 x64g_ftn;
// -d: where the record of the frame of the function is: [fb] = the record of the caller, [fb + 8] = the return address (the same as x29 of ARM64: __fp)
// the word [r15 + 800] of the block of the thread holds the record of the function that runs (the block has 1024 bytes, the first 792 are in use)
void x64g_fix_fntab(i64 codebase) {
    i64 i = 0;
    while i < x64g_ftn { x64_set32(x64g_ftpos[i], codebase + x64g_ftval[i]); i += 1; }
}
i64 x64g_saveat;                 // where: an offset from rsp

i64 x64g_saved_reg(i64 k) {
    if k == 0 { return X64_RBX; }
    if k == 1 { return X64_RBP; }
    return 10 + k;                                          // 12, 13, 14
}

// ---- live intervals (the second step of the speed work, docs/bench-x86-2026-12-22.md): two vregs whose intervals do not overlap may use the
// same register. An interval is [x64g_ilo, x64g_ihi] over the number of the instruction in the order of the blocks.
i64 x64g_dbg_max = 1000;           // -x64max N: only the first N vregs of a function get a register (to find the one that goes wrong)
i64 x64g_dbg_n;
i64 x64g_dbg_map;                  // -x64map: say the registers
i64 x64g_off;                      // -x64off N: the steps of the bits of N are off (1: dead instructions, 2: copies coalesced, 4: operands in their registers, 8: numbers and v29 as immediates)

void x64g_touch(i64 v, i64 i, bool isdef) {
    if v <= 0 || v >= IR_MAXV { return; }
    if x64g_ilo[v] < 0 { x64g_ilo[v] = i; x64g_idef[v] = 0; if isdef { x64g_idef[v] = 1; } }
    if i > x64g_ihi[v] { x64g_ihi[v] = i; }
}

void x64g_intervals() {
    i64 v = 0;
    while v < ir_nv && v < IR_MAXV { x64g_ilo[v] = 0 - 1; x64g_ihi[v] = 0 - 1; x64g_idef[v] = 0; v += 1; }
    // the places: the instructions in the order that the code is written (block 0, block 1 ...): after op_merge_blocks the chain of a block is at the end of the
    // arrays, so the array order is not the order of the code (an interval made from the array order was wrong for a loop whose header came later in the arrays)
    i64 np = 0;
    i64 blk = 0;
    while blk < ir_nb {
        i64 ii = ir_bs[blk];
        while ii < ir_be[blk] { x64g_pos[ii] = np; x64g_ord[np] = ii; np += 1; ii += 1; }
        blk += 1;
    }
    x64g_np = np;
    i64 p = 0;
    while p < np {
        i64 i = x64g_ord[p];
        i64 op = ir_op[i];
        // the reads first (an instruction that reads and writes the same vreg is a read at its first appearance)
        x64g_touch(ir_a[i], p, false);
        if ir_uses_b(op) && ir_bi[i] == 0 { x64g_touch(ir_b[i], p, false); }
        if op == IR_CALL || op == IR_CALLIND || op == IR_SYSCALL || op == IR_ATOMIC {
            i64 q = 0;
            while q < ir_ac[i] { x64g_touch(ir_args[ir_as[i] + q], p, false); q += 1; }
        }
        x64g_touch(ir_d[i], p, true);
        p += 1;
    }
    // a loop: a jump back to a block at or before the one it is in. What is alive when it enters, leaves, or is read before it is written
    // inside, must stay alive over the whole loop.
    i64 pass = 0;
    bool again = true;
    while again && pass < 4 {
        again = false;
        pass += 1;
        i64 e = 0;
        while e < ir_nb {
            if ir_be[e] > ir_bs[e] {
                i64 last = ir_be[e] - 1;
                i64 lop = ir_op[last];
                i64 h = 0 - 1;
                if lop == IR_JMP && ir_t1[last] <= e { h = ir_t1[last]; }
                if (lop == IR_BR || lop == IR_FBR) {
                    if ir_t1[last] <= e { h = ir_t1[last]; }
                    if ir_t2[last] <= e && (h < 0 || ir_t2[last] < h) { h = ir_t2[last]; }
                }
                if h >= 0 {
                    i64 ls = x64g_pos[ir_bs[h]];
                    i64 le = x64g_pos[ir_be[e] - 1];
                    if x64g_dbg_map == 1 { write_err("x64 loop blocks "); write_err_int(h); write_err(".."); write_err_int(e); write_err(" instrs "); write_err_int(ls); write_err(".."); write_err_int(le); write_err("\n"); }
                    i64 w = 1;
                    while w < ir_nv && w < IR_MAXV {
                        if x64g_ilo[w] >= 0 && x64g_ilo[w] <= le && x64g_ihi[w] >= ls {
                            bool carried = x64g_ilo[w] < ls || x64g_ihi[w] > le || x64g_idef[w] == 0;
                            if carried && (x64g_ilo[w] > ls || x64g_ihi[w] < le) {
                                if x64g_ilo[w] > ls { x64g_ilo[w] = ls; }
                                if x64g_ihi[w] < le { x64g_ihi[w] = le; }
                                again = true;
                            }
                        }
                        w += 1;
                    }
                }
            }
            e += 1;
        }
    }
}

// an instruction after which the registers rsi rdi r8 .. r11 may hold something else (a call, a system call, an atomic, anything that the list of
// the plain instructions does not name): a vreg that lives over it cannot be in one of them
bool x64g_clobbers(i64 op) {
    if op >= IR_CONST && op <= IR_ADDR_FUNC { return false; }
    if op == IR_JMP || op == IR_BR || op == IR_FBR || op == IR_RET || op == IR_PARAM || op == IR_NOP || op == IR_FCONST { return false; }
    return true;
}

// the registers for the vregs (class 0) that have most uses: a linear scan over the intervals, five registers (rbx rbp r12 r13 r14). When no
// register is free the vreg with the fewest uses of the ones that hold a register and of the new one goes to its cell.
void x64g_assign() {
    x64g_dbg_n = 0;
    if x64g_dbg_map == 1 { write_err("x64 function "); write_err(ir_stat_fn); write_err("\n"); }
    x64g_intervals();
    i64 i = 0;
    while i <= ir_n { x64g_headst[i] = 0 - 1; i += 1; }
    i64 w = 1;
    while w < ir_nv && w < IR_MAXV {
        x64g_nxtst[w] = 0 - 1;
        if x64g_ilo[w] >= 0 && x64g_use[w] > 3 && x64g_mem[w] == 0 && x64g_vreg[w] == 0 && w != 28 && w != 29 && w != 30 && ir_vcls[w] == 0 {
            x64g_nxtst[w] = x64g_headst[x64g_ilo[w]];
            x64g_headst[x64g_ilo[w]] = w;
        }
        w += 1;
    }
    x64g_cum[0] = 0;
    i = 0;
    while i < x64g_np {
        x64g_cum[i + 1] = x64g_cum[i];
        if x64g_clobbers(ir_op[x64g_ord[i]]) { x64g_cum[i + 1] += 1; }
        i += 1;
    }
    // the registers: 0 .. 4 rbx rbp r12 r13 r14 (kept by the callee: the function saves the ones it uses), 5 .. 10 rsi rdi r8 r9 r10 r11 (free for a vreg
    // that lives over no instruction that clobbers them: nothing to save)
    i64 r = 0;
    while r < 11 { x64g_regend[r] = 0 - 1; x64g_regv[r] = 0; r += 1; }
    x64g_nsave = 0;
    i = 0;
    while i < ir_n {
        i64 c = x64g_headst[i];
        while c >= 0 {
            i64 nxt = x64g_nxtst[c];
            bool callfree = x64g_cum[x64g_ihi[c] + 1] - x64g_cum[x64g_ilo[c]] == 0;
            i64 top = 5;
            if callfree { top = 11; }
            i64 pick = 0 - 1;
            i64 weak = 0 - 1;
            // a register that no call can change first (nothing to save), then the saved ones
            r = 5;
            while r < top {
                if x64g_regend[r] < i { if pick < 0 { pick = r; } }
                else if weak < 0 || x64g_use[x64g_regv[r]] < x64g_use[x64g_regv[weak]] { weak = r; }
                r += 1;
            }
            r = 0;
            while r < 5 {
                if x64g_regend[r] < i { if pick < 0 { pick = r; } }
                else if weak < 0 || x64g_use[x64g_regv[r]] < x64g_use[x64g_regv[weak]] { weak = r; }
                r += 1;
            }
            if pick < 0 && weak >= 0 && x64g_use[x64g_regv[weak]] < x64g_use[c] {
                x64g_vreg[x64g_regv[weak]] = 0;                // the weaker one goes back to its cell (this is a plan: no code was made yet)
                pick = weak;
            }
            if pick >= 0 && x64g_dbg_n >= x64g_dbg_max { pick = 0 - 1; }
            if pick >= 0 {
                x64g_dbg_n += 1;
                if x64g_dbg_map == 1 { write_err("x64 v"); write_err_int(c); write_err(" -> reg "); write_err_int(pick); write_err(" ["); write_err_int(x64g_ilo[c]); write_err(","); write_err_int(x64g_ihi[c]); write_err("]\n"); }
                i64 hr = x64g_saved_reg(pick) + 1;
                if pick >= 5 { hr = 6 + (pick - 5) + 1; }      // rsi 6, rdi 7, r8 .. r11 = 8 .. 11
                x64g_vreg[c] = hr;
                x64g_regend[pick] = x64g_ihi[c];
                x64g_regv[pick] = c;
                if pick < 5 && pick + 1 > x64g_nsave { x64g_nsave = pick + 1; }
            }
            c = nxt;
        }
        i += 1;
    }
}

// ---- a clean-up of the IR before the code (x86-64 only; the IR is not used again after x64_function): what the text path of ARM64 leaves and no
// pass removes. (1) dead instructions: the 8 PARAMs of every function (most are not used), copies into v19 .. v29 that only the ARM64 convention
// needed (x19 .. x28 are kept for the caller there; here every function has its own cells), copies of a vreg to itself, values nobody reads.
// (2) `t = op ...; x = copy t` with t dead after the copy becomes `x = op ...` (the loop counters of the text path: `v1 = add v20, 1; v20 = copy v1`).
// Both need the liveness of the vregs: bit sets, x64g_lnw words for each block (a function too big for X64G_LVCAP words is left as it is).
#define X64G_LVCAP 262144
i64^ x64g_lin;           // the vregs live at the start of each block (block b: the words b * x64g_lnw ..)
i64^ x64g_luse;          // read in the block before they are written
i64^ x64g_ldef;          // written in the block
i64^ x64g_lcur;          // the vregs live after the instruction being looked at (a walk backwards): words 0 .. x64g_lnw - 1
i64^ x64g_lsav;          // the same set as it was after the next instruction (the one after it in the code)
i64 x64g_lnw;
i64 x64g_ndead;          // how many instructions the clean-up removed / coalesced (all functions)
i64 x64g_ncoal;

bool x64g_lhas(i64^ s, i64 base, i64 v) { return (s[base + v / 64] & (1 << (v % 64))) != 0; }
void x64g_ladd(i64^ s, i64 base, i64 v) { if v > 0 && v < ir_nv { s[base + v / 64] = s[base + v / 64] | (1 << (v % 64)); } }
void x64g_ldel(i64^ s, i64 base, i64 v) { if v > 0 && v < ir_nv { s[base + v / 64] = s[base + v / 64] & ~(1 << (v % 64)); } }

// the vreg that the instruction j writes (0: none)
i64 x64g_ldst(i64 j) {
    i64 op = ir_op[j];
    if op == IR_NOP || op == IR_STORE || op == IR_JMP || op == IR_BR || op == IR_FBR || op == IR_RET || op == IR_TRAP { return 0; }
    if ir_d[j] <= 0 || ir_d[j] >= ir_nv { return 0; }
    return ir_d[j];
}

// the reads of the instruction j into the set s (as ss_reads: a always, b when it is a vreg, the arguments; a lane insert reads the other lanes of d)
void x64g_lreads(i64 j, i64^ s, i64 base) {
    i64 op = ir_op[j];
    if op == IR_NOP { return; }
    x64g_ladd(s, base, ir_a[j]);
    if ir_uses_b(op) && ir_bi[j] == 0 { x64g_ladd(s, base, ir_b[j]); }
    if op == IR_CALL || op == IR_CALLIND || op == IR_SYSCALL || op == IR_ATOMIC {
        i64 q = 0;
        while q < ir_ac[j] { x64g_ladd(s, base, ir_args[ir_as[j] + q]); q += 1; }
    }
    if op == IR_VINS { x64g_ladd(s, base, ir_d[j]); }
}

// the block number which (0, 1) that follows the block b: -1 none, -2 not known (then everything is live at the end of b)
i64 x64g_lsucc(i64 b, i64 which) {
    i64 j = ir_be[b] - 1;
    while j >= ir_bs[b] && ir_op[j] == IR_NOP { j -= 1; }
    i64 op = IR_NOP;
    if j >= ir_bs[b] { op = ir_op[j]; }
    if op == IR_RET || op == IR_TRAP { return 0 - 1; }
    if op == IR_JMP { if which == 0 { return ir_t1[j]; } return 0 - 1; }
    if op == IR_BR || op == IR_FBR { if which == 0 { return ir_t1[j]; } return ir_t2[j]; }
    if b + 1 < ir_nb { if which == 0 { return b + 1; } return 0 - 1; }          // the code falls into the next block
    return 0 - 2;
}

// x64g_lcur = the vregs live at the end of the block b
void x64g_lout(i64 b) {
    i64 w = 0;
    while w < x64g_lnw { x64g_lcur[w] = 0; w += 1; }
    i64 e = 0;
    while e < 2 {
        i64 t = x64g_lsucc(b, e);
        if t == 0 - 2 || t >= ir_nb { w = 0; while w < x64g_lnw { x64g_lcur[w] = 0 - 1; w += 1; } return; }
        if t >= 0 { w = 0; while w < x64g_lnw { x64g_lcur[w] = x64g_lcur[w] | x64g_lin[t * x64g_lnw + w]; w += 1; } }
        e += 1;
    }
}

// the liveness of the whole function (a fixed point over the blocks); false when the function is too big
bool x64g_live() {
    x64g_lnw = (ir_nv + 63) / 64;
    if ir_nb * x64g_lnw > X64G_LVCAP || x64g_lnw > 1024 { return false; }
    i64 b = 0;
    while b < ir_nb {
        i64 base = b * x64g_lnw;
        i64 w = 0;
        while w < x64g_lnw { x64g_luse[base + w] = 0; x64g_ldef[base + w] = 0; x64g_lin[base + w] = 0; w += 1; }
        i64 j = ir_be[b] - 1;
        while j >= ir_bs[b] {
            i64 dv = x64g_ldst(j);
            if dv > 0 { x64g_ladd(x64g_ldef, base, dv); x64g_ldel(x64g_luse, base, dv); }
            x64g_lreads(j, x64g_luse, base);
            j -= 1;
        }
        b += 1;
    }
    bool again = true;
    i64 guard = 0;
    while again && guard < 10000 {
        again = false;
        guard += 1;
        b = ir_nb - 1;
        while b >= 0 {
            i64 base = b * x64g_lnw;
            x64g_lout(b);
            i64 w = 0;
            while w < x64g_lnw {
                i64 nin = x64g_luse[base + w] | (x64g_lcur[w] & ~x64g_ldef[base + w]);
                if nin != x64g_lin[base + w] { x64g_lin[base + w] = nin; again = true; }
                w += 1;
            }
            b -= 1;
        }
    }
    return !again;
}

// an instruction with no effect but its result (a load only from the frame of the function, which is always there)
bool x64g_pure(i64 j) {
    i64 op = ir_op[j];
    i64 d = ir_d[j];
    if d <= 0 || d >= ir_nv || d == 28 || d == 29 || d == 30 || d == 31 || ir_vcls[d] == 2 { return false; }
    if op == IR_CONST || op == IR_COPY || op == IR_PARAM || op == IR_FCONST || op == IR_ADDR_GLOBAL || op == IR_ADDR_FUNC || op == IR_ADDR_SLOT { return true; }
    if op >= IR_ADD && op <= IR_SETCC { return true; }            // the arithmetic (a division by 0 gives 0 here, no trap), ext, setcc
    if op >= IR_FADD && op <= IR_FSETCC { return true; }
    if op == IR_FTRUNC || op == IR_FCEIL || (op >= IR_CLZ && op <= IR_POPCNT) || op == IR_ROTR32 { return true; }
    if op >= IR_F32IN && op <= IR_F32TOI { return true; }
    if op == IR_LOAD && ir_a[j] == 30 && ir_w[j] != 16 { return true; }
    return false;
}

// a vreg (a whole number or a double) that the clean-up may rename: not the registers with a meaning of their own (v28 thread, v29 globals, v30 frame, v31)
bool x64g_plain_c(i64 v) { return v > 0 && v < ir_nv && v != 28 && v != 29 && v != 30 && v != 31 && ir_vcls[v] < 2; }

// (3) numbers: a vreg that is written once, by a const that fits 32 bits, and is not live at the entry (so the const comes before every use),
// is used as the number by the instructions that take one (ir_bi = 1); v29, which no instruction writes, is the address of the global area
// X64G_GLOBAL (x64g_g29 = 1: x64g_load makes it with mov, [v29 + k] is the absolute address). The const goes in the clean-up when nothing else reads it.
i64^ x64g_ndef;          // how many instructions write the vreg (counted for the numbers)
i64^ x64g_kval;          // the number of its const (when it is one)
i64 x64g_g29;
i64 x64g_nkonst;

bool x64g_konst(i64 v) {
    if v == 29 { return x64g_g29 == 1; }
    return v > 0 && v < ir_nv && v != 28 && v != 30 && v != 31 && x64g_ndef[v] == 1 && x64g_kval[v] != 0 - 9223372036854775807 - 1 && !x64g_lhas(x64g_lin, 0, v);
}
i64 x64g_kof(i64 v) { if v == 29 { return X64G_GLOBAL; } return x64g_kval[v]; }

void x64g_numbers() {
    i64 v = 0;
    while v < ir_nv { x64g_ndef[v] = 0; x64g_kval[v] = 0 - 9223372036854775807 - 1; v += 1; }
    i64 j = 0;
    while j < ir_n {
        i64 dv = x64g_ldst(j);
        if dv > 0 {
            x64g_ndef[dv] += 1;
            x64g_kval[dv] = 0 - 9223372036854775807 - 1;
            if ir_op[j] == IR_CONST && ir_vcls[dv] == 0 && x64_fits32(ir_k[j]) { x64g_kval[dv] = ir_k[j]; }
        }
        j += 1;
    }
    if x64g_ndef[29] == 0 && x64_fits32(X64G_GLOBAL) { x64g_g29 = 1; }
    j = 0;
    while j < ir_n {
        i64 op = ir_op[j];
        bool takes = op == IR_ADD || op == IR_SUB || op == IR_MUL || op == IR_AND || op == IR_OR || op == IR_XOR || op == IR_SHL || op == IR_LSHR || op == IR_ASHR || op == IR_SETCC || op == IR_BR || op == IR_SDIV || op == IR_UDIV;
        bool comm = op == IR_ADD || op == IR_MUL || op == IR_AND || op == IR_OR || op == IR_XOR;
        if takes && ir_bi[j] == 0 && ir_vcls[ir_a[j]] == 0 {
            if comm && x64g_konst(ir_a[j]) && !x64g_konst(ir_b[j]) && ir_b[j] > 0 { i64 t = ir_a[j]; ir_a[j] = ir_b[j]; ir_b[j] = t; }
            if x64g_konst(ir_b[j]) && ir_b[j] != ir_d[j] {
                ir_b[j] = x64g_kof(ir_b[j]);
                ir_bi[j] = 1;
                x64g_nkonst += 1;
            }
        }
        j += 1;
    }
}

void x64g_prepare() {
    if (x64g_off & 3) == 3 && (x64g_off & 8) != 0 { return; }
    // the address of the frame is never read from a cell (x64g_load makes it with lea), and a copy of a vreg to itself does nothing
    i64 j = 0;
    while j < ir_n {
        if ir_op[j] == IR_ADDR_SLOT && ir_d[j] == 30 && ir_k[j] == 0 && ir_b[j] == 0 { ir_op[j] = IR_NOP; }
        if ir_op[j] == IR_COPY && ir_a[j] == ir_d[j] && ir_d[j] > 0 { ir_op[j] = IR_NOP; }
        j += 1;
    }
    i64 round = 0;
    while round < 4 {
        round += 1;
        if !x64g_live() { return; }
        if round == 1 && (x64g_off & 8) == 0 { x64g_numbers(); }
        if (x64g_off & 3) == 3 { return; }
        i64 changed = 0;
        i64 b = 0;
        while b < ir_nb {
            x64g_lout(b);
            i64 nxt = 0 - 1;                                     // the next instruction (in the code) that is not a nop; x64g_lsav = the set live after it
            j = ir_be[b] - 1;
            while j >= ir_bs[b] {
                if ir_op[j] != IR_NOP {
                    i64 dv = x64g_ldst(j);
                    if (x64g_off & 1) == 0 && dv > 0 && !x64g_lhas(x64g_lcur, 0, dv) && x64g_pure(j) {
                        ir_op[j] = IR_NOP;                       // its result is never read (nxt and lsav stay: they follow the instruction before j now)
                        x64g_ndead += 1;
                        changed += 1;
                    } else {
                        bool merged = false;
                        if (x64g_off & 2) == 0 && nxt >= 0 && dv > 0 && !x64g_lhas(x64g_lsav, 0, dv) {
                            // j writes t = dv and t is dead after the next instruction nxt, which reads it:
                            // c1 `x = copy t` (both whole numbers or both doubles): j writes x, the copy goes;
                            // c2 `t = load.8 [...]; f = bits2f t`: the load writes the double f (movsd);
                            // c3 `t = f2bits f; store.8 [...], t`: the store writes f, j goes
                            i64 no = ir_op[nxt];
                            i64 nd = ir_d[nxt];
                            bool c1 = no == IR_COPY && ir_a[nxt] == dv && nd != dv && x64g_plain_c(dv) && x64g_plain_c(nd) && ir_vcls[dv] == ir_vcls[nd];
                            bool c2 = no == IR_BITS2F && ir_a[nxt] == dv && ir_op[j] == IR_LOAD && ir_w[j] == 8 && ir_vcls[dv] == 0 && x64g_plain_c(nd) && ir_vcls[nd] == 1;
                            bool c3 = no == IR_STORE && ir_b[nxt] == dv && ir_a[nxt] != dv && ir_bi[nxt] == 0 && ir_w[nxt] == 8 && ir_op[j] == IR_F2BITS && ir_vcls[dv] == 0 && x64g_plain_c(ir_a[j]) && ir_vcls[ir_a[j]] == 1;
                            if c1 || c2 || c3 {
                                i64 w2 = 0;
                                while w2 < x64g_lnw { x64g_lcur[w2] = x64g_lsav[w2]; w2 += 1; }          // live after j = live after nxt (nothing between)
                                x64g_ncoal += 1;
                                changed += 1;
                            }
                            if c1 || c2 {
                                ir_d[j] = nd;
                                ir_op[nxt] = IR_NOP;
                                dv = nd;
                            } else if c3 {
                                ir_b[nxt] = ir_a[j];
                                ir_op[j] = IR_NOP;
                                x64g_lreads(nxt, x64g_lcur, 0);          // live before the store again (nxt and lsav stay)
                                merged = true;
                            }
                        }
                        if !merged {
                            i64 w = 0;
                            while w < x64g_lnw { x64g_lsav[w] = x64g_lcur[w]; w += 1; }
                            if dv > 0 { x64g_ldel(x64g_lcur, 0, dv); }
                            x64g_lreads(j, x64g_lcur, 0);
                            nxt = j;
                        }
                    }
                }
                j -= 1;
            }
            b += 1;
        }
        if changed == 0 { return; }
    }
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
void x64g_load(i64 rg, i64 v) {
    if rg == X64_RAX && v == x64g_rv && x64_pos == x64g_rv_pos && v > 0 && v < IR_MAXV && v != 28 && v != 30 {
        if x64g_vreg[v] == 0 { x64g_use[v] += x64g_weight; }
        return;
    }
    if v == 0 { x64_mov_ri(4, rg, 0); return; }
    if v == 28 { x64_mov_rr(8, rg, 15); return; }          // v28 (x27) is the block of the thread: it lives in r15 in every function
    if v == 29 && x64g_g29 == 1 { x64g_const(rg, X64G_GLOBAL); return; }          // the address of the global area: a number (not written in this function)
    if v == 30 {                                             // the register v30 is the address of the frame of the lifted function
        x64_mem_b(X64_RSP, x64g_frame_off(0));
        x64_lea(8, rg);
        return;
    }
    if v > 0 && v < IR_MAXV {
        if x64g_vreg[v] != 0 { if rg != x64g_vreg[v] - 1 { x64_mov_rr(8, rg, x64g_vreg[v] - 1); } return; }
        if x64g_xr[v] != 0 { x64_sse_rr(0x66, 0x7E, 1, x64g_xr[v] - 1, rg); return; }          // movq reg, xmm
        x64g_use[v] += x64g_weight;
    }
    x64_mem_b(X64_RSP, x64g_slot(v));
    x64_mov_rm(8, rg);
}

// the virtual register v = reg
void x64g_store(i64 rg, i64 v) {
    x64g_store0(rg, v);
    if rg == X64_RAX && v > 0 && v < IR_MAXV && v != 28 && v != 30 { x64g_rv = v; x64g_rv_pos = x64_pos; }
}

void x64g_store0(i64 rg, i64 v) {
    if v == 28 { x64_mov_rr(8, 15, rg); return; }
    if v > 0 && v < IR_MAXV {
        if x64g_vreg[v] != 0 { if rg != x64g_vreg[v] - 1 { x64_mov_rr(8, x64g_vreg[v] - 1, rg); } return; }
        if x64g_xr[v] != 0 { x64_sse_rr(0x66, 0x6E, 1, x64g_xr[v] - 1, rg); return; }          // movq xmm, reg
        x64g_use[v] += x64g_weight;
    }
    x64_mem_b(X64_RSP, x64g_slot(v));
    x64_mov_mr(8, rg);
}

// the register that holds the whole number v now (r15 for v28), -1: v is in its cell (or is not a vreg). -x64off 4: always -1
i64 x64g_rsrc(i64 v) {
    if (x64g_off & 4) != 0 { return 0 - 1; }
    if v == 28 { return 15; }
    if v > 0 && v < IR_MAXV && x64g_vreg[v] != 0 { return x64g_vreg[v] - 1; }
    return 0 - 1;
}

// the register in which an instruction makes its result: the register of d (dreg), else rax (then stored to the cell of d)
i64 x64g_work(i64 dreg) {
    if dreg >= 0 && (x64g_off & 4) == 0 { return dreg; }
    return X64_RAX;
}

// the memory operand of the cell of v for an instruction that reads it in place (x64_mem_b; counted as a use like x64g_load). Not for a vreg in a
// register (false), and never with x64g_cell: that would keep v out of the registers
bool x64g_cellop(i64 v) {
    if (x64g_off & 4) != 0 || v <= 0 || v >= IR_MAXV || v == 28 || v == 30 || (v == 29 && x64g_g29 == 1) || x64g_vreg[v] != 0 || x64g_xr[v] != 0 || ir_vcls[v] != 0 { return false; }
    x64g_use[v] += x64g_weight;
    x64_mem_b(X64_RSP, x64g_slot(v));
    return true;
}

// the xmm register in which a double operation makes its result: the register of d, else xmm0 (then stored to the cell of d)
i64 x64g_xwork(i64 d) {
    if (x64g_off & 4) == 0 && d > 0 && d < IR_MAXV && x64g_xr[d] != 0 { return x64g_xr[d] - 1; }
    return 0;
}

// the doubles: xmm n = the double v (a register copy when v lives in an xmm register)
void x64g_fl(i64 n, i64 v) {
    if v > 0 && v < IR_MAXV {
        if x64g_xr[v] != 0 { if x64g_xr[v] - 1 != n { x64_sse_rr(0, 0x28, 0, n, x64g_xr[v] - 1); } return; }
        x64g_use[v] += x64g_weight;
    }
    x64_mem_b(X64_RSP, x64g_slot(v));
    x64_movsd_rm(n);
}
// the double v = xmm n
void x64g_fs(i64 v, i64 n) {
    if v > 0 && v < IR_MAXV {
        if x64g_xr[v] != 0 { if x64g_xr[v] - 1 != n { x64_sse_rr(0, 0x28, 0, x64g_xr[v] - 1, n); } return; }
        x64g_use[v] += x64g_weight;
    }
    x64_mem_b(X64_RSP, x64g_slot(v));
    x64_movsd_mr(n);
}
// xmm n = xmm n op the double v (op with the prefix pre: F2 0F xx)
void x64g_fop(i64 pre, i64 op, i64 n, i64 v) {
    if v > 0 && v < IR_MAXV {
        if x64g_xr[v] != 0 { x64_sse_rr(pre, op, 0, n, x64g_xr[v] - 1); return; }
        x64g_use[v] += x64g_weight;
    }
    x64_mem_b(X64_RSP, x64g_slot(v));
    x64_sse_rm(pre, op, 0, n);
}

// reg = the number n (the shortest form)
void x64g_const(i64 rg, i64 n) {
    x64_mov_ri(8, rg, n);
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
    // a lives in a register: compare it where it is (no copy into rax first)
    if a > 0 && a < IR_MAXV && x64g_vreg[a] != 0 {
        i64 ar = x64g_vreg[a] - 1;
        if bi == 1 {
            if x64_fits32(b) { x64_alu_ri(7, 8, ar, b); return; }
        } else if b > 0 && b < IR_MAXV && x64g_vreg[b] != 0 {
            x64_alu_rr(7, 8, ar, x64g_vreg[b] - 1);
            return;
        } else if x64g_cellop(b) {
            x64_alu_rm(7, 8, ar);                                 // cmp a, [cell of b]
            return;
        } else {
            x64g_load(X64_RCX, b);
            x64_alu_rr(7, 8, ar, X64_RCX);
            return;
        }
    }
    x64g_load(X64_RAX, a);
    if bi == 1 {
        if x64_fits32(b) { x64_alu_ri(7, 8, X64_RAX, b); }
        else { x64g_const(X64_RCX, b); x64_alu_rr(7, 8, X64_RAX, X64_RCX); }
    } else if x64g_rsrc(b) >= 0 {
        x64_alu_rr(7, 8, X64_RAX, x64g_rsrc(b));
    } else if x64g_cellop(b) {
        x64_alu_rm(7, 8, X64_RAX);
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
    str_copy(x64g_cname + x64g_nc * 64, name, 64);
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
    s = 0;
    while s < x64g_nxs {
        x64_mem_b(X64_RSP, x64g_xsaveat + 8 * s);
        x64_movsd_rm(8 + s);
        s += 1;
    }
    if opt_debug == 1 {                                      // the record of the caller is the one that runs again
        x64_mem_b(X64_RSP, x64g_frame_off(0)); x64_mov_rm(8, X64_RCX);
        x64_mem_b(15, 800); x64_mov_mr(8, X64_RCX);
    }
    x64_alu_ri(0, 8, X64_RSP, x64g_total);                  // add rsp, total
    x64_ret();
}

// the instructions for the atomic operations (a memory operand is built first with x64_mem_b)
void x64g_cmpxchg_m(i64 rg) { x64_b(0xF0); x64_rex_m(1, rg, false); x64_b(0x0F); x64_b(0xB1); x64_modrm_mem(rg); }       // lock cmpxchg [mem], reg
void x64g_xadd_m(i64 rg) { x64_b(0xF0); x64_rex_m(1, rg, false); x64_b(0x0F); x64_b(0xC1); x64_modrm_mem(rg); }          // lock xadd [mem], reg
void x64g_xchg_m(i64 rg) { x64_rex_m(1, rg, false); x64_b(0x87); x64_modrm_mem(rg); }                                      // xchg [mem], reg (locked by itself)
void x64g_mfence() { x64_b(0x0F); x64_b(0xAE); x64_b(0xF0); }
void x64g_lfence() { x64_b(0x0F); x64_b(0xAE); x64_b(0xE8); }
void x64g_pause() { x64_b(0xF3); x64_b(0x90); }
void x64g_prefetch_m() { x64_rex_m(0, 1, false); x64_b(0x0F); x64_b(0x18); x64_modrm_mem(1); }          // prefetcht0 [mem]
void x64g_rdtsc() { x64_b(0x0F); x64_b(0x31); }

// fused multiply-add: fmul t = a * b with t used once, by the fadd / fsub that follows within a few instructions of the block
// -> one vfmadd231 / vfnmadd231 / vfmsub231 at the place of the add (the same results as the fmadd / fmsub / fnmsub of the ARM64 back end)
i64^ x64g_fm;                // at the add: the multiply + 1 that goes into it; at the multiply: -1 (it is not made)

// is the vreg t dead after the instruction j of the block b (written before it is read, or never read again)
bool x64g_fma_dead(i64 b, i64 j, i64 t) {
    i64 k = j + 1;
    while k < ir_be[b] {
        if ss_reads(k, t) { return false; }
        if ir_op[k] != IR_NOP && ir_d[k] == t { return true; }
        k += 1;
    }
    return !ss_live_after(b, t);
}

void x64g_fma_scan() {
    i64 k = 0;
    while k < ir_n { x64g_fm[k] = 0; k += 1; }
    if opt_fma != 1 || ir_nofma_fn != 0 { return; }
    i64 b = 0;
    while b < ir_nb {
        i64 i = ir_bs[b];
        while i < ir_be[b] {
            i64 op = ir_op[i];
            if (op == IR_FMUL || op == IR_FMUL32) && x64g_fm[i] == 0 && ir_bi[i] == 0 && ir_d[i] > 0 {
                i64 t = ir_d[i];
                i64 addop = IR_FADD;
                i64 subop = IR_FSUB;
                if op == IR_FMUL32 { addop = IR_FADD32; subop = IR_FSUB32; }
                i64 j = i + 1;
                bool stop = false;
                while j < ir_be[b] && j <= i + 6 && !stop {
                    i64 o2 = ir_op[j];
                    if o2 == IR_NOP { j += 1; continue; }
                    if (o2 == addop || o2 == subop) && ir_bi[j] == 0 && (ir_a[j] == t || ir_b[j] == t) && !(ir_a[j] == t && ir_b[j] == t) && x64g_fm[j] == 0 {
                        if x64g_fma_dead(b, j, t) {
                            x64g_fm[j] = i + 1;
                            x64g_fm[i] = 0 - 1;
                        }
                        stop = true;
                    } else if ir_is_term(o2) || o2 == IR_CALL || o2 == IR_CALLIND || o2 == IR_SYSCALL || o2 == IR_LCALL || o2 == IR_LENTRY || o2 == IR_ATOMIC || ss_reads(j, t) || ir_d[j] == ir_a[i] || ir_d[j] == ir_b[i] || ir_d[j] == t {
                        stop = true;
                    }
                    j += 1;
                }
            }
            i += 1;
        }
        b += 1;
    }
}

// where the start code writes 1 when the CPU has FMA3 and AVX (the OS saves the registers of AVX): behind the table of the signal handlers
i64 x64g_fma_flag() { return X64G_GLOBAL + gl_bytes + 768; }

// the start code: cpuid leaf 1 (FMA bit 12, OSXSAVE bit 27, AVX bit 28), then xgetbv (the OS keeps the state of XMM and YMM: bits 1 and 2)
void x64g_emit_fma_probe() {
    x64g_const(6, x64g_fma_flag());                                 // rsi (cpuid changes rdx)
    x64_b(0xB8); x64_set32(x64_pos, 1); x64_pos += 4;               // mov eax, 1
    x64_b(0x31); x64_b(0xC9);                                       // xor ecx, ecx
    x64_b(0x53);                                                    // push rbx (cpuid changes it)
    x64_b(0x0F); x64_b(0xA2);                                       // cpuid
    x64_b(0x5B);                                                    // pop rbx
    x64_b(0x89); x64_b(0xC8);                                       // mov eax, ecx
    x64_b(0x25); x64_set32(x64_pos, 402657280); x64_pos += 4;       // and eax, 0x18001000
    x64_b(0x3D); x64_set32(x64_pos, 402657280); x64_pos += 4;       // cmp eax, 0x18001000
    x64_b(0x75); x64_b(16);                                         // jne end
    x64_b(0x31); x64_b(0xC9);                                       // xor ecx, ecx
    x64_b(0x0F); x64_b(0x01); x64_b(0xD0);                          // xgetbv
    x64_b(0x83); x64_b(0xE0); x64_b(6);                             // and eax, 6
    x64_b(0x83); x64_b(0xF8); x64_b(6);                             // cmp eax, 6
    x64_b(0x75); x64_b(3);                                          // jne end
    x64_b(0xC6); x64_b(0x06); x64_b(1);                             // mov byte [rsi], 1
}

void x64g_fma_emit(i64 j) {
    i64 m = x64g_fm[j] - 1;
    i64 op = ir_op[j];
    bool is32 = op == IR_FADD32 || op == IR_FSUB32;
    bool issub = op == IR_FSUB || op == IR_FSUB32;
    i64 t = ir_d[m];
    bool tfirst = ir_a[j] == t;                                    // the product is the left operand
    i64 c = ir_a[j];
    if tfirst { c = ir_b[j]; }
    i64 fo = 0xB9;                                                  // vfmadd231: c + a * b
    if tfirst && issub { fo = 0xBB; }                               // vfmsub231: a * b - c
    if !tfirst && issub { fo = 0xBD; }                              // vfnmadd231: c - a * b
    i64 pre = 0xF2;
    if is32 { pre = 0xF3; }
    // the CPU has FMA3: one rounding; if not: the multiply and the add as before
    x64g_const(X64_RAX, x64g_fma_flag());
    x64_b(0x80); x64_b(0x38); x64_b(0);                             // cmp byte [rax], 0
    x64_b(0x0F); x64_b(0x84); i64 je_at = x64_pos; x64_pos += 4;    // je slow
    i64 n = 0;
    while n < 3 {
        i64 v = ir_a[m];
        if n == 1 { v = ir_b[m]; }
        if n == 2 { v = c; }
        x64_mem_b(X64_RSP, x64g_cell(v));
        x64_sse_rm(pre, 0x10, 0, n);                                // movsd / movss xmm n, [cell]
        n += 1;
    }
    x64_b(0xC4); x64_b(0xE2);
    if is32 { x64_b(0x79); } else { x64_b(0xF9); }
    x64_b(fo); x64_b(0xD1);                                         // xmm2 = the fused result
    x64_b(0xE9); i64 jmp_at = x64_pos; x64_pos += 4;                // jmp done
    x64_set32(je_at, x64_pos - (je_at + 4));
    // slow: xmm0 = a * b; xmm2 = c; the add or the subtract in the order of the operands
    x64_mem_b(X64_RSP, x64g_cell(ir_a[m]));
    x64_sse_rm(pre, 0x10, 0, 0);
    x64_mem_b(X64_RSP, x64g_cell(ir_b[m]));
    x64_sse_rm(pre, 0x59, 0, 0);                                    // mulsd / mulss xmm0, [b]
    x64_mem_b(X64_RSP, x64g_cell(c));
    x64_sse_rm(pre, 0x10, 0, 2);
    i64 ao = 0x58;
    if issub { ao = 0x5C; }
    if tfirst {
        x64_sse_rr(pre, ao, 0, 0, 2);                               // xmm0 = xmm0 op xmm2
        x64_sse_rr(0, 0x28, 0, 2, 0);                               // movaps xmm2, xmm0
    } else {
        x64_sse_rr(pre, ao, 0, 2, 0);                               // xmm2 = xmm2 op xmm0
    }
    x64_set32(jmp_at, x64_pos - (jmp_at + 4));
    if is32 {
        x64_sse_rr(0x66, 0x7E, 0, 2, X64_RAX);                      // movd eax, xmm2
        x64g_store(X64_RAX, ir_d[j]);
    } else {
        x64_mem_b(X64_RSP, x64g_cell(ir_d[j]));
        x64_movsd_mr(2);
    }
}

bool x64g_instr(i64 i, i64 b) {
    i64 op = ir_op[i];
    i64 d = ir_d[i];
    if op == IR_NOP { return true; }
    if x64g_fm[i] < 0 { return true; }
    if x64g_fm[i] > 0 { x64g_fma_emit(i); return true; }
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

    if op == IR_FADD || op == IR_FSUB || op == IR_FMUL || op == IR_FDIV {
        // doubles live in their cells as bits: movsd xmm0, [a]; op xmm0, [b]; movsd [d], xmm0
        i64 fo = 0x58;
        if op == IR_FSUB { fo = 0x5C; }
        if op == IR_FMUL { fo = 0x59; }
        if op == IR_FDIV { fo = 0x5E; }
        i64 fa = ir_a[i];
        i64 fb = ir_b[i];
        i64 xd = x64g_xwork(d);
        // d lives in an xmm register: made there (d = a; d = d op b). b in the register of d: a commutative operation turns round, else xmm0
        if xd != 0 && x64g_xr[fb] - 1 == xd && x64g_xr[fa] - 1 != xd && (op == IR_FADD || op == IR_FMUL) { fa = ir_b[i]; fb = ir_a[i]; }
        if xd != 0 && x64g_xr[fb] - 1 == xd && x64g_xr[fa] - 1 != xd { xd = 0; }
        x64g_fl(xd, fa);
        x64g_fop(0xF2, fo, xd, fb);
        x64g_fs(d, xd);
        return true;
    }
    if op == IR_FSQRT || op == IR_FFLOOR || op == IR_FCEIL || op == IR_FTRUNC {
        i64 xq = x64g_xwork(d);
        x64g_fl(xq, ir_a[i]);
        if op == IR_FSQRT { x64_sqrtsd(xq, xq); }
        else {
            x64_sse3_rr(0x66, 0x3A, 0x0B, xq, xq);                // roundsd x, x, mode
            if op == IR_FFLOOR { x64_b(9); } else if op == IR_FCEIL { x64_b(10); } else { x64_b(11); }
        }
        x64g_fs(d, xq);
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
        if op == IR_F2BITS && d > 0 && d < IR_MAXV && ir_vcls[d] == 0 && x64g_vreg[d] != 0 && (x64g_off & 4) == 0 {
            x64g_load(x64g_vreg[d] - 1, ir_a[i]);              // movq d, xmm (or the cell of a)
            return true;
        }
        i64 fr = X64_RAX;
        if op == IR_FCONST { x64g_const(X64_RAX, ir_k[i]); }
        else {
            fr = x64g_rsrc(ir_a[i]);                           // bits2f: the whole number straight from its register
            if fr < 0 { fr = X64_RAX; x64g_load(X64_RAX, ir_a[i]); }
        }
        x64g_store(fr, d);
        return true;
    }
    if op == IR_I2F {
        i64 xi = x64g_xwork(d);
        i64 ri = x64g_rsrc(ir_a[i]);
        if ri < 0 { ri = X64_RAX; x64g_load(X64_RAX, ir_a[i]); }
        x64_cvtsi2sd(xi, ri, 8);
        x64g_fs(d, xi);
        return true;
    }
    if op == IR_F2I {
        // towards 0, as on ARM64: a number that does not fit gives the nearest limit, not a number gives 0 (x86 gives the lowest number for both)
        x64g_fl(0, ir_a[i]);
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
        i64 cx = 0;
        if (x64g_off & 4) == 0 && ca > 0 && ca < IR_MAXV && x64g_xr[ca] != 0 { cx = x64g_xr[ca] - 1; } else { x64g_fl(0, ca); }
        x64g_fop(0x66, 0x2E, cx, cb);                                                    // ucomisd a, b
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
        str_copy(x64g_why, "a double or a vector (not made yet): the instruction ", 128);
        str_copy(x64g_why + str_len(x64g_why), ir_opname(op), 40);
        return false;
    }
    // a result that lives in a register of its own is made in that register (no trip through rax and no copy back): the first step of the
    // speed work of the x86-64 back end (docs/bench-x86-2026-12-22.md). Only when the register is known (the second run).
    i64 dreg = 0 - 1;
    if d > 0 && d < IR_MAXV && ir_vcls[d] == 0 && x64g_vreg[d] != 0 { dreg = x64g_vreg[d] - 1; }
    if op == IR_CONST {
        if dreg >= 0 { x64g_const(dreg, ir_k[i]); return true; }
        x64g_const(X64_RAX, ir_k[i]);
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_COPY {
        if dreg >= 0 { if ir_a[i] != d { x64g_load(dreg, ir_a[i]); } return true; }
        if (x64g_off & 4) == 0 && d > 0 && d < IR_MAXV && ir_vcls[d] == 1 && ir_a[i] > 0 && ir_a[i] < IR_MAXV && ir_vcls[ir_a[i]] == 1 {
            // a double: from xmm to xmm, from a cell into xmm, or from xmm into a cell (no trip through rax)
            if x64g_xr[d] != 0 { x64g_fl(x64g_xr[d] - 1, ir_a[i]); return true; }
            if x64g_xr[ir_a[i]] != 0 { x64g_fs(d, x64g_xr[ir_a[i]] - 1); return true; }
        }
        i64 cs = x64g_rsrc(ir_a[i]);
        if cs >= 0 { x64g_store(cs, d); return true; }          // mov [cell of d], the register of a
        x64g_load(X64_RAX, ir_a[i]);
        x64g_store(X64_RAX, d);
        return true;
    }
    if (op == IR_ADD || op == IR_AND || op == IR_OR || op == IR_XOR || op == IR_MUL) && dreg >= 0 && ir_bi[i] == 0 && ir_b[i] == d && ir_a[i] != d {
        // d = a op d with a commutative operation: the same as d = d op a, which needs no copy through rax
        i64 swap_t = ir_a[i];
        ir_a[i] = ir_b[i];
        ir_b[i] = swap_t;
    }
    if op == IR_ADD || op == IR_SUB || op == IR_AND || op == IR_OR || op == IR_XOR {
        i64 aop = 0;                                          // the number of the operation in the encoder: add 0, or 1, and 4, sub 5, xor 6, cmp 7
        if op == IR_OR { aop = 1; }
        if op == IR_AND { aop = 4; }
        if op == IR_SUB { aop = 5; }
        if op == IR_XOR { aop = 6; }
        if dreg >= 0 && !(ir_bi[i] == 0 && ir_b[i] == d && ir_a[i] != d) {
            // d = a op b in the register of d: d = a (nothing when d is a), then the operation with b (a number, a register or a cell)
            i64 ra = x64g_rsrc(ir_a[i]);
            if (op == IR_ADD || op == IR_SUB) && ra >= 0 && ra != dreg && ir_bi[i] == 1 && x64_fits32(ir_b[i]) && x64_fits32(0 - ir_b[i]) {
                // d = a + number (a in another register): lea d, [a + number]
                i64 lk = ir_b[i];
                if op == IR_SUB { lk = 0 - lk; }
                x64_mem_b(ra, lk);
                x64_lea(8, dreg);
                return true;
            }
            if op == IR_ADD && ra >= 0 && ra != dreg && ir_bi[i] == 0 && x64g_rsrc(ir_b[i]) >= 0 && x64g_rsrc(ir_b[i]) != dreg {
                x64_mem(ra, x64g_rsrc(ir_b[i]), 1, 0);              // lea d, [a + b]
                x64_lea(8, dreg);
                return true;
            }
            if ir_a[i] != d { x64g_load(dreg, ir_a[i]); }
            if ir_bi[i] == 1 && x64_fits32(ir_b[i]) {
                x64_alu_ri(aop, 8, dreg, ir_b[i]);
            } else {
                if ir_bi[i] == 1 { x64g_const(X64_RCX, ir_b[i]); x64_alu_rr(aop, 8, dreg, X64_RCX); }
                else if x64g_rsrc(ir_b[i]) >= 0 { x64_alu_rr(aop, 8, dreg, x64g_rsrc(ir_b[i])); }
                else if x64g_cellop(ir_b[i]) { x64_alu_rm(aop, 8, dreg); }               // op d, [cell of b]
                else { x64g_load(X64_RCX, ir_b[i]); x64_alu_rr(aop, 8, dreg, X64_RCX); }
            }
            return true;
        }
        x64g_load(X64_RAX, ir_a[i]);
        if ir_bi[i] == 1 && x64_fits32(ir_b[i]) {
            x64_alu_ri(aop, 8, X64_RAX, ir_b[i]);
        } else if ir_bi[i] == 0 && x64g_rsrc(ir_b[i]) >= 0 {
            x64_alu_rr(aop, 8, X64_RAX, x64g_rsrc(ir_b[i]));
        } else if ir_bi[i] == 0 && x64g_cellop(ir_b[i]) {
            x64_alu_rm(aop, 8, X64_RAX);
        } else {
            if ir_bi[i] == 1 { x64g_const(X64_RCX, ir_b[i]); } else { x64g_load(X64_RCX, ir_b[i]); }
            x64_alu_rr(aop, 8, X64_RAX, X64_RCX);
        }
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_MUL {
        if dreg >= 0 && !(ir_bi[i] == 0 && ir_b[i] == d && ir_a[i] != d) {
            // the result in the register of its own: imul dreg, a, number (one instruction) or imul dreg, b after dreg = a
            i64 asrc = X64_RAX;
            if ir_a[i] > 0 && ir_a[i] < IR_MAXV && x64g_vreg[ir_a[i]] != 0 { asrc = x64g_vreg[ir_a[i]] - 1; } else { x64g_load(X64_RAX, ir_a[i]); }
            if ir_bi[i] == 1 && x64_fits32(ir_b[i]) {
                x64_imul_rri(8, dreg, asrc, ir_b[i]);
                return true;
            }
            if asrc != dreg { x64_mov_rr(8, dreg, asrc); }
            if ir_bi[i] == 1 { x64g_const(X64_RCX, ir_b[i]); x64_imul_rr(8, dreg, X64_RCX); }
            else if ir_b[i] > 0 && ir_b[i] < IR_MAXV && x64g_vreg[ir_b[i]] != 0 { x64_imul_rr(8, dreg, x64g_vreg[ir_b[i]] - 1); }
            else { x64g_load(X64_RCX, ir_b[i]); x64_imul_rr(8, dreg, X64_RCX); }
            return true;
        }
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
    // the operations below make their result in wr: the register of d, or rax that is then stored to the cell of d
    i64 wr = x64g_work(dreg);
    if op == IR_SHL || op == IR_LSHR || op == IR_ASHR {
        i64 sop = 4;                                          // the group 2 of the encoder: shl 4, shr 5, sar 7
        if op == IR_LSHR { sop = 5; }
        if op == IR_ASHR { sop = 7; }
        if ir_bi[i] == 1 {
            x64g_load(wr, ir_a[i]);
            x64_shift_i(sop, 8, wr, ir_b[i] & 63);
        } else {
            x64g_load(X64_RCX, ir_b[i]);                      // the count first: b may be in the register of d
            x64g_load(wr, ir_a[i]);
            x64_shift_cl(sop, 8, wr);
        }
        if wr == X64_RAX { x64g_store(X64_RAX, d); }
        return true;
    }
    if op == IR_ROTR || op == IR_ROTR32 {
        i64 rsz = 8;
        if op == IR_ROTR32 { rsz = 4; }
        if ir_bi[i] == 1 { x64g_load(wr, ir_a[i]); x64_shift_i(1, rsz, wr, ir_b[i] & (rsz * 8 - 1)); }
        else { x64g_load(X64_RCX, ir_b[i]); x64g_load(wr, ir_a[i]); x64_shift_cl(1, rsz, wr); }
        if wr == X64_RAX { x64g_store(X64_RAX, d); }
        return true;
    }
    if op == IR_NEG || op == IR_NOT {
        x64g_load(wr, ir_a[i]);
        if op == IR_NEG { x64_neg(8, wr); } else { x64_not(8, wr); }
        if wr == X64_RAX { x64g_store(X64_RAX, d); }
        return true;
    }
    if op == IR_EXT {
        i64 es = x64g_rsrc(ir_a[i]);                          // movsx d, a straight from the register of a
        if es < 0 { x64g_load(wr, ir_a[i]); es = wr; }
        i64 eb = ir_k[i] / 8;
        if ir_w[i] == 1 { x64_movsx_rr(8, wr, eb, es); }
        else if eb == 4 { x64_mov_rr(4, wr, es); }
        else { x64_movzx_rr(8, wr, eb, es); }
        if wr == X64_RAX { x64g_store(X64_RAX, d); }
        return true;
    }
    if op == IR_SETCC {
        x64g_compare(ir_a[i], ir_b[i], ir_bi[i]);
        x64_setcc(x64g_cc(ir_k[i]), wr);
        x64_movzx_rr(4, wr, 1, wr);
        if wr == X64_RAX { x64g_store(X64_RAX, d); }
        return true;
    }
    if op == IR_LOAD || op == IR_STORE {
        i64 w = ir_w[i];
        i64 aw = w;
        if aw < 0 { aw = 0 - aw; }
        if aw != 8 && aw != 4 && aw != 2 && aw != 1 { x64g_fail("a load or a store of this width"); return false; }
        i64 sv = X64_RAX;                                     // the register of the value that is stored (its own register when it has one)
        i64 sx = 0 - 1;                                       // a double of 8 bytes in an xmm register: movsd [address], xmm
        if op == IR_STORE && aw == 8 && (x64g_off & 4) == 0 && ir_b[i] > 0 && ir_b[i] < IR_MAXV && ir_vcls[ir_b[i]] == 1 && x64g_xr[ir_b[i]] != 0 { sx = x64g_xr[ir_b[i]] - 1; }
        if op == IR_STORE && sx < 0 { sv = x64g_rsrc(ir_b[i]); if sv < 0 { sv = X64_RAX; x64g_load(X64_RAX, ir_b[i]); } }
        i64 off = ir_k[i];
        // a double that lives in an xmm register is loaded straight into it
        i64 lx = 0 - 1;
        if op == IR_LOAD && aw == 8 && d > 0 && d < IR_MAXV && ir_vcls[d] == 1 && x64g_xr[d] != 0 && (x64g_off & 4) == 0 { lx = x64g_xr[d] - 1; }
        if op == IR_LOAD && ir_vcls[d] != 0 { wr = X64_RAX; }
        if ir_a[i] == 30 {
            x64_mem_b(X64_RSP, x64g_frame_off(off));
        } else if ir_a[i] == 29 && x64g_g29 == 1 && x64_fits32(X64G_GLOBAL + off) {
            x64_mem(0 - 1, 0 - 1, 1, X64G_GLOBAL + off);            // [the global area + k]: an absolute address
        } else {
            i64 base = x64g_rsrc(ir_a[i]);                    // the address straight from its register
            if base < 0 { base = X64_RCX; x64g_load(X64_RCX, ir_a[i]); }
            if !x64_fits32(off) { x64g_fail("an offset that is too big"); return false; }
            x64_mem_b(base, off);
        }
        if op == IR_STORE {
            if sx >= 0 { x64_movsd_mr(sx); return true; }
            x64_mov_mr(aw, sv);
            return true;
        }
        if lx >= 0 { x64_movsd_rm(lx); return true; }
        if w < 0 && aw < 8 { x64_movsx_rm(8, wr, aw); }
        else if aw == 8 { x64_mov_rm(8, wr); }
        else if aw == 4 { x64_mov_rm(4, wr); }
        else { x64_movzx_rm(8, wr, aw); }
        if wr == X64_RAX { x64g_store(X64_RAX, d); }
        return true;
    }
    if op == IR_ADDR_SLOT {
        x64_mem_b(X64_RSP, x64g_frame_off(0));
        x64_lea(8, wr);
        if wr == X64_RAX { x64g_store(X64_RAX, d); }
        return true;
    }
    if op == IR_ADDR_GLOBAL {
        x64g_const(wr, X64G_GLOBAL + ir_k[i]);
        if wr == X64_RAX { x64g_store(X64_RAX, d); }
        return true;
    }
    if op == IR_ADDR_FUNC {
        x64_mem(X64_RIP, 0 - 1, 1, 0);
        x64_lea(8, X64_RAX);
        x64g_ref(ir_name + ir_k[i] * 64, x64_pos - 4, 1);
        x64g_store(X64_RAX, d);
        return true;
    }
    if op == IR_PARAM {
        if ir_vcls[d] != 0 { wr = X64_RAX; }
        x64_mem_b(X64_RSP, x64g_total + 8 + 8 * ir_k[i]);
        x64_mov_rm(8, wr);
        if wr == X64_RAX { x64g_store(X64_RAX, d); }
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
            x64g_ref(ir_name + ir_k[i] * 64, at, 0);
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
            i64 rg = X64_RDI;
            if q == 1 { rg = X64_RSI; }
            if q == 2 { rg = X64_RDX; }
            if q == 3 { rg = 10; }
            if q == 4 { rg = 8; }
            if q == 5 { rg = 9; }
            x64g_load(rg, ir_args[ir_as[i] + q]);
            q += 1;
        }
        i64 cn = x64g_const_of(ir_a[i], i, ir_bs[b]);
        if cn == 134 {                                        // rt_sigaction: x86-64 wants SA_RESTORER and a routine that returns from the handler
            i64 cf = x64_call32();
            x64g_ref("__x64_sigfix", cf, 0);
        }
        if x_os == 1 && cn >= 65536 + 59 && cn <= 65536 + 80 { pe_gui = 1; }
        if x_os == 1 && cn >= 131072 + 59 && cn <= 131072 + 80 { pe_gui = 1; }
        if x_os == 1 && cn >= 65536 + 81 && cn <= 65536 + 83 { pe_crypt = 1; }
        if x_os == 1 && cn >= 131072 + 81 && cn <= 131072 + 83 { pe_crypt = 1; }
        if x_os == 1 && (cn == 64 || cn == 63) {
            // Windows: write(fd, buf, n) and read(fd, buf, n) of the Linux table go to WriteFile / ReadFile on the standard handles (fd 0, 1, 2): see __win_io
            i64 cw = x64_call32();
            if cn == 64 { x64g_ref("__win_write", cw, 0); } else { x64g_ref("__win_read", cw, 0); }
            if d != 0 { x64g_store(X64_RAX, d); }
            return true;
        }
        if x_os == 1 && cn == 172 {                           // getpid -> GetCurrentProcessId
            x64g_const(X64_RAX, 65547);
            x64_syscall();
            if d != 0 { x64g_store(X64_RAX, d); }
            return true;
        }
        if x_os == 1 && cn == 222 {                           // mmap(addr, len, prot, ...) of anonymous memory -> VirtualAlloc(addr, len, MEM_COMMIT | MEM_RESERVE, protect)
            i64 cm = x64_call32();
            x64g_ref("__win_mmap", cm, 0);
            if d != 0 { x64g_store(X64_RAX, d); }
            return true;
        }
        if x_os == 1 && cn >= 0 && cn != 93 && cn != 94 && cn < 65536 {
            // Windows: a Linux system call is not translated; the OS layer (Library/runtime_x64.j, Sys::) calls the Windows API with numbers from 65536
            str_copy(x64g_why, "a Linux system call: on Windows use the OS layer (Sys::), see docs/SYS.md", 128);
            return false;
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
        str_copy(x64g_thn + x64g_nth * 64, @tn, 64);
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
        if ir_t1[i] == b + 1 && ir_t2[i] != b + 1 {
            x64g_jump(x64g_cc(ir_k[i]) xor 1, ir_t2[i]);              // the true branch is the next block: jump on the opposite condition, fall through
        } else {
            x64g_jump(x64g_cc(ir_k[i]), ir_t1[i]);
            if ir_t2[i] != b + 1 { x64g_jump(0 - 1, ir_t2[i]); }
        }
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
    str_copy(x64g_why, "the IR instruction ", 128);
    str_copy(x64g_why + str_len(x64g_why), ir_opname(op), 40);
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
    str_copy(x64g_fname + x64g_cur * 64, ir_fname, 64);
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
        x64g_xr[v] = 0;
        v += 1;
    }
    x64g_nvc = 0;
    i64 thg0 = x64g_thg;
    x64g_nth = 0;
    // the cells are counted first (a run that writes nothing that stays), so that the size of the frame is known
    i64 save = x64_pos;
    x64g_total = x64g_vbase + 4096 * 8;
    x64g_nsave = 0;
    x64g_nxs = 0;
    // a try block: after a throw the registers hold what a deeper function left there. A defer body runs from the unwinder: the same.
    // Such a function keeps everything in memory; with a try it still saves all five, so that its caller gets them back.
    bool has_try = false;
    bool has_defer = false;
    i64 q2 = 0;
    while q2 < ir_n {
        if ir_op[q2] == IR_CALL && str_eq(ir_name + ir_k[q2] * 64, "j2k_try_enter") { has_try = true; }
        if ir_op[q2] == IR_ADDR_BLOCK || ir_op[q2] == IR_LCALL || ir_op[q2] == IR_LENTRY { has_defer = true; }
        q2 += 1;
    }
    x64g_g29 = 0;
    if !has_try && !has_defer { x64g_prepare(); }
    x64g_fma_scan();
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
        x64g_assign();
    }
    if has_try { x64g_nsave = 5; }
    // the doubles that are used most (and only by the instructions that know xmm registers): xmm8 .. xmm13
    if !has_try && !has_defer && opt_xreg == 1 {
        while x64g_nxs < 6 {
            i64 xbest = 0;
            i64 xbu = 3;
            i64 xw = 1;
            while xw < ir_nv && xw < IR_MAXV {
                if x64g_use[xw] > xbu && x64g_mem[xw] == 0 && x64g_vreg[xw] == 0 && x64g_xr[xw] == 0 && ir_vcls[xw] == 1 { xbest = xw; xbu = x64g_use[xw]; }
                xw += 1;
            }
            if xbest == 0 { break; }
            x64g_xr[xbest] = 8 + x64g_nxs + 1;
            x64g_nxs += 1;
        }
    }
    if has_try && opt_xreg == 1 { x64g_nxs = 6; }
    x64g_saveat = x64g_vbase + x64g_nvc * 8;
    x64g_xsaveat = x64g_saveat + x64g_nsave * 8;
    x64g_total = (x64g_xsaveat + x64g_nxs * 8 + 15) / 16 * 16 + 8;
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
    sv = 0;
    while sv < x64g_nxs {
        x64_mem_b(X64_RSP, x64g_xsaveat + 8 * sv);
        x64_movsd_mr(8 + sv);
        sv += 1;
    }
    if opt_debug == 1 {                                      // the record of the frame: [fb] = the record of the caller, [fb + 8] = the return address
        x64_mem_b(15, 800); x64_mov_rm(8, X64_RAX);
        x64_mem_b(X64_RSP, x64g_frame_off(0)); x64_mov_mr(8, X64_RAX);
        x64_mem_b(X64_RSP, x64g_total); x64_mov_rm(8, X64_RAX);
        x64_mem_b(X64_RSP, x64g_frame_off(0) + 8); x64_mov_mr(8, X64_RAX);
        x64_mem_b(X64_RSP, x64g_frame_off(0)); x64_lea(8, X64_RAX);
        x64_mem_b(15, 800); x64_mov_mr(8, X64_RAX);
    }
    if x64g_vmap[29] >= 0 {                                  // v29 (x28) is the address of the global area: the same in every function
        x64g_const(X64_RAX, X64G_GLOBAL);
        x64g_store(X64_RAX, 29);
    }
    b = 0;
    while b < ir_nb && x64g_bad == 0 {
        x64g_boff[b] = x64_pos;
        x64g_rv_pos = 0 - 1;                                  // a block can be entered from elsewhere: rax is not known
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
            x64g_xfunc(x64g_thn + tk * 64);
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
        str_copy(x64g_fwhy + x64g_cur * 128, x64g_why, 128);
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
        if str_eq(x64g_fname + f * 64, name) { g = f; }
        f += 1;
    }
    if (g < 0 || x64g_fok[g] == 0) && name[0] == 'j' && name[1] == '2' && name[2] == 'k' && name[3] == '_' {
        char alt[80];
        str_copy(@alt, "__a32_", 80);
        str_copy(@alt + 6, name + 4, 70);
        f = 0;
        while f < x64g_nf {
            if str_eq(x64g_fname + f * 64, @alt) && x64g_fok[f] == 1 { g = f; }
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
    str_copy(x64g_fname + x64g_cur * 64, name, 64);
    x64g_foff[x64g_cur] = x64_pos;
    x64g_fok[x64g_cur] = 1;
}

// the end of a short jump that was made with x64_jcc8 / x64_jmp8: here
void x64g_here8(i64 at) { x64_code[at] = x64_pos - (at + 1); x64g_rv_pos = 0 - 1; }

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
    i64 lp = x64_pos;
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
    x64_code[jl] = lp - (jl + 1);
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

// Windows: j2k_thread_start makes the thread with CreateThread (it runs on a stack of Windows; the memory the caller gave holds only the block of
// the thread and, below it, the four words the new thread reads). The id word is 1 while the thread runs and 0 when it has ended.
void x64g_emit_winthread() {
    i64 over = x64_pos; x64_b(0xE9); x64_d(0);
    i64 tramp = x64_pos;                                             // the first code of the new thread: the convention of Windows, rcx = the words
    pe_hex("53 55 57 56 41 54 41 55 41 56 41 57 48 83 EC 28");       // keep the registers Windows wants kept
    pe_hex("48 89 CB 4C 8B 7B 10 48 89 5C 24 08");                   // r15 = the block of the thread
    pe_hex("48 8B 43 08 48 89 04 24 48 8B 03 FF D0");                // function(argument)
    pe_hex("48 8B 5C 24 08 48 8B 43 18 48 C7 00 00 00 00 00");       // *id word = 0: ended
    pe_hex("48 83 C4 28 41 5F 41 5E 41 5D 41 5C 5E 5F 5D 5B 31 C0 C3");
    x64_set32(over + 1, x64_pos - (over + 5));
    x64g_xfunc("j2k_thread_start");
    pe_hex("48 8B 44 24 08 48 8B 74 24 18 48 83 EE 20 48 89 06");   // rsi = top - 32; [rsi] = function
    pe_hex("48 8B 44 24 10 48 89 46 08 48 8B 44 24 28 48 89 46 10");   // argument, block
    pe_hex("48 8B 54 24 20 48 89 56 18 48 C7 02 01 00 00 00");       // id word, set to 1
    pe_hex("55 48 89 E5 48 83 EC 30 48 83 E4 F0");
    pe_hex("31 C9 BA 00 00 10 00 4C 8D 05"); x64_d(tramp - (x64_pos + 4));      // CreateThread(0, 1 MB, tramp, rsi, 0, 0)
    pe_hex("49 89 F1 48 C7 44 24 20 00 00 00 00 48 C7 44 24 28 00 00 00 00");
    pe_hex("FF 14 25"); x64_d(pe_iat(43));
    pe_hex("48 85 C0 74 11 48 89 C1 FF 14 25"); x64_d(pe_iat(9));    // CloseHandle: the thread is not waited for through it
    pe_hex("B8 01 00 00 00 EB 12");
    pe_hex("48 8B 46 18 48 C7 00 00 00 00 00 48 C7 C0 FF FF FF FF");  // it failed
    pe_hex("48 89 EC 5D C3");
}

// j2k_thread_start(function, argument, top of the new stack, the id word, the block of the thread): clone; the new thread calls the function
void x64g_emit_thread() {
    if x_os == 1 { x64g_emit_winthread(); return; }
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
    if x_os == 1 {
        // Windows: Sleep(20) is not exact (it is a multiple of the timer tick, 15.6 ms), so the time is read from QueryPerformanceCounter (syscall 65536 + 26 / 27):
        // ticks of rdtsc in the sleep * frequency of the counter / ticks of the counter in the sleep
        x64_alu_ri(5, 8, X64_RSP, 32);
        x64_mov_ri(4, X64_RAX, 65563); x64_mem_b(X64_RSP, 24); x64_lea(8, X64_RDI); x64_syscall();      // [rsp+24] = the frequency
        x64_mov_ri(4, X64_RAX, 65562); x64_mem_b(X64_RSP, 8); x64_lea(8, X64_RDI); x64_syscall();       // [rsp+8] = the counter before
        x64g_rdtsc();
        x64_shift_i(4, 8, X64_RDX, 32);
        x64_alu_rr(1, 8, X64_RAX, X64_RDX);
        x64_mem_b(X64_RSP, 0); x64_mov_mr(8, X64_RAX);                                                  // [rsp+0] = rdtsc before
        x64_mov_ri(4, X64_RAX, 65560); x64_mov_ri(4, X64_RDI, 20); x64_syscall();                       // Sleep(20)
        x64_mov_ri(4, X64_RAX, 65562); x64_mem_b(X64_RSP, 16); x64_lea(8, X64_RDI); x64_syscall();      // [rsp+16] = the counter after
        x64g_rdtsc();
        x64_shift_i(4, 8, X64_RDX, 32);
        x64_alu_rr(1, 8, X64_RAX, X64_RDX);
        x64_mem_b(X64_RSP, 0); x64_mov_rm(8, X64_RSI);
        x64_alu_rr(5, 8, X64_RAX, X64_RSI);
        x64_mem_b(X64_RSP, 24); x64_mov_rm(8, X64_RSI);
        x64_imul_rr(8, X64_RAX, X64_RSI);
        x64_mem_b(X64_RSP, 16); x64_mov_rm(8, X64_RDI);
        x64_mem_b(X64_RSP, 8); x64_mov_rm(8, X64_RSI);
        x64_alu_rr(5, 8, X64_RDI, X64_RSI);
        x64_cqo();
        x64_idiv(8, X64_RDI);
        x64_alu_ri(0, 8, X64_RSP, 32);
        x64_ret();
        return;
    }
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

// __win_write / __win_read: write(fd, buf, n) and read(fd, buf, n) of the Linux table on Windows (rdi = fd, rsi = buf, rdx = n; rax = the bytes, or -1):
// GetStdHandle(-10 - fd) then WriteFile / ReadFile (syscall 65536 + 1 / 2 / 3: the kernel32 calls of __win_sys), the count of bytes in [rsp]
void x64g_emit_win_io(char^ name, i64 fun) {
    x64g_xfunc(name);
    x64_alu_ri(5, 8, X64_RSP, 40);
    x64_mem_b(X64_RSP, 8); x64_mov_mr(8, X64_RSI);                       // [rsp+8] = buf
    x64_mem_b(X64_RSP, 16); x64_mov_mr(8, X64_RDX);                      // [rsp+16] = n
    x64_mov_rr(8, X64_RAX, X64_RDI);
    x64_neg(8, X64_RAX);
    x64_alu_ri(5, 8, X64_RAX, 10);                                       // rax = -10 - fd
    x64_mov_rr(8, X64_RDI, X64_RAX);
    x64_mov_ri(4, X64_RAX, 65537); x64_syscall();                        // GetStdHandle
    x64_mov_rr(8, X64_RDI, X64_RAX);                                     // rdi = the handle
    x64_mem_b(X64_RSP, 8); x64_mov_rm(8, X64_RSI);
    x64_mem_b(X64_RSP, 16); x64_mov_rm(8, X64_RDX);
    x64_mov_ri(4, X64_RAX, 0); x64_mem_b(X64_RSP, 0); x64_mov_mr(8, X64_RAX);   // the count = 0
    x64_mem_b(X64_RSP, 0); x64_lea(8, 10);                               // r10 = &count
    x64_mov_ri(4, 8, 0);                                                 // r8 = 0 (no overlapped)
    x64_mov_ri(4, X64_RAX, fun); x64_syscall();                           // WriteFile (2) or ReadFile (3)
    x64_test_rr(4, X64_RAX, X64_RAX);
    i64 jok = x64_jcc8(X64_NE);
    x64_b(0x48); x64_b(0xC7); x64_b(0xC0); x64_d(0 - 1);                 // mov rax, -1
    i64 jend = x64_jmp8();
    x64g_here8(jok);
    x64_mem_b(X64_RSP, 0); x64_mov_rm(8, X64_RAX);                       // rax = the count
    x64g_here8(jend);
    x64_alu_ri(0, 8, X64_RSP, 40);
    x64_ret();
}

// __win_mmap: rdi = address (0: any), rsi = length, rdx = prot (1 read, 3 read + write, 7 with execute); rax = the address, or -12
void x64g_emit_win_mmap() {
    x64g_xfunc("__win_mmap");
    x64_mov_ri(4, 10, 4);                                                 // r10 = PAGE_READWRITE
    x64_alu_ri(7, 4, X64_RDX, 7);
    i64 j1 = x64_jcc8(X64_NE);
    x64_mov_ri(4, 10, 64);                                                // PAGE_EXECUTE_READWRITE
    x64g_here8(j1);
    x64_alu_ri(7, 4, X64_RDX, 1);
    i64 j2 = x64_jcc8(X64_NE);
    x64_mov_ri(4, 10, 2);                                                 // PAGE_READONLY
    x64g_here8(j2);
    x64_mov_ri(4, X64_RDX, 12288);                                        // MEM_COMMIT | MEM_RESERVE
    x64_mov_ri(4, X64_RAX, 65540); x64_syscall();                         // VirtualAlloc
    x64_test_rr(8, X64_RAX, X64_RAX);
    i64 j3 = x64_jcc8(X64_NE);
    x64_b(0x48); x64_b(0xC7); x64_b(0xC0); x64_d(0 - 12);                 // mov rax, -12
    x64g_here8(j3);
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

// ---------------------------------------------------------------- Windows: the PE file (-target win64)
// The image base is 0x400000 (the same addresses as the ELF: the code at base + 0x1000, the global area at X64G_GLOBAL), no relocations, no ASLR.
// Sections (Windows wants them without a gap): .idata at 0x1000 (the imports of KERNEL32.DLL: the code calls through them), .text at 0x2000 (its
// virtual size reaches the global area: zero pages after the code), .data at X64G_GLOBAL (the global area, 0x1400000).
#define PE_BASE 4194304
#define PE_IDATA 4096
#define PE_ALIGN 512
void pe_w(char^ h, i64 off, i64 v, i64 n) {
    i64 k = 0;
    while k < n { h[off + k] = (v >> (8 * k)) & 255; k += 1; }
}
i64 pe_up(i64 v, i64 a) { return (v + a - 1) / a * a; }
// the imports of KERNEL32.DLL: the library calls number 65536 + i (syscall(65536 + i, ...)) and __win_sys calls the i-th function of this list through
// its address table (see Library/runtime_x64.j: W_*). The order is part of the contract with the library: new names are added at the end.
#define PE_NIMP 84
#define PE_NK32 44                       // the functions of KERNEL32.dll are 0 .. PE_NK32 - 1
#define PE_IDESC 160                     // the descriptors: six DLLs (the last three only for a program with a window) and the end, 20 bytes each
char^ pe_imp_name(i64 i) {
    if i >= 81 {                                        // crypt32.dll: 81 .. 83 (a program that does not use it leaves them out)
        if pe_crypt == 0 { return ""; }
        if i == 81 { return "CertOpenSystemStoreW"; }
        if i == 82 { return "CertEnumCertificatesInStore"; }
        return "CertCloseStore";
    }
    if i == 0 { return "ExitProcess"; }
    if i == 1 { return "GetStdHandle"; }
    if i == 2 { return "WriteFile"; }
    if i == 3 { return "ReadFile"; }
    if i == 4 { return "VirtualAlloc"; }
    if i == 5 { return "VirtualFree"; }
    if i == 6 { return "VirtualProtect"; }
    if i == 7 { return "SwitchToThread"; }
    if i == 8 { return "GetCommandLineW"; }
    if i == 9 { return "CloseHandle"; }
    if i == 10 { return "GetLastError"; }
    if i == 11 { return "GetCurrentProcessId"; }
    if i == 12 { return "CreateFile2"; }
    if i == 13 { return "SetFilePointerEx"; }
    if i == 14 { return "DeleteFileW"; }
    if i == 15 { return "MultiByteToWideChar"; }
    if i == 16 { return "RemoveDirectoryW"; }
    if i == 17 { return "CreateDirectoryW"; }
    if i == 18 { return "MoveFileExW"; }
    if i == 19 { return "GetFileAttributesExW"; }
    if i == 20 { return "GetFileInformationByHandle"; }
    if i == 21 { return "GetFileInformationByHandleEx"; }
    if i == 22 { return "GetCurrentDirectoryW"; }
    if i == 23 { return "SetCurrentDirectoryW"; }
    if i == 24 { return "Sleep"; }
    if i == 25 { return "GetSystemTimeAsFileTime"; }
    if i == 26 { return "QueryPerformanceCounter"; }
    if i == 27 { return "QueryPerformanceFrequency"; }
    if i == 28 { return "GetModuleFileNameW"; }
    if i == 29 { return "GetConsoleMode"; }
    if i == 30 { return "SetConsoleMode"; }
    if i == 31 { return "GetConsoleScreenBufferInfo"; }
    if i == 32 { return "SetConsoleOutputCP"; }
    if i == 33 { return "GetNumberOfConsoleInputEvents"; }
    if i == 34 { return "GetEnvironmentVariableW"; }
    if i == 35 { return "CreateProcessW"; }
    if i == 36 { return "CreatePipe"; }
    if i == 37 { return "SetHandleInformation"; }
    if i == 38 { return "WaitForSingleObject"; }
    if i == 39 { return "GetExitCodeProcess"; }
    if i == 40 { return "GetEnvironmentStringsW"; }
    if i == 41 { return "AddVectoredExceptionHandler"; }
    if i == 42 { return "SetThreadStackGuarantee"; }
    if i == 43 { return "CreateThread"; }
    // an empty name ends the functions of one DLL (Windows wants a zero between them); those of the next one follow, so the numbers stay in a row
    if i == 44 { return ""; }
    if i == 45 { return "BCryptGenRandom"; }               // bcrypt.dll
    if i == 46 { return ""; }
    if i == 47 { return "WSAStartup"; }
    if i == 48 { return "WSASocketW"; }
    if i == 49 { return "bind"; }
    if i == 50 { return "listen"; }
    if i == 51 { return "accept"; }
    if i == 52 { return "connect"; }
    if i == 53 { return "setsockopt"; }
    if i == 54 { return "getsockname"; }
    if i == 55 { return "shutdown"; }
    if i == 56 { return "closesocket"; }
    if i == 57 { return "WSAGetLastError"; }              // ws2_32.dll: 47 .. 57
    // 58 ends the list of ws2_32; USER32.dll: 59 .. 69, 70 ends it; GDI32.dll: 71 .. 76 (a program that has no window leaves them out: no name, no DLL)
    if i == 58 || i == 70 || i == 78 || pe_gui == 0 { return ""; }
    if i == 59 { return "CreateWindowExW"; }
    if i == 60 { return "PeekMessageW"; }
    if i == 61 { return "TranslateMessage"; }
    if i == 62 { return "DispatchMessageW"; }
    if i == 63 { return "ShowWindow"; }
    if i == 64 { return "GetDC"; }
    if i == 65 { return "ReleaseDC"; }
    if i == 66 { return "DestroyWindow"; }
    if i == 67 { return "IsWindow"; }
    if i == 68 { return "GetClientRect"; }
    if i == 69 { return "SetWindowTextW"; }
    if i == 71 { return "TextOutW"; }
    if i == 72 { return "SetTextColor"; }
    if i == 73 { return "SetBkColor"; }
    if i == 74 { return "CreateFontW"; }
    if i == 75 { return "SelectObject"; }
    if i == 76 { return "SetDIBitsToDevice"; }       // 12 arguments (StretchDIBits has 13)
    if i == 79 { return "SendMessageW"; }               // USER32 again (a second descriptor): 79, 80; 81 ends the list
    if i == 80 { return "GetWindowTextW"; }
    return "GetStockObject";                              // 77 (GDI32: 71 .. 77)
}
// the address of the slot of the i-th import (the address table follows the lookup table: 40 bytes of descriptors, then PE_NIMP + 1 entries of 8 bytes)
i64 pe_iat(i64 i) { return PE_BASE + PE_IDATA + PE_IDESC + (PE_NIMP + 1) * 8 + 8 * i; }
i64 pe_slot_exit() { return pe_iat(0); }
// bytes written as text: "55 48 89 E5"
void pe_hex(char^ s) {
    i64 k = 0;
    i64 v = 0;
    i64 nd = 0;
    while s[k] != 0 {
        i64 c = s[k];
        i64 d = -1;
        if c >= '0' && c <= '9' { d = c - '0'; }
        if c >= 'A' && c <= 'F' { d = c - 'A' + 10; }
        if d >= 0 { v = v * 16 + d; nd += 1; if nd == 2 { x64_b(v); v = 0; nd = 0; } }
        k += 1;
    }
}
#define PE_TEXT 8192

void x64g_write_pe(char^ path, i64 entry, char^ data, i64 maxoff) {
    i64 tr = pe_up(x64_pos, PE_ALIGN);
    i64 gsz = pe_up(gl_bytes + 1024, 4096);
    if gsz < maxoff { gsz = pe_up(maxoff, 4096); }
    i64 dva = X64G_GLOBAL - PE_BASE;
    if x64_pos > dva - PE_TEXT { die("the Windows target: the code is bigger than 16 MB"); }
    char h[4096];
    i64 z = 0;
    while z < 4096 { h[z] = 0; z += 1; }
    h[0] = 'M'; h[1] = 'Z';
    pe_w(@h, 60, 64, 4);
    h[64] = 'P'; h[65] = 'E';
    pe_w(@h, 68, 34404, 2);                                  // x86-64
    pe_w(@h, 70, 3, 2);                                      // three sections
    pe_w(@h, 84, 240, 2);
    pe_w(@h, 86, 34, 2);                                     // executable, large addresses
    i64 o = 88;
    pe_w(@h, o, 523, 2);                                     // PE32+
    pe_w(@h, o + 4, tr, 4);                                  // size of code
    pe_w(@h, o + 16, PE_TEXT + entry, 4);
    pe_w(@h, o + 20, PE_TEXT, 4);
    pe_w(@h, o + 24, PE_BASE, 8);
    pe_w(@h, o + 32, 4096, 4);
    pe_w(@h, o + 36, PE_ALIGN, 4);
    pe_w(@h, o + 40, 6, 2);
    pe_w(@h, o + 48, 6, 2);
    pe_w(@h, o + 56, dva + gsz, 4);                          // size of the image
    pe_w(@h, o + 60, 4096, 4);
    if pe_gui == 1 { pe_w(@h, o + 68, 2, 2); } else { pe_w(@h, o + 68, 3, 2); }          // 2: windows (a program that makes a window gets no console window; patch 0038 of the friend), 3: console
    pe_w(@h, o + 72, 8388608, 8);                            // stack: 8 MB (as on Linux)
    pe_w(@h, o + 80, 8388608, 8);                           // all of it ready: a big frame must not jump over the guard page
    pe_w(@h, o + 88, 1048576, 8);
    pe_w(@h, o + 96, 4096, 8);
    pe_w(@h, o + 108, 16, 4);
    pe_w(@h, o + 120, PE_IDATA, 4);                          // the import directory
    pe_w(@h, o + 124, 60, 4);
    // the section headers
    i64 s = o + 240;
    h[s] = '.'; h[s + 1] = 'i'; h[s + 2] = 'd'; h[s + 3] = 'a'; h[s + 4] = 't'; h[s + 5] = 'a';
    pe_w(@h, s + 8, 4096, 4); pe_w(@h, s + 12, PE_IDATA, 4); pe_w(@h, s + 16, 4096, 4); pe_w(@h, s + 20, 4096, 4);
    pe_w(@h, s + 36, 3221225536, 4);                         // data, read, write
    s += 40;
    h[s] = '.'; h[s + 1] = 't'; h[s + 2] = 'e'; h[s + 3] = 'x'; h[s + 4] = 't';
    pe_w(@h, s + 8, dva - PE_TEXT, 4); pe_w(@h, s + 12, PE_TEXT, 4); pe_w(@h, s + 16, tr, 4); pe_w(@h, s + 20, 8192, 4);
    pe_w(@h, s + 36, 1610612768, 4);                         // code, execute, read
    // the global area: one section for each stretch that has start values; the zeros between two stretches are only address space (a section reaches to the
    // next one: the sections of a PE file have no holes between them)
    i64 ds[80];
    i64 de[80];
    i64 nd = 0;
    i64 gap = 65536;
    while true {
        nd = 1; ds[0] = 0; de[0] = 0;                        // the first stretch begins at the start of the area
        bool full = false;
        i64 at = 0;
        while at < maxoff && !full {
            i64 end = at + 4096;
            if end > maxoff { end = maxoff; }
            bool any = false;
            i64 q = at;
            while q < end && !any { if data[q] != 0 { any = true; } q += 1; }
            if any {
                if at - de[nd - 1] >= gap {
                    if nd == 78 { full = true; } else { ds[nd] = at; de[nd] = end; nd += 1; }
                } else { de[nd - 1] = end; }
            }
            at += 4096;
        }
        if !full { break; }
        gap *= 2;
    }
    i64 rw = 8192 + tr;                               // the headers take 1024 bytes
    i64 rawsum = 0;
    i64 k = 0;
    while k < nd {
        s += 40;
        i64 next = gsz;
        if k + 1 < nd { next = ds[k + 1]; }
        i64 rs = pe_up(de[k] - ds[k], 512);
        h[s] = '.'; h[s + 1] = 'd'; h[s + 2] = (char)('a' + k / 26); h[s + 3] = (char)('a' + k % 26);
        pe_w(@h, s + 8, next - ds[k], 4); pe_w(@h, s + 12, dva + ds[k], 4); pe_w(@h, s + 16, rs, 4);
        if rs > 0 { pe_w(@h, s + 20, rw, 4); }
        pe_w(@h, s + 36, 3221225536, 4);
        rw += rs;
        rawsum += rs;
        k += 1;
    }
    pe_w(@h, 70, 2 + nd, 2);
    pe_w(@h, o + 8, 4096 + rawsum, 4);
    // the imports: the descriptor, the lookup table, the address table (the same: the loader fills it), the names of the functions, the name of the dll
    char im[4096];
    z = 0;
    while z < 4096 { im[z] = 0; z += 1; }
    i64 ilt = PE_IDESC;
    i64 iat = PE_IDESC + (PE_NIMP + 1) * 8;
    i64 nmo = iat + (PE_NIMP + 1) * 8;
    i64 ii = 0;
    while ii < PE_NIMP {
        char^ nm = pe_imp_name(ii);
        if nm[0] == 0 { ii += 1; continue; }
        pe_w(@im, ilt + ii * 8, PE_IDATA + nmo, 8);
        pe_w(@im, iat + ii * 8, PE_IDATA + nmo, 8);
        i64 nl = 0;
        while nm[nl] != 0 { im[nmo + 2 + nl] = nm[nl]; nl += 1; }
        nmo += (2 + nl + 1 + 1) / 2 * 2;
        ii += 1;
    }
    char^ dn = "KERNEL32.dll";
    z = 0;
    while z < 12 { im[nmo + z] = dn[z]; z += 1; }
    pe_w(@im, 0, PE_IDATA + ilt, 4);                         // OriginalFirstThunk
    pe_w(@im, 12, PE_IDATA + nmo, 4);                        // Name
    pe_w(@im, 16, PE_IDATA + iat, 4);                        // FirstThunk
    nmo += 14;
    char^ d2 = "bcrypt.dll";
    z = 0;
    while z < 10 { im[nmo + z] = d2[z]; z += 1; }
    pe_w(@im, 20, PE_IDATA + ilt + (PE_NK32 + 1) * 8, 4);
    pe_w(@im, 32, PE_IDATA + nmo, 4);
    pe_w(@im, 36, PE_IDATA + iat + (PE_NK32 + 1) * 8, 4);
    nmo += 12;
    char^ d3 = "ws2_32.dll";
    z = 0;
    while z < 10 { im[nmo + z] = d3[z]; z += 1; }
    pe_w(@im, 40, PE_IDATA + ilt + (PE_NK32 + 3) * 8, 4);     // its first function is number PE_NK32 + 3 (47)
    pe_w(@im, 52, PE_IDATA + nmo, 4);
    pe_w(@im, 56, PE_IDATA + iat + (PE_NK32 + 3) * 8, 4);
    if pe_gui == 1 {
        nmo += 12;
        char^ d4 = "user32.dll";
        z = 0;
        while z < 10 { im[nmo + z] = d4[z]; z += 1; }
        pe_w(@im, 60, PE_IDATA + ilt + 59 * 8, 4);
        pe_w(@im, 72, PE_IDATA + nmo, 4);
        pe_w(@im, 76, PE_IDATA + iat + 59 * 8, 4);
        nmo += 12;
        char^ d5 = "gdi32.dll";
        z = 0;
        while z < 9 { im[nmo + z] = d5[z]; z += 1; }
        pe_w(@im, 80, PE_IDATA + ilt + 71 * 8, 4);
        pe_w(@im, 92, PE_IDATA + nmo, 4);
        pe_w(@im, 96, PE_IDATA + iat + 71 * 8, 4);
        nmo += 11;
        char^ d6 = "user32.dll";                                // a second descriptor of USER32: SendMessageW and GetWindowTextW (slots 79, 80)
        z = 0;
        while z < 10 { im[nmo + z] = d6[z]; z += 1; }
        pe_w(@im, 100, PE_IDATA + ilt + 79 * 8, 4);
        pe_w(@im, 112, PE_IDATA + nmo, 4);
        pe_w(@im, 116, PE_IDATA + iat + 79 * 8, 4);
    }
    if pe_crypt == 1 {
        i64 dpos = 60;                                        // the next free descriptor: after ws2_32, or after the window DLLs
        if pe_gui == 1 { dpos = 120; nmo += 12; } else { nmo += 12; }
        char^ d7 = "crypt32.dll";
        z = 0;
        while z < 11 { im[nmo + z] = d7[z]; z += 1; }
        pe_w(@im, dpos, PE_IDATA + ilt + 81 * 8, 4);
        pe_w(@im, dpos + 12, PE_IDATA + nmo, 4);
        pe_w(@im, dpos + 16, PE_IDATA + iat + 81 * 8, 4);
    }
    i64 fd = cos_open(path, 577, 493);
    if fd < 0 { die("the x86-64 back end: the file cannot be written"); }
    cos_write(fd, @h, 4096);
    char pad[512];
    z = 0;
    while z < 512 { pad[z] = 0; z += 1; }
    x64g_fix_fntab(PE_BASE + PE_TEXT);
    cos_write(fd, @im, 4096);
    cos_write(fd, x64_code, x64_pos);
    cos_write(fd, @pad, tr - x64_pos);
    k = 0;
    while k < nd {
        i64 len = de[k] - ds[k];
        cos_write(fd, data + ds[k], len);
        cos_write(fd, @pad, pe_up(len, 512) - len);
        k += 1;
    }
    cos_close(fd);
    cos_exit(0);
}

// __win_sys: a system call of the program on Windows: rax = the number of x86-64 (the ones that the program uses are mapped to the Windows API here),
// arguments as for syscall. Step 1: exit and exit_group end the process (ExitProcess); every other call answers -38 (no such call).
void x64g_emit_winsys() {
    x64g_xfunc("__win_sys");
    // syscall(131072 + i, args): kernel32 function i with 10 arguments taken from the array args (CreateProcessW needs 10)
    x64_alu_ri(7, 4, X64_RAX, 131072);
    pe_hex("0F 82");                                                 // jb: over this part
    i64 over = x64_pos;
    x64_d(0);
    pe_hex("55 48 89 E5 48 81 EC 80 00 00 00 48 83 E4 F0");         // push rbp; mov rbp, rsp; sub rsp, 128; and rsp, -16
    pe_hex("48 89 54 24 60 4C 89 44 24 68 4C 89 4C 24 70 4C 89 54 24 78");   // [rsp+96] = rdx r8 r9 r10
    pe_hex("4C 8B 5F 20 4C 89 5C 24 20 4C 8B 5F 28 4C 89 5C 24 28 4C 8B 5F 30 4C 89 5C 24 30");   // arguments 5, 6, 7
    pe_hex("4C 8B 5F 38 4C 89 5C 24 38 4C 8B 5F 40 4C 89 5C 24 40 4C 8B 5F 48 4C 89 5C 24 48");   // arguments 8, 9, 10
    pe_hex("4C 8B 5F 50 4C 89 5C 24 50 4C 8B 5F 58 4C 89 5C 24 58");   // arguments 11, 12 (CreateWindowExW has 12)
    pe_hex("2D"); x64_d(131072);                                     // sub eax, 131072
    pe_hex("48 8B 04 C5"); x64_d(pe_iat(0));                         // mov rax, [rax * 8 + the address table]
    pe_hex("48 8B 0F 48 8B 57 08 4C 8B 47 10 4C 8B 4F 18");         // rcx rdx r8 r9 = args[0..3]
    pe_hex("FF D0");                                                 // call rax
    pe_hex("48 8B 54 24 60 4C 8B 44 24 68 4C 8B 4C 24 70 4C 8B 54 24 78");
    pe_hex("48 89 EC 5D C3");                                        // mov rsp, rbp; pop rbp; ret
    x64_set32(over, x64_pos - (over + 4));
    x64_alu_ri(7, 4, X64_RAX, 231);
    i64 j1 = x64_jcc8(X64_E);
    x64_alu_ri(7, 4, X64_RAX, 60);
    i64 j2 = x64_jcc8(X64_E);
    x64_alu_ri(7, 4, X64_RAX, 65536);
    i64 j3 = x64_jcc8(X64_AE);
    x64_b(0x48); x64_b(0xC7); x64_b(0xC0); x64_d(0 - 38);          // mov rax, -38 (ENOSYS)
    x64_ret();
    x64g_here8(j3);
    // a call of the library: syscall(65536 + i, a0 .. a5) = kernel32 function i with a0 .. a3 in rcx rdx r8 r9 and a4, a5 on the stack (shadow space of 32 bytes).
    // The Windows call may change rdx r8 r9 r10 (a system call of Linux does not): they are kept in the frame.
    pe_hex("55 48 89 E5 48 83 EC 60 48 83 E4 F0");                  // push rbp; mov rbp, rsp; sub rsp, 96; and rsp, -16
    pe_hex("48 89 54 24 40 4C 89 44 24 48 4C 89 4C 24 50 4C 89 54 24 58");   // [rsp+64] = rdx, +72 = r8, +80 = r9, +88 = r10
    pe_hex("4C 89 44 24 20 4C 89 4C 24 28");                         // [rsp+32] = r8 (a4), [rsp+40] = r9 (a5)
    pe_hex("49 89 D0 4D 89 D1 48 89 F2 48 89 F9");                   // r8 = rdx; r9 = r10; rdx = rsi; rcx = rdi
    pe_hex("2D"); x64_d(65536);                                      // sub eax, 65536
    pe_hex("48 8B 04 C5"); x64_d(pe_iat(0));                         // mov rax, [rax * 8 + the address table]
    pe_hex("FF D0");                                                 // call rax
    pe_hex("48 8B 54 24 40 4C 8B 44 24 48 4C 8B 4C 24 50 4C 8B 54 24 58");   // rdx r8 r9 r10 back
    pe_hex("48 89 EC 5D C3");                                        // mov rsp, rbp; pop rbp; ret
    x64g_here8(j1);
    x64g_here8(j2);
    x64_mov_rr(4, X64_RCX, X64_RDI);
    x64_b(0x48); x64_b(0x83); x64_b(0xE4); x64_b(0xF0);          // and rsp, -16
    x64_b(0x48); x64_b(0x83); x64_b(0xEC); x64_b(0x20);          // sub rsp, 32
    x64_b(0xFF); x64_b(0x15);                                    // call [rip + disp32]
    x64_d(pe_slot_exit() - (PE_BASE + PE_TEXT + x64_pos + 4));
    x64_ud2();
}

// Windows: a fault (a bad pointer, a stack that runs out) is told like on Linux: what the program printed comes first, then the line, exit code 139.
// A vectored handler (it needs no unwind tables, which this PE has not) is added by the entry; it gets EXCEPTION_POINTERS in rcx.
void x64g_emit_winfault() {
    i64 over = x64_pos; x64_b(0xE9); x64_d(0);
    i64 handler = x64_pos;
    pe_hex("48 8B 01 8B 00");                                        // rax = the record; eax = its code
    pe_hex("3D 00 00 00 C0 73 03 31 C0 C3");                         // not an error (below 0xC0000000): return 0, the search goes on
    pe_hex("89 C3");                                                 // ebx = the code
    x64g_const(15, X64G_GLOBAL + 72);                                // r15: the block of the thread
    pe_hex("48 83 E4 F0 53 53");                                     // and rsp, -16; push rbx twice (kept, and the stack stays aligned)
    i64 fl = x64g_find("__flush");
    if fl >= 0 && x64g_fok[fl] == 1 { i64 at = x64_call32(); x64_set32(at, x64g_foff[fl] - (at + 4)); }
    pe_hex("5B 5B 48 83 EC 30");                                     // pop rbx twice; sub rsp, 48
    char^ m1 = "runtime error: segmentation fault (null pointer, stack overflow, or a write to read-only data)\n";
    char^ m2 = "runtime error: stack overflow (a function calls itself too deep, or an array on the stack is too big)\n";
    pe_hex("48 C7 C1 F4 FF FF FF FF 14 25"); x64_d(pe_iat(1));       // GetStdHandle(-12)
    pe_hex("48 89 C1");                                              // rcx = the handle
    pe_hex("48 8D 15"); i64 l1 = x64_pos; x64_d(0);                  // rdx = m1
    x64_b(0x41); x64_b(0xB8); x64_d(str_len(m1));                    // r8d = length
    pe_hex("81 FB FD 00 00 C0 75 0D");                               // cmp ebx, STATUS_STACK_OVERFLOW; jne +13
    pe_hex("48 8D 15"); i64 l2 = x64_pos; x64_d(0);                  // rdx = m2
    x64_b(0x41); x64_b(0xB8); x64_d(str_len(m2));
    pe_hex("4C 8D 4C 24 28 48 C7 44 24 20 00 00 00 00 FF 14 25"); x64_d(pe_iat(2));      // WriteFile(h, m, n, &written, 0)
    pe_hex("B9 8B 00 00 00 FF 14 25"); x64_d(pe_iat(0));             // ExitProcess(139)
    x64_ud2();
    x64_set32(l1, x64_pos - (l1 + 4));
    for i = 0 < str_len(m1); i++ { x64_b(m1[i]); }
    x64_set32(l2, x64_pos - (l2 + 4));
    for i = 0 < str_len(m2); i++ { x64_b(m2[i]); }
    x64_set32(over + 1, x64_pos - (over + 5));
    pe_hex("53 48 89 E3 48 83 E4 F0 48 83 EC 30");                   // push rbx; mov rbx, rsp; and rsp, -16; sub rsp, 48
    pe_hex("C7 44 24 20 00 00 01 00 48 8D 4C 24 20 FF 14 25"); x64_d(pe_iat(42));        // SetThreadStackGuarantee(&65536)
    pe_hex("B9 01 00 00 00 48 8D 15"); x64_d(handler - (x64_pos + 4));      // rcx = first in the list, rdx = the handler
    pe_hex("FF 14 25"); x64_d(pe_iat(41));                           // AddVectoredExceptionHandler(1, handler)
    pe_hex("48 89 DC 5B");                                           // mov rsp, rbx; pop rbx
}

// the file: the entry, the functions that main can reach, the calls, the ELF headers
void x64_finish(char^ path) {
    x64g_emit_exc();
    x64g_emit_sysno();
    x64g_emit_thread();
    x64g_emit_cpufreq();
    x64g_emit_sigfix();
    if x_os == 1 { x64g_emit_win_io("__win_write", 65538); x64g_emit_win_io("__win_read", 65539); x64g_emit_win_mmap(); x64g_emit_winsys(); }
    i64 zero_off = x64_pos;                                  // j2k_fntab (the names of the functions for the trace of a panic): no names on this target, an empty table
    x64_q(0);
    x64g_ftn = 0;
    if opt_debug == 1 {                                      // a -d build: the table (address, name) of the functions in the order of the code, ended by two zeros
        i64 nmo[X64G_MAXF];
        while (x64_pos & 7) != 0 { x64_b(0); }
        i64 fun = 0;
        while fun < x64g_nf {
            nmo[fun] = x64_pos;
            i64 ci = 0;
            while x64g_fname[fun * 64 + ci] != 0 && ci < 62 { x64_b(x64g_fname[fun * 64 + ci]); ci += 1; }
            x64_b(0);
            fun += 1;
        }
        while (x64_pos & 7) != 0 { x64_b(0); }
        zero_off = x64_pos;
        fun = 0;
        while fun < x64g_nf {
            if x64g_fok[fun] == 1 {
                x64g_ftpos[x64g_ftn] = x64_pos; x64g_ftval[x64g_ftn] = x64g_foff[fun]; x64g_ftn += 1; x64_q(0);
                x64g_ftpos[x64g_ftn] = x64_pos; x64g_ftval[x64g_ftn] = nmo[fun]; x64g_ftn += 1; x64_q(0);
            }
            fun += 1;
        }
        x64_q(0);
        x64_q(0);
    }
    i64 main_fn = x64g_find("main");
    if main_fn >= 0 && x64g_fok[main_fn] == 0 {
        write_err("jexcmp: the x86-64 back end cannot make main: ");
        write_err(x64g_fwhy + main_fn * 128);
        write_err("\n");
        cos_exit(1);
    }
    if main_fn < 0 { die("the x86-64 back end: there is no main"); }
    char reach[4096];
    i64 f = 0;
    while f < x64g_nf { reach[f] = 0; f += 1; }
    reach[main_fn] = 1;
    i64 gsk = 0;                                             // the init() of the global structs runs before main: the functions are roots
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
    i64 args_fn = -1;
    if x_os == 1 && x_nostd == 0 {
        // Windows: the program gets argc / argv from the command line (the function of the library builds the block that the stack of Linux has)
        args_fn = x64g_find("rt_win_args");
        if args_fn < 0 { die("the Windows target: rt_win_args is not in the runtime"); }
        reach[args_fn] = 1;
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
                    write_err("jexcmp: the x86-64 back end: the function '");
                    write_err(x64g_cname + c * 64);
                    write_err("' is called but not made (the runtime of the x86-64 target is not written yet)\n");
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
            write_err("jexcmp: the x86-64 back end cannot make the function '");
            write_err(x64g_fname + f * 64);
            write_err("': ");
            write_err(x64g_fwhy + f * 128);
            write_err("\n");
            cos_exit(1);
        }
        f += 1;
    }
    // the calls and the addresses of functions
    i64 c2 = 0;
    while c2 < x64g_nc {
        if reach[x64g_cfn[c2]] == 1 {
            i64 g2 = x64g_find(x64g_cname + c2 * 64);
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
    if opt_fma == 1 { x64g_emit_fma_probe(); }
    if x_nostd == 0 && tg_on == 0 && x_os == 0 { x64g_emit_segv(); }
    if x_os == 1 && x_nostd == 0 && tg_on == 0 { x64g_emit_winfault(); }
    if x_os == 1 && x_nostd == 0 {
        i64 cwa = x64_call32();                                  // rax = the block (argc, argv ..., 0, 0) that rt_win_args made
        x64_set32(cwa, x64g_foff[args_fn] - (cwa + 4));
        x64g_const(X64_RCX, X64G_GLOBAL);
        x64_b(0x48); x64_b(0x89); x64_b(0x01);                   // mov [rcx], rax
    }
    // #pragma read: the pages of the read-only variables are made not writable (the start values are in the image already)
    i64 ro_i = 0;
    while ro_i < gcount {
        if gro[ro_i] == 1 {
            i64 ro_beg = (X64G_GLOBAL + gro_a[ro_i] + 4095) / 4096 * 4096;
            i64 ro_end = (X64G_GLOBAL + gro_a[ro_i] + gro_s[ro_i]) / 4096 * 4096;
            if x_os == 1 {
                // VirtualProtect(address, length, PAGE_READONLY, &old): the old value goes to the 16 bytes that are kept in front of the region
                x64g_const(X64_RCX, ro_beg);
                x64g_const(X64_RDX, ro_end - ro_beg);
                x64g_const(8, 2);
                x64g_const(9, X64G_GLOBAL + gro_a[ro_i] - 8);
                pe_hex("49 89 E4 48 83 E4 F0 48 83 EC 20");             // mov r12, rsp; and rsp, -16; sub rsp, 32
                pe_hex("FF 15"); x64_d(pe_iat(6) - (PE_BASE + PE_TEXT + x64_pos + 4));   // call [VirtualProtect]
                pe_hex("4C 89 E4");                                      // mov rsp, r12
            } else {
                x64g_const(X64_RAX, 10);                                 // mprotect(address, length, PROT_READ)
                x64g_const(X64_RDI, ro_beg);
                x64g_const(X64_RSI, ro_end - ro_beg);
                x64g_const(X64_RDX, 1);
                x64_syscall();
            }
        }
        ro_i += 1;
    }
    gsk = 0;
    while gsk < gsi_count {
        i64 gsn2 = 0;
        while gsn2 < gsi_n[gsk] {
            x64g_const(X64_RAX, X64G_GLOBAL + gsi_off[gsk] + gsn2 * ssize[gsi_s[gsk]]);
            x64_b(0x48); x64_b(0x83); x64_b(0xEC); x64_b(0x10);          // sub rsp, 16
            x64_mem_b(X64_RSP, 0);
            x64_mov_mr(8, X64_RAX);                                      // the argument: the address of the struct
            char gsn3[64];
            str_copy(@gsn3, sname + gsi_s[gsk] * 64, 64);
            i64 gsl3 = 0;
            while gsn3[gsl3] != 0 { gsl3 += 1; }
            char^ gss3 = "__init";
            i64 gsq3 = 0;
            while gss3[gsq3] != 0 && gsl3 + gsq3 < 62 { gsn3[gsl3 + gsq3] = gss3[gsq3]; gsq3 += 1; }
            gsn3[gsl3 + gsq3] = 0;
            i64 gsc = x64_call32();
            i64 gsg = x64g_find(@gsn3);
            if gsg >= 0 { x64_set32(gsc, x64g_foff[gsg] - (gsc + 4)); }
            x64_b(0x48); x64_b(0x83); x64_b(0xC4); x64_b(0x10);          // add rsp, 16
            gsn2 += 1;
        }
        gsk += 1;
    }
    i64 cat = x64_call32();
    x64_set32(cat, x64g_foff[main_fn] - (cat + 4));
    if x_os == 1 {
        // Windows: ExitProcess(eax) through the import table (the stack aligned to 16 with 32 bytes of shadow space)
        x64_mov_rr(4, X64_RCX, X64_RAX);
        x64_b(0x48); x64_b(0x83); x64_b(0xE4); x64_b(0xF0);          // and rsp, -16
        x64_b(0x48); x64_b(0x83); x64_b(0xEC); x64_b(0x20);          // sub rsp, 32
        x64_b(0xFF); x64_b(0x15);                                    // call [rip + disp32]
        x64_d(pe_slot_exit() - (PE_BASE + PE_TEXT + x64_pos + 4));
    } else {
        x64_mov_rr(4, X64_RDI, X64_RAX);
        x64_mov_ri(4, X64_RAX, 231);
        x64_syscall();
    }
    x64_ud2();
    // the start values of the global area (the ARM64 target stores them at the start; here they are the content of the segment of the global area)
    i64 maxoff = 0;
    i64 dsz = (gl_bytes + 1024 + 4095) / 4096 * 4096;                // the image of the global area: pages that are touched only where there is a value
    char^ x64g_data = (char^)cos_mem(dsz);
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
    if x_os == 1 { x64g_write_pe(path, entry, x64g_data, maxoff); }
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
    x64g_fix_fntab(4194304 + hdr);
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
    i64 fd = cos_open(path, 577, 493);
    if fd < 0 { die("the x86-64 back end: the file cannot be written"); }
    cos_write(fd, @h, hdr);
    cos_write(fd, x64_code, x64_pos);
    char pad[4096];
    i64 pz = 0;
    while pz < 4096 { pad[pz] = 0; pz += 1; }
    cos_write(fd, @pad, dataoff - codeend);
    sg = 0;
    while sg < nseg {
        if seg_len[sg] > 0 { cos_write(fd, (char^)((i64)x64g_data + seg_at[sg]), seg_len[sg]); }
        sg += 1;
    }
    cos_close(fd);
    cos_exit(0);                                          // the file is written: nothing else (the ARM64 text is not assembled)
}

// the tables of this file (made by tools/tables_to_reserve.py; a program that imports only this file calls it itself)
void tables_init_jc_x64g() {
    x64g_ilo = (i64^)tbl_get((IR_MAXV) * 8);
    x64g_ihi = (i64^)tbl_get((IR_MAXV) * 8);
    x64g_idef = (i64^)tbl_get((IR_MAXV) * 8);
    x64g_nxtst = (i64^)tbl_get((IR_MAXV) * 8);
    x64g_headst = (i64^)tbl_get((IR_MAXI + 1) * 8);
    x64g_pos = (i64^)tbl_get((IR_MAXI + 1) * 8);
    x64g_ord = (i64^)tbl_get((IR_MAXI + 1) * 8);
    x64g_cum = (i64^)tbl_get((IR_MAXI + 2) * 8);
    x64g_regend = (i64^)tbl_get((16) * 8);
    x64g_regv = (i64^)tbl_get((16) * 8);
    x64g_fname = (char^)tbl_get((262144) * 1);
    x64g_foff = (i64^)tbl_get((X64G_MAXF) * 8);
    x64g_fok = (i64^)tbl_get((X64G_MAXF) * 8);
    x64g_fwhy = (char^)tbl_get((524288) * 1);
    x64g_thn = (char^)tbl_get((4096) * 1);
    x64g_thblk = (i64^)tbl_get((64) * 8);
    x64g_cname = (char^)tbl_get((4194304) * 1);
    x64g_cat = (i64^)tbl_get((X64G_MAXC) * 8);
    x64g_cfn = (i64^)tbl_get((X64G_MAXC) * 8);
    x64g_ckind = (i64^)tbl_get((X64G_MAXC) * 8);
    x64g_boff = (i64^)tbl_get((IR_MAXB) * 8);
    x64g_jat = (i64^)tbl_get((X64G_MAXJ) * 8);
    x64g_jblk = (i64^)tbl_get((X64G_MAXJ) * 8);
    x64g_vmap = (i64^)tbl_get((IR_MAXV) * 8);
    x64g_why = (char^)tbl_get((128) * 1);
    x64g_use = (i64^)tbl_get((IR_MAXV) * 8);
    x64g_mem = (i64^)tbl_get((IR_MAXV) * 8);
    x64g_vreg = (i64^)tbl_get((IR_MAXV) * 8);
    x64g_xr = (i64^)tbl_get((IR_MAXV) * 8);
    x64g_ftpos = (i64^)tbl_get((2 * X64G_MAXF + 8) * 8);
    x64g_ftval = (i64^)tbl_get((2 * X64G_MAXF + 8) * 8);
    x64g_fm = (i64^)tbl_get((IR_MAXI) * 8);
    x64g_lin = (i64^)tbl_get((X64G_LVCAP) * 8);
    x64g_luse = (i64^)tbl_get((X64G_LVCAP) * 8);
    x64g_ldef = (i64^)tbl_get((X64G_LVCAP) * 8);
    x64g_lcur = (i64^)tbl_get((1024) * 8);
    x64g_lsav = (i64^)tbl_get((1024) * 8);
    x64g_ndef = (i64^)tbl_get((IR_MAXV) * 8);
    x64g_kval = (i64^)tbl_get((IR_MAXV) * 8);
}
