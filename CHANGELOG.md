# Changelog

## 1.2.49.16 (2026-12-24)
* **Fixed: `-target arm32` hung when the program has more than 2048 functions** (`jcmp/jc_a32.j`, `a32_finish`: `char reach[2048]` against `A32_MAXF` = 8192 functions; the writes past the array made the compile of the compiler itself for ARM32 run for ever once the RISC-V back end made it 2,154 functions; found with a debug print of the function names (`-dbgf` in a scratch build): the last function seen was `main`, the hang was in `a32_finish`): the array is 8192. Before: `bin/jcmp -target arm32 jcmp/jcmp.jex` ran more than 45 minutes of CPU without ending (it is what `package_release.sh` and `tools/selfhost32.sh` do); the release-15 sources (fewer functions) built in under 2 minutes.
* **Measured: the RISC-V back end after the register work** (the compiler of f1ae4a8; it builds to the same bytes as the one the sample ran with): `tools/rv_check.sh` 409 of 409 programs agree with ARM64 on qemu-riscv64 (406 before; the 3 thread tests t178, t714, t823 passed within the script's two tries: the qemu race is not fixed, only not hit this run). simu-rv64 instructions executed, baseline -> now: fib 2,204,033 -> 1,095,759 (-50 %); i32_loop 5,483,738 -> 1,692,711 (-69 %); sha256 20,763,727 -> 6,364,088 (-69 %); matmul 5,615,795 -> 1,909,727 (-66 %); vec3 24,083,555 -> 9,695,878 (-60 %); memory accesses fib 1,497,048 -> 440,749, matmul 3,975,462 -> 350,352. Code of fib 162,720 -> 89,012 bytes. qemu-riscv64 wall time of the full-size benches (emulation on a loaded phone, one run, not the speed of a RISC-V chip): fib 1.96 -> 1.64 s, i32_loop 3.20 -> 1.09 s, sha256 11.15 -> 6.60 s, vec3 4.42 -> 3.40 s, matmul 2.3 .. 3.9 s both before and after (three runs each: no gain under qemu, whose floating point helpers dominate; 27 instructions per inner turn now). Not run on RISC-V hardware.
* **Faster (RISC-V): a load or store at `[x + the global area + k]` is `lui` + `add` + the access** (`jcmp/jc_rvg.j`: `rvg_ga_pos` / `rvg_ga_end` / `rvg_ga_v` / `rvg_ga_x`): when `d = x + v29` is followed at once by a load or store at `[d + k]` that ends d (the load writes d again, or `rvg_dead_after`), the add is taken back and the address is `lui t6, hi(global + k); add t6, t6, x; ld rd, lo(t6)` (a global array element: 7 -> 4 instructions after the index). The result of a call goes straight to the register of the copy that follows it (`mv s0, a0; mv s3, s0` -> `mv s3, a0`, through `rvg_put1`). simu-rv64 instructions executed (before -> after this change): fib 1,111,890 -> 1,095,759; i32_loop 1,708,842 -> 1,692,711; sha256 6,765,243 -> 6,364,088; matmul 2,309,861 -> 1,909,727; vec3 9,712,009 -> 9,695,878. Code of fib 89,504 -> 89,012 bytes. Sample (every 8th test, rv64): 52 same, 6 different (as before); the 15 thread / atomic / channel tests: 15 same; a test of global arrays of 1, 4 and 8 bytes and of doubles agrees with ARM64.
* **Faster (RISC-V): small forms** (`jcmp/jc_rvg.j`, `jcmp/jc_rv.j`): `v30 = addr.slot` makes no code (v30 is made from sp where it is read) and `v30 + k` is one `addi` from sp (`rvg_src` gives sp itself when the frame starts at sp); `and` with a mask of the low n bits (n > 12) is `slli` + `srli` (no number to build: `x & 4294967295` was lui + slli + addi + and); `rv_li` makes 2^n - 1 above 32 bits as `addi -1` + `srli` (2 instructions, was 3); a copy of a double into an f register folds into the instruction that made it (`rvg_fput1`, `rvg_lwf_pos`, as `rvg_put1` for the x registers; also for an 8-byte load into an f register). simu-rv64 instructions executed (before -> after this change): fib 1,169,210 -> 1,111,890; i32_loop 1,708,848 -> 1,708,842; sha256 7,826,691 -> 6,765,243; matmul 2,309,867 -> 2,309,861; vec3 10,492,165 -> 9,712,009. Code of fib 92,084 -> 89,504 bytes. Sample (every 8th test, rv64): 52 same, 6 different (as before); the 15 thread / atomic / channel tests: 15 same.
* **Faster (RISC-V): no code for a result nobody reads, no move for a copy that ends its source, no ra save in a leaf function** (`jcmp/jc_rvg.j`): `rvg_dead` (a pure instruction whose live interval is that one instruction and only writes: the six unused parameters of every lifted function, dead constants and copies); `rvg_put1` keeps in mind the last machine instruction that alone made a result in its register, and `IR_COPY` of that vreg, when the vreg is dead after the copy (`rvg_dead_after`: its interval ends there, or the same block writes it again before any read, `rvg_reads`; needed because v1 (x0 of ARM64) carries one interval over the whole function), rewrites that instruction's rd to the register of the copy (`add s0, a0, 1; mv a0, s0` -> `add a0, a0, 1`); `rvg_leaf`: no call, atomic or local call: ra is not stored and loaded. `-x64map` prints the IR and the register of every vreg of each RISC-V function. simu-rv64 instructions executed (before -> after this change): fib 1,513,174 -> 1,169,210; i32_loop 1,966,068 -> 1,708,848; sha256 10,902,945 -> 7,826,691; matmul 2,314,739 -> 2,309,867; vec3 12,832,659 -> 10,492,165. Code of fib 101,212 -> 92,084 bytes. Sample (every 8th test, rv64): 52 same, 6 different (as before); the 15 thread / atomic / channel tests: 15 same.
* **Faster (RISC-V): doubles in f registers** (`jcmp/jc_rvg.j`: `rvg_scan` (the linear scan for one class), `rvg_freg_of`, `rvg_fr`, `rvg_fsrc`, `rvg_fdst`, `rvg_fput`, `rvg_fl_sp`; the save area holds the f registers after the x registers): a class-1 vreg gets fs0 .. fs11 (kept by the callee, saved and restored) or, for a call-free interval, ft3 .. ft7, fa0 .. fa7, ft8 .. ft11; f0 f1 f2 stay the work. An f register holds the 64 bits of the cell exactly (moves are `fsgnj.d`, which keeps every bit); a vreg read as a float (`rvg_flw`) stays in its cell; with `try` all twelve are saved. `IR_FADD` .. `IR_FDIV`, `IR_FSQRT`, `IR_FSETCC` / `IR_FBR`, `IR_I2F`, `IR_F2I` work on the registers; `IR_FNEG` / `IR_FABS` are `fsgnjn.d` / `fsgnjx.d` (new `rv_fsgnjn_d` in `jcmp/jc_rv.j`, checked by `tools/rvenc_check.py`: 103 instructions read back as meant; 3 new lines in `tools/rvenc.jex`); 8-byte loads, stores and parameters go straight to / from the f register. simu-rv64 instructions executed: matmul 2,977,141 -> 2,314,739; vec3 16,103,180 -> 12,832,659; the others the same (fib 1,513,174, i32_loop 1,966,068, sha256 10,902,945). Code of fib 102,664 -> 101,212 bytes. Sample (every 8th test, rv64): 52 same, 6 different (t544_xtorch_fast agrees now; it agrees with the older compilers too when run alone: a timeout of the sample under load, not a fix). 15 thread / atomic / channel tests (skipped by the sample), run with the compiler of the next change (which holds this one): 15 same. NaN, infinities, -0, float/double mixing, conversions: a test program agrees with ARM64.
* **Faster (RISC-V): the operations work on the registers of their operands and of their result** (`jcmp/jc_rvg.j`: `rvg_src`, `rvg_srcb`, `rvg_dst`, `rvg_put`; `rvg_operands` removed): `add a, b, c` is one instruction; a number of 12 bits is an immediate (`addi` (also for `sub`), `andi`, `ori`, `xori`, `slli` / `srli` / `srai` (the amount & 63), `slti` / `sltiu` for `<`, `<=`, `>=`, `==`, `!=`); loads and stores use the register of the address and of the value; `IR_BR` compares the two registers in the branch (`rvg_branch` takes registers; when the true block is the next one, one branch over the jump to the false one); `IR_FBR` the same; call arguments are stored from their registers; v29 (the global area) is `lui` where it is read and a global load / store is `lui` + the 12 low bits in the instruction (no cell, `rvg_g29`, when no instruction writes v29). simu-rv64 instructions executed (before -> after this change): fib 2,375,986 -> 1,513,174; i32_loop 5,483,751 -> 1,966,068 (the loop: 125 -> 45 instructions for 7 turns); sha256 20,620,380 -> 10,902,945; matmul 5,615,813 -> 2,977,141; vec3 23,933,542 -> 16,103,180. Code of fib 170,528 -> 102,664 bytes. Sample (every 8th test, rv64, qemu): 51 same, 7 different (the same 7 as before).
* **Faster (RISC-V): a register allocator for `-target rv64`** (`jcmp/jc_rvg.j`: `rvg_assign`, `rvg_clobbers`, `rvg_reg_of`; the live intervals of `x64g_intervals`, made longer over the loops, and a linear scan as `x64g_assign`, uses weighted by 8 per loop depth): whole numbers and doubles get s0, s3 .. s10 (kept by the callee: saved in the prologue, restored in the epilogue) or, for an interval that crosses no call, system call, atomic, bit operation or vector, a0 .. a7, t3 .. t5 (nothing to save); never t0 t1 t2 t6 (the work), s1 s2 (`j2k_throw`), s11 (the thread block). A function with `try` or `defer` keeps every vreg in its cell (as on x86-64); with `try` it saves all nine. `rvg_load` / `rvg_store` / `rvg_fld` / `rvg_fsd` / `rvg_flw` move from the register (`mv`, `fmv.d.x`, `fmv.x.d`, `fmv.w.x`). simu-rv64 memory accesses: fib 1,497,048 -> 847,501; i32_loop 3,778,610 -> 616,453; sha256 14,659,532 -> 4,304,234; matmul 3,975,462 -> 487,100; vec3 18,966,129 -> 5,897,691; instructions executed about the same (fib 2,204,033 -> 2,375,986: the saves; i32_loop 5,483,738 -> 5,483,751; sha256 20,763,727 -> 20,620,380; vec3 24,083,555 -> 23,933,542). Code of fib 162,720 -> 170,528 bytes. Sample of the suite (every 8th test, rv64, qemu): 51 same, 7 different before and after (the same 7: t464 t496 t514 t533 t544 t559 t699).
* **Measured: the speed of the RISC-V back end before the register work** (branch opt-rv; `simu-rv64` with a counter of the loads and stores added in a local copy; the benches of `tools/bench` with smaller counts: fib(22), i32_loop 300,000 turns, sha256 of 16 KB once, matmul n = 40, vec3 30,000 turns): instructions executed / memory accesses: fib 2,204,033 / 1,497,048; i32_loop 5,483,738 / 3,778,610; sha256 20,763,727 / 14,659,532; matmul 5,615,795 / 3,975,462; vec3 24,083,555 / 18,966,129 (every vreg in a cell of the frame: 3 to 4 memory accesses per IR instruction; the i32_loop loop is 125 instructions for 7 turns). Code (the first PT_LOAD of the ELF) of fib: 162,720 bytes.
* **Faster (x86-64): numbers as immediates** (`jcmp/jc_x64g.j`: `x64g_numbers`, `x64g_konst`, `x64g_g29`; `-x64off 8` switches it off): a vreg written once in the function, by a `const` that fits 32 bits, and not live at the entry is used as the number by `add sub mul and or xor shl lshr ashr setcc br sdiv udiv` (a commutative one turned round); `v29`, which no instruction writes, is the address of the global area: `mov reg, X64G_GLOBAL`, `add rbx, 0x10000000`, `[v29 + k]` an absolute address, and the frame no longer keeps a cell for it. Executed instructions under qemu-x86_64: sha256 4,067,927 -> 3,988,737, matmul 1,502,783 -> 1,370,014 (the inner loop 21 -> 19 instructions, 5 -> 3 memory accesses of the frame per turn); i32_loop, fib, vec3 the same; code of i32_loop 112,051 -> 110,150 bytes. Every 8th test under qemu-x86_64: 51 same, 7 different (the same 7 as the base compiler); `st1.jex`/`st2.jex` (scratch: loops, calls, doubles; 64- and 32-bit division and modulo by 19 constants for 20,000 numbers) print the same as ARM64.
* **Faster (x86-64): doubles are computed in their own xmm register** (`jcmp/jc_x64g.j`: `x64g_xwork`): `fadd`/`fsub`/`fmul`/`fdiv` (`d = a; d op= b`, a commutative one turned round when b is in the register of d), `sqrt`/`floor`/`ceil`/`trunc`, `i2f` (`cvtsi2sd xmm, reg` from the register of the source), the compare of `fsetcc`/`fbr` (`ucomisd a, b` without the copy into xmm0), a store of a double from its register (`movsd [address], xmm`), a load of a double into its register; and the clean-up of the IR (`x64g_prepare`) also coalesces `t = op; f = copy t` for doubles, `t = load.8; f = bits2f t` into a double load and `t = f2bits f; store.8 [..], t` into a double store. Executed instructions under qemu-x86_64: matmul (40 x 40) 2,161,984 -> 1,502,783 (the inner loop 31 -> 21 instructions per turn), vec3 11,972,355 -> 9,661,955; i32_loop, sha256, fib unchanged. Every 3rd test under qemu-x86_64: 136 same, 19 different (the same 19 as the base compiler); a test of nested loops with breaks, calls, int / double mixes (`st1.jex`, scratch) prints the same as ARM64.
* **Faster (x86-64): the operands are used where they are** (`jcmp/jc_x64g.j`: `x64g_rsrc`, `x64g_work`, `x64g_cellop`; `-x64off 4` switches it off): a result is made in the register of its vreg for shifts, rotates, `neg`, `not`, `ext` (`movsxd rbx, ebx` from the register of the source), `setcc`, loads (`movsxd rbx, [rsp + 16]`; the address straight from its register, `[r15 + k]` for the thread block), `param`, `addr.global`, `addr.slot`, `f2bits`; a store takes the value from its register; `add`/`sub` with a number into another register is `lea d, [a + k]`, `add` of two registers `lea d, [a + b]`; an operand in a cell is read in place (`add rbx, [rsp + K]`, `cmp r8, [rsp + K]`); copies of a double go xmm to xmm / cell; `x64g_load` / `x64g_store` no longer copy a register to itself. Executed instructions under qemu-x86_64 (after the previous step -> now): i32_loop 2,616,245 -> 1,688,850 (the loop: 61 -> 39 instructions per turn of 7 elements), sha256 5,262,745 -> 4,067,927, matmul 3,053,622 -> 2,161,984, fib(20) 492,636 -> 388,630, vec3 15,660,376 -> 11,972,355; code of i32_loop 126,258 -> 112,780 bytes, the compiler built for x86-64 2,951,359 -> 2,624,166 bytes of code, its build 7.5 s -> 7.3 s. Every 3rd test under qemu-x86_64: 136 same, 19 different (the same 19 as the base compiler).
* **Faster (x86-64): a clean-up of the IR before the code (`x64g_prepare` in `jcmp/jc_x64g.j`, with a liveness of the vregs per block: `x64g_live`, `x64g_lout`, `x64g_lreads`; `-x64off 1` / `-x64off 2` switch the two parts off)**: (1) instructions whose result nobody reads are removed (the 8 `PARAM`s that every lifted function starts with, copies into v19 .. v29 that only the ARM64 convention needed, `v30 = addr.slot`, copies of a vreg to itself); (2) `t = op ...; x = copy t` with `t` dead after the copy becomes `x = op ...` (the loop counters of the text path: `v1 = add v20, 1; v20 = copy v1` is one `add rsi, 1` now). Executed instructions under qemu-x86_64 (small versions of the benches, counted with `qemu -d exec`): i32_loop (300,000 turns) 3,226,881 -> 2,616,245, sha256 (one round of 8 KiB) 6,918,970 -> 5,262,745, matmul (40 x 40) 3,198,737 -> 3,053,622, fib(20) 711,245 -> 492,636, vec3 (30,000 turns) 18,101,431 -> 15,660,376; the hot loop of i32_loop 73 -> 59 instructions per turn (7 elements); code of i32_loop 150,831 -> 126,258 bytes, the compiler built for x86-64 3,252,516 -> 2,951,359 bytes of code; its build (`-target x64 jcmp/jcmp.jex`) 7.4 s -> 7.5 s. Every 3rd test under qemu-x86_64: 136 same, 19 different (the base compiler: 135 / 20; the 19 are the same programs, t524_profile differs by timing).
* **Added: `-x64off N`** (hidden, `jcmp/jcmp.jex`): switches off the steps of the x86-64 back end in the bits of N (`x64g_off` in `jcmp/jc_x64g.j`: 1 dead instructions, 2 coalesced copies, 4 operands in their registers, 8 `v29` as a number), to find the step that breaks a program.

* **Faster (x86-64, and the RV64 allocator of branch opt-rv): an `int` local is promoted to a register too** (`jcmp/jc_opt.j` `op_promote`, new `pm_narrow`; request of the X86 and RV agents): a load of the low 1, 2 or 4 bytes (signed or not) at the start of a plain slot whose every store is 8 bytes no longer forbids the slot; once promoted the load becomes `IR_EXT` of the vreg (k = 8 / 16 / 32 bits, signed for a negative width). A store of another width still forbids the slot. ARM64 is unchanged (op_promote runs only for `x_target == 64`). Measured under qemu (emulation, loaded phone): `tools/bench/i32_loop.jex -target x64` 1590 -> 398 ms (exit code 253 both); `-target rv64` 3007 -> 3027 ms (rv2 has no RV64 allocator yet). Samples with this compiler: x64 every 16th 25 same / 4 different (the same 4 as without the change: t496 t514 t533 t699), rv64 every 16th 25 / 4 (the same 4), t886 the same on x64 and rv64.
* **Fixed (ARM64): `pt_hoist_const` took the join of an `if` for a loop** (`jcmp/jc_regs.j`, the entry check of `pt_hoist_const`): an `if` whose block is laid out after the join `.align 16 / L1:` and jumps back with `b L1` has one reference to `L1`, like a rotated loop; the walk did not require that jump to be a line of the region, so the constants after the join were made in a room that the jump skips (the compiler built with 548df5a wrote `fmovi d3O` for `d31` and could not build itself). Now the back jump must be a line of the loop and no jump from outside may reach any line of it, its head included. `t886_dst_hoist_coalesce` has the case (`join_not_loop`, called through a pointer so that it is not inlined: the compiler of e472ab5 prints `d3O...`). Self-build check without the cache: the compiler built by c15 from this source builds itself, and that one builds the same bytes again (2,295,832 bytes, `-nocache`; with the cache the check differs also on plain rv2: baseb 2,298,940 vs basec 2,284,352 bytes).
* **Faster (ARM64): a load of a frame cell stored a few lines before becomes a register copy** (`jcmp/jc_regs.j` new rule `pt_fwd_slot`): `str rS, [x29, #K] / (lines) / ldr rR, [x29, #K]` -> `fmov dR, dS` (`mov xR, xS`) when rS is not written in between, or the copy moves up to right after the store when rS is written but rR is not named in between; nothing between may store (except to other cells `[x29, #K']` that do not overlap), call, branch, change x29 or be an atomic; 8-byte accesses of the same kind only. The store then goes by `pt_dst`. vec3: 97 -> 89 instructions in main, hot loop 39 -> 31 (rv2: 55, dev: 61). Measured on this phone (ARM64, native, loaded machine, median of 5): vec3 44 ms (dev) / 41 ms (rv2) -> 26 ms; mandel 39 -> 36 ms; matmul, fib, sha256, nbody, i32_loop, i32_matmul, particles, nn unchanged within noise (their whole-program instruction counts change by 0..6).
* **Faster (ARM64): constants out of loops, into registers that the function never names** (`jcmp/jc_regs.j` new `pt_hoist_const`, called by `pt_hoist` for every rotated loop; `pt_named`, `pt_regtxt`): `mov x17, K / fmov dN, x17`, `fmovi dN, I` and `mov xN, K` (x0..x15 but x8) of the loop are made once in the room before its `.align` into d16..d31 / x9..x15 that no line of the function names (so nothing can spill; the number of such registers is the cap), and the line in the loop becomes a copy that the copy rules fold away. The loop is every line reachable from its head before the line after the back jump (blocks out of line that jump back belong to it); it must contain no call, no `ret` / `br`, and have one way in (no jump from outside into it, no line outside that falls into it: the first version missed this and `t886`'s `first_turn` caught it, 1458000 -> 810000). Also `pt_dead`: x16 / x17 are dead at a `bl` (AAPCS64 scratch registers). vec3: 98 -> 97 instructions in main, hot loop 47 -> 39. `-nohoist` switches it off.
* **Faster (ARM64): a double copied back into the register of its variable is made there** (`jcmp/jc_regs.j` new rule `pt_coalesce` with `pt_dexact`, `pt_dshort`; `pt_mirror` now knows that `fmadd` / `fmsub` / `fnmadd` / `fnmsub` write only their first operand, so the value numbering no longer forgets everything at them): `FOP dA, ... / (lines) / fmov dB, dA` becomes `FOP dB, ...` with the reads of dA up to the next write of dA reading dB, when the lines between do not name dB, the lines after the copy do not write dB, all is one straight run and every mention is a plain `dN`. vec3 (the value a loop carries: `fmadd d5, d28, d0, d11 / ... / fmov d11, d5`): 105 -> 98 instructions in main, hot loop 51 -> 47. `-noicopy` switches it off.
* **Fixed + faster (ARM64): the dead stores to the frame are found safely, and also inside the register pass** (`jcmp/jc_peep.j` `dst_run`, new `dst_fn_start`, `dst_proper`, `dst_foreign`; `jcmp/jc_regs.j` new rule `pt_dst` in `regs_post`, `rg_dst_all` set in `regs_run`). `dst_run` of branch rv2 cut the text into "functions" at every label that is not `L<digits>`, so a function split by such a label could lose a store that is read after the label; a piece now runs from one `name:` + `sub sp, sp, #` to the next, stores are dropped only in functions with the standard frame (`str x29, [sp, #0]` / `str x30, [sp, #8]` / `add x29, sp, #0`), and nothing is dropped anywhere when code outside such a function names `[x29` (a naked function or an asm block would read the frame of its caller). `pt_dst` applies the same rule to one function inside the rounds of `regs_post` (only when every local label it names is its own), so the moves that only fed a dead store are removed by the other rules too. Also: a copy `fmov dD, dS` into d8..d31 that nothing reads is dropped, and `pt_dead` knows that the exit system call (`mov x8, 94` / `svc 0`) reads no d8..d15. `-nodst` switches all of it off. Measured (`-asm main` of `tools/bench/vec3.jex`): dev 117 -> rv2 110 -> 105 instructions; the hot loop 61 -> 55 -> 51. New test `t886_dst_hoist_coalesce` (8 functions: a vec3 loop, a swap of doubles, a local whose address is taken, calls with stack arguments, constants around a call, whole-number constants, a block out of line that runs in the first turn).
* **Added: `ship_when_ready.sh VERSION "title"`** (private): waits for the batches of tools, checks that dev is clean and the notes are written, bootstraps, runs the whole suite (no stamp shortcut) and only then calls `ship.sh`.
* **Added: the SIGSEGV handler in programs for `-target rv64`** (as on the other targets, design 41): a stack of its own (`sigaltstack`), what the program printed is flushed first, then `runtime error: segmentation fault (...)` on stderr and exit 139: t187_null_segv agrees with ARM64.
* **Added: `#pragma read` on RISC-V** (`mprotect` PROT_READ on the pages of the read-only variables before `main`): t356_pragma_read agrees.
* **Added: `crc32` / `crc32c` of 1, 2, 4 and 8 bytes on RISC-V** (CPU instructions 48 to 55, bit by bit): t491_crc32 agrees.
* **Fixed: a system call of RISC-V gives 0 in the argument registers that were not given** (`futex` reads a timeout from the fourth).
* **Measured: `tools/rv_check.sh` with the compiler of this change: 409 programs, 403 agree with ARM64 before the three fixes above (t187, t356, t491 now agree too: 406); the 3 left (t178_multithread, t714_multithread_new_loop, t823_multitask) agree about 3 runs in 4 and hang the others on two cores or more under qemu-riscv64: qemu-user writes the thread id of `CLONE_PARENT_SETTID` after the child may have ended and cleared it (the same word, `CLONE_CHILD_CLEARTID`), so the parent waits for ever; a real kernel stores it before the child can run.
* **Fixed: `-target rv64` reads the table of the generic Linux ABI** (`jcmp/jc_lex.j`: `push_prelude()` instead of `push_prelude_x64()`, `ARCH` is "rv64"): the library used the words of x86-64 (the place of the mode in `stat`, open flags, errors), so `Dir::exists`, `Dir::make_all`, files and folders gave wrong answers. Now t226_os, t374_std_categories2, t440_fs_module, t464_sys agree with ARM64.
* **Added: `renameat` (38) is turned into `renameat2` (276) with flags 0 in the system call of the RISC-V back end** (RISC-V Linux has no `renameat`): t455_http_download, t464_sys, t683_game_libs agree.
* **Added: the CPU instructions 41, 42, 43 on RISC-V**: `Cpu::counter` = `rdtime`, the frequency of the counter measured in 20 ms (`__rv_cpufreq`), the core number by `getcpu`: t289_cpu_atomic, t649_profile_fast agree.
* **Added: threads and global structs with `init()` in the RISC-V back end** (`jcmp/jc_rvg.j`): `j2k_thread_start` (clone with the flags of the other targets; the new thread has its own block in s11, calls the function and ends), and the `init()` of the global structs runs before `main` (the functions are roots of the reach). Programs that agree with ARM64 now: t175_threads, t176_threads2, t177_thread_uncaught, t178_multithread, t499_thread_after_proc, t525_jobs, t529_tasks.
* **Added: bit operations, rotations and defer in the RISC-V back end** (`jcmp/jc_rvg.j`: `rvg_bits_instr`; `IR_ADDR_BLOCK` with the routines that run a defer body for the unwinder; `IR_LCALL`, `IR_LENTRY`, `IR_LRET`): `clz` (six steps without a branch), `popcnt`, `bswap`, `rbit`, `rotr` of 64 and 32 bits made from base instructions. Programs that were "not made" and now print what ARM64 prints under qemu-riscv64: t223_defer, t372_ast_more, t414_ast_switch, t278_bit_ops, t286_naked.
* **Added: vectors in the RISC-V back end** (`jcmp/jc_rvg.j`: `rvg_vec_instr`, `rvg_lane_ld`, `rvg_lane_st`, `rvg_vaddr`): loads, stores and copies of 16 bytes, `IR_VLANE`, `IR_VINS`, `IR_VDUP`, and `IR_VOP` lane by lane (float add/sub/mul/div of 32 and 64 bits, integer add/sub/mul/and/or/xor, `ushl`, compare equal / greater / greater-equal, `sdot`). Of the 34 programs that were "not made" because of a vector, 31 now print what ARM64 prints under qemu-riscv64 (the 3 others: a thread program (`j2k_thread_start` not made) and two that need file system calls (error 38)).
* **Added: the RISC-V back end** (`-target rv64`: `jcmp/jc_rv.j` encoder (RV64IMAFD), `jcmp/jc_rvg.j` code generator; integers, doubles, floats, atomics, exceptions `try`/`throw`; checked by `tools/rv_check.sh` against the ARM64 output: 286 of 409 programs equal in the last full run before exceptions; vectors, `init()` of global structs and CPU counters are still missing) and `tools/rvenc.jex` + `tools/rvenc_check.py` (100 instructions agree with the disassembler), `tools/rvhello.jex` (prints 5050 on qemu-riscv64).
* **Added: `docs/TARGET_SUPPORT.md`** (the matrix of the targets with the evidence for each status) and `tools/x64_check.sh` runs the x86-64 programs in parallel (`X64_JOBS`, default 4) and tries a failed one again; `tools/x64_one.sh`.
* **Added: `docs/TUTORIAL.md` lessons 176 (`-target`: one program, many machines, checked on x64 and rv64), 177 (tests: `check`, exit code = failures) 180 (`url`), 181 (`html`), 182 (a `httpserver` and a `web` client that test each other in one program, on a free port: no internet needed), and 178 (a whole project: `Stats`, `count_words`, `scan`) and 179 (project: a ledger, 90 lines with its own checks: `Entry`, `find`, `parse` with `out^`, `add_line`)**; every example compiled and run (5050 on arm64/x64/rv64, `PASS`, `3 lines, 10 words`). Thai text of 176-179 is in `TUTORIAL.th.md`.

## 1.2.49.15 (2026-12-24)
* **Changed: every `for i in a..b` of the project is written in the counting loop of the owner, `for i = a < b; i++`** (spec 111; `tools/loop_migrate.py`): 1,209 loops in 269 files of this repository: `std/` 283 (and `Library/`, made by `gen_std.sh`), the sources of the compiler `jcmp/` 40, `test/` 869 (except `t54_for_range`, `t255_range_vars`, `t354_fail_raw_range`, `t367_ranges_rotate`, `t368_counted_loops`, `t428_warn_oldlen`, `t371_ast_probe`: they test the range form or a warning inside a loop head), `examples/` 41, `tools/` 18. The counter is an `int` now (32 bits); the whole suite and the bootstrap (`.jasm` 7,085,141 -> 7,086,481 bytes) are the check. Lesson 4 of the tutorial says so.
* **Fixed: the counting loop refused a text or a character in its bound** (`for i = 0 < "ab".len; i++` gave "this for loop mixes two forms"; `for_count` in `jc_expr.j` copies a text or a character whole now). Test `t883_loop_header_temp` has one.
* **Known limit:** a warning inside the head of a counting loop shows the rewritten text and a shifted column (`t428_warn_oldlen`); see `docs/plan-parts.md`.
* **Changed: the compiler's own sources no longer use a word of the language as a name** (82 places in 14 files of `jcmp/`: `reg` -> `rg`, `fn` -> `fun`, `raw` -> `rw`, `frame` -> `frm`, `shl` -> `shlv`, `loop` -> `lp`, `align` -> `alg`, `in` -> `inp`, `itf` -> `iface`, `local` -> `loc`, `fnd` -> `fdd`, `f32` -> `is32` inside one function each); `jexcmp -Wreserved-name jcmp/jcmp.jex` now says nothing (was 82); the bootstrap makes the same `.jasm` (7,085,137 bytes before and after). What is left for the default-on step: the tests (about 30 places), `examples/`, and the libraries (`native.j` 270 warnings from one parameter `fn` of its `naked` functions and calls, `png.j` 30, `tasks.j` 24, `vulkan.j` 8, `websocket.j` 6, `gguf.j` 4).
* **Fixed (C9): `take()`, `unwrap()` of `Result` and `unwrap()`, `or()` of `Option` leaked 48 bytes with a String inside** (`std/result.j`, `Library/core.j`): `T out;` makes a String header and `Mem::copy(@out, ...)` overwrote its pointer. The value and `out` now change places with the new `Mem::swap_bytes(a, b, n)` (`std/rt_mem.j`); the Result or Option keeps the empty one and frees it with itself, which works for self-freeing types too (the earlier try, `return self.Ok_value`, was refused for them). Test `t885_result_take_no_leak` under `-d` (the 1.2.49.14 compiler reports 2 leaks of 48 bytes for the same program).
* **Added: `tools/rvhello.jex`** makes a RISC-V ELF program (Linux riscv64: header, one program header, code made with `jc_rv.j`: a loop that sums 1..100, a division loop that writes the number with `write` (system call 64), `exit` (93)); it runs on `qemu-riscv64` and writes 5050 (the first RISC-V code of the project that runs). Registered in `run_all_tests.sh` as `rvhello` (skipped without `qemu-riscv64`: `pkg install qemu-user-riscv64`).
* **Added: the encoder of the RISC-V back end, `jcmp/jc_rv.j`** (step R1 of `docs/design/06-riscv-xtensa.md`; not used by a back end yet; not imported by `jcmp.jex`): `rv_add .. rv_and`, the M extension (`rv_mul rv_mulh rv_mulhu rv_div rv_divu rv_rem rv_remu`, `rv_addw rv_subw rv_mulw`), `rv_addi .. rv_andi`, `rv_addiw`, `rv_slli rv_srli rv_srai`, loads `rv_lb .. rv_lwu`, stores `rv_sb .. rv_sd`, branches `rv_beq .. rv_bgeu`, `rv_jal`, `rv_jalr`, `rv_lui`, `rv_auipc`, `rv_ecall`, `rv_ebreak`, `rv_mv`, `rv_ret`, the A extension (`rv_amoswap_d rv_amoadd_d rv_amoxor_d rv_amoand_d rv_amoor_d rv_lr_d rv_sc_d`) and `rv_li` (a number of 12 bits, 32 bits with `lui` + `addiw`, or 64 bits). Test `tools/rvenc.jex` + `tools/rvenc_check.py` (registered in `run_all_tests.sh` as `rvenc`): 74 instructions are read back by capstone (`cstool riscv64`) as the text that was meant (skipped when `cstool` is missing).
* **Faster (x86-64): `d = a op d` with a commutative operation (`add`, `and`, `or`, `xor`, `mul`) is made as `d = d op a`** (`jcmp/jc_x64g.j`): no copy through `rax`/`rcx`; the loop of the multiplication example is now `add rbx, r9` + `add rbx, rsi` where it had `mov rax, r9; mov rcx, rbx; add rax, rcx; mov rbx, rax` and one more such group.
* **Faster (x86-64): a constant factor is folded into `IR_MUL`** (`jcmp/jc_opt.j`, the constant-propagation step, only when `x_target == 64`: a number from 0 to 2147483647): the loop of the line below now has `imul rbx, rdi, 0x3e8` and `imul rbx, rbx, 3` where it had `mov ebp, 0x3e8` + the four instructions through rax/rcx; `x64_check` 409 of 409 the same as ARM64. Still to do on the same loop: the `mov r9, rbx` copy and `add` through rax/rcx (the result of the add has no register of its own).
* **Faster (x86-64): `IR_MUL` made in the register of its own result** (`jcmp/jc_x64g.j`): `imul dreg, a, number` is one instruction when the factor is a number that fits 32 bits (`x64_imul_rri`, already in the encoder), else `mov dreg, a` + `imul dreg, b`; before, every multiplication went through `rax`/`rcx` (`mov rax, a; mov rcx, b; imul rax, rcx; mov dreg, rax`). Loop `s += i * 1000 + (i & 7) * 3` (3,000,000 turns) under qemu-user: 0.050 s -> 0.037 s of user time (noisy: one run each); `x64_check` 409 of 409 the same as ARM64. The number still sits in a register of its own (`mov ebp, 0x3e8`): folding a constant into the operand of the IR instruction is the next step (the x86-64 code is read with `cstool` and a small script, not kept in the repository).
* **Added: `-Wreserved-name`** (step 1 of section 141): a warning when a local variable or parameter is named like a keyword or a type (`words_kw()` / `words_ty()` in `jc_expr.j`, the same lists that `jexcmp -words` prints; `is_reserved_name`; `self` is allowed). Off by default because it finds 388 places in 60 files of `test/`, `examples/` and the libraries (`fn` 278, `raw` 66, `frame` 19, `pool` 6, `local` 6 ...) and 82 in the compiler itself (`reg` 37, `fn` 16 ...); the default is switched on and then turned into an error after those are renamed.
* **Fixed (C3): a text with a zero byte (`"a\x00b"`, `"p\0q"`) was cut at the zero without a word** (a String made from it had length 1). It is now a compile error in `jcmp/jc_lex.j` (`a text cannot hold a zero byte ...`, with the way to do it: `s.push(0)`); no program of `test/`, `std/`, `jcmp/` or the libraries used it. Test `t884_fail_text_zero_byte`.
* **Fixed (C13): a String made in the header of a `for i in a..b` loop was freed inside the body.** In `jcmp/jc_astlow.j` the tree lowering ends every statement of a block with `go_flush`, which takes the next flush event of the owner list; the statement inside the loop (`m.push(' ')`) had no event of its own and took the flush of the loop header's temporary (`line.slice(0, at)` in `for i in 0..wid(line.slice(0, at))`), so the slice was freed on every turn (a double free; the heap chunk was reused by `m` and the result held old text: `x: tool      ^^^^!`). Now `gl_block_list` records where the statement began (`go_set0`) and `go_flush_mine` takes a flush only when its first temporary was added inside that statement. This was the cause of `jexcli_test` failing only in the optimised build (the old `-noastmain` workaround is not needed). Test `t883_loop_header_temp` (4 cases; the 1.2.49.14 compiler prints the wrong text in case 2).

## 1.2.49.14 (2026-12-23)
* **Added: x86-64 keeps the variables of a function in registers** (`op_promote` in `jcmp/jc_opt.j`, called before the passes when the target is x86-64): a plain 8-byte local whose address is never taken lives in one of the registers x19 .. x25 that the function does not use, instead of a cell of the frame; a loop of 2,000,000 turns went from 68,146,628 to 46,101,309 instructions (simucli count, -32%), same result; debug flags `-nopromote`, `-pmmax N`, `-pmmin N`, `-pmfn N`.
* **Fixed: the live intervals of the x86-64 allocator were made in the order of the arrays, not of the code** (`x64g_intervals`, `x64g_assign`, new `x64g_pos` / `x64g_ord`): after `op_merge_blocks` the chain of a block is at the end of the arrays, so the interval of a loop whose header came later in the arrays was wrong and a register could hold two values at once; found by promotion (a 12-line program gave another result); debug flags `-x64map`, `-x64max N`, `-iroff N`.
* **Added: `docs/learn/using-the-compiler.md`** (Teach / Read / Show, every output run on 2026-12-23): compile and run, read an error (`file:line:col`, the marks, `help:`), `-d` (bounds check and leak report), `-target x64` with qemu, `-emit-asm` / `-asm`, `simucli stats`; linked from `docs/learn/README.md`.

* **Changed: test `t684_general_libs`** follows `bigint 0.2.0` (`add`, `sub`, `mul` and `compare` take a `BigInt^`: `f.mul(@fi)`): the test failed to compile after the libraries of the library window were merged.

* **Added: `docs/SYNTAX.md`**, every form of the language in one table (what it means, a tiny example) and `test/t882_syntax_table` (every example of the table in one program, output worked out by hand: 17 lines); linked from `README.md` ("Syntax at a glance") and `docs/README.md`.
* **Added: `AGENTS.md`**, the page for an AI that comes to work with Jex: where to search (SYNTAX, CHEATSHEET, LANGUAGE, API, COOKBOOK, HUB), the rules that differ from C, how to check (compile, run, read the `help:` line), how to change the repository.
* **Changed: `README.md` is the 60-line cover** (install, a first program, what it can do, the three doors) with `docs/install/*` (7 pages), `docs/use/README.md` (31 pages A to Z), `docs/ABOUT.md` (the old long cover), `docs/banner.svg`: the branch `docs-order` was finished on 2026-12-23 but had never been merged into `dev`; merged now.

* **Changed: test `t870_fail_spawn_float_arg`** now passes a `String` parameter to `spawn` (a `double` is allowed since `spawnargs`; the old test expected the refusal of a double and failed after the merge); the message is checked as "only whole numbers, bool, char, pointers and double".

* **Fixed (C10): decimal float literals are rounded to the nearest double** (`float_literal_bits` in `jcmp/jc_expr.j` works with exact whole numbers of 80 limbs of 16 bits: `bn_set`, `bn_mul_small`, `bn_cmp`, `bn_sub`, `bn_shl1_add`, `bn_bits`; round to nearest, ties to even; subnormals): before, a power of ten above 10^22 was built by multiplications, so `1.0e300` was one bit off (…189 instead of …188), `1.7976931348623157e308` became infinity and `5.0e-300` was 2 bits off. Now 65 values (`t880_float_literal_rounding`) have the bits of the exact value on ARM64 and x86-64.
* **Changed: the limit of a float literal** is now `-360..330` for the power of ten after the digits are counted (was -308..308, which refused `2.2250738585072014e-308`); a literal that is too big for a double is the error `float literal too big for a double` (`t881_fail_float_too_big`).

* **Fixed: `spawn f()` with no arguments** (the argument splitting of `gen_spawn` counted one empty argument; found by `t869_spawn_await` after merging `spawnargs`).

* **Added: `Sys::fsync(fd)`** (`tools/gen_sysmap.py` run again: `jcmp/jc_x64sys.j` maps ARM64 82 to x86-64 74; `std/sys.j`, `std/sys_linux.j`, `SYS_FSYNC` 82 on ARM64 and 74 on x86-64): the data of a file is on the disk when it returns 0 (needed by the library `sqlite`, stage 2, to survive a power cut); a negative descriptor gives `ERR_BADF`. Windows: shortcut, reports 0 without `FlushFileBuffers` (not imported yet). Test `t879_fsync` (file made, forced, refused for -1).

* **Added: `struct Tasks { static Task run(f, arg) }`** in `std/tasks.j` / `Library/tasks.j` (the library window's `tasks_test` calls `Tasks::run`).
* **Fixed: `Channel<T>` / `Chan<T>` copies share the queue again**: the `free(self)` added to `Channel<T>` in this release line made `Channel<i64> e2 = e;` a move (the old `e` was empty: `tasks_test` segfault at line 92); it is now `release(self)` (by hand, like before the change), `Chan<T>.free` calls it. `tasks_test` 35/35 with the built-in tasks.
* **Changed: no `-Wstruct-no-free` warning for `Channel<T>` and `Chan<T>`** (`warn_owns_memory` in `jcmp/jc_stmt.j`): they are handles by design; the warning appeared in every program that used `chan`.

* **Added: `spawn` takes `double` parameters** (the arguments are cut at the commas by `gen_spawn`; an argument of a double parameter is written `Math::to_bits(arg)`: the call convention of the compiler gives a double in a general register as its bits, so the task cell holds them as they are); the text of a macro may be 1000 characters (was 300). Test `t878_spawn_double` (ARM64, ARM32, x86-64). A `float` parameter, a String, an array, a struct are still refused with a message; more than 6 parameters too.
* **Added: `alias Busy = Spinner;`** (spec 139): a second name for a type (a struct, a number type, a pointer, an array, a generic instance such as `Task<int>`); `parse_alias` in `jc_stmt.j` makes a `#define` of the type text; a struct or a function with the name is an error. Tests `t874_alias`, `t875_fail_alias_name_taken`, `t876_fail_alias_no_equals`, `t877_alias_generic`.
* **Changed: `spawn`, `await`, `async`, `chan<T>`, `Task<R>`, `Chan<T>` need no library** (`std/tasks.j` is part of the compiler: `Library/tasks.j`, made by `gen_std.sh`; `gen_item` reads it before an item that uses one of the words; `#import <tasks>` still works and loads the same file; the helpers are `task_body`, `task_cell`, `task_wrap`; `Channel<T>` and `Chan<T>` have `free(self)` now). Tests t869, t871, t872 have no import any more, `t873_import_tasks` keeps the import. The library `tasks` of Jexcmp-libs is replaced by this one (it is removed there).
* **Changed: the cover and the documents in the style of today** (`README.md` 333 -> 60 lines: install, a first program that runs, what it can do and what not, three doors; `docs/install/` one page for each platform: `android-termux`, `from-source`, `linux-arm32`, `linux-arm64`, `linux-x86_64`, `windows-x86_64` (the Windows page from the real package: `jexcmp.exe`, `Library\`, `INSTALL.txt`, `bootstrap.ps1`), `docs/use/README.md` the index of 31 pages A to Z, `docs/ABOUT.md` the long text of the old cover; `docs/INSTALL-x86_64.md` is a pointer now). The standard for every repository: `docs/work-orders/README-STANDARD.md` (private).
* **Changed: the library repository is `Jexcmp-libs`** (renamed from `Jcmp-libs` on GitHub, 2026-12-23; the old address redirects): the addresses in the docs, the workflows and `index.txt` of the library repository.
* **Added: `.github/workflows/refaudio.yml`** (three small audio files made by ffmpeg and the md5 of their decoded PCM: the reference for the decoders of our own).
* **Changed: `xr/bench.sh`** prints the median of 7 runs (the times of one run on GitHub Actions move by 3x with the machine; a claim needs several runs or the count of instructions).
* **Added: `chan<T> name(n);`, `await c.send(x)`, `await c.recv()`** (spec 130.4, first version): `chan<int> jobs(16);` is `Chan<int> jobs = Chan<int>::make(16);` (new `gen_chan_decl` in `jc_gen.j`, the statement hook in `parse_statement_inner`, and `gen_item` makes the instance `Chan<T>` before the item); the library `tasks` 0.3.0 has `Chan<T>` (a bounded queue over `Channel<T>`), `Sent`, `Recvd<T>`; send waits while the queue is full, recv gives `Option<T>`; tested `t872_chan` on ARM64, ARM32 and x86-64 (qemu). Not yet: a real hand-over for capacity 0, waiting without sleeping, `select`.
* **Fixed: x86-64 live intervals missed the arguments of `IR_ATOMIC`** (`x64g_intervals` in `jc_x64g.j`: a temporary vreg that was read only as an argument of an atomic operation could lose its register before that read; found with the experimental allocator by webs, branch `ra-web`, where `t176_threads2` failed 4 of 6 runs; the allocator of dev did not show it in the tests).

## 1.2.49.12 (2026-12-23)
**A speed and language version: the x86-64 back end keeps more values in registers (fewer loads and stores of the stack; the speed gain on a real machine is NOT yet confirmed: see the correction below), and the words `spawn`, `await` and `async` are in the language.**
* **Changed: x86-64 registers by live intervals** (`x64g_intervals`, `x64g_assign` in `jc_x64g.j`; new tables `x64g_ilo`, `x64g_ihi`, `x64g_idef`, `x64g_nxtst`, `x64g_headst`, `x64g_regend`, `x64g_regv`): a linear scan over the intervals of the vregs (an interval is made longer over a loop when the value is carried to the next turn) replaces the five registers that were given to the five most used vregs for the whole function; vregs whose intervals do not overlap share a register, and the one with the fewest uses goes to its cell when the registers are full.
* **Changed: rsi, rdi, r8 .. r11 for vregs that live over no call** (`x64g_clobbers`, `x64g_cum`): six more registers, nothing to save; an instruction that is not in the list of plain instructions (a call, a system call, an atomic, ...) counts as a place where they change.
* **Changed: a result that lives in a register is made in that register** (`IR_CONST`, `IR_COPY`, `IR_ADD`, `IR_SUB`, `IR_AND`, `IR_OR`, `IR_XOR` in `x64g_instr`): no trip through rax and no copy back (`add $1,%rbx`).
* **Correction (2026-12-23): the speed numbers of the next line are one run of three.** The same compiler measured again on GitHub Actions gives `i32_loop` 211 / 253 ms in two runs and 758 / 792 ms in two others (the programs compiled by the same compiler have the same number of stack accesses in the disassembly): the time of a loop whose counters stay in stack cells moves by 3x with the machine / the address of the stack, while gcc moves 10 %. What is certain: the code has fewer instructions (the compiler made on x86-64 is 3,629,056 -> 3,596,288 bytes) and correct (below). A reliable speed claim needs the median of several runs: `bench.yml` will run three times and print the median (next).
* **Measured, one run** (`xr/bench.sh`, `.github/workflows/bench.yml`, GitHub Actions, AMD EPYC, against gcc -O2; `docs/bench-x86-2026-12-22.md`): `i32_loop` 761 -> 211 ms (17.3x -> 5.3x of gcc), `sha256` 280 -> 171 ms (8.5x -> 5.3x), `matmul` 32 -> 19 ms (8.0x -> 3.8x), `game` 244 -> 151 ms (15.3x -> 10.1x), `vec3` 117 -> 83 ms, `arrays` 363 -> 200 ms; the compiler made on x86-64 became 3,629,056 -> 3,596,288 bytes. Correctness: `tools/x64_check.sh` 409 same as ARM64 after every step; the x86 CI: Linux 408 of 409, Windows 397 of 400 (the failures are the known ones: `t816_win_hello` runs on Linux by a list mistake, `t142_sys`, `t454_http`, `t455_http_download`), the compiler of the branch gives the same bytes twice; the whole suite 1072 passed, 0 failed.
* **Added: `spawn f(args)`, `await t` and `async`** (spec 130.3, first version, on threads): see the 1.2.49.11 entry below for the words; the library `tasks` 0.2.0 holds `Task<R>`, `spawn0` .. `spawn6` and `spawnw0` .. `spawnw6` (tests `t869_spawn_await`, `t870_fail_spawn_float_arg`, `t871_async_marker`; the example of `docs/LANGUAGE.md` runs). Not yet: `chan<T>`, `arena`, the scheduler with small stacks, decimal / String / array / struct arguments, more than 6 parameters.
* **Added: `xr/bench.sh` and `bench.yml`** (the speed of the compiler against gcc and clang on a real x86-64 machine; `from_source=true` builds the compiler of the branch; the disassembly of five programs is kept as an artifact: the ELF has no section headers, so `objdump -D -b binary -m i386:x86-64` is used).
* **Changed: 13 old plan and handover notes moved to `docs/archive/2026-12`** (private; nothing public linked to them); `docs/README.md` is the index of the documents in four ways (by reader, by task, by topic, by language), `docs/banner.svg` is the new banner.

## 1.2.49.11 (2026-12-22)
**A fix version: wrong code from the optimizer is fixed, the tables of the compiler grow with the program, and the C99 minimum limits are met.** The list below is everything of this version.
* **Added: `spawn f(args)`, `await t` and `async` (spec 130.3, first version).** `spawn` turns the call into `spawnN<R>((void^)f, args)` of the library `tasks` 0.2.0 (new `gen_spawn` in `jc_gen.j`, the result type of each function is kept in the new table `frettxt`; `ty_txt` in `parse_type`); `await t` is `t.wait()` (`gen_await` in `jc_expr.j`, also as a statement `await t;`); `await spawn f(x)` calls `spawnwN`; `async` before a top-level function is accepted. Tests: `t869_spawn_await` (ARM64, ARM32, x86-64 under qemu), `t870_fail_spawn_float_arg`, `t871_async_marker`. Not yet: `chan<T>`, `arena`, the scheduler with small stacks, arguments that are decimal numbers, Strings, arrays or structs, more than 6 parameters.
* **Added: `itf` grows (spec 138).** A method with a body inside an `itf` is a default: a struct that says `impl Name` may leave it out (`t865_itf_default_method`; new table `svbody`, flag `abs_semi`). `impl Name for Type { methods }` gives an interface to a struct that already exists (new `parse_impl_for`, table `imp_ty/imp_it`; error "this impl does not write a method of its interface", `t868`). A generic may ask for it: `T largest<T impl Shape>(T a, T b)` (new table `tpl_bound`; error "the type 'X' does not implement the interface 'Shape'", `t867`; `t866`). Tested on ARM64, ARM32 and x86-64. Not yet: a default method through `impl ... for` (an error says so), `Name^` of a struct that got its interface by `impl ... for`, `alias` (waits for the owner).
* **Changed: expected pictures of `t242_gfx_solar`, `t245_blackhole_color`, `t246_logo`** (3 `.out` files): the library `screen` 0.9.189 made `Screen::glow` symmetric (the second blur round read the buffer it was writing), so the glow of these pictures changed; x64 check 409 same as ARM64.
* **Fixed: `j2k_asm.jex` and `gen_std.sh` after the table change:** the stand-alone assembler cuts its tables itself (`tbl_get`, `tables_init_jc_asm`); `gen_std.sh` no longer writes the old `@lvl_name` text back into `jc_std.j` (a regeneration had made `#import <math>` + `using math::vector` fail in the bootstrapped compiler, 5 suite failures).
* **Fixed: wrong code (found 2026-12-22): `i += 1; if i < n && p[i] == c` indexed with a stale register.** The peephole rule `add x0, xK, #c / mov xK, x0 / cmp x0, A / b.cc L` (`jcmp/jc_peep.j`) dropped the write of `x0`, but the line two places after the branch (and its target) read `x0`: the program printed `after: 12` where `13` is right. The rule now follows the lines down and the jump to its label (`peep_x0_dead_after_branch`, `peep_dead0`, `peep_line_x0`, `peep_label_line`) and applies only when `x0` is dead on every path. Test `t860_peep_branch_reads_x0` (the old compiler: 12, now: 13). Found because the tables of the compiler became pointers (below): the compiler's own `-jh` printer got a `;` too many.
* **Changed: the 989 fixed tables of the compiler (`T name[N];`) are reserved tables** (`jcmp/jc_tables.j`, made by `tools/tables_to_reserve.py`; `tbl_get`, `tbl_reserve`, `tables_boot`, a `tables_init_FILE()` at the end of each file): one mapping of up to 16 times the old sizes (the system gives the pages when they are touched; a 32-bit host, ARM32, takes 1 time). 1632 uses of `@table` became `table`; the 6 uses of `@table[i]` became `(table + (i))`; one name that is also a local array (`lname`) stays fixed. `tools/x64enc.jex` takes its own tables (`tables_init_jc_x64`). Bootstrap: identical (`jcmp2` = `jcmp3`), `.jasm` 7058505 -> 6962540 bytes; `t229` 1.57 s -> 1.41 s.
* **Changed: a function takes 128 parameters and a call 128 arguments** (was 16; the C99 minimum is 127), on ARM64, ARM32, x86-64 and Windows (`jc_stmt.j`, `jc_expr.j` `fdefv`/`fpown` stride 128, `fptid2` stride 120, `fpd2[]`, `jc_lift.j` stack arguments for x86-64 and ARM32). Test `t859_limit_params_127` (all four targets: 8001). An array parameter must be among the first 62.
* **Fixed: the compiler died silently (exit 2) with more than 22 nested blocks** (`recover_statement`: one `try` for each level, the table holds 24; now the first 16 levels). 63 nested blocks compile. Test `t856_limit_nested_63`.
* **Changed: a text literal may have 8000 characters** (was 1000; `t857_limit_string_4095`); **an enum may have 2048 members** (was 64; `t858_limit_enum_1023`); **384 structs** (was 256; `t855_struct_table_300`). `python3 tools/gen_limit_tests.py`: the 13 minimum limits of C99 5.2.4.1: 13 of 13 (before 9 of 13).
* **Added: the compiler is checked on real x86-64 machines** (GitHub Actions: `.github/workflows/x86.yml`, `xr/x86.sh`, `xr/win.ps1`): the compiler of the branch is built on x86-64 by the release compiler and then by itself twice (the same 4,448,256 bytes), the 410 programs of `test/x64_list.txt` are built and run natively on Linux, and the programs of `test/win_list.txt` (or all of them, `win_all`) on Windows. The exit codes of `run_all_tests.sh` are checked too (mod 256). First native numbers: Linux 406 of 410, Windows 398 of 410 (+2 not built); see "Known, not fixed".
* **Changed: `test/win_list.txt`** gets `t859_limit_params_127 0` (it had no exit code); **`tools/docs_gate.sh`** lets `docs/work-orders` name the real folders.
* **Changed: the documents** `docs/USAGE.md` (the table of the limits), `docs/LIMITS.md`, `docs/LANGUAGE.md` (128 parameters on the stack, 384 structs).
* **Tested:** the whole suite with the J2K compiler (bootstrap twice, `jcmp2` = `jcmp3`, 6962540 bytes of `.jasm`): **1070 passed, 2 failed**: `docs_gate` (the orders of the windows named a real folder: `tools/docs_gate.sh` now lets `docs/work-orders` do that; it says `docs_gate: ok`) and `x64 check` for `t576_ui_modern` (it fails under qemu on the phone with this compiler and with the older ones; on a real x86-64 Linux machine it passes). `python3 tools/gen_limit_tests.py`: 13 of 13. On real x86-64 machines (GitHub Actions, run 51004985649): the compiler of this branch made itself on x86-64 with the same bytes three times; Linux 406 of 410, Windows 398 of 410 (+2 not built), the rest listed under "Known, not fixed".
* **Known, not fixed (found by the native run of 2026-12-22):** `t142_sys`, `t290_abi`, `t96_syscall` give the exit code of ARM64 minus some checks on x86-64 (13 for 17, 14 for 34, 33 for 35); on Windows `t484_division` and `t698_sys_named` end with 139 where 0 is right and `t128_std_file` fails 3 checks; `t96_syscall` and `t510_gamej` are not built for Windows; `t700_term`, `t701_signal`, `t814_os_const` differ on Windows; `t576_ui_modern` fails in `x64 check` with this and the older compiler. The two programs of the kit that nobody has run natively with the shipped binaries (XK-2) are still to do.

## 1.2.49.10 (2026-12-21)
**A small version: three more checks of the ownership system, a time out on the sockets of a network client, and the answer of an HTTP request as one type (`HttpResponse`, `Net::request`).**
* **Added: ownership m4, the warning `-Wown` "this returns the address of a local variable"** (`jcmp/jc_stmt.j` `return`, `jcmp/jc_expr.j` the `@` handler sets `at_local_plain`): `return @x;` where `x` is a plain local (not a pointer, not a dynamic array, no `[ ]` `.` `^` after it); not inside `unsafe { }`. **Limit (written in docs/plan-parts.md):** only this plain form is found. Test `t852_own_return_local` (+ `.warn`, `.out`).
* **Added: ownership m5, the warning `-Wown` "this pointer is only lent to the function; storing it here keeps it ..."** (`jc_stmt.j` `parse_assign_core`): `target = p;` where `target` is a field, an element or a global and `p` is a parameter without `own`. **Limit:** only this plain form. Test `t853_own_lent_store` (+ `.warn`, `.out`).
* **Added: ownership m6, the warning `-Wown` "points into the array ... that has grown since (push may move it)"** (`jc_expr.j`: `lloan[]`, `lloanbad[]`, `at_arr_li`, `loan_break`, `loan_read`; `jc_stmt.j` declarations and `parse_assign`): `int^ first = @a[i];` then `a.push(...)` then a read of `first`, on the straight line of one function. **Limit:** one function, the straight line. Test `t854_own_array_loan`. The six audit programs of `test/ms_audit` (m1 .. m6) each give their warning now.
* **Changed: the ownership check found a real case in the compiler itself** (`jcmp/jc_cache.j` `cc_stat`: `cc_dir = dir;` kept a lent pointer in a global): the folder is copied into `cc_stat_dir[300]`.
* **Added: a time out on the TCP sockets of a client** (`std/net.j` `Net::tcp_connect`: 30 s without a byte, 30 s to connect; `std/sys.j` new `Sys::set_send_timeout`; `NET_SNDTIME 21` in `std/sys_linux_arm64.j` and `std/sys_linux_x64.j`; Windows already took the name 21). **Before:** a server that took the call and said nothing kept a program for ever (proved with a silent server: no end after 40 s; the radar of `cnf` turned for ever). **Now:** the program ends after 31 s with `receive failed: timed out: nothing came in the time that was given (30 seconds for a network call) (error 11)` (`std/result.j`: the reason of the error 11 says it). **Limits:** the 30 s cannot be changed by a program; no time out on the server side (accept, the reads of an accepted socket).
* **Added: `HttpResponse` and `Net::request(method, url, headers, body, follow)`** (`std/net.j`; N1 of docs/plan-net.md): one type for the whole language, with `status`, `head` (the header lines WITHOUT the status line, each ended by CR LF), `body`, `header(name)` (any case), `ok()` (200 .. 299) and `free(self)`; `Net::request` gives it with the status, the header lines and the body (redirects followed when `follow` is 1). The library `web` had its own copy of the same type (same fields): it uses this one now (`web` 0.1.4 needs this compiler), and `telegram` takes the value from a call (`rr.unwrap()`) as a value that frees itself must. This is **one struct more** in every program: the room of 256 structs of the compiler is the limit (`t229_many_structs` passes with 190 structs of its own; the limit is to be lifted: docs/plan-parts.md L2).
* **Changed: `docs/API.md`** is written again (`tools/make_api.sh`); the expected output of `t683_game_libs` (the bar of `Ansi::bar` is 3 wide since `ansi` 0.1.2), `t171_warn_owner` (+1 warning: its function frees a pointer that is only lent), `run_all_tests.sh` registers `t852` and `t853`.
* **Tested (the whole suite with the J2K compiler, after the last change): 1064 passed, 1 failed**: `x64 check` for `t576_ui_modern`, the test that takes more than its 120 s under qemu when the machine is busy; **run alone, its x64 output is the same as the ARM64 one**. Rounds before this one found 31 false failures (the library was changed while a round ran) and 6 real ones (all fixed above). `bootstrap`: `jcmp2` and `jcmp3` are identical.
* **Not done (written in docs/plan-parts.md):** the plain forms only of m4 / m5 / m6; `-Wunsafe`; no test for m6; no server side time out; the room of 256 structs; `async` / `await`; the rest of the network (UDP, IPv6, DNS records, TLS server, HTTP server).

## 1.2.49.9 (2026-12-21)
**A small version: the second check of the ownership system (a lent pointer cannot be freed), and the x86-64 test kit is published.**
* **Added: `-Wown` warning "this pointer is only lent to the function, it cannot be freed here"** (ownership step m3, docs/syntax-design.md 135): a pointer parameter without `own` that is given to `Mem::free` inside the function. `own int^ p` is not warned; a block `unsafe { }` is not checked. Files: `jcmp/jc_stmt.j` (parse_function records the offsets of the lent pointer parameters in `bpar_off[16]`, `bpar_n` is reset for each function), `jcmp/jc_expr.j` (the check at the call of `Mem__free`; `unsafe_depth` moved here from jc_stmt.j so that it is declared before use).
* **Changed: the expected messages of `t171_warn_owner`** (`test/t171_warn_owner.warn`): its function `take(void^ p) { free(p); }` frees a pointer that is only lent, so it now gets the new warning (2 warnings -> 3).
* **Added: the x86-64 test kit of this version is a file of the release** (`x86kit-1.2.49.8.tar.gz` / `.zip` + `SHA256SUMS`, built by `tools/mkx86kit.sh`: 409 Linux programs, 404 Windows programs; every Windows program gives the expected output on simucli) (the project runs it on real x86-64 machines first; the issue #2 is the place for the results). The kit of 1.2.49.9 is built the same way.
* **Measured:** the whole suite with the J2K compiler: 1059 passed, 0 failed (before this change 1057 + the new test t851 and the changed t171).
* **Added test:** `t851_own_lent_free` (+ `.warn`), registered in `run_all_tests.sh`. Audit programs: m1, m2, m3 now warn (before: m1, m2); m4, m5, m6 not yet.
## 1.2.49.8 (2026-12-21)
**A small version: the first step of the ownership system (`own`, `own(p)`, `unsafe { }`, `-Wown`), the release in four complete packages, and the tests of the name searches.**
Ownership system, step 10.5a (docs/syntax-design.md 135, 135.1, 135.2; the owner chose way B, `own`, `unsafe`, `own(p)` at the call). **Not an error or a warning of old code: only new words.**
* **Added: the parameter modifier `own`** (`void eat(own int^ x)`): the function takes the ownership of the pointer and frees it at every way out of its body (the same records as a local made by `alloc`). Before, `eat(move(p))` with a plain parameter leaked the block (measured: `-d` reported 1 block, 16 bytes never freed); with `own` there is no leak. `own` is read as a modifier only before a pointer parameter and only when no struct is named `own`; a name `own` (`int own = 5;`) works as before. jc_stmt.j `parse_function`.
* **Added: `own(p)` at the call** is read as `move(p)` (one token rewrite in jc_lex.j, so the text path and the tree path do not change); it is read so only when no function is named `own`.
* **Added: an `own` parameter must be given with `own(p)` or `move(p)`**; a plain `eat(p)` is an error: "this parameter takes the ownership (it is an own parameter)" with the help "give it away at the call: write own(p) (or move(p)); a plain name only lends". New table `fpown[16 * function]` in jc_expr.j, checked in `parse_args`.
* **Added: the block `unsafe { ... }`** (a block for the unchecked pointer operations; today it is only parsed as a block; the rules of 135.1 come in the steps 10.5b-10.5e); the counter `unsafe_depth` is kept for `-Wunsafe`.
* **Added tests:** t846_own_param (an own parameter, `own(p)`, `unsafe`), t847_own_move_form (`move(p)` for an own parameter; `own` as a name), t848_own_call_plain (the error of a plain name).
* **Added: the warning `-Wown` for a second name of an owned block** (`int^ q = p;` where `p` owns the block; jc_stmt.j): "'q' is a second name for the block that 'p' owns; write move(p) to give the block to it, or lend it through a parameter". It is the first stage of the roll out (a warning; `-st` makes it an error); it is the answer to the audit programs m1 and m2 (a use after a free through an alias, a free through an alias). Tests t849_own_alias_copy and t850_own_alias_free (with `.warn` files).
* Not done yet (next steps): the pass that finds a use after a move, borrow rules, the loans of a container, `-Wunsafe`, `-Wown`; the six programs of `test/ms_audit/` are not yet refused.
* **Added: the release has four packages, each complete and built apart, with the binary AND the source to bootstrap on that machine** (owner 2026-12-21): `jexcmp-VERSION-linux-arm64.tar.gz`, `jexcmp-VERSION-linux-arm32.tar.gz`, `jexcmp-VERSION-linux-x86_64.tar.gz`, `jexcmp-VERSION-windows-x86_64.zip`. Each also holds the folder `jcmp/` (the source of the compiler) and a script that bootstraps it: `bootstrap.sh` (Linux: stage 1 and stage 2 must be the same bytes) or `bootstrap.ps1` (Windows). Each holds the compiler (`jexcmp`, `jexcmp.exe`), `Library/`, README, LICENSE, VERSION, `examples/`, `docs/`, `hello.jex`, `PACKAGE.txt` (what it is and how it was made) and, for Linux, the assembler `j2k_asm`; the Windows one has `INSTALL.txt`. Each has its own `.sha256` and is in `SHA256SUMS`. New script `tools/package_release.sh [DIR]`, called by `release.sh`; every package is tried before it is kept (the ARM64 compiler runs; the x86-64 one by `qemu-x86_64`; the Windows one by `simucli`: it says its version; the Linux ones also build and run a small program). The x86-64 and Windows compilers are cross built by the ARM64 compiler from the same sources.
* **Kept for now:** the loose files `jcmp`, `jexcmp`, `jcmp.tar.gz`, `jexcmp.tar.gz`, `jcmp-library.tar.gz`, `jcmp-linux-x86_64`, `j2k_asm` (`install.sh` and `-update` of the compilers that are installed fetch them by these names); they end with 1.2.50.
* **Added: `bootstrap-package.sh`** (copied into every Linux package as `bootstrap.sh`) and `tools/bootstrap_windows.ps1` (the package's `bootstrap.ps1`): the bootstrap on the machine of the package, from the compiler of the package; no ARM64 file is needed (an x86-64 PC, a GitHub Codespace, an ARM32 board).
* **Added: regression tests of the name searches** (`t840_search_defines`, `t841_search_types`, `t842_search_locals`, `t843_search_generics_1`, `t844_search_generics_2`, `t845_search_generics_3`; generator `tools/gen_search_tests.py`): all 53 first characters (`a-z`, `A-Z`, `_`), names that begin alike, a name that is the beginning of another, upper and lower case twins, names with digits and underscores; the expected number is computed by the generator, not by the compiler. They give the same result with the compiler before the first-character test (1.2.49.6) and after it, and **a mutation test catches 6 of 6 deliberately broken guards** (the table off by one, the wrong character, the wrong sense, the case folded).
* **Found (not a bug of the compiler):** the x86-64 check of the suite runs `t576_ui_modern` close to its limit of 120 s under qemu (it fails when the machine is busy) and `t550` (a fake Discord gateway on a port) fails when other jobs run at the same time; both pass alone.

## 1.2.49.7 (2026-12-21)
**A small version: the compiler builds a program about 17 % faster, and `bootstrap.sh` can be repeated.**
Measured on the phone (hello with `#import <stdlib>`, best of 7, no cache): 282 ms -> 235 ms (-17 %); the self-compile of the compiler is unchanged in output (jcmp2 == jcmp3 byte for byte); the suite: 1034 passed + docs_gate.
* **Changed: `find_define` (jcmp/jc_lex.j).** New table `def_fc[256]` (1 = some `#define` name starts with this character). `find_define` returns -1 at once when the first character of the name is not in the table, and compares the first character of an entry before it calls `str_eq`. The table is filled in `add_define` and where a program `#define` ends its name, and cleared in `lex_init`. Before: every identifier of the source was compared with every define by `str_eq` (15 % of the build time in the profile).
* **Changed: first-character test before `str_eq` in 7 more searches:** `find_struct`, `find_field`, `find_enum`, `find_local` (jcmp/jc_expr.j), the template search `gen_find_tpl` (jc_gen.j), the name search of the IR (jc_ir.j), the local search of the AST (jc_ast.j) and the function table of the AST lowering (jc_astlow.j). The result is the same; the call is not made when the first characters differ.
* **Changed: `hint_add` (jcmp/jc_expr.j).** The entry is made in a small local buffer and copied to `hint_buf + hint_len`; before, `str_len` scanned the whole buffer (up to 16 KB) three times for every entry.
* **Changed: `bootstrap.sh` compiles the three stages with `-j 4`.** The label numbers of the `.jasm` text depend on the number of worker processes, and the default of `-j` (the cores that the process may use) changes on a phone from minute to minute (measured: `nproc` 8, then 2); the stages could differ in label numbers only while the programs were identical (jcmp2 and jcmp3 are the same bytes). With a fixed number the check is repeatable (the same md5 three times with `-j 4`).
* **Added: `tools/mkx86kit.sh`.** Builds the test kit for x86-64 Linux and Windows: 409 Linux programs and 364 Windows programs of the suite (the Windows ones that give the expected output on simucli), the expected output of each, 26 benchmark programs with their C sources, the runner scripts `run-linux.sh`, `bench-linux.sh`, `run-windows.ps1`, `bench-windows.ps1` and a `README.txt`; writes `_out/x86kit-VERSION.zip` and `.tar.gz` (60 MB).
* **Added: `.gitignore` entry `_out/`** (the output of the kit script).
* **Docs added:** `docs/bench-2026-12-21.md` (the measurement against gcc and clang: start 2.1 ms against 17-18 ms, the build of hello, the run-time ratios of 26 programs, peak memory, stack depth), `docs/plan-simucli-refactor.md`, `docs/PLAN-QUEUE-2026-12-21.md`.

## 1.2.49.6 (2026-12-21)
**A small version: words for a kernel (memory access, sections, `isr`), a line table, and two x86-64 fixes.**
* **Added: `Mem::read8/16/32/64` and `Mem::write8/16/32/64`** (decision 134.1): library functions for a device register or a physical address.
* **Added: `section("name")` and `align(N)` before a variable or a function, and `-layout FILE`** (decision 134.2): the place of code and data in the output (`section .boot at 0x40000000`, `section .text after .boot align 4096`); the assembler knows `.org`.
* **Added: the word `isr`** (decision 134.3), an alias of `interrupt`.
* **Added: `-xlines FILE`** (design 53): the source line of each range of code (ARM64, statement granularity); ranges close at the end of each function.
* **Fixed (x86-64): `init()` of global structs now runs before `main`**, and the struct copy of a packed struct copies the tail byte by byte. 54 more programs are in the x86-64 check list (409).
* **Fixed: the stand-alone assembler `j2k_asm` builds again** (its line-table variables moved into `jc_asm.j`).

## 1.2.49.5 (2026-12-14)
**A small version: the progress bar leaves `std/net.j`.**
* **Changed: the progress bar is no longer in `std/net.j`.** The bar, its state and the two text helpers (`http_show_progress`, `http_size_text`, `http_time_text`) are removed; the parameter `show` of `Net::http.download` / `try_download` / `http_download_to` stays and is ignored, so a program that passes it still compiles and downloads, without a bar. A program that wants a bar uses the library **libcgate** (`#import <cgate>`: `Cgate::get`, `get_many` with parallel downloads). The network work stays in `net.j`: TCP, HTTP and TLS. Suite: see the release notes of the next version.

## 1.2.49.4 (2026-12-14)
**A small version: `packed struct`.**
* **Added: `packed struct Name { ... }`** (spec 133, the owner's form): no filling between the fields, the size is the sum, a field may be at any byte. The assembler writes `ldur` / `stur` for an offset that is not a multiple of the size (-256 .. 255; a negative offset is no longer written as garbage), and a copy of a struct whose size is not a multiple of 8 ends with 4, 2, 1 bytes (the helper `j2k_copy` and the tree) so that nothing next to it is touched. `packed` is a word of `jexcmp -words`. ARM64 only so far; test t832.

## 1.2.49.3 (2026-12-14)
**A small version: the core layer for an OS, `-nofp`, the x86-64 / Windows set of the friend.**
* **Added: `-nofp`** (the switch of a kernel build): no FP / SIMD register at all. A float or `vec` in the code is an error that shows the line; the vector loops are off (`-novec` is implied); the start code of a machine does not switch the FP / SIMD unit on. Tests t831.
* **Added: the core layer.** `-nostd`, `#!nostd` and `#target bare` keep the words of the machine: `Cpu::`, `Atomic::`, `Bit::`, `Cache::` and `Mem::barrier*` (single instructions, no heap, no system call; unused functions cost nothing). Before, they were "unknown name" because they lived in the runtime that `-nostd` leaves out. **An OS is compiled with `-nostd`.** `Cpu::require_check` (the check of `#require cpu "crc32"`) moved out of `Cpu` into the runtime as `rt_cpu_require`. New file `std/rt_core_mem.j` and `Library/runtime_core.j`; test t830.
* **Added: the example `examples/kernel/regs/` and the lesson 22** (the registers in a kernel: the map, the boot, a switch of two tasks with `frame Context`).
* **Added (x86-64 / Windows; the friend's patches, merged):** fused multiply-add on x86-64 with a cpuid check and a fallback (0002); doubles kept in xmm8-13 (0003); a load that was just stored is not loaded again, and a jump whose true branch is the next block jumps on the opposite condition (0004: a float loop 1.084 s -> 0.621 s); `SendMessageW` and `GetWindowTextW` for window programs (0037); **Windows trusts the certificates of the system** (crypt32; `Crypto::win_roots`; `J2K_CA` still overrides) so that `jurl` on Windows reaches github.com without a setting (0039); one list of the tests that cannot run on Windows (`tools/win_skip.txt`, 0040).

## 1.2.49.2 (2026-12-13)
**A small version: smaller programs, the OS block `fnos`, and fixes; the language does not change for programs that do not use `fnos`.**
* **Added:** the block of an operating system **`fnos NAME { ... }`**: the same block as `#target` with an easier name (spec section 132, owner's decision). New keys: `cpu arm64;` (another CPU is a clear error: its start code is not built) and `start NAME;` (the function where the program starts, as `#start NAME`). The start code of a machine now turns the FP / SIMD unit on (CPACR_EL1), so a plain loop that the compiler writes with SIMD stores no longer dies with "Undefined Instruction" in a kernel. `fnos` is also in the word list of `jexcmp -words`.
* **Smaller programs (ARM64, ARM32, x86-64):** the size classes of the heap are made by a function at the start instead of 282 stored values (fib 6220 -> 4508 bytes; every program was 1.7 KB bigger).
* **Fixed (x86-64):** `Cpu::crc32`, `crc32c`, `crc32_u8`, `crc32c_u8` called from a function other than `main` gave "called but not made"; and `#require cpu "crc32"` stopped every x86-64 program (it reads the ARM64 AT_HWCAP). Both fixed (t491 runs on x86-64 and Windows).
* **Fixed:** a line of an `asm { }` block that the assembler does not know is an error that shows the line and says to use `raw<u32>[...]` or `Cpu::inst` (it said "bug in jexcmp").
* **Fixed:** `Native::poke32` and `poke64` are one store of their width when the address is aligned (a device register needs one access, not four bytes; t826).
* **Windows (x86-64):** a program that calls USER32 / GDI32 is a window program (no console window opens; patch 0038 of the friend).
* **Docs:** `docs/USING.md` (the forms of `using`), the lesson 21 `fnos` (English and Thai), the words of the language in levels (README), the chapter "a large kernel and a kernel with no #target" in BARE, the examples `examples/kernel/` (a raw kernel and a `#target` kernel), CLI-STANDARD section 9 (the rules of a prompt), the comparison with C (`docs/compare-c-2026-12-13.md`), the gaps (`docs/gaps-2026-12-13.md`).

## 1.2.49.1 (2026-12-13)
**This version only fixes bugs and speeds up one ARM32 case; no new language feature.**
* **Fixed:** a `String` made in the body of a C-style `for` loop was freed at the end of the function (a crash when the loop did not run; t824). The block that the tree builds round a C `for` is not counted for the ownership events any more.
* **Fixed (x86-64):** a lifted method with more than 8 arguments read its stack arguments from the wrong place (`fnpar` counted `self` twice; t557, t825).
* **Added (Windows target):** the win64 programs: more system calls, the `-d` names, the fixed font and the USER32 / GDI32 imports for a window program; `tools/win_test.ps1` runs the suite on Windows and skips the tests that cannot run there (`tools/win_skip.txt`).
* **Faster (ARM32):** a multiplication whose high word nobody reads is one `mul` (an index or an address: `t[y*w+x]` 187 -> 167 ms); a direct copy of a frame slot into a register that holds a vreg.

## 1.2.49.0 (2026-12-12)
**This version adds `#multitask` and the Windows target.**
* **Added: `#multitask`** is the directive of a loop whose iterations run in parallel; it replaces `#multithread` (owner's decision). The old name still works. Test t823.
* **Added (friend's side): the Windows (win64) target.** `-target win64` writes a PE program: files, folders, time, threads, more than one DLL, sockets; the compiler itself runs on Windows. The system layer is split into `sys_linux` and `sys_win` (the `Sys::` names stay).
* **Added (friend's side):** unsigned `u64` in the tree (compare, divide, shift, print); x86-64 frees arrays and Strings from text; the array that a call gives to another call is freed.
* **Fixed:** the array-handle hoist (a loop test block used a stale graph) segfaulted on some nested loops (t340): one loop is handled in each round now.
* **Fixed:** the register pass dropped the exit code in `exit(n)` when the number was set before other code (exit code 255, t698).

## 1.2.48.0 (2026-12-09)
**This version adds Linux x86-64 (the install and the release file); ARM64 has only the small fixes listed below.**
* **Added: Linux x86-64 can install the compiler.** A compiler built for x86-64 makes x86-64 programs by default (`-target arm64` / `arm32` / `x64` stay explicit; `--version` and `-help` name the machine); `install.sh` accepts `x86_64` / `amd64` and takes the file `jcmp-linux-x86_64` of the release; `release.sh` builds that file (the ARM64 compiler writes it with `-target x64`) and lists it in `SHA256SUMS` (the friend's side: Issue #52). Test t812.
* **Fixed (found by the friend's side):** an array that a function gives, passed as an argument to another function that only looks at it (`n(mk())`), was never freed; it now has a hidden owner slot and is freed at the end of the statement, in the tree and in the text path (t811).
* **Faster (ARM64):** a `bool` local in a loop (a flag set and read in a loop with `break`) was written with 8 bytes and read with 1 byte by the tree, so the register pass kept it in memory and lost the registers of the other variables of the function (a loop counting primes 0.14 s -> 0.09 s). A `bool` local is now read like a number. A slot that is read or written in another width is no longer taken for a double (`fs_*` pass). Test t732.
* **Added (tree):** `@self.Some_value` (the address of a String or array field through a pointer), `return "text"` from a function that gives a `char^`.
* **Added (tree):** a text written in a cast, `(i64)"abc"` / `(char^)"abc"`; `@x` of a `String`, a dynamic array or a `bool` variable and of a `String` / array field (a step to delete the text path; t730, t731).

## 1.2.47.0 (2026-12-09)
* **Added (friend's side):** x86-64 keeps the most used virtual registers in rbx, rbp, r12-r14 (compiler for x86 6.0 -> 4.7 MB; a loop test 2.1 s -> 1.0 s).
* **Fixed (found by the friend's side, written by the same):** in a `-d` build on ARM64 a loop such as `while tab[di] != 0 { di += 1; }` over an array went wrong (it segfaulted): a peephole rule folded `add x0, xK, #c / mov xK, x0 / cmp x0 / b.cc` although the bounds check of `-d` splits the statement and the branch target still reads x0. The rule is not used with `-d`. Test t810.
* **Changed (the message):** a for loop written as `for i = 1; i < 101; i++ { }` (the counting loop and the C style mixed) said "expected 'in', but found '='" and then "unknown name 'i'". It says now what the forms are: `for i = 1 < 101; i++ { }`, `for int i = 1; i < 101; i++ { }` or `for i in 1..101 { }`. Test t729. Found by an exercise on the friend's PC.
* **Docs (found by the review of the friend's side, every example compiled):** LIMITS.md (`int` is 32 bits; an x86-64 target exists but is slow; the ARM32 range of speed; the gaps: the depth of a pointer is not checked, a struct that holds memory needs `free`), LANGUAGE.md (the extensions, a duplicated loop, `ARCH` is `x64` on x86-64, `sizeof` prints `4 16 40 4`, `HELLO, JEX 10`, the CRC example prints `3421780262`, `(i64)p` for a pointer as a number, a struct with `free` is moved, `T[]` holds structs, the `device` example declares `ctrl`), lesson 04 (the real assembly of `add3`: 8 instructions with `sxtw`), lesson 06 (the question), lessons 08 and 10 (the table of chapters, `interrupt`, how to run `hello.elf`: `simu86 boot`).
* **Fixed:** `-show NAME` and `-mc NAME` stopped at the `.align 16` in front of the head of a loop (a function with a loop showed 4 instructions) and `#expect instructions <= N` counted the same short piece, so it was too lenient for a function with a loop. The directives `.align` are part of the function now and are not counted as instructions. Test t728. Found by the friend's review of lesson 07.
* **Fixed (the help text and USAGE.md):** `-jh FILE` prints the interface; `-jh FILE -o OUT` writes it (the lesson said `-jh file out.jh`, which does not write the file).
* **Fixed (a bug of every release since at least 2026-12-01):** `int n = 0; jin >> n;` left `n` as 0 (also `i32` and `char`, `double` with a start value): the pass of the optimiser that takes a local written once for a constant did not know that `jin` stores through the address of the variable. A local whose address is made is not a constant now. Test t727. Found by a friend who tried the cookbook recipes of the new documents.
* **Added: the warning `-Wstruct-no-free`:** a variable of a struct that holds a `String` or an array in a field but has no `free(self)` is named once (such a struct does not free what it holds; the memory is lost). The message says what to add. Found when the new libraries leaked under `-d`.
* **Fixed:** `s += ...` after a loop whose limit read a row of an array of arrays (`for i in 0..g[0].len { s += g[0][i]; }`) was refused with "a row of an array of arrays cannot be replaced": the flag of the row stayed set from the limit. Found by the friend's side while writing the library `csv`. Test t726.
* **Added: `Console::get()`** in the library `<os>` (0.2.0): the next byte from the input line of a `#target` machine (waits; `-1` without an `input` line). New names `TARGET_INPUT` and `TARGET_INPUT_FLAGS`.
* **Added (tree):** `T[][]`, `return [a, b]` (also `[]`, rows, Strings), `flt[]` / `float[]` and `bool[]` arrays are now built from the tree (nothing falls back to the text path for them). Float arrays use the fused multiply-add like doubles; the last digits of float sums in `t590_ujam` changed (unroll-and-jam on and off give the same bits).
* **Added (tree):** a function pointer that is a local variable (`int(int, int)^ f = sum;`, calls through it), and lambdas written `fn(..) { }` / `fnv(..) { }` as the value of a variable or an argument.
* **Added (tree):** the length of an array that a call gives and nobody names, `f(x).len` and `.cap` (the array is freed at the end of the statement).
* **Added:** `a.clone()` and `int[] x = move(y);` in the tree; `for x in int[]` in a function of the tree.
## 1.2.46.0 (2026-12-07)
* **Fixed: `Thread::join` could sleep for ever** when the thread ended between the test of its word and the call of futex (the word was read twice; the second read was 0, so futex waited while the value was 0 and nobody woke it). Seen on x86-64 under qemu (`Jobs::run` with more threads than jobs hung in 3 runs of 4; `t525_jobs` failed one run in three), in principle possible on ARM64. The word is read once now. Test t717 (also in the x86-64 list).
* **Fixed:** the list of words (`jexcmp -words`, read by fcode to colour and complete) lacked `pool`, `alloc`, `free`, `Pool`, `#target`, `#start`, `#define`, `#!nostd`; the suite now checks it (`tools/wordscheck.py`). The suite also checks every relative link of the public documents (`tools/linkcheck.py`).
* **Added:** `simu86` 0.4.0 shows the memory map of the empty machine (`simu86 map`) and runs Windows programs.
* **Added: `Cpu::svc(n);`** in a `naked` function: the real instruction `svc #n`. In a `#target` program the plain `svc(n)` is a call of the shim of the runtime (so a kernel could not raise a system-call exception); `Cpu::svc(n)` is always the instruction. Test t716 (a kernel that sets `vbar_el1` and takes an `svc` exception; it ran on `simu86 boot` and printed `S`).
* **Added: `using stdlib::NAME;`** opens one function of the standard library alone (`using stdlib::alloc;`), and `using stdlib::cpu;` opens the processor words, as `using stdlib::mem;` already opened the memory words. A `using` inside a function closes at its end; an unknown name is an error. `Mem::alloc` still works. Test t715. New reference `docs/MEMORY.md`; the teaching texts no longer say `Mem::`.
* **Docs:** eight new lessons of the learn hub (13 interrupts, 14 a processor that is a program, 15 a JIT, 16 the MMU, 17 x86-64 in bytes, 18 drivers, 19 the GPU from the driver up, 20 power and low resources), each with a Thai twin and a working example; `docs/MEMORY.md`; `Mem::` is out of the teaching texts.
* **Tests of the documents:** the suite now compiles the examples of every document (not a fixed list) and checks `loop_migrate` and `docimports`; the example of `docs/BUILD.md` that needs the library of makej is a fragment.

## 1.2.45.0 (2026-12-06)
* **Added: `pool<T>`**: `pool<Bullet> bullets(1000);` (or `bullets(1000, grow)`) is a fixed stock of equal places: `take`, `give`; a place never moves; a give twice or a foreign place is found and throws. Library form `Pool<T>` in `std/collections.j`. A global pool has no size at its declaration and says so. Tests t712, t713.
* **Added: `#multithread`** takes the counting loop `for i = a < b; i++ { ... }` (the old range form still works). Test t714.
* **Added to the standard library:** `utf8` 0.2.0 (`count`, `chars`, `text_at`, `cols`) and `qr` 0.2.0 (`Qr::make`). Test t711.
* **Fixed (x86-64):** the table of Linux x86-64 has `SYS_JARIC_FRAME` and `SYS_JARIC_TOUCH`, so `gamej` builds with `-target x64`.
* **Docs:** every example uses the counting loop and asks only for the imports it uses (`tools/loop_migrate.py`, `tools/docimports.py`); new `docs/TARGET.md` (map of the modes); `docs/API.md` regenerated.

## 1.2.44.0 (2026-12-06)
* **Added: `-nostd`** (also `#!nostd` or `#target bare` as one of the first lines of a file): the program is the language only, with no runtime and no library; `jout`, `String`, `arr`, `try` and `#import` are errors that say they need the standard library. A program of a few lines is under 1 KB. Tests t704 - t710. (The first step of the three layers core / stdlib / system, docs/design/42-cstd.md.)
* **Fixed (x86-64):** the table of Linux x86-64 lacked `SYS_JARIC_FRAME` and `SYS_JARIC_TOUCH`, so a program that imports `gamej` did not build with `-target x64`.
* **Fixed:** `g = text.split("\n");` into a global list (or any place that already exists) crashed with a segmentation fault in a small function (the tree lowering loaded the call as a place). Test t703.

## 1.2.43.0 (2026-12-06)
* **Added (experimental): `jexcmp -target x64`** writes a program for Linux on x86-64 (ELF64; no libc). 348 of the 397 programs of the test suite that have an expected output give the same output on `qemu-x86_64` as on ARM64, and the compiler built for x86-64 builds the compiler with the same bytes as the native one. Works now: more than 8 arguments, `defer` (also when a `throw` unwinds), naked functions and named blocks, the atomic loops of the text path (jobs, tasks, threads), store-release / load-acquire, the vector operations mul / compare / ushl / sdot. Not yet: register allocation (slow code), the SIGSEGV message, ARM-only instructions written by hand (cls, flags, crc32 of the cpu library, ARM32 raw words). See docs/design/41-x86-64-backend.md.
* **Added:** the message of a stack that ran out is its own ("stack overflow ...", exit 139), apart from a null pointer ("segmentation fault ..."); the handler is now always installed with the signal information (also without `-d`). Test t702.
* **Added:** `Signal::watch / caught / ignore / restore` (std/sys.j): stop a program cleanly on Ctrl-C or `kill` (test t701).

## 1.2.42.0 (2026-12-05)
* **Removed (as announced two releases ago):** the call `str(x)` is an error now; write `stg(x)` (`str` is still the short name of the type String, and a method called `str` stays). All tools and libraries of the project were changed first.
* **Added: the words of the machine.** The numbers of the system calls and the values of flags, signals and errors are in one table of the target (`std/sys_linux_arm64.j`, read in front of every program): `SYS_*`, `OPEN_WRITE | OPEN_CREATE | OPEN_TRUNC`, `MODE_FILE`, `SEEK_END`, `SIG_TERM`, `ERR_NOENT`, `TTY_*`, `MEM_*`, `NET_*`. `Sys` and the whole library use the words; a port to another machine is another file with the same words (`std/sys_linux_x64.j` is the table of Linux x86-64; `tools/tables_check.py` checks that the tables have the same words). Test t699.
* **Added: more of `Sys` by names, short and plain** (`docs/GLOSSARY.md`, also in Thai): the terminal `tty_get tty_set tty_resize tty_claim ioctl`, the pseudo terminal `pty_open pty_unlock pty_num`, the processes `detach parent_id user_id group_id kill_group try_wait on_signal`, files `read_at write_at symlink link disk_info dup_to nonblock`, memory `map`, sockets `socket_local shutdown sendto recvfrom getsockopt`. Test t698. `Sys::call(number, ...)` stays only for a call that Sys has no name for.
* **Added: `Term::raw_on`, `raw_keys`, `raw_full`, `raw_off` and `Term::key(ms)`:** the keyboard key by key, with no copy of the termios code in each program. Test t700.
* **Added (library):** the libraries gguf 0.2.4, gpu 0.2.6, discord 0.2.3, native 0.1.4, opengl3 0.3.3, telegram 0.1.2, vulkan 0.3.4 and popupcanvas 0.1.3 (a message of the app comes as an event) use the words of the table, so they need this compiler.
* **Added (a first step to x86-64):** the encoder of the x86-64 back end (`jcmp/jc_x64.j`, not used by the compiler yet): 294 instructions give the bytes of llvm-mc (`tools/x64enc_check.py`). Design in `docs/design/41-x86-64-backend.md`.
* **Docs:** the learn hub (`docs/LEARN_HUB.md`, also in Thai) lists every lesson of the project; chapters 0 and 7 to 10 of `docs/learn/` (what you can make, reading code, the scheduler, memory, the road to a kernel), the glossary of `Sys` and of the system registers of ARM64. The language is called Jex in all texts (the name of the organisation is C2k-studio now).

## 1.2.41.15 (2026-12-02)
* **Added:** `jexcmp -words` prints the words of Jex (keywords, types, builtin names, directives) one a line, with a category tag (`kw`, `ty`, `fn`, `drt`), so a tool like a highlighter or `fcode` can read the current list instead of keeping its own copy by hand.

## 1.2.41.14 (2026-12-01)
* **Added:** a list after `return`: `return [a, b];` makes a new array that the caller owns (also `String[]`, `[]`, rows `[[1], []]`). t697.

## 1.2.41.13 (2026-12-01)
* **Fixed:** a `local` function or global took its name for the whole program: another file could not use the same word (the program's own `count` silently meant the hidden one, or "defined twice"). It now belongs to its file only. t694, t695.
* **Fixed (all releases):** an imported file with a value in a text (`"{x}"`) near its end did not compile ("unknown name 'fnv'" in the program that imported it). t696.
* **Fixed:** `jexcmp -update` and `install.sh` work where there is no `curl` or `wget` (exshell): they use `jurl`. A script that cannot be fetched is reported as a failure.

## 1.2.41.12 (2026-12-01)
* **Fixed (libraries):** `#import <png>`, `sprite`, `spritebatch`, `phys2d`, `draw2d`, `glcanvas`, `compute`, `canvas`, `quat`, `jobs`, `tasks` compile with their own import alone (each imports what it uses).
* **Changed:** the source files of the project are `.jex` now (the compiler itself is `jcmp/jcmp.jex`; tests, tools, examples, documents). `.j` modules keep their name; `.jk` files are still read. An import by name looks for `.j`, `.jex`, `.jk` in this order. Hints name `.jex`.
* **Changed:** the advice for a missing library is `jex install NAME` (`jex list` shows them).
* **Changed: the name `jcmp` is gone from what you see.** Every message, the help text, the install script (the program is installed as `jexcmp`; an old `jcmp` becomes a link to it) and the documents say `jexcmp`. A release also holds the files `jexcmp` and `jexcmp.tar.gz` (the `jcmp*` files stay for old scripts). The library is looked for in `../Library/jexcmp` too.
* **Fixed:** the message "the library was not found" showed a line of your program that has nothing to do with it; it now says what to do (`ex install jexcmp`).
* **Speed:** loops over global arrays (above all arrays of structs) no longer add the distance of the array to the address at every access: it is part of the pointer of the loop. `particles`: about 8 % faster on a phone (ARM64). t693.

## 1.2.41.11 (2026-12-01)
* **Fixed (a crash, in all releases):** a function that returned an array it had only been lent (a parameter, or a second name of an array) gave back the same array in a normal build: it was freed twice (`segmentation fault`) and changing one changed the other. The caller now gets a copy, as `-noast` always did. t692.
* **Added:** arrays of arrays: `int[][]`, `String[][]` (spec 125): `push` copies the row, `push(move(row))` hands it over, `g[i]` is the row, `for row in g`; everything is freed. Not yet: struct rows, global or struct-field arrays of arrays, `insert` / `remove` / `clear` on the outer array. Such functions are compiled without the newest optimiser for now. t691.
* **Docs:** new `docs/BUILDING.md` (every way to build); `docs/INTEROP.md` rewritten and run again (`int` is 32 bits: the old examples used 64-bit types), C by `dlopen`, Python and Java.

## 1.2.41.10 (2026-12-01)
* **Docs:** tutorial lessons 171 (lists and structs in place) and 172 (lending and handing over); PERFORMANCE.md has the numbers of 2026-12-01 (honest: the start time of a program taken off; ARM64 and ARM32); LANGUAGE says that `move` can start a new variable.
* **Added (tools of the developer):** `tools/fuzz_own.py` (random programs of Strings and arrays in blocks, `if`, loops, `move`; default against `-noir` and `-d`; it finds the fault of 1.2.41.8) and `tools/round.sh` (one round of all the fault finders, the measure toward 1.0).
* **Fixed (a memory leak):** `T[] b = move(a);` and `int^ q = move(p);`: the new name did not own the memory, so it was never freed. t690.

## 1.2.41.9 (2026-12-01)
* **Fixed (a silent bug, on by default in 1.2.41.4 - 1.2.41.8 too):** `if c { x = 1; } else { x = 0; }` of two numbers (worked out without a jump) did not count its two blocks, so Strings made later in the function could be freed in the wrong block: a String pushed to an array came out empty (`[>>]` came out `[]`). The same cause was behind the bug of the branch-free counter of 1.2.41.0 - 1.2.41.3. An unrolled loop now also keeps the count right. t688, t689.
* **Speed:** the branch-free counter (`if a == b { n += 1; }`) is on again (`-noifconv` turns it off): a program that counts neighbours in a map is 1.8 times as fast (the vectoriser reads it).
* **Added:** lists and structs written in place: `int[] a = [1, 2, 3];`, `a = [4];`, `Point p = {x: 1, y: 2};`, `int v[3] = [1, 2, 3];`, `double m[2][3] = {{1, 2, 3}, {4, 5, 6}};` (spec 124). t687.
* **Added:** `fdiv(a, b)`: division of whole numbers that rounds down (spec 123; with `#import <stdlib>`).
* **Fixed:** a comment with a comma or a bracket inside a declaration split the declaration in two (`int a = 1 /* x, */;`).
* **Fixed:** a build with `-target arm32` wrote thousands of lines of the intermediate code to the error output.
* **Added:** `flt` is the short name of `float` (the owner's decision, spec 122): `flt x`, `flt f(flt a)`, `(flt)n`, `sizeof(flt)`, `Box<flt>`; a variable called `flt` still works. t686.
* **Fixed:** `Option<str>` (and any generic given `str`) did not compile.
* **Fixed (a silent bug of the register pass):** a repeated load `ldr xN, [xB, xI, lsl #3]` was dropped as "the same load" although a line in between had changed the index register xI, so the second element was read as the first (found by SHA-1: the message schedule read wrong words). The index register is now checked like the base register. t680.
* **Fixed (`Regex`):** `^` and `$` are the start and the end of the text wherever they stand (before: `Regex::matches("^abc$", "abc")` was false, and a `$` inside a group was taken as a character; write `\$` for the character). Some patterns with repeated groups ended the program with a segmentation fault. The matcher is new: it follows every way at once, so no pattern runs out of stack or takes more than pattern length times text length; a pattern that is not complete or larger than 20000 steps matches nothing, and a count may not be over 1000. t685, and `tools/libcheck_py.py regex` against Python.
* **Fixed (hardening of the same mistake):** two more rules of the register pass look at every register of an address now (the index too), and at the 32-bit name of a register.
* **Added (tools of the developer):** `tools/fuzz_arr.py` (random programs on arrays, default against `-noir` / `-noregs` / ARM32; it finds the mistake of 1.2.41.8 within 300 programs, 2000 programs found nothing in this version), `tools/libcheck_py.py` (the libraries against Python on random inputs).
* **Fixed (measuring):** `tools/bench/run.sh` takes off the time a program needs to start (a C program of this phone needs about 15 ms: short benchmarks looked better for J2K than they are); a C compiler that does not work is said at once.
* **Added (libraries, in Jcmp-libs, `jex lib install NAME`):** `ease`, `astar`, `url`, `args`, `timer`, `table`, `noise`, `glob`, `savedata`, `keymap`, `tween`, `dialog`, `ansi` (all 0.1.0), and `digest` (MD5, SHA-1; it needs this compiler).
* **Docs:** tutorial lessons 164-170; README, USAGE, LANGUAGE and TUTORIAL use `.jex` and the names `jexcmp` / `jexc`; the examples are `.jex` files.
* **Added (libraries):** `lists`, `ini`, `template`, `bigint`, `ring`, `uuid`; `astar` 0.2.0 and `glob` 0.2.0 are much faster.
* **Tests:** t680-t689; the whole suite passes.

## 1.2.41.8 (2026-11-30)
* **Added:** `fnf name(...)` is a function that returns float and `fnd name(...)` one that returns double (also in a struct and as a lambda; the owner's decision, syntax-design 121). t678.
* **Changed (text):** three errors of a `for` head (and of a declaration) now say how a good one looks: a variable name, a loop variable, an assignment (`for int i = 1; i < 12; i *= 2 { }`). t679.

## 1.2.41.7 (2026-11-30)
* **Changed (text):** the help of the compiler says what is true now: `usage: jexcmp input.jex` and the example `jexcmp hello.jex -o hello`; a library that is not installed is told to be installed with `ex lib install NAME` (the old `jc lib install` and `jget -li` are not the way any more).
* **Tests:** the whole suite (779) passes; two tests that look for the old words were changed to the new ones.

## 1.2.41.5 (2026-11-30)
* **Fixed (a silent bug of the optimiser):** in a large function (long unrolled loops, for example a picture decoder) the tables of the optimiser could fill up; it then read values from stack places that were never written, and the program crashed or computed wrong numbers. A value is now kept in the stack only when that store can be written. The JPEG reader of the tool `imgj` was hit (`-noir` was the way round).
* **Fixed (text):** in a text that has a value inside (`"... {x}"`), a `{` that no letter and no `(` follows was read as a value too: `"{1} and {x}"` lost its braces and some texts did not compile. Such a brace stays a brace now, as the manual says.
* **Fixed (documents):** the library `<native>` keeps handles and addresses in `i64` (an `int` cuts them), and `#import <native>` works on its own (library 0.1.2).
* **Added (tests):** t673 - t675 (`<npu>`: a convolution and a whole network on the NPU), t674 (`<native>` alone), t676 (the large unrolled function), t677 (braces in a text).

## 1.2.41.4 (2026-11-27)
* **Fixed (a silent bug of 1.2.41.0 - 1.2.41.3):** the branch-free counter (`if a == x { n += 1; }` worked out as `n += (a == x)`) was on by default, although it was measured slower and meant to be off. In a function with two such counters a String that was pushed to an array afterwards came out empty (the tokenizer of jsh lost `>>`). It is off by default now; `-ifconv` turns it on, `-noifconv` is still accepted.
* **Added (tests):** t672 (two counters and a String pushed after them).
## 1.2.41.3 (2026-11-27)
* **Added (language):** `jout << a, " ", b << nl;` - in a `jout` / `cout` chain a comma joins the next item like `<<` does (it writes nothing, no space and no line end).
* **Added (tools):** `tools/shortcount.py` and eight small programs in six languages (`tools/bench/short/`: Jex, C, Rust, Java, C#, Python) that measure how many tokens the same program needs (Jex: 25% shorter than C, 21% than Java, 11% than C#; 2% longer than Rust).
* **Added (tests):** t671 (the comma in a `jout` chain).
* **Added (documents):** spec 120.1 (kernels easier than in C and Rust, no silent bugs, the plan of the profiler and of ARM32 within 2x of C) and 120.2 (the comma).
* **Changed (size):** a `#target` program that never prints has no printing routines and no flush at the end (the demo kernel 6.7 KB -> 3.8 KB).
## 1.2.41.2 (2026-11-27)
* **Added (programs without an operating system, ARM64):** `#target NAME { entry ram stack heap console input exit format }` makes a program for a board, a kernel or the emulator `jemu --system`: the compiler writes the start code (the stack, the global area and the heap set to zero, the start values, `main`), the file is an ELF at the entry address or the bytes of the code only (`format bin;`), and the names `TARGET_RAM`, `TARGET_CONSOLE`, `TARGET_HEAP_START` ... are known to the program. **The whole runtime works there: `jout`, `jin`, `alloc` / `free` / `alloc<n>`, dynamic arrays, `String` and `Arena`**, on a lower layer of five calls (memory, write, read, give back, end) with defaults from the `#target` line (the heap line, the `console` and `input` registers, the `exit` register); a program may write the lower layer itself with the functions `os_write`, `os_read`, `os_map`, `os_unmap`, `os_exit`. A thread is refused (one core, no scheduler). `#start NAME` says where a program starts (also in a raw `#!library` file). The guide is `docs/BARE.md` (Thai: `BARE.th.md`).
* **Added (the hardware):** a variable at an address, `int reg @ 0x40020014;` (also `char`, `i16`, `i64`, a pointer): every read and every write in the text is one access (`ldar` / `stlr`) that no pass joins, moves, repeats or drops. `asm { ... }`: lines of assembly written as they are, in a function (naked or not), between functions, or as a whole raw file; the assembler takes `adds` / `subs` with a number and `mov sp, xN` / `mov xN, sp`. `Cpu::irq_off()`, `irq_on()`, `irq_state()`, `irq_restore(s)`, `Cpu::read_sysreg(vbar_el1)` and `Cpu::write_sysreg(vbar_el1, v)` (the register is a word; the compiler writes `mrs` / `msr`).
* **Added (libraries):** `<os>` 0.1.0, the layer above the runtime: `Console` (`put`, `print`, `line`, `num`, `hex`), `Heap` (`alloc`, `free`, `left` from a range of your own) and `Pool` (blocks in a row, all given back at once); call a part by its name or write `using Console;`.
* **Added (language):** `fn` and `fnv` also in the methods of a struct (`static fnv hi() { }`, `fnv bump(self) { }`).
* **Added (speed):** the vectoriser reads comparisons (1.2.41.1) and ARM32 inlines small functions and works the invariant part of an address out before the vectoriser (the game 2.7 times, vec3 1.9 times, the tile map 1.6 times faster on ARM32; the ARM32 branch is not in this release).
* **Added (tests):** t657 - t670 (a variable at an address, the files of a `#target`, the refusals, `#start`, `asm { }` in a function and as a file, the irq and system register calls, `fnv` in a struct, `<os>`, the runtime and the lower layer on a `#target`); the kernel tests K0 - K0g of Jaric run them in `jemu --system`.
* **Added (documents):** `docs/BARE.md`, `docs/BARE.th.md`, spec 120, the book chapter on loops that look at their neighbours, PERFORMANCE.md (the table of 28 programs, the temporary exceptions to the 1.10 limit with the measured reasons), plan part O (the work without an OS).
* **Fixed:** the assembler could not read `mov sp, x0`.

## 1.2.41.1 (2026-11-27)
* **Added (speed):** the vectoriser reads comparisons: a loop that counts neighbours with `if a[i] == 1 { c += 1; }` and stores a 0 or 1 from them is vector code (`cmeq` / `cmgt` / `cmge`, four numbers at a time); a local of the loop body (`int c = 0; ... c += ...`) lives in the lanes; an index such as `y * w + x - 1` and two different global arrays with different row offsets are understood. The parts of an address that do not change in the loop (`(y + dy - 1) * w`) go into cells before the vectoriser looks. The tile map is 2.1 times faster on the little cores and 2.75 -> 0.98 of C on the big ones; the Jex table is now 18 of 28 programs within 1.10 times the time of C -O2 on a big core.
* **Added (speed):** a number or a float that a loop writes to memory and reads again (a field of an array of structs: `ps[i].x += ...; if ps[i].x < 0.0 ...`) is kept in a cell and not loaded again (`particles` 37 -> 30 ms); `fcmp sN, #0.0`; `-mfmax`, `-mfname`, `-mfhit`, `-mftrace` find the place of a wrong forwarding, `-irdbg 18014398509481984` switches it off.
* **Added (assembler):** `cmeq`, `cmgt`, `cmge` on vectors (ARM64) and the same three on ARM32 (`vceq`, `vcgt`, `vcge`).
* **Added (tests):** t655 (values kept across loads and stores), t656 (a loop that compares neighbours and mixes the 0 or 1 of six comparisons, for six row widths).
* **Measured and rejected:** float constants kept in registers outside a loop, double variables in d24 - d31, `fccmp` for `a < 0.0 || a > 100.0`, the limit of a loop made once before it: none made `particles` or `strings` faster (the gap is not the number of instructions).

## 1.2.41.0 (2026-11-27)
* **Added (speed):** a function that gives a whole number and ends with `return f(args)`, `return X + f(args)` or `return X * f(args)` (a call of itself) no longer calls itself for that last call: the parameters are changed and the function jumps back to its start, the sum or product so far waits in a cell of the frame (what clang does too). `fib` does half the calls: `i32_fib` 81-86 ms -> 69 ms (clang -O2 73-79 ms, 1.0x); `gcd`, `sum`, `fact` and similar recursions have no call of themselves left and no depth limit. A function with owners, tries, texts or structs as parameters is left as it was; `-irdbg 2251799813685248` switches it off.
* **Added (speed, in-order cores):** a counter that grows by a comparison (`if a[i] == 1 { c += 1; }`) is `cmp` + `cinc` (no jump); `a || (b && c)` and `if cond { x = 1; } else { x = 0; }` on plain variables are worked out with `cset` / `and` / `orr` (no jump the processor cannot guess); a load is moved up over the lines before it (never over a store, call, branch or the stack pointer) and gets another scratch register when needed, so the loads of a stencil leave together: the tile map is 19 % faster on the little cores (A53 / A55), the same on the big ones. `-nosched`, `-noifconv` and `-irdbg 4503599627370496` switch them off.
* **Added (assembler):** `cinc xd, xn, cond` and `cinc wd, wn, cond`.
* **Added (tests):** t654 (branch-free conditions, selects, counters that wrap at 32 bits, loads that wait for their compare); t653 (fib, factorial, sum, gcd, a counter with two parameters, a return in a loop, the order of side effects, two functions that call each other, a power that wraps, a call in both operands).
* **Measured and rejected:** `x * 2^n` as a shift (no change), the branch-free `if c { n += 1; }` (`-xifconv`, 20 % slower on the tile map), the paired `stp`/`ldp` frame as default (4 %, still off: `-stp2`).

## 1.2.40.0 (2026-11-27)
* **Added (language):** `=>` makes a function with a name of one expression: `int sq(int a) => a * a;` (functions, methods and `static` functions that give a value; a lambda keeps its braces). `str(x)` still works but gives a `[-Wdeprecated]` warning (it stops working in 1.2.42.0): write `stg(x)`. A method or a function that is called `str` is not touched.
* **Added (speed):** a float is calculated in the float registers: it is read straight into one (`ldr s0`), written straight from one (`str s0`), and a product that is added or taken away is one `fmadd` / `fmsub` (as C compilers do by default); `particles` went from 1.97 to about 1.34 of C. The vectorizer reads the new float loads and stores, so a float loop stays vector code (`widths`).
* **Added (compiler):** the compiler and its Library folder share an ABI number (`Library/ABI`, `JCMP_ABI`) instead of the exact version: a library with the same ABI is used whatever its version says, another ABI is refused with both numbers named. The assembler takes `fmadd` / `fmsub` of single floats and `wzr` in `fmov`.
* **Added (libraries):** `<utf8>` 0.1.0: characters instead of bytes (len, at, slice, reverse, upper, lower, valid, encode, decode, and the columns on a terminal: a Thai mark takes 0, a Chinese character 2). `<profile>` 0.2.0: the counter of the CPU instead of a system call (start + stop 962 -> 327 ns, by number 176 ns), `make_exact()`, `timer()`, `stop_id()`.
* **Added (tools):** `tools/featuremap.py` (which parts of the spec have no teaching text), `tools/suite_stamp.sh` (the release does not run the whole suite twice for the same files), the pushes of `ship.sh` use the token as a header, and it shows why a bootstrap fails.
* **Added (documents):** the section on `#if` and the constants of the compiler, `=>`, the chapter of `<utf8>`, the target of the speed work and the stable-value measuring rule (PERFORMANCE.md), spec 113-119 (the decisions of the day), the master plan and the tracks for jene, exshell, tools and updates.
* **Fixed:** a comparison kept in a variable (`bool over = a[i] > limit;`) sent the whole function to the old text path; a global `bool` was printed `1` in a function made by the tree path; `int arr[3], n = 3;` gave the array a value (an array does not take the value of a declaration list); a doc example gave an `i32` / `i64` mismatch (`Num::parse_int`).
* **Added (tests):** t643 - t652 (a comparison as a value, a global bool, `str`, `stg`, a declaration list, utf8, profile, `=>`, the old `str(x)` warning, a float vector loop).

## 1.2.39.0 (2026-11-27)
* **Added (language):** `str` is the short name of `String` (`str s`, `str[] v`, `fn f(str name)`); `str(x)` and a variable called `str` keep working. `stg(x)` makes text from a value (the old `str(x)` still works). `int a, b = 5;` gives the value to every name before it (`double x, y = 2.5;` both 2.5; an array in the list does not take it).
* **Fixed (compiler):** a function that kept a comparison in a variable (`bool over = a[i] > limit;`) used to be given to the old text path (the tree lowering could not write the comparison as a value); it is lowered now (`cmp` and `cset`). A global `bool` is printed `true` / `false` in a function made by the tree path (it printed 1).
* **Added (speed):** a 32-bit `int` that is loaded or stored is no longer cut a second time (the loop of `i32_gcd` had three `sxtw`, it has one); a float that went through a whole number register and back is a copy between float registers (`particles` 2.2x -> 2.05x of C); `-stp2` (a plain `stp x29, x30` frame, 4 % on `fib`; optional).
* **Added (tools):** `tools/bench/run.sh` times the J2K and the C programs in the same rounds and prints the stable value (the middle of the rounds without the fastest and slowest fifth) and the spread of every line; `tools/bench/selfhost.sh` does the same for the compiler compiling itself and checks that every round gives the same program. The goal and the measuring rules are in docs/PERFORMANCE.md (not more than 1.10 times the time of C -O2).
* **Added (tests):** t643 (a comparison kept as a value), t644 (a global bool is printed), t645 (`str`), t646 (`stg`), t647 (several names in one declaration), t627 repaired for arrays in a list.
* **Rejected after measuring:** if-conversion of `if c { n += 1; }` (slower on this phone: the gain of clang there is NEON); a `stp`/`ldp` frame with write-back (slower).

## 1.2.38.0 (2026-11-26)
* **Fixed (crash):** a loop that divides by a local number and reads an array (`i64 n = list.len; ... for j in 0..cnt.len { s += newest[j] * 9 / n; }`) read the field at 16 of the NUMBER `n` before the loop (the check of a divisor was taken for the null check of an array handle in the hoist of handles): "runtime error: segmentation fault". `jsh` hit it as soon as the grey text found a line of the history. Test t637. Programs built with 1.2.2x - 1.2.37 can have it: build them again.
* **Fixed (speed):** a `for` loop of the C form (`for int i = 0; i < n; i++ { }` and the counting loop) was never made by the tree path: every function that had one was made from its text (values in stack cells). It is now lowered by the tree path (the step runs at `continue`); a loop that chases pointers in `main` went from 445 to 169 ms.
* **Added (library):** `<draw2d>` 0.1.0: ellipses, boxes with round corners, rings, arcs, cubic Bezier curves, convex polygons, horizontal / vertical / radial gradients, outlines and colour mixing, over any `Canvas2d` (OpenGL, memory ...); opaque colours have no seams.
* **Added (compiler):** `-asm NAME` (the assembler text of a function, `-asm all` the whole program; the old `-show` is the same) and `-mc NAME` (the machine code of a function on ARM64: address, the word in hex, the assembler line).
* **Added (language):** constants of the compiler (`ARCH`, `VERSION`, `POINTER_BITS`, `BIG_ENDIAN`, `DEBUG`: ordinary `#define` lines that the compiler makes; a `#define` of the program replaces them) and `#if CONDITION` ... `#else` ... `#end`: the part that is not chosen is not read at all.
* **Changed (language):** a number written in the program that is shifted (`1 << b`) or negated with `~` stays such a number, so it takes the type of the other side without a cast: `u64 x; x |= 1 << b;`, `u32 z = 1 << b;`, `u64 mask = ~(1 << b);` compile.
* **Added (tests):** t639 (the numbers that adapt), t638 (`#if`), t637, t635 (pixels of every shape on the memory backend), a check of `-asm` and `-mc`.

## 1.2.37.0 (2026-11-26)
* **Added (language):** `local` before a function or a global variable: only the file that declares it may use it; another file gets the error "this function is local to another file" (or "variable"), with the way to fix it. It hides a name, not the code.
* **Added (tests):** t632 (local names used inside their file), t633 and t634 (a call and a write from another file are rejected).

## 1.2.36.0 (2026-11-26)
* **Added (language):** the counting loop `for i = 0 < n; i++ { }`: `i` is a new `int`, it starts at the first value and runs while `i < bound`; the bound is worked out once, before the first turn; any step (`i += 2`) is allowed; it works in the tree and the text path. `for i in a..b` stays until the migration tool.
* **Fixed:** the cost of `int` wrapping (1.2.35): a number written in the program no longer forces a cut (`i64 big = 100000 * 100000` stays 64 bits).
* **Added (tests):** t631 (the counting loop, both paths).

## 1.2.35.0 (2026-11-26)
* **Fixed (language):** `int` arithmetic wraps at 32 bits where the result is made, not only when it is stored: with `a = 2000000000`, `a + a < 0` is true, `a + a` is -294967296, `dbl(a)`, `(a * 3) / 7`, `(a + a) >> 1` and `(a + a) % 10` give what C gives (tree path and text path; the cut after `+ - * <<` is one `sxtw`, which the optimiser drops when a value cannot need it; measured over 13 benchmarks: no change on average).
* **Added (tests):** t630 (the same program as a C twin).

## 1.2.34.0 (2026-11-26)
* **Added (language):** the ending `.jex` for a program: `jcmp hello.jex` makes the program `hello`, and `#import "name"` finds `name.jex` (after `name.j` and `name.jk`).
* **Fixed:** the build of the compiler failed with "the assembler could not read this line of the code written by jcmp" when its own assembler text passed 8 MB (it is 10 MB before the back end): the buffers of the peephole and the register pass were 8 MB and the text was written past their end, spoiling the memory behind. Both are 16 MB now and a text that is longer gives a clear error. (The cache and `-nopeep` had hidden it.)
* **Added (tests):** t629 (a `.jex` import).

## 1.2.33.0 (2026-11-26)
* **Added (language):** several declarations in one statement (`int a = 1, b = 2;`, also in the head of a `for`: `for int i = 0, n = 5; i < n; i++ { }`; the type belongs to every name; a statement with a `<` in it is not read as a list); `using Math, stdlib;` for `using Math; using stdlib;`. Both work in the tree path and in the text path.
* **Added (bench and tools):** `tools/bench/nn.*` (the same neural network in J2K, C, Python and Rust, with the lengths and the run times), `tools/bench/a32.sh` (the ARM32 table against clang), `tools/tokcount.py` (the number of tokens of two files).
* **Fixed:** nothing in the compiler; two older bugs of the text path are recorded as known exceptions of the campaign (t128_std_file exits with 128 and t590_ujam prints a double differently with -noast).
* **Known (open-questions.md):** the build of the compiler can fail with "the assembler could not read this line" when a function grows past a size that is not known yet (the garbage is in the table of function names; `-nopeep` avoids it; always test a build with J2K_CACHE= as the bootstrap does).

## 1.2.32.0 (2026-11-25)
* **Added (speed, games):** a compare of two `float` values is written on the floats (`fcmp s0, s1`) without the two conversions to double, and a `float` read from memory goes straight into an `s` register (`ldr s0, [...]`) instead of `ldrsw` + `fmov` (ARM64 only; `-irdbg 140737488355328` turns both off). The particle benchmark (floats in a struct array) is about 20 % faster; the results are the same, also for NaN.
* **Changed:** the repositories have new names: the compiler is `J2k-studio/Jexcmp` and the tools are `J2k-studio/Jextool`. The old names still work (GitHub forwards them), so installed compilers keep updating; the links in the README, the documents, `install.sh` and the messages of the compiler use the new names.
* **Added (tests):** t626 (float compares and loads, with the switch off and on the text path).
* **Fixed:** none in this release.

## 1.2.31.0 (2026-11-25)
* **Added (language):** a lambda can be written `fn(int a, int b) { ... }` (result `int`) or `fnv(...) { ... }` (no result); `alloc<type name>(count)` and `free<name>` as another way to write `alloc[type^ name = count]` and `free[name]`; the line `#!using asm` (it names the low-level words that the file uses; accepted now, those words are open in every file for the moment).
* **Added (speed):** inside a completely unrolled loop (`for dx in 0..3`) the known part of an array index goes to the displacement of the load: `tiles[(y + dy - 1) * w + (x + dx - 1)]` works out `row + x` once for the three loads of a row (tile-map scan about 7 % faster; `-irdbg 140737488355328` turns it off).
* **Fixed:** the result of a function whose type is `i8`, `i16`, `u8`, `u16` or `char` was not cut to that size at `return` (`i8 f(i8 v) { return v + v; }` gave 200 for 100; now -56 as in C).
* **Added (tests):** t621 (the result is cut), t622 (known part of an index, also with the switch off), t623 (lambda with `fn`), t624 (`alloc<>` and `free<>`), t625 (`#!using asm`).

## 1.2.30.0 (2026-11-25)
* **Added (language):** the 16-bit types `i16` and `u16` (locals, globals, arrays, struct fields, pointers, casts, `sizeof`; the same on ARM64 and ARM32); the assembler knows `sxth` and `uxth`. `fn` (returns `int`) and `fnv` (returns nothing) at the start of a function; the long forms still work.
* **Added (warning):** a `main` that gives a value and has no `return` warns (`[-Wmain-return]`) and ends with 0; `fnv main()` has no result and no warning.
* **Added (tests):** t618 (16-bit numbers), t619 (`fn`/`fnv`), t620 (the `main` warning); the frozen assembly seed skips the t6xx tests.
* **Fixed:** the README said `int` was 64 bits; it is 32 bits since 1.2.23.0 (README and the version example corrected).

## 1.2.29.0 (2026-11-06)
* **Added (speed):** a loop over `i % c` (c up to 8, starting at a multiple of c) is run in whole rounds of c turns with the body written c times, so the remainders are numbers: `loop` 267 -> 139 ms (clang -O2: 198), the 32-bit `loop` 281 -> 209 (212). `-irdbg 281474976710656` turns it off. Test t617. `loop` and `i32_loop` leave the known exceptions of `gate.sh`.
* **Fixed:** none in this release.

## 1.2.28.0 (2026-11-06)
* **Added (speed):** a local that is written once with a number in the entry block (`int w = 512`) is that number everywhere it is read (`-irdbg 70368744177664` turns it off); `(x + c1) - c2` is folded when the constants cancel (`-irdbg 8796093022208`); loads of 32-bit locals leave loops like the 64-bit ones; `main` uses the free caller-saved registers when it makes no call (`-irdbg 4398046511104`). The tile-map scan: 2.2 -> 1.7 times clang -O2. Tests t616 and the switch runs.
* **Fixed:** the switch of the value numbering across an `if` (1.2.27.0) is `-irdbg 17592186044416`; the bit named in the 1.2.27.0 notes (1<<50) belongs to another pass.

## 1.2.27.0 (2026-11-06)
* **Added (speed):** value numbering now goes through an `if` (a triangle or a diamond whose sides are single blocks): what was computed before the `if` is reused after it, and what a side changed is forgotten (`-irdbg 17592186044416` turns it off). The tile-map scan: 2.4 -> 2.1 times gcc -O2. Test t615 (compared with a Python reference and with the switch off).
* **Fixed:** none in this release.

## 1.2.26.0 (2026-11-06)
* **Added (speed, games):** a `for` loop over constants with 1 to 8 turns and a small body that leaves the counter alone (`for dy in 0..3`) is written out once for each turn, so the offsets of the body become constants (`-irdbg 1099511627776` turns it off). A tile-map neighbour scan (3 x 3 inside two loops): 127 -> 86 ms (gcc -O2: 35). Test t614 (compared with a Python reference and with the switch off).
* **Added (bench):** `particles` (array of structs with float fields), `tilemap` (grid scan with `if` in nested loops) and `soa` (struct of arrays) with C twins: the game-like loops show the gaps that the old table did not (`particles` 2.0 times gcc, `tilemap` 2.5 times, `soa` 0.6 times); `gate.sh` lists the first two as known exceptions.
* **Fixed:** none in this release.

## 1.2.25.0 (2026-11-06)
* **Added (speed, games):** the words of a small struct (8 or 16 bytes, `vec2`, `vec3` of two or three fields) live in registers when every use is a plain 8-byte load or store (`-irdbg 274877906944` turns it off); callees of up to 30 instructions are inlined (it was 8; the assembler needed more labels for that: 131072 instead of 32768, see Fixed). The game benchmark: 58 -> 50 ms (gcc -O2: 47), `int` game 54 -> 50 (44), a float vec2 loop 10 -> 8. Test t613.
* **Fixed:** the assembler failed on a big program with `.quad j2k_fs828`: its label table held 32768 labels, now 131072. An inlined callee that takes the address of a function (`op = add`) kept the name of the old function in the program (`IR_ADDR_FUNC`).
* All benchmarks of `tools/bench` are within 1.4 times gcc -O2 (`gate.sh`).

## 1.2.24.0 (2026-11-06)
* **Added (speed, 32-bit `int`):** a scalar `int` local lives in a register (`-irdbg 34359738368` turns it off; before, every `int` local stayed in memory because the register pass refused slots read with `ldrsw`); 32-bit reductions (`s += a[i]`, `s += a[i] * b[i]`, `s -= b[i]`) use four NEON lanes with wrap-around at 32 bits (`-irdbg 68719476736`); the variables of a vector loop weigh more in the register pass so a vector loop inlined into `main` keeps its pointer and counter in registers (`-irdbg 137438953472`). Tests t610, t611, t612.
* Measured (ms, best of 6, `int` programs against gcc -O2 `int`): loop 735 -> 271 (198), sieve 97 -> 59 (71), gcd 504 -> 296 (272), qsort 184 -> 172 (134), arrays 445 -> 90 (73), fib 80 -> 80 (68); every benchmark of `tools/bench` is within 1.4 times gcc -O2.
* **Fixed:** none in this release.

## 1.2.23.0 (2026-11-06)
* **Changed (breaking):** `int` is a 32-bit integer; `i32` is another name of it; `i64` is the 64-bit integer. `int + int` wraps at 32 bits. A program that needs 64 bits keeps its meaning when `int` is written `i64`: `python3 tools/int2i64.py FILE...` does it (not in comments or text); see `docs/MIGRATION.md`. The compiler, the standard library, the libraries (`Jcmp-libs`) and the tests are written with `i64` where they mean 64 bits. Test t609.
* **Added:** `i64` as a type name (it was only a name in the design); `-showlib` shows a library as it is written.
* **Fixed:** `Span<i64>` and `Span<int>` were different generic instances while `i64` was a name of `int`.
* **Documents:** the table of types in `LANGUAGE.md`, the examples that need 64 bits write `i64`; `docs/MIGRATION.md`.

## 1.2.22.0 (2026-11-06)
* **Fixed (speed regression of 1.2.19.0 - 1.2.21.0):** the `arrays` benchmark took 609 ms instead of 124. After the repeated clean-up a `double` kept in a stack cell is loaded as a float-typed value, and the vectoriser gave up on it (it did not count as loop-invariant); now it does (`-irdbg 562949953421312` turns it off). Test t605.
* **Fixed:** the debug switch of the wrapping counter shared a bit with the variable-stride pass; it has its own now (`-irdbg 140737488355328`).
* **Added (speed):** two peephole rules: `OP x16,... / mov xK,x16` becomes `OP xK,...`, and `add x0,xK,#c / mov xK,x0 / ... / cmp x0,A` becomes `add xK,xK,#c / ... / cmp xK,A` (`-irdbg 18014398509481984`, `-irdbg 2251799813685248`). Test t604.
* **Added (bench):** `tools/bench/gate.sh` fails when a program is slower than 1.5 times gcc -O2 (arrays, loop, hashmap are listed exceptions); all 16 programs of `run.sh` are within 1.5 times on this build.

## 1.2.21.0 (2026-11-06)
* **Added (speed):** `i % c` in a counted `for` loop (constant start >= 0, 2 <= c <= 4095, the body leaves `i` alone) keeps the remainder as a wrapping counter (`-irdbg 140737488355328` turns it off, bit corrected in 1.2.22.0); the `loop` benchmark runs in 270 ms instead of 759 (gcc -O2: 190). Test t602.
* **Added (speed):** a call reads only the argument registers of its callee in the lifter (`__flush` none, a known function its parameter count; `-irdbg 4611686018427387904` turns it off). Dead argument set-up and the stores of a dead struct temporary no longer stay alive; the game benchmark runs in 56 ms instead of 64 (gcc -O2: 44). Test t603.
* **Fixed:** none in this release.

## 1.2.20.0 (2026-11-06)
* **Fixed:** `Channel<T>::receive` / `try_receive` on a closed empty channel with a struct `T` crashed (1.2.19.0 used the cast `(T)0`, which copies from address 0 for a struct); the value is now all zero bytes. Test t600. The cast itself is noted in `docs/open-questions.md`.
* **Added (speed):** strength reduction also recognises element addresses that value numbering keeps in a frame cell (`-irdbg 1152921504606846976` turns it off); the per-turn `mul` is gone from such inner loops. Test t601.
* **Added (bench):** `tools/bench/game.jk` / `game.c` (3000 vec2 entities, update and neighbour collision; 65 ms against gcc 47 ms); `run.sh` does not compare the exit code of the float programs nbody and mandel (fma contraction changes the rounding).

## 1.2.19.0 (2026-11-06)
* **Added (speed):** the clean-up of dead cells and temporaries and the scalar replacement of struct locals now repeat until nothing changes (at most 4 rounds; `-irdbg 2199023255552` turns it off). Before, a struct local (`vec3 p`) stayed in the frame because the chain of address computations needed several rounds; `vec3` runs in 40 ms instead of 54 (gcc -O2: 46). Test t591.
* **Fixed:** `Channel<T>::receive` / `try_receive` on a closed empty channel returned an uninitialised `T` (now `(T)0`; a struct `T` still gives unspecified field values).

## 1.2.18.0 (2026-11-05)
* **Added (speed):** array handles whose null check was already dropped are hoisted out of counted loops when their data pointer is the base of an indexed access (`-irdbg 288230376151711744` turns it off); a heap-array matmul (`double[]`, n = 300) runs in 46 ms instead of 79 ms, the same as gcc -O2. Test t596.
* **Added (speed):** a scratch temporary of the lifter may reuse the register of an operand that is read for the last time by the writing instruction (`-irdbg 576460752303423488` turns it off). Before, a block with many temporaries could overflow the two scratch registers, and the lifter then silently kept the unoptimised text of the whole function (this hit `main` of the matmul benchmark).
* **Fixed:** the lifter gave the scratch registers x15/x16 in strict alternation, so a temporary that lived across two later definitions in a block could be overwritten (not reproduced by a small program; guard test t595). It now picks the register that holds no live temporary, and keeps the original text when both are busy.
* **Added (bench):** `tools/bench` has `heapmm`, best of 6 runs, a check of the exit code against the C program, and a history file.

## 1.2.17.0 (2026-11-05)
* **Added (speed):** strength reduction accepts a loop-invariant variable stride (`b[k*n+j]`, `(i*n+k)*8 + data`); the hoist of array checks also covers loops with an `if` inside and handles whose null check was already dropped (only if the handle is null-checked somewhere in the function). Switches: `-irdbg 2305843009213693952` (variable stride), `72057594037927936` (straight chains only), `144115188075855872` (no unchecked case). Tests t593, t594. No measurable speed change on the benchmarks (the pointer cells stay in memory under register pressure); this is groundwork.
* **Fixed:** none in this release.

## 1.2.16.0 (2026-11-05)
* **Added (speed):** the null checks and the data-pointer loads of arrays are hoisted out of innermost counted loops into a guarded preheader (a zero-trip loop with a null array still does not panic; a null array in a loop that runs still panics with the same message); a matmul over `double[]` heap arrays (n = 500) runs 2.5 times faster. `-irdbg 1125899906842624` turns it off. Test t549_arr_hoist.
* **Fixed:** none in this release.

## 1.2.15.0 (2026-11-05)
* **Added (speed):** unroll-and-jam now covers global arrays and heap arrays (`double[] a = arr(n)`); matmul with global arrays is 25 % faster.
* **Added (speed):** a float copy before a constant load is folded (`fmovi` counts as a write); mandel -11 %.
* **Added (documents):** `LEARN.md` / `LEARN_EN.md` (one path from zero) and `docs/book` (deep lessons: english, jcmp, machine, programs).
* **Fixed:** the unroll-and-jam pass gave up when the handle cell of an array was only read in the loop.

## 1.2.14.0 (2026-11-05) -- pre-release, still in development (the speed gate of 1.3.0 is not passed yet)
* **Added (speed):** the vectoriser works on heap arrays (`float[] x = arr(n)`) and on matrix indices (`c[ci + j] += av * b[bk + j]`, row offsets in locals), with a run-time overlap test; the scalar broadcast and the loads of the array header are hoisted out of the vector loop; blocks are merged and cells are promoted to registers inside a block (vec3 -16 %). Float update 5.2x -> 0.8x of C; GEMM row form 6.6x -> about 1.9x.
* **Added (speed, vectors):** a vector multiply and add (`a + b * c`, one value used once) becomes one `fmla`; a repeated `dup` is dropped; the assembler knows `fmla`. With it, `<neuron>` 0.7.2 multiplies float32 tables with a 4 x 8 register-blocked kernel: 512 x 512 in 18.8 ms on one thread (14 GFLOPS), about 31 GFLOPS with four threads; a C program with the same NEON kernel runs 14.5 GFLOPS on the same phone. The last digit of a float result can differ from a program built with `-nofma` (one rounding instead of two).
* **Added (library):** `<neuron>` 0.7.2 (`nt_gemm`, test t590).
* **Fixed:** a `String` field in a `{ ... }` initialiser (`Room r = {"Hall", 1};`) made a bad String and the program crashed; a function pointer type with a `String` or array parameter could not be called, so `sort_by<String>` did not compile; `String^` now says what to write instead; a peephole moved a `ldr` past a write of its own index register (`-nopeep` and the default differed for `e[p+j] + e[q+j]` with overlapping rows).
* **Added (documents):** the tutorial has 154 lessons (speed and GEMM, training a model with `<neuron>`, real programs, scope, tables, binary search, debugging); `docs/BASICS.md` (ten chapters for a beginner, also in Thai), `CHEATSHEET.md`, `FAQ.md`, the guides `PERFORMANCE`, `TRAIN_AI`, `INTEROP`, `BUILD`, `SYSTEMS`, `SIMD`, `GPU`, `NPU`, `APP_PACKAGING` (index `GUIDES.md`), `ARCHITECTURE`, `CONTRIBUTING`, `TESTING`, `INTERNAL_API`.
* **Not claimed:** the plain triple loop of a matrix product is still 1.6x to 2.5x of C; fib, the struct temporaries (`vec3`) and some scalar loops are 1.2x to 1.8x of C; J2K is faster than Java in one of the five programs of `tools/bench/langs`. Loops over arrays that come in as pointer parameters are not vectorised in this release. All numbers are from one phone and are noisy.

## 1.2.13.0 (2026-11-04)
* **Fixed:** a function of the program that has the name of a function of the standard library (`pad`, `padl`, `fmt`, `tohex`, `tobin` came with 1.2.12) no longer stops the build with "defined twice": the program's function is the one that runs, and the library keeps its own under the name `NAME__std`. Two functions of the program with one name are still an error (t575).
* **Added (speed):** loop-invariant motion: the null check and the loads of the header of an array that do not change in a loop move before the loop; constants too; a second use of a scratch register is renamed so that both loads can move; `add xA, xB, xI, lsl #k` + `str v, [xA]` becomes one store with a register offset. Option `-nohoist` switches it off.
* **Added (library):** `<ui>` 0.2.0: a modern look (rounded boxes, soft shadows, gradients, glow, a background of slow moving light, a light under the finger, a ring after a tap), five themes (`u.theme(0..4)`), a **tab bar with a sliding pill** (`u.tabs("Home|Search|Me", @tab)`), `progress`, `item`, `caption`, `separator`, `u.fit(400.0)` (the sizes follow the width of the surface and the touch with them) and `u.font(...)` for real text.
* **Added (library):** `<font>` 0.1.0: reads a TrueType file (the phone has them in `/system/fonts`), draws smooth letters at any size, Latin, numbers, signs and Thai (marks over and under the letters), made once and kept as small pictures; `<softcanvas>` 0.1.0: a `Canvas2d` that draws into memory (pictures of an interface with `save_ppm`, tests of screens); `Text2d` in `<canvas2d>`.
* **Added (documents):** the tutorial has 89 lessons (new: Span, UTF-8 and `<font>`, light and colours, keys with HKDF and `jmaip`); `tools/make_tutorial.py` writes all of them (lessons 61-85 were only in the .md files and a regeneration would have lost them; they are now in `tools/tutorial_raw.py`), and `jout`/`jin`/`jerr` in all of them.
* **Fixed:** the contents list of the tutorial showed only 60 lessons.

## 1.2.12.0 (2026-11-04)
* **Added (speed):** the code of loops over arrays is shorter, and nothing changes in what a program prints. (1) The null checks of local arrays and Strings were never removed in a function that makes the array with `arr(n)`: the compiler did not recognise the cleanup record in the form it has first. It does now, and a slot that has just received the result of `arr(n)` is known not to be null (`arr` panics when there is no memory). `y[k] = y[k] * 0.5 + x[k]` on two local arrays: 33 instructions a round before, about 16 now. (2) A copy `mov xT, xV` / `fmov dT, dV` is folded through the checks that jump to a panic (`-noicopy` switches it off); `lsl` and an index load become one `ldr d0, [x1, x19, lsl #3]`; a float constant such as `0.5` is one `fmov s1, #0.5` instead of two instructions; a float that goes into an integer register and comes back for nothing stays where it is; a register that is written and never read, and a store to a slot that nobody loads, are not written.
* **Added (speed, loops):** loop rotation at the end of the compiler (a jump back to a small test block is written as a copy of the test: the loop costs one branch a turn; `-norotate` switches it off, `-rotmax N` limits it to find a loop that a measurement does not like) and the head of a loop starts at a multiple of 16 bytes (`-noloopalign`). Measured on the six programs of `bench/vs_c` (best of 5, the phone busy, load 44) against 1.2.11: float update 92 -> 52 ms, integer sum 57 -> 29 ms, fib 81 -> 74 ms; the sieve of the benchmark program measured 90 -> 115 ms (the same sieve alone: 75 -> 77 ms: it comes from the registers that the big `main` of the benchmark gets).
* **Added (speed, floats and registers):** a float copy `fmov s1, s8` is folded like the integer one, and `fadd s0, s8, s1` / `fmov s8, s0` becomes `fadd s8, s8, s1` (the sum of a float array: 72 -> 29 ms); the check that a float register is not needed any more knows the `s` registers; the loop depth that the register pass uses is counted once for each loop head and up to 8 (jumps back from cold code, like the slow path of an inlined `push`, made the depth too big everywhere, and the cap at 3 hid the order: the variables of the inner loop of a big `main` could lose their register); the end of a loop body is written after the code that does the work; calls of the runtime routines that read few arguments (`j2k_print_*`, `__flush`, `__panic`, `__Arr__free`, `__Arr__grow`, `__Arr__make`) do not keep `x1` .. `x7` alive, so `mov x3, x20; str s0, [x3]` becomes `str s0, [x20]`.
* **Added (library):** `Net::http_exchange(method, url, headers, body, follow, 0)`: a request with a method, headers and a body, the head and the body of the answer as one text (the tool jget 1.1.0 uses it to be a curl too).
* **Added (library):** `<ui>` 0.1.0 (buttons, labels, switches, sliders, columns, over `<canvas2d>`); the short layout functions for `jout`: `fmt(x, digits)`, `tohex`, `tobin`, `pad`, `padl` (syntax-design 107: no format strings); `fs.read_text`, `fs.write_text`, `fs.append_text`, `fs.read_lines` (the long names of `fs.read` ...).
* **Added (documents):** `docs/COOKBOOK.md` (15 programs, each compiled and run; also in `examples/cookbook/`), `docs/UI.md`, tutorial lessons 83 to 85 in English and Thai (layout of output, screens with `<ui>`, an apk without the Android tools with `apkj`).
* **Changed:** the standard library, the tests, the benchmarks, the examples and the documents use `jout`, `jin` and `jerr` (the old names still work; `jcmp migrate` converts a program).
* **Fixed:** the runner of the tests waits until the pretend servers of t546 and t547 listen (a fixed second was too short on a busy phone).
* **Not claimed:** J2K is still not equal to C. Loops are shorter but not vectorised; the allocation of small arrays and the code that the inliner makes for it are the next work (design 25, sections 8 to 9).

## 1.2.11.0 (2026-11-03)
* **Added (language):** `jout`, `jin` and `jerr` are the names of `cout`, `cin` and `cerr` (the owner's decision, docs/syntax-design.md 105 and 106). The old names still work in this version; they will be removed on the way described in 106 (a warning in 1.3, an error in 2.0). `jcmp migrate [-c] FILE...` rewrites the old names in the code of a file (not inside a string or a comment). Tests t567, t568.
* **Added (library):** `<npu>` 0.1.0: a layer with fixed weights on the NPU of the phone through NNAPI (`NpuLinear::make(w, bias, m, k, n)`, `l.run(x, y)`, `Npu::available()`). Measured on a Kirin 990: a 512 x 512 x 512 product in 8.5 ms (our CPU 37 ms, the GPU 15 ms); a call costs about 3 ms, so it pays from 8 rows; for inference (the weights stay), not for training; half precision. Test t569, `bench/npu_layer.jk`, `bench/npu_nnapi.jk`.
* **Added (speed):** `x.push(v)` puts the common case in line (room in the array: no call); `Mem::alloc` and `Mem::free` have shorter fast paths (the counters of the leak report are kept only in the `-d` build); the output buffer is 16 KB (it was 64 KB) so that the global variables that follow are within one instruction of the base register. Making and freeing a small array is about 30 % faster.
* **Added (library):** short layout helpers for `jout` (owner's decision, syntax-design 107; no new syntax): `fmt(x, digits)`, `tohex(n)`, `tobin(n)`, `pad(s, width)`, `padl(s, width)`, e.g. `jout << fmt(3.14159, 2) << " " << tohex(255)`. Test t570.
* **Fixed:** a miscompile found by the suite before the release: using `x2`..`x4` as homes of variables in functions that call other functions lost a value (the heartbeat number of t550); that change was taken out again. `tools/diffcheck.sh` has the variant `-nonullchk` and `OLD=compiler` to compare with an older compiler.

## 1.2.10.0 (2026-10-30)
* **Added (compiler, speed of loops over arrays):** the loops use 10-25 % fewer instructions (`y[k] = y[k] * 0.5 + x[k]` in a function: 67 instructions before, 51 now). What changed: the index of an element of 2, 4, 8 or 16 bytes is a shift; a float is loaded and stored straight into a floating-point register (`ldr s0, [x2, x0, lsl #2]`, `str s0, ...`) instead of through a whole-number register and `fmov`; a load and a store can use a register offset (`[xN, xM, lsl #k]`, the assembler knows the form); the check of an array variable for null is dropped when every way in has passed the same check (a data flow over the blocks; `-nonullchk` switches it off); the header of an array is not loaded again while nothing has changed memory (a store into the frame no longer counts as a change); `mov xT, xV` is forwarded into the line that reads xT; the search for dead registers knows that `__panic` never comes back.
* **Not claimed:** J2K is not yet equal to C. The first comparison (`bench/vs_c`, six programs, measured on a busy phone) shows 1.1 to 4.7 times the time of C -O2; the plan to close it (webs as virtual registers, loop-invariant motion, the vectoriser for floats) is in `docs/design/25-language-roadmap.md`, section 8.
* **Fixed:** `ship_tool.sh` adds only the tool `jcmp` and `versions.txt` to Jcmp-Tools (it had swept other files in).
* Same output as 1.2.8.0 on all 309 tests that print something (compared program by program), and the whole suite is run by `ship.sh`.

## 1.2.8.0 (2026-10-30)
* **Added (docs):** `docs/design/25-language-roadmap.md` (the versions to 2.0, what each promises, the ten next steps, the rule for features near the hardware) and the first table of J2K against C and C++ (`bench/vs_c`, taken on a busy phone).
* **Added (compiler):** `jcmp fmt [-c|-p] FILE...`, the formatter (white space only: line ends, trailing spaces, tabs at the start of a line, blank lines, the last newline; idempotent; the code of 63 programs is the same before and after). Test t566.
* **Fixed:** none.

## 1.2.7.0 (2026-10-30)
* **Added (compiler):** a `float` local lives in a floating-point register (`d8`..`d15`) instead of the stack: the slot is a whole 8-byte value, assignments read and write it where it is, the register pass knows `fmov sK, wR` / `fmov wR, sK`, and new peepholes turn `fmov` through a whole-number register into `fmov sM, sK` and a float load or store of an array element into `ldr sK` / `str sK` (a loop that sums floats is about 25% faster; the assembler knows `fmov sN, sM` and `ldr` / `str` of an `s` register). The search of the dead-register question follows a loop once (it ran out of steps before). Test t561.
* **Added (libraries):** `neurongpu` 0.1.0 (`NeuronGpu::enable(min_work)`: the products of `Tensor32.matmul` on the GPU, 1.5 times faster at 256 x 256 and 2.4 times at 512 x 512 on a Kirin 990; `neuron` 0.7.1 has the hook), `retrieve` 0.1.0 (BM25 search over passages of text, English and Thai; the first part of the assistant), `simd` 0.10.0, `mlp` 0.1.0 (train a small network in a few lines: `Mlp::make`, `fit`, `fit_classes`, `predict`, `accuracy`, `save` / `load`), `vulkan` 0.3.0 (a device and queue, buffers the CPU and GPU share, a compute pipeline from SPIR-V: a vector add runs on the Mali through Vulkan); lessons for 20 libraries in Jcmp-libs. Tests t562-t565.
* **Fixed:** the test runner waits for the last heartbeat of the test server (t550) and for the local TLS server to listen (t458, t462) instead of a fixed second: both failed only on a busy phone.

## 1.2.6.0 (2026-10-30)
* **Added (language):** `i8x16` in `<simd>`: sixteen bytes in one register (`load`, `store`, `+`, `-`) and `a.dot(b)`, the int8 dot product of the CPU (`SDOT`, 16 multiply-adds in one instruction), made as one instruction by the compiler (the lifter, the IR and the assembler know it; the pseudo instruction `sdotz`); tests `t558_i8x16_dot`. A quantised model product is 2-3 times faster with it (`<llama>`: 120 tokens a second for a 15 M model on a Kirin 990).
* **Added (compiler):** four `IR_VDUP` of the same value (`{a, a, a, a}`) become one `dup` (P1 of docs/design/21-loop-speed.md); the lifter reads `.16b` vectors.
* **Fixed:** an argument that goes to the 9th to 16th parameter of a function was not checked or converted (a decimal number for a `float` parameter became the bits of a `double`, so the function saw 0); it is now checked like the first eight (test `t560_many_params`). A load or a store of a `<simd>` type in a function that the tree path takes was a call of the plain function: those functions now use the text path that makes the 16-byte instruction.
* **Added (libraries):** `neuron` 0.7.0 (float32 `Tensor32`, autograd `Graph`, AdamW, layers for text and images, `Gpt` that trains on the phone, faster kernels), `websocket` 0.2.0, `discord` 0.2.0 (the Gateway), `gguf` 0.2.0 and `llama` 0.2.0 (GGUF models with int8 products), `simd` with `i8x16`. Tests t544 to t560.
* **Added (docs):** the tutorial has 82 lessons (67-75: the web, bots, WebSocket, tensors and gradients, training, a language model, GGUF models, fast code, `jc`; 76-82: binary and hex, negative numbers, floating point inside, gates and an adder, a tiny CPU, its assembler, an ARM64 instruction as 32 bits), `docs/DEVELOPING.md`, the cost of the language measured (`bench/lang.jk`, `tools/bench/langs`).


## 1.2.5.0 (2026-10-29)
* **Added (libraries):** `web` 0.1.0 (an HTTP client for APIs: any method, headers, body, status, redirects, chunked answers, https), `telegram` 0.1.0 (a bot: `me`, `poll`, `send`) and `discord` 0.1.0 (a bot over REST: `send`, `messages`); tests t545-t547 run them against pretend servers (no real token in a test).
* **Added (library):** `neuron` 0.2.0: `Tensor.matmul_fast` (float32, NEON dot products, 4 threads): 5-7 times faster than `matmul` on 128x128 and 256x256 tables (0.5 to 2.5 and 4.7 GFLOPS on a Kirin 990); `Dense` uses it; test t544.
* **Added (measurements and plan):** `bench/` (matmul against C: the first numbers, `cores.jk`: how many cores a program uses), `docs/design/21-loop-speed.md` (what the code of a loop shows and the passes to make it fast), syntax-design 101-103 (names `<camcv>` `<vision>`, the proposal for `f16`/`bf16`/`i8`/`i4`, decisions of the owner).
* **Fixed:** none (the compiler itself did not change: this release brings the libraries, tests and numbers).


## 1.2.4.0 (2026-10-29)
* **Added (a root like an OS):** with `JARIC_ROOT=DIR` in the environment, every program made by jcmp reads a path that begins with `/` in that folder when its first name is a folder there: `/etc/hosts` is `DIR/etc/hosts`, `/` is `DIR`, `/u` is `/sdcard`; the places of the system (`/proc /dev /sys /sdcard /storage /data /system ...`) stay real. `Sys::chdir`, and `Sys::getcwd` shows the path back. Without `JARIC_ROOT` nothing changes. The Jaric app 0.0.147 uses it. Test `t543_virtual_root`.
* **Fixed:** `Env::get`, `Env::args`, `Proc::run` and the environment lookups of `net` and `crypto` crashed inside a shared library (`-l`: no start of a program); they answer "nothing" now. Test `t542_lib_env`.
* **Added (library):** `<qr>` 0.1.0: reads QR codes from a picture (`Qr::scan(px, w, h, @ok)`): versions 1 to 40, the four levels of error correction (Reed-Solomon repairs mistakes), numbers, letters and UTF-8 text, any turning, uneven light, a little tilt. Test `t541_qr`.
* **Added (library):** `glcanvas` 0.2.1: `GlCanvas::image_rot` draws a picture turned about its middle (for a rocket that turns).
* **Fixed:** none.

## 1.2.3.0 (2026-10-28)
* **Added:** `#import <native>` (so `<opengl3>` and `<vulkan>`) makes the program a dynamic executable by itself: no `-dyn` needed. `Gl::attach` (opengl3 0.3.0) draws on the OpenGL ES context an app made current; a `-l` library that draws with the chip was checked in a foreign process (python).
* **Added:** interfaces `itf` / `impl` (version 1); the library `<tasks>`, `<profile>`, `<jobs>`, `<spritebatch>`, `<shaders>`, `<compute>`, opengl3 0.2.0 (textures, framebuffers, instancing), `Native::call9`.
* **Added (libraries):** `<canvas2d>` (the `Canvas2d` interface: one way to draw 2D), `<glcanvas>` (its OpenGL ES 3 backend: a whole frame in one draw call), `AppCanvas` in `<gpu>` 0.2.0 (the same interface on the Jaric app commands).
* **Added (library):** `<glapp>`: a game that is a shared library inside an Android app (a `GLSurfaceView` calls `game_init / game_resize / game_frame / game_touch`); `makej` 0.10.0 builds the app (`render = "gl"`).
* **Fixed:** a program with more than about 1000 functions (many libraries) ran a method of a struct inside an array as a method of a list (`free`, `push`...) or crashed: the number of a function was taken for the code of such a method. Test `t540_many_functions`.
* **Fixed:** virtual methods and interfaces work on ARM32 (the tables of methods were never filled there).

## 1.2.2.0 (2026-10-29)
* **Added:** `jcmp -novec`: no loop is turned into NEON code (for machines and emulators without NEON, such as the emulator of Jaric OS). The same program, the same results, only slower.
* **Changed:** the messages about a missing library tell `jc lib install NAME` (the installer of libraries and tools is `jc`; `jget` only downloads). Documents follow (`jc install`, `jc lib`).
* **Added (libraries, downloaded with `jc lib install`):** `png`, `sprite`, `tilemap`, `phys2d`, `profile`, `jobs`, `spritebatch`, `shaders`, `compute` (the game engine parts) and `gamej` 0.2.2 (a backend for Jaric OS).
* **Fixed:** none. Suite: 630 passed, 0 failed; the bootstrap built the compiler identically.

## 1.2.1.0 (2026-10-28)
* **Added:** default arguments, text with values inside and raw-mode returns (below). Bootstrap checked 7+ times in a row, suite 621 passed.
* **Added (default arguments, syntax-design section 98, A):** `int add(int a, int b = 10)`: the last parameters may have a constant default and a call may leave them out (functions and methods). A parameter without a default after one with a default is an error. Test `t519_default_args`.
* **Fixed (raw mode):** a `#!library` file can have functions that give a value (`int f()`, `bool f()`): the check "the function ended without a return" needs the runtime and is left out in a raw file (before: `internal error ... adr x0, j2k_fntab`). Test `t518_bare_return`.
* **Added (text with values inside, syntax-design section 99, the owner chose A):** `"x = {x}, y = {y + 1}"` is `"x = " + str(x) + ", y = " + str(y + 1)`; `{{` and `}}` are braces. The lexer rewrites such a text before it is read (a text without `{name` / `{(` / `{{` / `}}` is not touched, so old programs keep working). Test `t517_interp`.
* **Decided:** default arguments, section 98: A (designed by the AI at the owner's request, adjustable); built (above).
* **Added (the release scripts):** `ship_tool.sh` publishes the compiler of every release also as the tool `jcmp` of Jcmp-Tools (`jget tool jcmp`); `ship.sh` calls it. The tool had stayed at 1.0.0.0, so tools that need a newer compiler (makej, mujic, neuron ...) failed on phones with jcmp 0.9.x ("unknown escape sequence"). The tool `jcmp` 1.2.0.0 is published now.
* **Changed (docs):** the package of Jaric is called `.jc` (was `.jec`) in the documents; `docs/syntax-design.md` sections 96-99 hold proposals for interfaces, concurrency forms (`Task`, `async`), default arguments and text with values inside; the owner chooses (questions in Thai in `docs/open-questions.md`). `docs/plan-parts.md` has the plan after 1.2.0.0.
* **Changed (library):** `gpu` reads `JC_ASSETS` (and still `JEC_ASSETS`). **Added:** `gamej` 0.2.1: `Game::allowed("audio")` and `sound` checks the permission `audio` when `jc` started the program (`JC_PERMS`).
* **Checked:** the bootstrap was run 6 times in a row after the release: the J2K compiler built itself identically every time (the one failure seen once during the 1.2.0.0 chain did not come back).

## 1.2.0.0
* **Inheritance:** `struct Dog : Animal` (the fields of the base come first, at the same places; the methods of the base are found through the chain). `virtual` / `override` methods are called through the real type: `Animal^ a` calls the method of a `Dog`. A struct with virtual methods needs `void init(self)` (it sets the hidden pointer to the table of methods). Tests t515, t516.
* **Native GPU:** `jcmp -dyn` makes a dynamic executable that Android's loader starts; the libraries `native`, `opengl3` (OpenGL ES 3.1, compute shaders), `vulkan`, `gpu` and `gamej` use it. Tests t512 to t514, t510, t511.
* **Faster compile on many cores:** `jcmp -j N` runs the passes ir and registers on many processes (same output as one core); `jcmp -progress FILE` writes the percent and the stage; `-norot` switches the new loop rotation pass off.
* `Fs::read.text`, `Fs::read.bytes`, `Fs::read.lines`; `Cpu::inst` accepts `s0`, `d0`, `w0`, `v0` register names; library `deflate`, `neuron`.
* **Fixed:** a `bool` field of a struct was read and written with 8 bytes (now 1 byte).

## 1.1.0.0
* **Regex grows (decision 9):** groups `( )` and `(?: )` with `|` inside and a quantifier after them, counted repetition `x{n}` `x{n,}` `x{n,m}`, lazy quantifiers `x*?`, and `Regex::find_all`, `count`, `replace`, `split`. Test t504. No captures yet.
* **`jcmp file.jk -l -o libname.so`: shared libraries (stage 1).** A function marked `export` (`export int add(int a, int b)`) is an entry point with the C calling rules of the platform; `-l` makes an ELF shared object (arm64) that the loader of Android or Linux loads (`dlopen`, `System.loadLibrary`, python `ctypes`). The parameters and the result may be `int`, `bool`, `char`, `float`, `double` and pointers (up to 8 parameters; JNI names such as `Java_com_example_Core_add` work); the global variables of the library get their first values when it is loaded. `cout`, the heap, Strings and arrays work inside a library. Not yet: String, arrays and structs across the border, ARM32. A function that returns the String of an array element no longer gives away the memory of the array (t503). Test t502; docs: LANGUAGE.md "Shared libraries", tutorial lesson 59.

## 1.0.0.0
The first stable release. The number has four parts: A.B.C.D, A a big step, B new features, C small updates, D fixes only; a 1.x.x.x release keeps working programs working.
* **The language and the compiler**: whole numbers of 64 bits, `double` / `float`, strings and arrays that free themselves, structs, enums, `try / catch`, threads, generics, lambdas, `Result` / `Option` and `?`, `defer`; the CPU level (`register { }`, `naked`, atomics, raw machine words, `Cpu::inst`, `reg<int x19>`, `#require cpu "crc32"`, `Cache::prefetch`); the compiler is written in J2K and builds itself, byte for byte, on ARM64 and on ARM32.
* **Speed**: ARM64 within 1.5 times of `clang -O2` on the benchmarks (except one loop that clang turns into SIMD); ARM32 at 1.7 to 5.6 times of the ARM64 time (11 times for 64-bit integer work such as SHA-256).
* **Tools**: `jcmp -show NAME` shows the code of a function, `#expect instructions <= N` guards its size, `-d` checks memory (ARM64).
* **Library**: files, text, JSON, CSV, TOML, regular expressions, collections, SHA-256, TCP and https (TLS 1.3), the keyboard (`read`), more downloaded with `jget`.
* **Documentation**: a tutorial of 60 lessons (basics, the library, the machine, raw CPU instructions, more of the language), the language reference with only programs that compile, the API of the library, the known limits.
* **License 1.2**: programs built with jcmp may be distributed and sold freely; every update of jcmp 1.x is free; the compiler may not be modified and redistributed.
* **Fixed before 1.0:** `unwrap()`, `take()` and `or()` of a `Result` / `Option` now move the value out (the temporary or the variable used to free it again: a use after free, seen as a changed array or a crash much later); a thread made after the heap was used could not be joined (the word of its id was not cleared); the standard output is buffered when it is not a terminal (a program that prints a lot is up to 3 times faster).
* Tested by a campaign of three clean runs in a row on this commit: the whole test suite (ARM64 and ARM32), the suite with `-noast`, the comparison of option sets, fuzzers for numbers and texts on both targets, damaged programs, the compiler building itself on ARM32, the documents, and a fresh install of the previous public release.

## 0.9.206
* **A bug fixed on ARM64:** a `double` that lived in a register (d8 to d15) across a call of a function that catches a throw (`try / catch`) could have a wrong value after the throw, when the functions were not inlined. The dead code pass removed the code that gives the registers back. Test t495.
* **LICENSE 1.2:** programs built with jcmp may be distributed, sold and used commercially without asking and without payment (no credit line needed); the compiler, library and runtime may not be modified and redistributed (a private copy may be changed for own use); selling or offering the compiler itself needs permission.
* The tutorial has 60 lessons (two new ones write whole functions in raw CPU instructions).

## 0.9.205
* ARM32: more direct work on the registers where the values live: numbers that fit an instruction (`+ 4`, `& 255`, `< 100`, ...) are immediates, shifts by a number and multiplications by a power of two go from register to register, `& 0xFFFFFFFF` is a move. Small gains on top of 0.9.204 (qsort 982 ms to 892 ms, sha256 884 ms to about 830 ms). The same results: the whole test suite, the compiler building itself on ARM32 byte for byte, 600 random programs.

## 0.9.204
* **A faster ARM32 target.** The doubles and the whole numbers that a function uses most now live in registers for the whole function: doubles in d8 to d15, whole numbers in the three pairs r4:r5, r8:r9, r6:r7 (together with the variables of the frame, chosen by how often they are used, a use in a loop counts more). Additions, comparisons, loads and stores work on those registers directly. Measured on the benchmarks (ARM32 time against ARM64 time): nbody 14.1x to 3.5x, sha256 19.2x to 11.2x, qsort 10.4x to 7.4x, strings 4.0x to 2.4x, loop 6.0x to 4.8x; mandel 1.7x, gcd 2.4x, fib 2.7x. The programs give the same results (checked by the whole test suite, the compiler building itself on ARM32 byte for byte, and 1200 random programs).
* `-xnodreg`, `-xnoireg` and `-xdirect N` (hidden options) switch the new parts off to compare or to find a mistake.

## 0.9.203
* **`read` grows** (the names are the assistant's, adjustable): `read.key()` knows Home, End, Delete, PageUp, PageDown, Insert and F1 to F4; `read.key_timeout(ms)` gives -2 when no key came in time; `read.password()` reads a line without an echo; `read.decimal()` reads a number with a decimal part. Tested on a pseudo terminal (t493).
* The tutorial has 44 lessons (a library tour of 8 lessons).
* A program with `#require cpu "crc32"` checks the CPU at the start of `main` and stops with a clear message when the extension is missing.

## 0.9.202
* **A variable in a register: `reg<int x19> c = 0;`** (the owner's choice 13; the form `int c @ x19 = 0;` stays). docs/syntax-design.md section 91.
* **`Cache::prefetch(p)`** (a hint that a line is wanted soon) and **`Cpu::speculation_barrier()`** (the owner's choice 15), on ARM64 and ARM32.
* **`#require cpu "crc32"`** and **`Cpu::crc32`, `crc32c`, `crc32_u8`, `crc32c_u8`** (the owner's choice 16): the CRC instructions of the CPU (ARM64); without the directive a call is a compile error.
* **`Input::read`** (`read.line()`, `read.number()`, `read.yes()`, `read.enter()`, `read.key()`), the tutorial has a lesson for it and a new Part 3 ("to the bone", six lessons).
* docs/syntax-design.md sections 90 to 92.

## 0.9.201
* **`cout` prints a `bool` as `true` / `false` and a pointer as `0x...`** (the owner's choice A of the printing design). `(int)p` still prints a number. docs/syntax-design.md section 89.

## 0.9.200
* **Wide arithmetic in `Bit`** (the owner's choice, items 11 and 12 of the decisions for 1.0): `Bit::add_carry(a, b, cin)` and `Bit::sub_borrow(a, b, bin)` give the result and the carry (borrow) out as a struct `BitCarry`; `Bit::mul_hi`, `Bit::mul_wide` (the 128-bit product, `BitWide`), `Bit::div_rem` (`BitDivRem`) and `Bit::add_sat` (the sum that stops at the largest or smallest number). The same result on ARM64 and ARM32.
* **The flags of the CPU:** `x1 = Flags::c;` (also `z`, `n`, `v`) inside `register { }` reads the flag that the last instruction left (ARM64).
* docs/syntax-design.md section 87, docs/LANGUAGE.md ("Wide numbers and the flags of the CPU").
* The programs are the same as in 0.9.199.

## 0.9.199
* **`#expect instructions <= N`** (the owner's idea, item 14 of the decisions for 1.0): a directive in front of a function; when the function is made of more than N instructions the compiler stops and says how many it has (`jcmp FILE -show NAME` shows the code). It guards the size of the code of a hot function against a change of the program or of the compiler. The count is for ARM64; `-target arm32` does not check it. See docs/LANGUAGE.md and docs/syntax-design.md section 86.
* The programs are the same as in 0.9.198.

## 0.9.198
* **`Cpu::inst` on ARM32:** `ubfx sbfx udiv sdiv umull smull mla mul uxtb uxth sxtb sxth ldrex strex` and the data processing forms are assembled into machine words (docs/syntax-design.md section 84). **Fixed:** after raw machine words the compiler still believed it knew the value of a register (a wrong result).
* **ARM32 is faster again (10 to 25%):** the high word of a result that nobody reads (an address, a counter) is not worked out or stored, and a result that only the next instruction reads stays in the registers.
* Tools: `tools/campaign.sh` (the test campaign before 1.0: complete runs in a row with no change of the code), `tools/stdcheck.py`.
* The programs for ARM64 are the same as in 0.9.197.

## 0.9.197
* **`jcmp -show NAME`** writes the code of one function as it is in the program (ARM64) and how many instructions it has: you see what the compiler made of your code. (A first step of "the CPU is not hidden from the writer"; the next ones wait for the owner's choices.)
* **ARM32: the vectorizer (NEON) is on.** The loops over arrays are vectorized as on ARM64: the benchmark `arrays` went from 31 times to 7 times slower than ARM64.
* **Documents:** `docs/LIMITS.md` (known limits), `docs/API.md` (every function of every library, made by `tools/make_api.sh` and checked by the tests), and the tests compile every example of README, LANGUAGE and TUTORIAL.
* The programs for ARM64 are the same as in 0.9.196.

## 0.9.196
* **The CPU level on ARM32.** `Atomic::*`, `Mem::barrier*`, `Cpu::wait / event / send_event / pause / nop / isb / counter / frequency / id` and `Cache::clean_code / invalidate_code` work with `-target arm32`; so do `register { in / out / clobber }` blocks, `naked` functions, `abi` blocks, named blocks and `raw<u32>[...]` (the machine words of ARM32, put in the code as written). The register names stay `x0 .. x30` (the same source builds for both targets). Not on ARM32 (the compiler says why): `Cpu::inst` of an instruction that ARM32 does not have, `Sys::` registers, `Cache::clean / invalidate / zero`. See docs/syntax-design.md section 84.
* **Fixed:** `Atomic::cas` on ARM32 looped for ever when the word was not the expected value.
* **ARM32 is faster:** variables of the frame live in registers (three pairs), results nobody reads are not stored, numbers and values just stored are not loaded again, the division of numbers below 2^52 is done as doubles (a `gcd` loop: 62 s to 4 s), the high half of a 64-bit product is a routine by hand (a loop with `% 7`: 16 s to 5.5 s). Against ARM64 the benchmarks are 2x to 17x slower (arrays 31x: ARM64 vectorizes them), see tools/bench/baseline32.txt.
* ARM32 passes 221 of the 233 tests that have an expected output (tools/a32sweep.sh); the compiler built for ARM32 still makes the same compilers byte for byte.
* The programs for ARM64 are the same as in 0.9.195.

## 0.9.195
* **Faster loops of `float`.** A float literal in an expression of floats (`fa[i] * k + 2.0`) is a whole number constant for the optimizer now, so these loops are vectorized: the benchmark `widths` went from 6x to 1x of clang `-O2`. All the benchmarks are within 1.5x of clang `-O2` except `loop` (3.6x: clang proves that the counter fits in 32 bits and vectorizes `i % 7`).
* **The examples of the documents compile.** The README example lacked a `;` after `using stdlib`, the thread example of LANGUAGE.md lacked `#import <stdlib>`; `tools/doccheck.py` compiles every program of README.md, LANGUAGE.md and TUTORIAL.md and is part of the test suite. `Sys::name` without the library now says how to get it.
* Checked again for 1.0: the fuzzers (numbers and texts, also with `-target arm32`) and `diffcheck` give no new difference.
* The programs for ARM64 are the same as in 0.9.194 except the loops of float that use a literal.

## 0.9.194
* **The compiler runs as an ARM32 program.** `jcmp jcmp/jcmp.jk -target arm32` builds the whole compiler for ARM32 (5.7 MB); it compiles programs and **itself**, and the ARM64 compiler and the ARM32 compiler that it makes are the same, byte for byte, as the ones made by the ARM64 compiler (`tools/selfhost32.sh`, part of the test suite). To get there the ARM32 back end got bigger tables, the start values of the global area are kept as records that the start code copies (the file stays small however big the global area is), and the global area is mapped by the start code. The syntax tree keeps more functions at once (a bigger store).
* ARM32 programs are about 10% faster (a number made in a block and the value just stored are not loaded again).
* The programs for ARM64 are the same as in 0.9.193.

## 0.9.193
* **ARM32: SIMD** (`f64x2`, `f32x4`, `i32x4`, `i64x2`, byte vectors: NEON for the whole numbers and the float lanes, VFP for the two doubles), **`#multithread` loops** (the worker is a function of its own), arrays of structs that free themselves (`S__free_arr`), and a `double` after the eighth argument of a call from the syntax tree.
* `-d` with `-target arm32` stops with a clear message (it is for ARM64 builds).
* 214 of the 230 tests with an expected output give the same output on ARM32 (`tools/a32sweep.sh`); the others need machine-specific code (`register { }`, naked / abi, `Cpu` atomics, `#pragma read`), `-d`, `fma` (not fused on ARM32), or arguments / a network that the sweep does not give.
* The programs for ARM64 are the same as in 0.9.192.

## 0.9.192
* **ARM32: `defer`.** The body of a `defer` runs on the frame of its function (a local call), also when a `throw` leaves the function: a small routine per `defer` gives the unwinder the frame of the owner (the state of the unwinder is kept in the thread block while the body runs).
* **ARM32: `expr?` with a text or array content** (`Fs::read_text`, `Fs::read_lines`, `t226`, `t440` run) and unsigned whole number to `double`.
* 205 of the 230 tests with an expected output give the same output on ARM32 (`tools/a32sweep.sh`); not yet: SIMD, the `#multithread` loop, raw `register { }` blocks, `fma`.
* The programs for ARM64 are the same as in 0.9.191.

## 0.9.191
* **ARM32: system calls.** The structures that the ARM64 table passes with 64-bit fields (`timespec`, `timeval`, the `execve` arrays) are turned into the 32-bit form (`__a32_sys` in `std/rt_a32.j`): `sleep`, the clock and time, processes and `ppoll` give the same results as on ARM64. 195 of the 230 tests with an expected output give the same output on ARM32 (`tools/a32sweep.sh`).
* **`expr?` from the syntax tree** (a Result or an Option whose content is a number, a char, a bool or a pointer), on both targets: an `Err` / `None` goes back to the caller as the text path did.
* The syntax tree makes 95.5% of the functions of the tests and examples. Also `-target arm32` is described in `docs/USAGE.md`.
* The programs for ARM64 are the same as in 0.9.190 except those that use `expr?` (made from the tree now).

## 0.9.190
* **ARM32 (first working version, `-target arm32`).** `jcmp -target arm32 x.jk -o x` writes a 32-bit ARM program (ELF32, EABI 5) that runs on a 64-bit ARM Linux machine that runs 32-bit programs (Android phones do). `int` stays 64 bits (a pair of registers). It makes: functions, recursion, loops, 64-bit arithmetic and shifts, division, `double` and `float` (VFP), `cout`, strings, dynamic arrays, structs, the heap (`alloc` / `free`), `try` / `catch` / `throw`, threads, atomics, lambdas, function pointers, the SHA / RSA / ECDSA / AES-GCM code of the library. The routines that the ARM64 target has as assembly are written in J2K (`std/rt_a32.j`). 184 of the 230 tests with an expected output give the same output as on ARM64 (`tools/a32sweep.sh`). Not yet: SIMD, `defer`, raw `register { }` blocks, the standard input of `cin` on a terminal, more than a plain build (no register allocation yet: the code is slow). `-target arm64` is the default.
* **The syntax tree makes more code** (95% of the functions of the tests and examples): `float`, arrays of structs, function pointers and lambdas, methods on a text (`"x".trim()`), `String[]` parameters, `assert` / `exit`, more than 8 arguments (ARM32 only). A bug of the tree was found and fixed: `~x` was made as a logical not.
* `tools/elfcmp.sh` compares the programs of two compilers; `tools/a32sweep.sh` measures ARM32 on the tests; hidden `-xall`.
* The programs for ARM64 are the same, byte for byte, as in 0.9.189 (checked on all tests and examples).

## 0.9.189
* Internal: the syntax tree (the part of the compiler that makes the code) now builds more functions: methods called on a text (`"  x ".trim()`), `String[]` parameters, and `assert` / `exit` / `panic` / `len` when they are functions of the library (`using stdlib::sys`). The programs are the same; new tests `t465`, `t466`. A hidden option `-xall` measures the whole library on the tree.

## 0.9.188
* **The cache is on by default** (owner: after three releases without a difference, make it the default; it has been public since 0.9.177). `~/.j2k/cache` is used for a program whose code is big enough to gain (a small program is faster without the files); `J2K_CACHE=dir` chooses the folder, `J2K_CACHE=` (empty) or `-nocache` turns it off; a folder that cannot be made is ignored and the build goes on. The key of a function now also holds a hash of the compiler file itself, so another build of the compiler (even of the same version) never reuses its entries; a used entry is touched, and when the folder is over `J2K_CACHE_MAX_MB` (default 512) the files not used for the longest time are deleted. The program is the same, byte for byte (the text from `-emit-asm` has other label numbers when entries are used).
* **The interface file `.jh`**: `jcmp -jh FILE [-o OUT]` writes the interface of a file: the directives, the globals, the headers of the functions without the bodies, the structs and enums with the headers of their methods, the comments in front of them; the first line holds the compiler, the hash of the source and the hash of the interface (it stays the same when only a body changes). `jcmp -api NAME` does it for a library (`jcmp -api net`). See `docs/design/16-separate-compilation.md` for what it is for and what comes after.
* The bootstrap, the tests and `tools/cachecheck.sh` run without the default cache (the text of the stages must be the same).

## 0.9.187
* **Only what is needed comes with the compiler.** The folder `Library` of a release now has the standard library (`core number text files system time data crypto net`), `math` (`vector`, `matrix`) and `cpu`. `simd`, `quat`, `complex`, `stats`, `canvas` and `screen` (so `gfx`) moved to [Jcmp-libs](https://github.com/J2k-studio/Jcmp-libs) and are **downloaded** with `jget -li install NAME` (`gfx` installs `canvas` and `screen`); they are put in `~/.j2k/Library`. The compiler loads them as files (one loader for all: `push_lib`) and, when one is missing, says `the library 'simd' is not installed` and `jget -li install NAME`.
* `gen_std.sh` writes the bundled libraries to `Library/` and the others to `build/libs/` (and to `~/Jcmp-libs/libs/` when that folder is there); the tests find them through `J2K_PATH`.
* The line at the end of a download says `in 0:00 (2.2 MB/s)` also for a very short download (it said `0 B/s`).

## 0.9.186
* **`Sys`: the system by names** (owner's idea): about 60 functions (`Sys::open_read`, `read`, `write`, `lseek`, `stat`, `rename`, `unlink`, `mkdir`, `pipe`, `fork`, `wait`, `kill`, `clock_gettime`, `sleep_ms`, `random`, `mmap`, sockets ...) with checks of the arguments that would make the kernel touch a wrong place (null buffer, negative size, signal to a group, address that is not a page). The whole standard library now uses `Sys::` and no number of a system call; the runtime (`rt_*.j`) is the layer under it. `Sys::call(number, ...)` for a call that is not there yet.
* **Warning `-Wsyscall`**: `syscall(number, ...)` in a program says to use `Sys` (an error with `-st`); `#allow syscall` (a new directive) turns it off; the library never warns. The compiler's sources have the directive.
* The flag `O_DIRECTORY` of the library was the number of another machine (0x10000); it is 16384 on ARM64 now, in one place.
* Tests: `t464_sys` (files, folders, pipe, fork, clock, random, and the refusals), the warning test.

## 0.9.185
* **The cache is easy to use:** `J2K_CACHE=dir` (in your shell profile) makes every build use the cache folder; `-nocache` turns it off for one build; `jcmp -clean dir` deletes the files of a cache. The compiler compiling itself: 5.0 s clean, 1.7 s with a full cache (the same program, byte for byte).
* **The syntax tree makes pointer arithmetic** (`@array + n`, `p + n`, `n + p`, `p - n`, `p - q`; the number is in bytes): about a tenth of the functions of the compiler that were left on the text path now come from the tree (A6).
* **A better progress line** (`Net::http.download`, `jget`): `[#########>         ]  50%  13.1 MB / 25.9 MB  844.9 KB/s  ETA 0:15`; the speed is that of the last second, not the average of everything; the bar fits the width of the terminal; when the size is not known a block goes to and fro with the size, the speed and the time; at the end `[##########] 100%  25.9 MB in 0:31  (840.1 KB/s)`.
* Library index: [github.com/J2k-studio/Jcmp-libs](https://github.com/J2k-studio/Jcmp-libs) is organised (libs/, tools/add.sh, tools/check.sh with a check on GitHub, CONTRIBUTING) and has an example library; `jget -li install example` works end to end.

## 0.9.184
* **TLS: AES-128-GCM added** (TLS_AES_128_GCM_SHA256 is offered after ChaCha20-Poly1305 and used when the server chooses it): servers that prefer or only have AES are reached. AES (FIPS 197) and GCM (SP 800-38D) are written in J2K and checked with the NIST test cases (`t463_aes_gcm`); `t462` runs against a server with only AES and one with only ChaCha20. Speed with a local server: 5 MB in 1.5 s with AES-GCM, 0.35 s with ChaCha20.

## 0.9.183
* **TLS 1.3 in the library, written in J2K, with the check of the certificate.** `Net::http.get / download` now speak **https://**: DNS by our own resolver, X25519 key exchange, ChaCha20-Poly1305 (the cipher suite offered is TLS_CHACHA20_POLY1305_SHA256), the whole handshake (RFC 8446), and the server is checked: the chain of certificates (X.509, RSA PKCS#1 v1.5 and PSS, ECDSA P-256 and P-384, SHA-256/384/512), the name (subjectAltName, `*.` wildcards of one label), the dates, a trusted root (the file named in `J2K_CA` or `SSL_CERT_FILE`, `$PREFIX/etc/tls/cert.pem`, `/etc/ssl/certs/ca-certificates.crt`, Android's `/system/etc/security/cacerts`), and the signature of CertificateVerify. Tried on 8 real sites (github.com, example.com, google.com, cloudflare.com, python.org, pypi.org, amazon.com, wikipedia.org) and against `openssl s_server`. The code is new and not audited, and not constant time (docs/design/17-tls.md).
* **`Crypto`** (new struct in the `crypto` unit; the `net` unit loads it): SHA-384/512, HMAC, HKDF, ChaCha20-Poly1305, X25519, big numbers (Montgomery), RSA, ECDSA, X.509, base 64, the TLS client (`Crypto::tls_connect(fd, host, insecure)`, `tls_send`, `tls_recv`, `tls_close`). Tests with the vectors of the RFCs and with signatures and chains made by openssl: t456, t457, t459, t460, t461, t462, t458.
* A server that does not offer the cipher suite (older servers, TLS 1.2 only) is not reached by our client; `jget` still falls back to curl for those.
* Language notes found on the way (not changed): `p + n` on an `int^` adds n bytes; `char^ c = (char^)Mem::alloc(n)` makes `c` an owner that is freed at the end of its block (keep the address as an `int` to keep the block); a text literal on the right of `&&` / `||` as an argument is refused.

## 0.9.182
* **`Net::http.download(url, file, show)`** (`try_download` gives a Result): a file is written to disk as it arrives (binary, any size, a given length or chunked answers), to `file.part` first and renamed when whole; `show` 1 draws a progress bar (percent, size, speed) on the error output when it is a terminal. Test `t455_http_download` (binary bytes, a length, chunks, a cut-off answer, an error status).
* **`jget` is a project of its own** ([github.com/J2k-studio/jget](https://github.com/J2k-studio/jget), version 0.2.0): it downloads files (the name of the file is the last part of the address, `-o`, progress bar, `-q`), several index mirrors, several addresses for a library file. It is no longer in this repository or in the releases of the compiler (`examples/jget.jk`, `dist/jget` and its line in `install.sh` are gone); its tests are in its own repository and run from `run_all_tests.sh` when it is at `~/jget`.

## 0.9.181
* **The library is no longer inside the compiler** (owner, 2026-10-17: "the library inside the compiler should be a separate Lib, downloaded together with the compiler"). The compiler reads the folder `Library/` (`JCMP_LIB`, `Library` next to `jcmp`, `../Library/jcmp`, `../Library`); the two are a pair (`Library/VERSION` must be the version of the compiler). The compiler is 30% smaller to build (`jc_std.j` went from 6 700 lines to 236) and does not carry the text of the library. If the folder is missing the compiler says so and how to get it. `install.sh` and `jcmp -update` install both; `jcmp.tar.gz` holds `jcmp` and `Library`; `bin/Library` is the library of the committed `bin/jcmp` (stage 0 of the bootstrap).
* **`Dns` and `Http`** (new, in the `net` unit of the library): `Dns::lookup(name)` (address, `localhost`, the hosts files, then a name server over UDP: `J2K_DNS`, the resolv.conf files, the Android property `net.dns1`, else 1.1.1.1), `Http::get(url)` (http:// only: redirects, chunked answers, status errors). Test `t454_http` (a small server in a child process; no network needed).
* **`jget -h http://...` is fetched by `jget` itself** (no curl or wget needed); `https://` and other addresses still use curl / wget (TLS is not written yet).
* Test: the library folder (another version refused, a missing folder explained, `-showlib` writes the file).

## 0.9.180
* **`jget` is a fetch tool too, not only for libraries** (owner, 2026-10-17): `jget -h URL [-o FILE]` fetches the data at an address (to the screen or to a file; a bare `jget URL` does the same) with `curl` or `wget`. Libraries: `jget -li install NAME`, `jget -li uninstall NAME`, `jget -li list`, `jget -li installed` (the old words without `-li` still work).
* `jget -li install cpu` says that `cpu` (and the other libraries of the compiler) is inside the compiler and needs no install, instead of a 404; when the index cannot be fetched the message says that the project index is not published yet and how to set `JGET_INDEX`.
* Development notes and stray files (`plan-test.md`, `t391_net.jk`, `docs/roadmap-1.0.md`, `docs/error-messages-plan.md`) are no longer in the public branch (`.publish-ignore`).

## 0.9.179
* **The compiler is about 2 times faster** (the compiler compiling itself: 17.6 s to 9.2 s on the same machine in the same minute; the program that comes out is byte for byte the same). Found with a new sampling profiler (`tools/profile.py`, with the hidden option `-xmap FILE` that writes the address of every label):
  1. returning from an imported file or a generic instance scanned the whole text of the file below it to find its length (a quarter of the time): the length is now saved when the file is entered;
  2. `find_func` / `find_global` compared the name with every function and global (a quarter of the time): hash tables now;
  3. the register-web pass cleared 65 536 table entries for every function and every call (a tenth): only the entries that can be used.
* Hidden: `-xmap FILE`, `-xlex`.

## 0.9.178
* **`jget` version 0** (`examples/jget.jk`, built into the release as `jget`): `jget list | install NAME | remove NAME | installed`. A library is one source file; the index is a text file `NAME VERSION URL SHA256`; the download uses `curl`, the SHA-256 is checked before anything is installed (a wrong checksum installs nothing); names with `/` or `..` are refused. The library goes to `~/.j2k/Library` (`JGET_LIB`), where `#import <NAME>` looks. `install.sh` installs `jget` next to `jcmp`. The public index repository does not exist yet (open question): use `JGET_INDEX`.
* The message "library not found" says that `jget install NAME` fetches a library.
* Hidden: `-xtime` shows pass 1 and pass 2 separately.
* Test: `jget` (install, wrong checksum, bad name, remove, import) with a local index.

## 0.9.177
* **Cache of the back end (experimental, `-cache DIR`).** The functions that did not change are not compiled again by the back end (IR passes, registers, peephole): their final code is read from the folder DIR. The key of a function is a hash of its code (the numbers of the local labels renumbered), of everything it can call, of the options and of the version of the compiler. The program is **byte for byte the same** as a clean build (checked on 726 builds of all tests and examples, with an empty cache, a full cache and a cache made by other programs). The compiler compiling itself: 11.7 s clean, 7.9 s with a full cache (the front end, 70% of the rest, is the next step: interface files `.jh`). Off by default; the folder can be deleted at any time.
* **Two bugs fixed that the cache check found** (a function got another code depending on the functions compiled before it): the loop-invariant pass (`op_licm_run`) kept data of the earlier function, and the choice of the scratch registers x15 / x16 (`lw_tmp_i`) was never reset. Programs that were correct stay correct; some now use another scratch register. New check `-xrepeat` (hidden): the passes run twice on every function and must give the same IR.
* Hidden tools: `-xpre FILE`, `-xcachestat DIR`, `-xcachelist`, `-xcachecut`, `-xrepeat`; `tools/cachecheck.sh`. Design: `docs/design/16-separate-compilation.md` (stage A done).
* Gate: 520 tests pass in the three modes (default, `-noast`, library as files), `-cache` suite (only the checks of "lowered from the tree" messages differ, because a function from the cache is not lowered), 300 + 200 fuzz programs, `diffcheck` the same 2 differences.

## 0.9.176
* **The library as files, paired with the compiler.** The repository and every release now have a folder **`Library/`** (one file per unit: `core.j number.j text.j files.j system.j time.j data.j crypto.j net.j ...` and `VERSION`), made by `gen_std.sh` from `std/`. The compiler uses it when it finds it (`JCMP_LIB=DIR`, `Library` next to the compiler, `../Library/jcmp` next to it); otherwise the copy inside the compiler is used, so a single `jcmp` file still works alone. The version in `Library/VERSION` must be the version of the compiler, or the compiler stops and says what to do. The assembler text of a program is the same with both.
* **`jcmp -update [version]`** replaces the compiler and its library together (as a pair) with the latest release (or the given version) through the install script; the old program is replaced by a rename, so it works while `jcmp` itself is running.
* `install.sh --with-lib` / `--libdir DIR`; releases contain `jcmp-library.tar.gz` and the folder `Library/` in the big archive.
* Other libraries are also searched in `~/.j2k/Library` and the `Library` folder next to the compiler (was `lib`).
* New document `docs/design/16-separate-compilation.md` (research and the middle way; nothing locked).
* Gate: 519 tests pass; the whole suite also passes with the library read from files.

## 0.9.175
* **Network objects:** `Listener::on(port)` (`port()`, `accept()`, `close()`) and `Connection::to(ip, port)` (`receive()`, `receive_max(n)`, `send(text)`, `close()`). Nothing closes by itself: the owner calls `close()` (0, or the number of the system error). The old `tcp.xxx` functions stay. (docs/syntax-design.md 79.1, 79.2)
* **`jcmp -showlib NAME`** writes the source of a library that is inside the compiler (`net`, `text`, `math`, ...). The libraries are part of the program `jcmp`, which is why an unpacked release has no library folder (docs/roadmap-1.0.md).
* AST: methods of structs that give a String, `a.len` of tables, `split`, tables of 2-3 dimensions, bool arrays; 1960 of 2112 corpus functions (92.8%).
* New documents: `docs/roadmap-1.0.md` (what 1.0.0.0 is and its checklist), `docs/design/15-arm32.md` (the phone runs 32-bit ARM programs; the plan).
* Gate: 518 tests pass (default and `-noast`), 300 fuzz programs, `diffcheck` the same 2 differences. Tests: `t453_net_objects`, `-showlib`.

## 0.9.174
* **AST A6:** tables of two and three dimensions (local and global: `grid[i][j]`, `cube[i][j][k]`), `a.len` of fixed arrays (the first dimension for a table), `text.split(sep)`, functions that return a `char` or a `char^`, and the methods of structs that give a String list are made from the tree. 1942 of 2099 corpus functions (92.5%).
* Fix (inside the tree lowering): a call of a runtime routine with three or more arguments could pass a stale register as the third one (`gl_rt2`).
* Gate: 515 tests pass (default and `-noast`), 300 fuzz programs, `diffcheck` the same 2 differences. Tests: `t451_ast_tables`, `t452_ast_split`.

## 0.9.173
* **AST A6:** `for x in things { }` (arrays of numbers, pointers and Strings, the chars of a String, fixed arrays, lists that a call made), `move(p)`, `alloc[...]` / `free[...]` / `grow[...]` / `arr[n]` (the tree now reads the parser's own rewriting), `sizeof(expression)`, pointers to `void`, casts of a pointer to a number, the call `alloc(n)` whose result is not used, String methods on a new String (`(a + b).trim()`), `c()` and `replace`, methods of arrays of numbers (`sort` `remove` `insert` `contains` `index_of`), methods of structs that give a list, arrays of `bool` (local, global, parameter), `cout` of a global array of chars. 1908 of 2088 corpus functions (91%).
* `-ast2` names the smallest part of a statement that the tree lowering does not take (`culprit:`).
* Gate: 511 tests pass (default and `-noast`), 300 fuzz programs, `diffcheck` the same 2 differences. Tests: `t447` .. `t450`.

## 0.9.172
* **AST A6:** `argc()` and `arg(i)`, `str(x)` (a whole number, a char, a double or a String: a new String), and `switch` on the result of a call (`switch Num::parse_int(text) { ... }`) are made from the tree. 1855 of 2063 corpus functions (90%).
* Gate: 503 tests pass (default and `-noast`), 300 fuzz programs, `diffcheck` the same 2 differences. Tests: `t445_ast_args`, `t446_ast_str`.

## 0.9.171
* **AST A6:** structs that have `init()` (a variable, and every element of an array of them, gets it from the tree), **operators of structs** (`a + b`, `a - b`, `a * 2.0`, `2.0 * a`, `a == b`, `a != b`, `-a`, `a += b`: method calls `add` `sub` `mul` `div` `eq` `neg`), a method whose object is the result of another call (`(a + b).dot(c)`), and a field of such a result are made from the tree. 1837 of 2058 corpus functions (89%).
* Gate: 499 tests pass (default and `-noast`), 300 fuzz programs, `diffcheck` the same 2 differences.

## 0.9.170
* **Short names for seven more modules:** `csv` (`split` `quote` `join`), `toml` (`get` `get_or` `get_int` `get_bool` `get_double`), `regex` (`find` `text` `matches`), `hash` (`sha256` `sha256_file`), `num` (`parse_int` `parse_double`), `hex` and `base64` (`encode` `decode`); throwing, `try_` for a `Result`. All fifteen modules with a short form are listed in `docs/STDLIB.md` ("Short names").
* The short names of a unit live in one struct (`__Files`, `__System`, `__TimeM`, `__Data`, `__Text`): a program may have 256 structs at most, and a struct per module would have taken room from the programs. The compiler adds the prefix (`fs_read`) itself.
* Gate: 498 tests pass (default and `-noast`), 300 fuzz programs, `diffcheck` the same 2 differences; 1817 of 2054 corpus functions from the tree. Test: `t443_modules_rest`.

## 0.9.169
* **Big doubles:** a `double` of 2^64 or more is written as `1.901476e+30` (it was the word `big`); `inf` and `nan` as before. A float literal may have an exponent up to e308 (`1.0e300`, was e22) and a long whole part (`12345678901234567890.0`) or fraction (`3.14159265358979323846`): digits beyond 18 are not kept (a double has about 16).
* Gate: 497 tests pass (default and `-noast`), 300 fuzz programs, `diffcheck` the same 2 differences. Test: `t442_big_doubles`.

## 0.9.168
* **Short names for nine modules (docs/syntax-design.md 75, 77):** with `using Fs;` (or the full name `Fs::fs.read(p)`): `fs.read`, `fs.lines`, `fs.write`, `fs.append`, `fs.exists`, `fs.size`, `fs.remove`, `fs.rename`; `dir.make`, `dir.make_all`, `dir.remove`, `dir.list`, `dir.current`, `dir.exists`; `path.join`, `path.name`, `path.parent`, `path.ext`, `path.stem`; `json.parse`, `json.quote`; `env.get`, `env.get_or`, `env.args`; `proc.run`, `proc.output`; `term.cols`; `time.now_ms`, `time.sleep_ms`; `random.range` ... A failure is **thrown** as a text (`try { } catch (e) { }`); `try_name(...)` returns the `Result`. The long names (`Fs::read_text`, ...) keep working. New: `Result::take()` and `Error::raise(text)`.
* **`nl`** is a new line without a backslash: `cout << x << nl;` (`"\n"` still works).
* **Fix: a dynamic array returned from a name that does not own it** (a name taken out of a data enum, a borrowed parameter) is returned as a copy. `Result<String[], Error>.unwrap()` freed the same array twice.
* Gate: 496 tests pass (default and `-noast`), 300 fuzz programs, `diffcheck` the same 2 differences; 1790 of 2024 corpus functions from the tree. Tests: `t439_nl`, `t440_fs_module`, `t441_modules_misc`.

## 0.9.167
* **All the mistakes of a file are shown, not only the first one.** After an error the compiler skips to the end of the statement (or the item) and goes on reading; at most 20 errors, then `too many errors`. `N errors generated.` closes the list. (`die_end` throws to `recover_statement` / `parse_program` in passes 1 and 2.)
* **Clearer messages for common slips:** a statement outside a function (`while`, `if`, `cout`, `x = 5;` at the top of the file) says `a statement cannot be written here, outside a function` with the fix; `int main {` says the ( ) are missing and still reads the body; `while x = 2 {` says that = stores and == compares; the error about a file that cannot be read no longer starts with `:0:0:`.
* **New warning `-Wslash-n`:** a text that ends with `/n` (slash, letter n) is almost always a mistake for `\n`.
* Gate: 493 tests pass (default and `-noast`), 300 fuzz programs, `diffcheck` the same 2 differences. Tests: `t437_fail_many_errors`, `t438_warn_slash_n`.

## 0.9.166
* **Library names have three layers (docs/syntax-design.md 77):** `Net::tcp.listen(8080)` is the full name; `using Net;` opens the modules of `Net` so that `tcp.listen(8080)` works; `using Net::tcp.listen;` opens only that function. The syntax tree reads all three forms too.
* **A module that is not open is an error that says how to open it:** `unknown name 'tcp' (the module is not open)` + `help: write Net::tcp.listen(...), or add using Net; (or using Net::tcp.listen;)`. This replaces the automatic `module.function` of 0.9.164 (which was never documented; `tcp.listen` now needs `using Net;`).
* Modules known so far: `fs`, `dir` (Fs), `path`, `json`, `tcp` (Net), `env`, `proc`, `term`, `time`, `random` (Time), `csv`, `toml`, `regex`, `fmt`, `math`, `str`, `log`, `date`, `num`, `arena`; the short function names are added module by module in the next releases (the old names keep working).
* Gate: 491 tests pass (default and `-noast`), 300 fuzz programs, `diffcheck` the same 2 differences; 1746 of 1972 corpus functions come from the tree. Tests: `t435_names_layers`, `t436` (closed module), `t434_tcp_module` uses `using Net;`.

## 0.9.165
* **Keyboard input errors say what is wrong:** `cin >> x` with a wrong word throws `invalid input: a whole number was expected, but found 'n'` (was `invalid input`); a number followed by letters says where the number should have ended; the end of the input says what was expected.  The wrong word stays in the input, as before (a program that catches the error skips it with `cin >> word;`).
* (The source of 0.9.164 on `main` already held this change by mistake while its binary did not; 0.9.165 makes them agree. A release now waits until nothing in the repository is edited.)
* Gate: 489 tests pass (default and `-noast`), 300 fuzz programs, `diffcheck` the same 2 differences.

## 0.9.164
* **`module.function(...)` for every library:** the lower-case name of a module (the struct with a capital letter) and a dot reach its static functions: `fs.read_text(p)`, `json.parse(t)`, `math.sqrt(x)`, `path.join(a, b)`. `Struct::function` and `using` keep working. A variable, a global, a function or an enum of the same name wins. (docs/syntax-design.md 75)
* **New module `tcp`** (struct `Tcp` in `<net>`): `tcp.listen(8080)`, `tcp.accept(l)`, `tcp.connect(ip, port)`, `tcp.recv(c)`, `tcp.send(c, text)`, `tcp.close(c)`. An error is thrown as a text (`try { } catch (e) { }`); `tcp.try_listen` ... return a `Result` for `?`. The old `Net::` functions stay.
* AST: the same dot form is read by the syntax tree; a text literal as `char^`, `syscall`, `__hash`, `__panic`, array parameters, unsized char arrays and the constructors of Result / Option are made from the tree (1733 of 1959 corpus functions).
* Gate: 489 tests pass (default and `-noast`), 300 fuzz programs, `diffcheck` the same 2 differences. Tests: `t434_tcp_module`.

## 0.9.163
* **Fix (Android / Termux): `Net::accept` made the system call `accept` (202), which the filter of Android kills with "Bad system call"; it uses `accept4` (242) now.** A program that listened and accepted (a web server) died at the first connection. `send` / `recv` / `accept` also try again when a signal interrupts them.
* **`using net;`** (also `using fs;` ...): the lower-case name of a module makes its functions plain names (`send(c, "hi")` instead of `Net::send`). A call used as a statement can be followed by `.method()` (`pair(@p).unwrap();`).
* **Error messages say why:** an unreadable source file says if there is no file with that name, no permission, or a folder, offers a file of almost the same name and names the folder searched; no more `:0:0:` in front. The errors of `Fs` and `Net` carry the reason in words (`cannot open x: there is no file or folder with this name (error 2)`) from one table (`Error::from_errno`).
* The runtime `std/prelude.j` is split into `rt_heap`, `rt_hw`, `rt_mem`, `rt_arr`, `rt_str`, `rt_in`, `rt_mt` (the generated code is the same); plan in `docs/design/14-modules.md`.
* Gate: 488 tests pass. Tests: `t432` (unreadable file), `t433_using_module`.

## 0.9.162
* **AST A6:** `__hash(x)`, `char s[] = "text"`, `0` as a null pointer, `__panic("text")`, and the assignment of a value that frees itself (the old content is freed, the new one moved in: the constructors `Result::Ok` / `Err` and `Option::Some`) are made from the tree.
* Fix: a struct that owns memory, taken out of a data enum in `unwrap`, stays on the text path (found by `diffcheck`; test `t430_unwrap_struct`). A function whose result is a struct, a String or an array only takes a `return` of a value of that kind.
* Fix: the help line "the methods of 'X' are: ..." printed empty names.
* Gate: 486 tests pass (default and `-noast`), 300 fuzz programs, `diffcheck` the same 2 differences. 1702 of 1927 corpus functions come from the tree.
* Tests: `t429_ast_hash`, `t430_unwrap_struct`, `t431_ast_result_new`.

## 0.9.161
* **AST A6:** array parameters (`int a[]`, `P ps[]`, `char t[]`), the arguments that are arrays or texts (address + number of elements), `a.len` on them, and `char w[16] = "text"` with `cout << w` are made from the tree.
* **New warning `-Woldlen`:** `name__len` is the old way to read the length of an array parameter; use `name.len`. The old name still works.
* Gate: 481 tests pass (default and `-noast`), 300 fuzz programs, `diffcheck` the same 2 differences. 1549 of 1846 corpus functions come from the tree.
* Tests: `t426_ast_chararray`, `t427_ast_arrparam`, `t428_warn_oldlen`.

## 0.9.160
* **AST A6:** `syscall(n, ...)` and a text literal where a `char^` is wanted (`char^ p = "abc"`, `f("text")`) are made from the tree.
* Fix: a `main` that contains a system call was cut at the first `svc` by the lifter and the register pass; its end is `mov x8, 94` + `svc 0` now.
* Gate: 476 tests pass (default and `-noast`), 300 fuzz programs, `diffcheck` the same 2 differences. 1508 of 1823 corpus functions come from the tree.
* Tests: `t424_ast_textptr`, `t425_ast_syscall`.

## 0.9.159
* **AST A6:** `switch` over data enums (`Option::Some(v): ...`) and structs with `free(self)` by value (moved into a copy, the source emptied) are made from the tree.
* Error messages: `help:` lines for ~60 common errors.
* Gate: 472 tests pass, 300 fuzz programs, `diffcheck` the same 2 differences. 1496 of 1814 corpus functions come from the tree.
* Tests: `t422_ast_dataenum`, `t423_ast_freestruct`.

## 0.9.158
* **AST A6: `try` / `catch` / `throw` from the tree** (the 120-byte snapshot of `x19` .. `x25` and `d8` .. `d15`, `j2k_try_enter`, the reload in the catch; `break` / `continue` / `return` inside a `try` leave the tries first). The name in `catch (e)` is a `char^` in the tree now (it was typed like a String), so `cout << e` prints a text.
* **Dynamic arrays of pointers and of enum members** (`Node^[] list = arr(2);`, `list.push(p)` moves an owner into the array, `list[i]^.v`), **arrays that are returned and passed on** (`int[] f()`, `return a;`, `int[] b = f();`), **`a == null` / `a != null`**, `a = null`.
* **Arrays of Strings** (`String[]`): `push`, `pop`, `insert`, `remove`, `clear`, `sort`, `contains`, `index_of`, `join`, `resize`, `free`, `len`, `names[i]` as a String place (read, `=`, `+=`, a method).
* Statement tags: a variable that the parser made null (its memory moved) is looked at only when it is the value of the statement being lowered (a push no longer takes the null of the next statement).
* `-ast2` prints the first statement or condition that the lowering does not take (`stmt: ...` / `cond: ...`), in the syntax of the tree.
* `tools/fuzz_str.py` uses an array of Strings too (270 more programs, 0 differences).
* The gate: 468 tests pass with the default and `-noast`, 300 fuzz programs, `diffcheck` the same 2 differences. 1367 of 1743 functions of the corpus are built from the tree.
* Tests: `t420_ast_try` (6), `t421_ast_arrays` (9).

## 0.9.157
* **`main` is made from the syntax tree too** (hidden `-noastmain` goes back). The reason it was off in 0.9.156 was the layout of blocks, not the register pass: the text path writes a loop as test, body (falls through), jump back; the tree wrote test, exit, ... and the body at the end of the function, so the live range of a variable of the loop spanned everything in between and the variables of the later loops found no register. **The layout puts the side of a branch that leads back to the test (the body of a loop) next to the test now**, for all code (the benchmarks `arrays`, `strings`, `mandel`, `sha256` of the tree are at the speed of the text path again).
* `-rgdbg` (hidden): what the register pass thinks of every slot of `main` (state, uses, weight).
* The gate: 464 tests pass with the default and with `-noast`, 300 fuzz programs, `diffcheck` the same 2 differences, benchmarks equal within the noise of the phone. 1227 of 1671 functions of the corpus are built from the tree (the mains count now).
* Counts of the lowering tests (`t405` .. `t419`) are one more each (the `main` of the test).

## 0.9.156
* **Vectoriser: one pointer for all arrays that a loop walks together.** A vector loop used one pointer (a cell of the frame, loaded at every access) for each array; now the arrays of the same base whose offsets are equal modulo 16 and within 60000 bytes share one pointer, and the distance between the arrays goes into the offset of each `ldr q` / `str q`. `c[i] = a[i] + b[i] * k` was 3 pointers and 3 steps for each turn: now 1 and 1. The `arrays` benchmark (an `axpy`, a copy and a sum of 2048 elements, 60000 times) is 187 -> 139 ms.
* `main` made from the tree is behind the hidden switch `-astmain` (it works and passes the tests, but the register pass gives the variables of `main` to other slots than the text path does and the `arrays` benchmark was 172 -> 210 ms, `strings` 72 -> 81 ms); every other function is made from the tree by default as before.
* The gate: 464 tests pass with the default and `-noast`, 300 fuzz programs, `diffcheck` the same 2 differences.

## 0.9.155
* **AST A6, ownership layer 4: Strings and dynamic arrays in struct fields, in globals and through pointers.** `r^.name`, `s.items`, `gname`, `grec.name` as the receiver of every String / dynamic array operation, as the target of `=`, `+=`, `push`, `free()`, as an argument, as the base of `[i]` and `.len`; `d = arr(n)` and `d = other` on a place; a local struct with a String or an array in it starts as zeros (like the text path); `s.free()` on a String. A place may be a chain of fields, derefs and indexes that has no call in it (it is worked out twice).
* `tools/fuzz_str.py` also uses a struct with two Strings (local and global) and a global String: 150 more programs, 0 differences between the tree and `-noast`.
* The gate: 464 tests pass with the default and `-noast`, 300 fuzz programs, `diffcheck` the same 2 differences, speed equal. 1041 of 1483 functions of the corpus are built from the tree.
* Test: `t419_ast_fields` (3 functions).

## 0.9.154
* **AST A6, ownership layer 3: Strings from the tree.** String variables and parameters (borrowed), `String s;` / `= "text"` / `= other` (a copy) / `= a + b` (taken over), `s = ...` (the old content goes), `s += String | text | char`, `a + b` and `+` chains (a new String is a temporary owner that is freed at the end of the statement, or before the jump of an `if` / `while` condition), `== != < <= > >=`, `s.len`, `s.cap`, `s[i]`, `cout << s`, `push` / `pop` / `clear` / `append`, `find` / `contains` / `starts_with` / `ends_with` / `count` / `to_int` / `to_double`, `slice` / `trim` / `upper` / `lower` / `repeat`, a text given to a String parameter (a temporary String is made), functions that return a String (an owner or a temporary moves out, anything else is copied), calls used as statements. The text parser records its decisions (temporaries added, the places where they are freed, what was moved) and the tree follows them; any difference stops the tree for that function.
* `tools/fuzz_str.py`: random String programs compiled both ways must do the same (100 programs, 0 differences).
* The gate: 462 tests pass with the default and with `-noast`, 300 fuzz programs, `diffcheck` the same 2 differences, speed equal. 964 of 1443 functions of the corpus are built from the tree.
* Tests: `t417_ast_string` (3 functions), `t418_ast_string2` (7).

## 0.9.153
* **AST A6, ownership layer 2: dynamic arrays of numbers from the tree.** `T[] a = arr(n);` (also `T[] a;` and `T[] b = a;`), `a.len`, `a.cap`, `a[i]` (with the null check of the header), assignment and op-assignment on elements, `a.push(v)`, `a.pop()`, `a.resize(n)`, `a.clear()`, `a.free()`, passing an array to a function (`int[] a` parameters borrow), for `int`, `i8`, `i32`, `char` and `double` elements. The owner records and the frees at the end of blocks come from the parser's events (layer 1). A `-d` build, an array of structs / Strings / pointers, assigning to an array variable, `sort` / `insert` / `index_of` and the other list functions stay on the text path.
* The gate: 458 tests pass with the default and `-noast`, 300 more fuzz programs, `diffcheck` the same 2 differences, speed equal. 926 of 1421 functions of the corpus are built from the tree.
* Test: `t416_ast_dyn` (3 functions).

## 0.9.152
* **AST A6, ownership layer 1: memory that frees itself (`alloc`, `free`, owners of structs that free themselves) from the tree.** The text parser still decides what is owned and where it is freed; it now records its decisions as a list of events per function (an owner was added, a place where owners are freed: end of a block, `return`, `break`, `continue`, end of the function; a variable became null because it was freed or moved). The tree makes the same record of the cleanup chain (`[x27 + 784]`), the same frees and the same nulls from that list, and **refuses the function when the list does not match exactly what the tree did** (any event left over, any place that was not met): the text path then makes it, as before. Covered: `T^ p = (T^)alloc(n)`, `free(p)`, `Mem::free(p)`, `return p` (the owner is null first), storing an owner into a field / element (it becomes null), owners freed at the end of blocks and loops, structs with `free(self)` as variables and by-value parameters. `-d` builds keep the text path for functions that own memory (the line of every allocation).
* The frame offsets of the 32-byte cleanup records come from the parser's list and are checked against it.
* `-ast2` also prints the events (`own FUNCTION: type a b c d`).
* The gate: 456 tests pass with the default and with `-noast`, 300 more fuzz programs, `diffcheck` the same 2 differences as before, speed equal. 909 of 1411 functions of the corpus are built from the tree.
* Test: `t415_ast_own` (4 functions: lists, nested blocks, `break` / `continue` / `return` with owners).

## 0.9.151
* **AST A1b, seventh part: `switch`, `sizeof(Type)`, `Bit::clz / ctz / popcount / bswap / rotl / rotr` and `__fsqrt / __ffloor / __fceil / __ftrunc` from the tree.** A `switch` on a whole number, a `char` or an enum with constant patterns (`1, 2:`, `-5:`, `'a':`, `Kind::Plus:`) and `_`: the tests in order, then the bodies; the default runs when nothing matched wherever it is written; `break` / `continue` inside go to the loop around the switch. `sizeof(int)`, `sizeof(P)`, `sizeof(int^)` are numbers in the tree. The functions of `Bit` are the one instruction (`clz`, `rbit` + `clz`, `popcnt`, `rev`, `ror`) and the four functions of the double unit are `fsqrt`, `frintm`, `frintp`, `frintz`, as in the text path. 900 of 1404 functions of the corpus are built from the tree (873 of 1387 in 0.9.150).
* The gate: 454 tests pass with the default and with `-noast`, 300 more fuzz programs, `diffcheck` (`-noast`, `-noir`, `-noinl`) the same differences as before (an out of range read in `t154_bounds` that depends on what is in the frame), speed equal.
* Test: `t414_ast_switch` (7 functions).

## 0.9.150
* **The tree is the default path (A6, first step): the functions of the subset are built from the syntax tree without any switch.** `-noast` (hidden) makes every function from its text as before; `-ast` is accepted and does nothing. The functions that the tree does not lower yet (Strings and dynamic arrays, `alloc` / `free` / `arr`, `switch`, `try`, lambdas, `float`, structs that free themselves) are still made from the text, one function at a time, and the frame check keeps the two paths consistent. The compiler built with the tree path is byte-identical when it compiles itself again (fixed point). Compile time of the compiler: 6.5 s -> 7.1 s (the tree is read for every function); the program is 0.9 % smaller.
* **Lists of values from the tree:** `int a[4] = {1, 2, 3};` (the rest is 0), `int b[] = {..}`, `double`, `char`, `i32` arrays, structs `P p = {7, 8};`, nested structs, arrays inside structs.
* `-ast2` names the first builtin that keeps a function on the text path (`kind 35 arr`).
* The gate: 452 tests pass with the default and with `-noast`, 300 more fuzz programs, `diffcheck` with the default as the base; `tools/diffcheck.sh` has `-noast` among its variants now. Speed equal to the text path.
* Test: `t413_ast_list` (2 functions).

## 0.9.149
* **AST A1b, sixth part: `cout` in the lowering from the tree** (`-ast`): texts, whole numbers, `char`, `bool`, enum values, doubles, expressions; one value alone ends the line, as the text path does. The literals are the ones the text path placed in the data area (the compiler keeps a list per function and the tree finds its literal there; nothing is placed twice). A call to a function that returns a pointer can start a pointer variable (`P^ r = pick(@a, @b, 0);`). 847 of 1385 functions of the corpus are built from the tree (835 of 1373 before the count of this release's tool; 727 in 0.9.148).
* The text of a character literal is a `char` in the tree now (`cout << 'z'` prints `z`; it was typed as a number).
* **The buffer of the compiler for the assembly text is 16 MB** (it was 8 MB): the compiler is close to 8 MB while it works (the final file is 5.5 MB) and one more function made it stop with `output too large`.
* The gate: all 449 tests pass with `-ast`, `diffcheck -ast` 172 builds 0 differences, 300 more fuzz programs (their `main` is built from the tree), speed equal to the text path.
* Test: `t412_ast_cout` (6 functions from the tree).

## 0.9.148
* **AST A1b, fifth part: structs, enums and methods in the lowering from the tree** (`-ast`): fields of structs (`s.x`, `p^.x`, `a[i].x`, `s.inner.x`, `s.arr[i]`; locals, globals and pointers), nested structs, arrays of structs (locals, globals, `P^` indexed), `@s`, `@s.x`, `@a[i]`, op-assignment and `++` on fields, bool / `char` / `i32` / `double` / pointer fields with their own width; structs **by value**: parameters (the callee copies the struct that came by address, as the text path does), results (the address of a hidden slot goes in the first register), `a = b`, `T c = f(x)`, `return v`, a struct as an argument, results of calls as arguments (`dot(mk(1, 2), twice(mk(3, 4)))`), methods that take or give structs; methods (`s.add(v)`, `p^.mean()`); members of plain enums (`Color::Red`, `using enum`) as values, enum variables, parameters, results, fields and arrays. The hidden slots of results of calls get the offsets that the parser gives them (checked by the frame hint, as before). 727 functions of the corpus are built from the tree (465 before; 1367 functions in all).
* Fixed in the tree (not visible in programs, found while lowering): `u8` / `u32` / `u64` locals were typed like members of an enum, and a variable of the first enums (type ids 3, 4, 7, 8) was typed like `bool` / `i32` / `double` / `int`; arrays of enums have 8-byte elements in the tree now, as in the text path.
* `-ast2` says why a function stays on the text path (`astlow: NAME rejected: ...`).
* The gate: all 448 tests pass with `-ast`, `diffcheck -ast` 171 builds 0 differences (and `-ast -d` the same 5 differences as plain `-d`), 300 more fuzz programs (struct by value is lowered there), speed equal to the text path on `vec3`, `nbody`, `hashmap`, `qsort`, `sha256`, `strings`, `matmul`, `mandel`; a loop over an array of particles is 56 -> 39 ms from the tree.
* Tests: `t409_ast_struct` (9 functions), `t410_ast_enum` (6), `t411_ast_byvalue` (13).

## 0.9.147
* **AST A1b, fourth part: `char`, `i8` and `i32` in the lowering from the tree** (`-ast`): narrow locals, parameters, globals, fixed arrays (`char b[12];` takes 12 bytes in the frame), `char^` / `i32^` pointers, elements and `p^` read with their own width (`ldrb`, `ldrsb`, `ldrsw`) and written with a store of that width, a store into a narrow variable and a cast `(char)x` wrap the value. 465 functions of the corpus are built from the tree (426 before).
* The gate: all 442 tests pass with `-ast`, `diffcheck -ast` 168 builds 0 differences, 200 more fuzz programs, speed equal to the text path.
* Test: `t408_ast_narrow` (5 functions from the tree).

## 0.9.146
* **AST A1b, third part: pointers and arrays of whole numbers and doubles in the lowering from the tree** (`-ast`): `int^` / `double^` parameters, locals and globals, fixed one-dimensional arrays (`int a[10];`, locals and globals), `a[i]`, `p[i]`, `p^`, `@x`, `@a[i]`, assignment and op-assignment through them (`a[i] += v`, `p^ = v`, `a[i]++`), pointer comparison with `==` / `!=`, and a call of a `void` function as a statement. The address of an element with a number as index is a base register and an offset (no arithmetic); a global array is `add x0, x28, i, lsl #3` and the offset of the array goes into the load, as the text path does. The left operand of a binary operator waits in a register (v9 ..) when the right one has no call, a number or a variable goes straight to the second operand; before this a cell of the frame was used, and the inliner kept the cells (`rotr` of `sha256` was not inlined as a rotation: 80 -> 143 ms). The functions that the text path turns into instructions (`Bit::`, `Cpu::`, `Cache::`, `Atomic::`, `Mem::barrier*`) and `-d` builds (bounds checks) stay on the text path. 426 functions of the corpus are built from the tree (289 before), 2 are refused by the frame check.
* The gate: all 440 tests pass with `-ast` on, `diffcheck` with `-ast` and `-ast -d` (the `-d` tests that must stop do the same as `-d` alone), 600 fuzz programs with `-ast`; speed equal to the text path on `sha256`, `qsort`, `hashmap`, `arrays`, `fib`, `gcd` (the other benchmarks give the same program, byte for byte).
* `tools/ast_lower_corpus.sh`: how many functions of the corpus come from the tree.
* Test: `t407_ast_pointer` (10 functions from the tree: sums, a bubble sort through `@p[j]`, doubles in arrays, global arrays and pointers).

## 0.9.145
* **AST A1b, second part: `double` in the lowering from the tree** (`-ast`): `double` parameters, locals, globals, results, literals (`float_literal_bits` is shared with the text path), `+ - * /`, comparisons (also a whole number against a double), casts `(double)` / `(int)`, op-assignments, calls with double arguments (the 64 bits go in the whole number registers, as the text path does). The left operand of a binary operator waits in a double register (d24 .. d29) while the right one is worked out; only an expression that has a call in it uses the stack. 289 functions of the corpus are built from the tree now (200 before). A function with a pinned variable is refused by the frame check, as it must.
* The gate (the same as for 0.9.144): all 438 tests pass with `-ast` on, `diffcheck` 166 programs 0 differences, 250 fuzz programs with `-ast`. Speed of double code from the tree is that of the text path (49 -> 53 ms of a loop of Mandelbrot and Newton: the noise of the phone).
* Test: `t406_ast_double` (6 functions from the tree, checked against Python).

## 0.9.144
* **AST A1b, first part: a function body can be built straight from the tree** (hidden switch `-ast`; `-ast2` also says which functions were built from the tree). The functions that use only `int` / `bool` parameters, locals and globals, arithmetic and comparisons, `&& || !`, `if` / `while` / `for a..b`, `break`, `continue`, `return` and calls of such functions get their IR from the tree (`jcmp/jc_astlow.j`: `ast_lower`); every other function is lifted from its text as before. Division and remainder by a constant use the magic number (shared with the text path: `div_magic`), by a variable they stop for 0 unless the variable was tested against 0 by the loop or `if` that holds the division. The frame that the tree computes (offsets of the parameters and locals, the hidden bound of a `for`) is compared with the hint line of the text parser, and the text path is used when they differ.
* The gate: all 436 tests pass with `-ast` on (every test built both ways), `tools/diffcheck.sh` has `-ast` among its variants (164 programs, 0 differences), 150 fuzz programs with `-ast`. Speed: `fib` 72 -> 74 ms, `gcd` 276 -> 287 ms (the same code; noise of the phone).
* Bugs of the tree probe found by running it on real builds (it only ran with `-xast` before): `#multithread` and `#pragma read` were left switched on after the probe read ahead; `a[lo..hi]` is rewritten to `span(a, lo, hi)` in the buffer while it is read, and the probe put the old length back (the file seemed to end early). The numbers of the locals are those of the body now.
* Test: `t405_ast_lower` (7 functions from the tree; checked against Python).

## 0.9.143
* **`#define` is right now** (the owner: "fix define"): a text that is an arithmetic expression of several tokens is kept in parentheses, so `#define N 2+3` and `N * 2` give 10, not 8. A text that is not an expression (a type, an argument list, a statement, an assignment, a string, a keyword statement) is substituted as written, as before.
* **An array size may be a constant expression**: `int a[N * 2 + 1];`, `char b[1 << 8];` (numbers, `( )`, unary `-` and `~`, `* / % + - << >> & xor |`; a division by zero is an error). Before, only a single number was accepted.
* **AST A2 (the tree resolves what it held without understanding)**, measured with the new `tools/ast_corpus.sh` on the 1054 bodies of the tests, the benchmarks and the examples: nodes of unknown type 762 -> 38, names kept by their text 259 -> 0 unresolved (each is classified: a member of an enum / of a data enum / made visible by `using enum` / a function used as a value / a library name / a device), every body is in the subset (1054 of 1054; before: two bodies of `Option` / `Result` with `self^`). Element types of dynamic arrays are kept (`v[i]`, `pop`, `get` give the element), the results of the methods of String and arrays have types (void is kind 7), `alloc[... int^ p]` declares its pointer, `using enum` is read by the tree, lambdas and `using` have their own node kinds. `-xast2` lists every node the tree does not understand.
* Tests: `t403_define_expr`, `t404_ast_resolve` (with `t404_ast_resolve.ast`: nothing left unresolved).

## 0.9.142
* **A local `double` is no longer moved through a whole number register** (`op_fslots` in `jcmp/jc_opt.j`). The front end keeps a double in an 8-byte slot with `fmov x0, d0 / str x0, [slot]` and `ldr x0, [slot] / fmov d0, x0`; when the slot became a register the two moves between the register files stayed in the middle of the chain of a loop that carries `x` and `y` (3 - 5 cycles each). A slot whose stores all put in the result of an `f2bits` (or a constant, or a load of another such slot) and whose loads are read by `bits2f` only is a double slot now: its stores and loads work on double registers (`str d`, `ldr d`), and the register pass (`jc_regs.j`) understands them (`rg_isd`).
* **The copy of a double that waits in another register is forwarded** (`pt_fwd_copy`): `fmov d25, d9 / fmul d16, d25, d25` becomes `fmul d16, d9, d9`; every read of the copy up to the next label, jump or call reads the original, and the copy goes when it is not needed afterwards.
* `mandel` 45 -> 40 ms, `matmul` 39 -> 36 ms; `nbody` and `vec3` unchanged.
* Test: `t402_double_slots` (checked against Python; the same output with `-irclr 32`, `-noir`, `-noregs`).

## 0.9.141
* **What does not change from turn to turn is made once, in front of the vector loop** (`vz_licm` in `jcmp/jc_opt.j`): the body of a vector loop reused the registers of the scalar body, so the general LICM could not move anything out of it, and the broadcast of `k`, the float `2.0` and the load of a parameter were done again in every chunk. The body is renamed (a new name at every write), the instructions that read only registers that the body does not write are moved into a block that runs once, and the same value computed in two chunks is made once. `widths` 185 -> 101 ms.
* **Four chunks of 16 bytes in a turn** (two for `char`, so that short arrays still get a vector loop), and **a partial sum of its own for each chunk** (the four additions of a turn do not wait for each other). `arrays` 248 -> 190 ms.
* `bootstrap.sh`: the tests `t4xx` are not compared with the frozen seed (it has no `float`).
* Test: `t401_vectorize_carry` (a dependence between two elements of one turn: `p[i + 2] = p[i] + 1`, sums, every length).

## 0.9.140
* **The vector loops understand elements of 4 bytes (`float`, `i32`) and 1 byte (`char`)**, and whole number arithmetic on them: `fb[i] = fa[i] * k + 2.0;`, `ib[i] = ia[i] + c;`, `cb[i] = ca[i] xor c;`, also `- * & | xor` and `<<` by a number (the lanes keep the low bytes of the result, which is all that a store keeps). A turn handles 2 x 16 bytes: 4 / 8 / 32 elements; the odd tail runs in the scalar loop. `tools/bench/widths.jk`: 1075 -> 185 ms (clang -O2: 80 ms).
* **A number written in the body of a vector loop is no longer a reason to stay scalar** (`a[i] * 2.0`, `p[i] + 3`): the address of the left side of an assignment was kept in a temporary cell below the frame while the right side was computed; the pass that forwards a stored value to its load did not touch such a cell unless it was written again. Now a temporary cell that exactly one load reads is forwarded (`cf_nloads` in `op_cell_fwd`). This also removes a store and a load in other scalar code.
* NEON in the assembler: `add sub mul` with `.16b`, `and orr eor` on vectors, `ushl`, `dup vD.16b, wN` (checked against llvm-mc: `test/asm_check_neon.txt`).
* Tests: `t399_vectorize_const`, `t400_vectorize_widths` (the same result with the vectoriser off and with `-noir`, for every length 0 .. 70).

## 0.9.139
* **More messages say what was found and how to go on.** "an expression was expected, but found ';'", "a type was expected, but found ...", "a statement was expected, but found ...", "the name of the function was expected, but found the number 5" (a number is named as a number, not by an old word), each with a `help:` line. `unknown escape sequence` names the character and lists the known ones; `^` on a value that is not a pointer, `.len` on a value without a length and an array argument that is not an array explain the rule. (`write_found` / `die_found` in `jcmp/jc_lex.j`.)
* Tests: `t394` .. `t398`.

## 0.9.138
* **A program that uses `try`, `throw` or `cin` has its variables in registers again** (the biggest speed gain of the standard library: 25 - 45 %). Until now `used_try` switched the register pass off for the whole program, because a throw jumps over the frames in between without giving their registers back; but `Map.get`, `Option.unwrap`, `String.to_int`, `Result` and `cin` all throw, so every program that used them ran with all its variables in memory. Now only a function that has a `try` itself keeps its variables in the frame, and it saves x19 .. x25 / d8 .. d15 into its frame when the try begins and puts them back where it catches (`try_regs` in `jcmp/jc_stmt.j`). Measured with `tools/bench/stdlib_speed.jk` (new; ms for the same work, before -> after): Map<int,int> 131 -> 90, Map<String,int> 129 -> 97, sort_by 133 -> 91, Json::parse 37 -> 26, Sha256 15 -> 8, Fmt::fixed 45 -> 32, Csv::split_line 58 -> 37, String append 42 -> 28.
* **The caller-saved registers x8 and x9 for the variables that live between two calls** (`rg_callpre` in `jcmp/jc_regs.j`): in a function that is not a leaf, a variable whose interval has no call inside may take them when the text does not mention them.
* **`Mem::alloc` / `Mem::free` do the common case in the function itself** (one thread, a small block with a free list): 60 -> 40 ns for a pair. **A new dynamic array or String is one allocation** (the first data block is part of the block of the header; `h[2] == h + 32` tells it; the data moves to a block of its own when the array grows).
* Test: `t393_try_registers` (a throw through functions that use many registers; the same output with `-noregs`, `-noir`, `-d` and with the compiler of 0.9.137).

## 0.9.137
* **New parts of the standard library** (`docs/STDLIB.md`): `Fmt` (text: `fixed`, `pad_left`, `pad_right`, `thousands`, `hex`, `bin`, `percent`, `bytes`), `Regex` (text: `matches`, `find`, `find_text`; `. \d \w \s [a-z] [^0-9] * + ? ^ $ |`), `Date` (time: a calendar date and time from and to seconds since 1970, `weekday`, `day_of_year`, `add_days`, `text`), `Csv` and `Toml` (data: one line of values with quotes; settings by `section.key`), `Log` (system: messages with a level on standard error), `Net` (a new category `<net>`: TCP sockets, `pair`, `listen`, `accept`, `connect`, `send`, `recv`) and `Arena` (core: memory handed out in a row and given back at once).
* `gen_std.sh` has 9 units now (the new `net` is bit 8, `stdlib` is 511).
* Tests: `t387_fmt`, `t388_date` (checked against Python), `t389_csv_toml_log`, `t390_regex` (checked against Python `re`), `t391_net` (a socket pair, and a listening socket with a client in the same program), `t392_arena`.

## 0.9.136
* **Error messages in plain sentences with the facts** (`docs/error-messages-plan.md`, the night of 2026-10-14): `'break' can only be used inside a loop` (the position is the keyword; it was the token after it); `'a' is already declared in this block (the first one is on line 2)`; `the file ends inside a block: the '{' on line N is never closed`; `expected ';', but found 'x'` (the token that was found is named); `the struct 'P' has no field 'y'` / `no method 'go'` with the list of the fields (methods) of the struct; `this value cannot be indexed with [ ]`; `a variable cannot be called like a function`; `argument 1 of 'twice': a text was given, but the parameter is a number`; `a decimal number cannot be stored in a whole number (int)`; `this operation needs numbers, but the left side is a String`; `this function returns a String, but this 'return' gives a number`; `a String cannot be made from a number`; `unknown type 'Foo'`; `library not found 'x'` with the places that were searched; `unknown function 'alloc'` says to write `#import <stdlib>`.
* The names of types in messages: a String, null, nothing (void) are named (before the name of a String was empty).
* Tests: `t375` .. `t386` (twelve messages); `t330`, `t309`, `t311` check the new / old words.

## 0.9.135
* **The standard library in categories** (`docs/STDLIB.md`): `#import <core>`, `<number>`, `<text>`, `<files>`, `<system>`, `<time>`, `<data>`, `<crypto>` read only their own part and the parts it needs (`#import <stdlib>` reads all, as before). `std/os.j` is split into `fsdir.j` (`Fs`, `Dir`), `system.j` (`Env`, `Proc`, `Term`), `time.j` (`Time`, `Random`), `num.j` (`Num`); `Path` has its own file. `gen_std.sh` makes one function `push_std_units(mask)`.
* **Fixed:** `Sys::write(...)` and every other function of the struct `Sys` called with its name in front was refused as "not a system register" since 0.9.80; a name that is a function of `Sys` is a call now.
* Tests: `t373_std_categories`, `t374_std_categories2`.

## 0.9.134
* **The syntax tree reads every function body of the corpus: 949 of 949** (before: 535; `docs/design/10-structured-pipeline.md` 8.6): `String`, dynamic arrays, enums, methods, `?`, `switch` with patterns, `try` / `catch`, `throw`, `defer`, `cin`, lambdas and function pointers, slices, tables of several dimensions, pointers to pointers, `Name::function`, `Enum::Member`, the built-in names. The hidden switches `-xast` / `-xastdump` print the result; the generated code is the same. The message for a body that does not fit names the token and the line.
* Every local variable of the tree has a unique number (a block that ends does not reuse it); the dump prints compound assignments (`+=`, `shl=` ...), `for x in things`, members and methods.
* Tests: `t372_ast_more` (the tree of a program with String, array, enum, switch, try, defer and methods, and its output); `t371_ast_probe` follows the new tree.
* **A test that was wrong:** `Counter c;` without `init` has an undefined `n` (the first version of `t372` printed 12 or 15 or a large number): the test uses `Counter c = {0};`.

## 0.9.133
* **Types on the nodes of the syntax tree (A2, begun; `docs/design/10-structured-pipeline.md` 8.5):** every expression node has a type (width code and kind: scalar, pointer, array, struct); `a op b` follows double > float > u64 > int, a comparison is `bool`, a cast has its target, `@x` is a pointer, a call has the type of the function's result. The hidden switch `-xastdump` prints the tree of every body in the subset with the types (the generated code is the same).
* **Fixed in the tree before it mattered:** the statements of a block and the arguments of a call were chained through the field that `for`, `if` and an assignment use for their body, else and target (a statement list overwrote it); the lists have their own field now.
* Test: `t371` checks the printed tree (`test/t371_ast_probe.tree`).

## 0.9.132
* **The syntax tree reads structs (A1c-2, `docs/design/10-structured-pipeline.md` 8.4):** struct values and pointers to structs (`p^.x`; `p.x` inside a method), fields of every scalar, pointer and array type, nested structs, arrays of structs (`b[i].x`), initial lists, `null`, `Name::function(...)` calls. The probe (`-xast`; the generated code is the same) finds **535 of the 945 bodies (57 %)** in the subset (before: 367). Left out on purpose: `switch`, `throw`, `try` (the unwinding of the frame), String and dynamic arrays, methods.
* Test `t371_ast_probe` (a function with a struct is in the subset, one with a String is not).

## 0.9.131
* **The syntax tree reads more (A1c-1, `docs/design/10-structured-pipeline.md` 8.3):** scalars of every width and `double`, pointers (`p[i]`, `p^`, `@x`, `@a[i]`), fixed arrays of one dimension (locals and globals), casts to a scalar type, `++` / `--`, `cout << ...`, calls of functions that return a scalar or a pointer. The probe (`-xast`; the generated code is the same) finds **367 of the 945 function bodies** of the tests, benchmarks and examples in the subset (before: 153); the message of a body that is not says the token where it stopped.
* Test `t371_ast_probe`.

## 0.9.130
* **Floating point loops are vectorised again** (0.9.128 turned them off from a measurement of the poor vector loop of that time, 320 ms against 308 ms scalar, and an explanation that was wrong: the target core is wide, not a little in-order core). With pointers that move on and one branch for each turn the vector loop of `c[i] = a[i] + b[i] * k` is **106 ms against 297 ms scalar** (clang -O2: 86 ms vectorised, 148 ms scalar). `-irdbg 536870912` keeps floating point loops scalar (the test `t369_vectorize` runs both ways). The function has no fused multiply-add (the elements of the vector loop and of the remainder are made the same way); a vector `fmla` is the next step.
* Measured with the arrays benchmark (a copy, an axpy and a sum of 2048 elements): J2K 436 ms (0.9.126) -> 260 ms, clang -O2 130 ms.
* Tests: the suite (397), 400 random programs with four option sets.

## 0.9.129
* **Strength reduction of array addresses in counted loops** (`op_ssr` in `jcmp/jc_opt.j`): the address `base + f * i + c` of an element (the base: the global area, the frame, or a pointer in a plain slot that the loop does not write; `f`: 8 for `a[i]`, the size of the struct for `b[i].x`) is a pointer in a stack cell (a register after the register pass): made in a new block in front of the loop, moved on by `f * step` in a block that the step of the counter falls into. `c[i] = a[i] + b[i] * k` is 9 instructions per element (was 13); measured with the same compiler, `-irclr 1073741824` switches it off: 340 -> 300 ms.
* **The vector loop tests at the bottom** (one branch for each turn, before: two jumps and a compare at the top): an int copy of 2048 elements, 100,000 times: 301 ms scalar, 66 ms vectorised.
* **The benchmark `arrays` was wrong in the first version** (a function called 60,000 times with the same arguments: clang -O2 computed it once, 125 ms); the arguments change in every turn now, the program of C and J2K give the same result.
* Tests: the suite (397), 500 random programs with four option sets.

## 0.9.128
* **Vector loops walk along the arrays with pointers**: the address `base + 8 * i + c` of each access is a pointer kept in a stack cell (the register pass keeps it in a register) that moves on by 32 bytes a turn; the vector body of `copy` is `ldr q / str q / ldr q / str q` and four adds (14 instructions for four elements in `axpy`, before 30). `q[i] = p[i]` over 2048 whole numbers: 278 -> 88 ms.
* **Floating point loops are not vectorised any more (measured)**: on the target (Cortex-A55) two 64-bit lanes are no faster than the scalar instructions: `c[i] = a[i] + b[i] * k` was 308 ms scalar (with `fmadd`) and 320 ms vectorised. `-irdbg 536870912` vectorises them (the test `t369_vectorize` runs both ways). Copies, fills and sums of whole numbers are vectorised.
* **Text rules for the scratch registers x15 and x16** (the registers of the temporaries of the IR lowering): `mov x15, x2` / use of x15 becomes a use of x2, and `add x16, x2, #32` / `mov x2, x16` becomes `add x2, x2, #32` (before, only x0 .. x7 and x10 .. x14, x0).
* Tests: the suite (397), 250 random programs with four option sets.

## 0.9.127
* **A syntax tree per function body, first step (A1a; the owner chose T1 + T2 in parts, `docs/design/10-structured-pipeline.md` 8.1/8.2).** `jcmp/jc_ast.j` reads the body of a function a second time with a small parser into a tree, for a subset (whole numbers, `int` locals and parameters, calls of functions that return a whole number, all binary operators in the order of the language, `if / else`, `while`, `for i in a..b`, `return`, `break`, `continue`), and puts the lexer back: the generated code is the same. Hidden switch `-xast` prints for every function whether its body is in the subset and why not. Measured on the 945 bodies of the tests, benchmarks and examples: 153 (16 %) are in the subset; the main reasons for the rest are parameters that are not whole numbers (356) and statements such as `cout` (324), which the next steps add by the largest reason first.
* Test: the probe is checked in `run_all_tests.sh` (`t371`).

## 0.9.126
* **The vectoriser keeps its variables in registers and does less work per element** (found by a micro benchmark after 0.9.125: the first version was *slower* than the scalar loop, 818 ms against 526 ms): the function was marked with a text line `;NOFMA` that the register pass read as the marker of a naked function, so `i` and `n` stayed in the frame; the mark is now a list of names (`nofma_names` in `jcmp/jc_ir.j`). The limit `n - 1` / `n - 3` is made once in the block in front of the loop (kept in a stack cell, then a register), the broadcast of a double that the loop only reads is made once, the address `base + 8 * i` is made once for all accesses of a turn, and the body is unrolled twice (four elements per turn).
* **Reductions of whole numbers (V3b)**: `s = s + p[i]`, `s = s + p[i] - q[i]`, `s = s + 3`, several accumulators in one loop: two partial sums in a vector, added to the variable when the vector loop ends. Only whole numbers (floating point sums keep their order, as in C without fast-math); a running sum that is also stored (`r[i] = s`) or a product stays scalar.
* New benchmark `tools/bench/arrays.jk` (+ C twin): `c[i] = a[i] + b[i] * k`, an int copy and an int sum, 2048 elements, 60000 times: scalar 480 ms, vectorised 300 ms, clang -O2 126 ms (the rest of the gap: clang unrolls 4 times, uses 32 bit lanes for `int`, and loads with a register offset).
* Tests: `t370_vectorize_sum`.

## 0.9.125
* **The first vectoriser (V3a, `op_vectorize` in `jcmp/jc_opt.j`, design `docs/design/13-vectorizer.md`): innermost counted loops over arrays run two elements per turn.** `for i in 0..n { c[i] = a[i] + b[i] * k; }`, `a[i] = b[i]` (also whole numbers), `c[i] = k`: 16-byte loads and stores and the NEON `+ - * /` on two lanes in front of the original loop, which stays and does the rest (the length is not known at compile time). Only for the accesses that cannot get in each other's way (global or local arrays; two accesses of one array are the same element or at least two elements apart: `a[i + 2] = a[i] + 1.0` is vectorised, `a[i] = a[i - 1] + 1.0` stays scalar); loops with calls, `-d` builds and loops that carry a value in a register (sums) are left alone (reductions are the next step, V3b).
* A function that got a vector loop has no fused multiply-add (the line `;NOFMA` in its text): the elements made by the vector loop and those of the remainder are made the same way, so the result of an element does not depend on its place.
* Tests: `t369_vectorize` (every length 0 .. 11 and 63 against the values of a Python model, the same output with `-noir`, `-d`, `-nofma`).

## 0.9.124
* **Counted loops are recognised on the IR** (`op_counted_loops` in `jcmp/jc_opt.j`; design `docs/design/13-vectorizer.md` V2; no change of the generated code, the vectoriser V3 builds on it): a loop whose header is `load i; load n | number; br i < n` and whose only write of the plain slot `i` is `i = i + step` is described (counter, step, bound as a number or a slot that nothing writes in the loop, number of calls, blocks, innermost or not). Hidden switch `-irdbg 134217728` prints the loops of a program.
* **Decision of the owner (2026-10-14): T1** (a tree per function body) and T2 grown in parts beside it (`docs/design/10-structured-pipeline.md` 8.1: parts A1-A6; the hidden switch `-noast` will compare the two paths).
* Tests: `t368_counted_loops` (and the check of the recogniser in `run_all_tests.sh`).

## 0.9.123
* **Known ranges of whole numbers** (`op_range_run` in `jcmp/jc_opt.j`, design `docs/design/13-vectorizer.md` V0/V1). For every whole number the compiler now keeps "never negative, at most N" (from constants, masks, shifts, `%` and `/` by constants, loop counters, unsigned loads), across blocks and through the frame slots of variables; a counter that grows by small steps is "never negative, no bound". Used for: a shift that moves every bit out (`x >> 63` of a counter: the sign fix of `i % 7` and `i / 10`) is 0, `x & 0xFFFFFFFF` of a value that fits is a copy, and an operation with the neutral number (`x + 0`, `x * 1`, `x & -1`, `x << 0`) is a copy.
* **`ror w`: the rotation of a 32-bit value is one instruction.** `((y >> n) | (y << (32 - n))) & 0xFFFFFFFF` with `y` known to fit in 32 bits (written `y = x & 0xFFFFFFFF` first, in any number of blocks) is `IR_ROTR32` -> `ror32 xD, xA, #n` (the assembler knows the pseudo-instruction `ror32`, checked against llvm-mc `ror w`). `Sha256::rotr` in `std/hash.j` and the benchmark mask first; the rotation is 1 instruction instead of 4 (sha256 1.5x -> 1.0-1.3x of clang -O2).
* The register pass knows `ror` / `ror32` as arithmetic that only writes its first operand.
* Tests: `t367_ranges_rotate`; the tests `t360`..`t366` (SIMD, float32) are now registered in `run_all_tests.sh` (they were not run before).
* Not done yet (design 13): V2/V3, the vectoriser. `loop` is still 3.2x: clang makes 8 lanes of 32 bits; the sign fix of the remainder is gone (the loop is 8 instead of 10 instructions).

## 0.9.122
* **32-bit `float` in the IR.** A function that has `float` values (`fmov sN, wN`, `fadd s0, s0, s1`, `fcvt`, `fcmp s..`, `scvtf s..`, `fcvtzs x, s..`) was left as the parser wrote it; it is lifted and optimised now (new IR operations `IR_F32IN`, `IR_F32OUT`, `IR_FADD32 .. IR_FDIV32`, `IR_FUN32`, `IR_FCVT_DS`, `IR_FCVT_SD`, `IR_I2F32`, `IR_F32TOI`; a float is held in the low 32 bits of a double register vreg, a comparison converts both sides to doubles, which is exact). This includes every function that has an `f32x4`.
* Tests: `t366_float32_ir` (the same output with the default options, `-noir`, `-noregs`, `-noinl`, `-d`).

## 0.9.121
* **SIMD step S4: `v.sum()`, `v.min()`, `v.max()`** on `f64x2`, `i64x2`, `f32x4`, `i32x4` (the methods of the proposal in `docs/syntax-design.md` 59). `sum()` of four lanes is `(x + y) + (z + w)`. They are small methods of `std/simd.j`; the IR inlines them, so a vector that is only summed at the end stays in a register.
* Known: a function that uses `float` (32 bits) values, so every function with an `f32x4` brace initialiser, is still not lifted into the IR (`fcvt s0, d0`); it works, it is not optimised. 32-bit floats in the IR are the next step.
* Tests: `t365_simd_sum_min_max`.

## 0.9.120
* **SIMD step S3: `f64x2::load(a, i)` and `v.store(a, i)`** (the methods `load()` / `store()` of the proposal in `docs/syntax-design.md` 59; the owner said "ทำเลย"): one 16-byte load or store at the element `i` of an array (`f64x2` and `i64x2`: elements of 8 bytes, `f32x4` and `i32x4`: 4 bytes). The array is written as its first element address: `f64x2::load(@a[0], i)`, or a pointer.
* **Vectors live in registers** (new `jcmp/jc_vec.j`, at the end of the IR, before the text is written): a 16-byte stack object that is only loaded and stored as a whole or by lane (and whose address is only used for that) becomes a vector register; the other vectors get one of `v17 .. v29` that the function does not use as a double (graph colouring, copies joined). An object that is alive over a call is stored before and loaded after it. Lane reads and writes (`v.x`, `v.y = 1.0`, `{a, b}`) are `umov` / `ins` / `dup`.
* The loop `acc += d * 2.0` (2*10^8 times) takes 0.19 s (was 1.18 s in 0.9.118); `y[i] = y[i] + x[i] * 0.001` over 10^6 doubles, 200 times: 0.31 s (scalar J2K 0.59 s, clang -O2 0.28 s).
* The assembler knows `umov smov ins dup dN, vN.d[i]` (31 more instructions in the llvm-mc check, `test/asm_check_neon.txt`).
* Tests: `t363_simd_regs` (the same output with the default options, `-noir`, `-noregs`, `-noinl`, `-d`), `t364_simd_load_store`.

## 0.9.119
* **SIMD step S2b: vectors in the IR.** A function that uses the simd operators is lifted and optimised like any other: a vector is a temporary of a new class 2 (`ldr q` / `str q` of 16 bytes, `IR_VOP` for `fadd fsub fmul fdiv add sub mul` on `.2d` / `.4s`, `IR_VDUP`), scratch registers v20..v27. Copies of a simd value are one `ldr q` / `str q` (`j2k_copy16`), and a vector that is stored and loaded again in a block is not read from memory (`op_vfwd`). The loop of 2*10^8 `acc += d * 2.0` went from 1.18 s to 0.67 s.
* The text peepholes do not fold an address into `ldr q` / `str q` unless the offset is a multiple of 16. The assembler knows `mov vD.16b, vN.16b`.
* Tests: `t362_simd_ir` (the same output with the default, `-noir`, `-noregs`, `-noinl`, `-d`).

## 0.9.118
* **SIMD step S2: operators** (owner's "S2" on `docs/syntax-design.md` 59): on `f64x2`, `i64x2`, `f32x4`, `i32x4` the operators `+ - * /` (and `+= -= *= /=`) are one NEON instruction on the whole 16 bytes. The right side can be a number (`v * 2.0`, `2.0 * v`, `m * 3`): it is used for every lane. `/` only for the float types; `i64x2` has no `*` (NEON has none for 64 bits). The two values must be of the same type.
* The assembler knows `fadd fsub fmul fdiv add sub mul` on `vN.2d` / `vN.4s`, `dup vN.T, xN|wN` and `ldr/str qN, [..]`.
* A function that uses these operators is not yet lifted into the IR (it keeps the text path); step S2b puts the vectors into the IR and the register allocator.
* Tests: `t360_simd_ops`, `t361_fail_simd_i64_mul`.

## 0.9.117
* **`#import <simd>`: vector types, step S1** (owner's answer "S1" on `docs/syntax-design.md` 59): `f64x2`, `i64x2`, `f32x4`, `i32x4`, 16 bytes each, lanes `x y z w`, written `f64x2 a = {1.5, 2.5};`. No operators yet (S2).
* **Fixed:** a decimal literal in `{ ... }` for a `float` field was stored as the low half of a double (`F f = {1.5, 2.5};` gave 0 0).
* Tests: `t358_simd_types`, `t359_float_struct_init` (the suite: 382).

## 0.9.116
* **`#pragma read`** (owner's answer 4.1; `docs/syntax-design.md` 70): global data that must not change. `#pragma read` before a declaration (that variable), `#pragma read begin` ... `#pragma read end` (the block), or as the first thing of a file (all its globals); `readonly` is the same word. A direct write is a compile time error; the variable gets pages of its own that the start code makes not writable (`mprotect`), so a write through a pointer stops the program (the segmentation fault text now ends with "or a write to read-only data").
* Tests: `t356_pragma_read` (a write through a pointer: exit 139), `t357_fail_pragma_read` (the suite: 380).

## 0.9.115
* **`raw<type>[values];`** (owner's answer 4.2): bytes of the program as they are written, in a naked function, a register block or a `_.name { }` block: `raw<u32>[0xd503201f];`, `raw<u8>[0x1f, 0x20, 0x03, 0xd5];`, `raw<u16>[...]`, `raw<u64>[...]` (little endian; a value that does not fit the type is an error; a partial last word is padded with zeros). The assembler has a `.word N` directive for it.
* Tests: `t353_raw_words`, `t354_fail_raw_range`, `t355_raw_in_function` (the suite: 378).

## 0.9.114
* **`a[lo..hi]` is a view of a part of an array** (owner's answer 5.1): `Span<int> s = a[1..5];` is written `span(a, 1, 5)` by the lexer (a name directly followed by brackets with `..` at their top level, on one line; `alloc`, `alloc0`, `free`, `grow`, `arr` are left alone). `lo` and `hi` can be any expression.
* **A call of a generic without `<...>` accepts any expression for an argument that does not give a type** (`span(a, i + 1, n - 1)`: only the arguments that bind a type parameter must be simple).
* Tests: `t352_slice_view` (the suite: 375).

## 0.9.113
* **Fused multiply-add** (owner's answer 1, way 1 of `docs/syntax-design.md` 69): `fmul` followed (up to four lines later) by the `fadd` / `fsub` that is the only reader of the product becomes `fmadd` / `fmsub` / `fnmsub`; a load of the other operand that wrote one of the factors is made into the register of the product. No new syntax or function. **`-nofma`** keeps the two roundings (the result of C without contraction: `nbody` gives the same exit code as `clang -ffp-contract=off`). `fmadd fmsub fnmadd fnmsub` in the assembler (four more lines of the llvm-mc check, 120).
* First version fused over a line that wrote one factor (`fmovi d1, 112` in `x * y + 1.0` gave 2.5 for 4.75; a second one loaded the addend into the register of a factor): found by `t249`, `t283`; the lines in between are now a list of known instructions.
* Tests: `t350_fma` (the exact error of a product is not 0), `t351_nofma` (the same source with `-nofma` prints 0); the suite (374), 900 random programs.

## 0.9.112
* **`_.` blocks (owner's answer 5.2):** `_.name { ... }` at the top level is a block with a name: a function without parameters made of low-level statements (like a naked function, with a `ret` at the end), called with `_.name;` from normal code, register blocks and naked functions. `_. { ... }` inside a function is the same as `register { }` (with `in` / `out` / `clobber`). In a `#!library` file `_.start { }` can be the entry.
* Tests: `t348_named_block`, `t349_named_block_raw` (the suite: 372).

## 0.9.111
* **`and` / `orr` / `eor` with a shifted register** (`orr x0, x10, x11, lsl #30`; lsl, lsr, asr, ror) in the assembler, and a register-pass rule that joins `lsl|lsr|asr xS, xA, #n` with the following `orr|eor|and` that reads xS: a rotate written as `(x >> n) | (x << (32 - n))` is two instructions instead of three. The assembler check (llvm-mc) has four more lines (116).
* **A value that goes through a plain frame slot and is read once is passed in a register** (`op_cell_fwd`, second case): `store [slot], r ... d = load [slot]` where the slot has no other load: when `d` or `r` is written in between (an inlined parameter `x` that the body shifts), the value waits in a register that the block does not name (and that does not live after it). The parameter slots of the inlined `rotr` of `sha256` are gone; sha256 100 -> 90 ms.
* About 32-bit numbers (owner's answer 3: option ก): `u32` and `i32` already wrap around at 32 bits at every step (the result is cut after each operation); the work that was left was the code, not the meaning. A real `ror w` is a later step.
* Tests: the suite (370), 500 random programs (`-noinl`, `-d`), bootstrap; the stand-alone assembler (`bin/j2k_asm_j2k`) must be rebuilt after this change (`ship.sh` does).

## 0.9.110
* **A local that is set once to a number is that number everywhere** (`op_const_cells`): `int n = 200;` that nothing changes (one store in the function, of a number made in the same block, in a block that comes before every load) - its loads become the number, so `n * n` and `cmp k, n` fold and the loop bounds are immediate numbers. In `matmul` the three copies of `n` in registers and the loads in the inner loop are gone. A hidden switch: `-irdbg 33554432`.
* Tests: `t347_const_cells` (the suite: 370), 400 random programs (`-noinl`, `-d`), bootstrap.

## 0.9.109
* **A second `Mem::free(p)` says so:** `this variable was already freed by Mem::free and is freed again (it is null now)` (before: the general "used afterwards" text). Case 2 of the ownership proposal in `docs/error-messages-plan.md`; case 4 (a leak) is not needed because owners are freed at the end of their block.
* Tests: `t346_fail_double_free` (the suite: 369).

## 0.9.108
* **`Span<T>`** (`std/collections.j`): a view of a part of an array without copying: `Span<int> s = span<int>(a, 1, 5);` `s.get(i)`, `s.set(i, x)`, `s.len`, `s.sub(lo, hi)`, `s.to_array()`. Checked index (throws `span index out of range`). Chosen by the owner's agreement with `docs/syntax-design.md` 67 (option B).
* **`in` / `out` / `clobber` in a `register { }` block** (68 (a)): `in x1 = expr;` makes the value in the register before the instructions, `out x0 = variable;` stores it after, `clobber x4;` lists the other registers (a warning for a register that the block changes and that is in no list, `-Wregister-block`).
* Tests: `t343_span`, `t344_register_in_out`, `t345_fail_register_clobber` (the suite: 368).

## 0.9.107
* A `mov` / `fmov` into x15, x16 or x17 that nothing reads afterwards is removed (the `fmov x15, d12` pairs that were left in the `vec3` loop after the struct temporaries went into registers).
* Docs: `docs/syntax-design.md` 67 (Span / slice) and 68 (the `_.` block) from `plan-test.md`: comparisons for the owner, nothing locked.
* Tests: the suite (365), 300 random programs (`-noinl`, `-d`), bootstrap.

## 0.9.106
* **A file that `#import "name"` cannot find has a message of its own:** `cannot find the file to import: 'name' (looked for name.j and the same with .jk, next to this file and in the -I folder)` with a `help:`; `#import "name.jk"` (an extension in the quotes: the dot means a folder, so the compiler looked for `name/jk.j`) says so. Before: `cannot read file '.../name/jk.j'`.
* Tests: `t341_fail_import_ext`, `t342_fail_import_missing` (the suite: 365).

## 0.9.105
* **Standard library (`std/collections.j`): sort with a comparator, binary search, Queue, Deque, Heap.** `sort_by<T>(a, less)` (stable merge sort, n log n, one buffer; `less(x, y)` true when x comes first), `lower_bound<T>`, `upper_bound<T>`, `binary_search<T>` (sorted arrays, by `<`), `Queue<T>` (`push pop front len free`), `Deque<T>` (`push_back push_front pop_front pop_back front back get len free`), `Heap<T>` (a min-heap by `<`: `push pop top len free`). Empty ones throw "empty". The type is written (`sort_by<int>(v, ...)`, `Queue<int> q;`) as for every generic.
* Tests: `t340_sort_search_queue` (checked against Python), the suite (363).

## 0.9.104
* **Struct temporaries (`vec3` and the like) live in registers:** the argument and result cells of inlined operator calls (`v + a * 0.5`) were kept in the frame because a value stored to a stack cell and loaded back in the same block could not be named when its register was written in between. `op_cell_fwd` turns such a store into a copy into the register of the load (the load goes away), the dead stores follow, and a second SROA round (only when a cell went away) makes the temporaries plain words that the register pass puts into registers. `vec3`: the loop of the benchmark has no loads or stores of its temporaries any more (85 -> 56 ms, clang -O2: 52).
* The exit call (`svc` with 93 or 94 as the number) reads only x0: x1..x8 were taken as alive in the whole of `main` (dead address computations were kept alive by them).
* A hidden switch turns the new pass off: `-irdbg 16777216`.
* Found on the way: dead-cell removal before the address walk of SROA is wrong (the first version of the order broke the compiler itself; found by the three-stage bootstrap).
* Tests: the suite (362), 600 random programs (`-noinl`, `-d`), bootstrap; `t339_struct_temps` (checked against Python).

## 0.9.103
* **A value that does not change in a loop is made once also when nothing is stored in a variable:** `i * n` in `a[i * n + k]` inside the loop over `k` is computed before the loop, kept in a new stack cell (the register pass puts it into a register when it can) and read in the turns. Moved only when the chain has a multiplication or a division (integer or double) or three instructions.
* Tests: the suite (361), 1,200 random programs.

## 0.9.102
* **Expressions out of loops** (`op_licm_exprs` in `jcmp/jc_opt.j`): a value that is the same in every turn of a loop is computed once before it. The address of `b[i]` inside the loop over `j` (a multiplication and an addition per turn) is made in front of the loop and read from its cell in the turns: the chains that end in a store to a slot or a stack cell (the variables of the program live in cells at this stage and the register pass puts them into registers afterwards), or in a register that is written once in the loop. Only pure instructions (arithmetic, loads of cells that the loop never writes) are moved, so no read or write of memory changes its place; nothing is moved when its values are read by anything else that cannot be given the loaded value. Loops are done innermost first, so an invariant of the inner loop can leave the outer loop too.
* n-body (the inner loop of `advance`): the address of `b[i]` is out of the loop; `matmul`, `mandel`, `qsort` and the others are unchanged in speed.
* `-xtime` also tells how long the pass took and how many instructions it moved (compiling the compiler: 130 ms, 1,226 instructions). A hidden switch turns it off: `-irdbg 8388608`.
* A first version moved the code of the whole function (the loop was found without the test that its header dominates the back edge): found by the suite at once (t285, t281, the fuzzer); a second one gave the moved temporaries the two scratch registers of the lowering and lost the value of one of them: a moved chain keeps the registers it had (none of them is live at the entrance of the loop).
* Tests: the suite (361), 3,300 random programs (also `-noinl`, `-d`, `-irclr 1`), 1,050 garbage programs; `t338_licm_exprs`.

## 0.9.101
* **Fixed a latent bug of the register pass rules:** the search "is this register needed afterwards" took `blr x9` (a call through x9) as a place where x9 is not read: the register of the address was found dead. The address of a call is read now.
* A move into a register that nothing reads afterwards (`mov x25, x0` left by the register pass) is removed.
* Tests: the suite (360), 1,100 random programs with `-noir`, `-noinl`, `-d`, `-irclr 1`, 1,050 garbage programs.

## 0.9.100
* **A use after `Mem::free(p)` is reported** (a warning `-Wmoved`, an error with `-st`) when `p` is a variable that owns its memory and the use follows in the same block: `this variable was freed by Mem::free and is used afterwards (it is null now)`. It was silent before (found only by `-d` at run time, as a null access). A new value stored in `p` clears it. First of the cases of `docs/error-messages-plan.md` (ownership messages): a warning, as proposed there.
* Tests: `t336_fail_use_after_free`, `t337_free_then_new`.

## 0.9.99
* **Constants out of loops is on by default** (`-irlicm` was a hidden switch; `-irclr 1` turns it off): a number that is made in every turn of a loop (`mov x4, 5270498306774157605` for `% 7`) is made once before it when a register is free. 600 random programs and the whole suite were run with it before the change. hashmap -8 %, strings -6 %, sha256 -15 %.
* **Fixed (found by the benchmark `alloc`, 20 % slower since 0.9.97):** the values that the load CSE of 0.9.97 keeps in a cell made everything computed from them "heavy", so the register pass saw extra stores and loads in `Mem::free_raw` (index arithmetic of the size classes). The loaded value is a cell of its own now and the mark is not passed on. `alloc` is back at 125 ms.
* The blocks of 256 KB and more use two small functions (`alloc_direct`, `free_direct`) so that the hot path of `alloc` / `free` is as short as before 0.9.95.
* New baseline of `tools/bench/perf_check.sh` (with the three new benchmarks).

## 0.9.98
* **An array index is one instruction less:** `lsl x0, x8, #3` + `add x0, x28, x0` becomes `add x0, x28, x8, lsl #3` (a register pass rule; the register that gets the value is the same). The assembler (the built-in one and `j2k_asm`) reads `add / sub xD, xN, xM, lsl|lsr|asr #n` (checked against llvm-mc: 112 lines, 0 differences).
* Tests: the suite (358), 550 random programs.

## 0.9.97
* **The arrays of a program are near the base of the globals:** the table of the live blocks of a `-d` build (768 KB) is not a global array any more (it comes from `mmap` in `Mem::debug_on`), so the global arrays of a program start at an offset of a few KB instead of 790 KB. A load or a store at such an address is `ldr x0, [x0, #8616]` (the offset is inside the instruction) instead of an extra `add x0, x0, #795040`: one instruction less for every access to an element of one of the first arrays.
* **A second load of the same element of a global array** (same address, no store and no call in between, inside one chain of blocks) is not made again: `keys[i] != 0 && keys[i] != k` reads once. Only arrays of the program (addresses made from the base of the globals): a read through a pointer is never merged (a device register may change between two reads).
* **A load from a stack cell that held a small number or the address of a frame object** is made again from the number (no memory read) when no register holds it.
* Tests: the suite (358), 700 random programs with the default options, `-noir`, `-noinl`, `-d`. The instruction count of the benchmarks: hashmap -4 %, vec3 -3 %, strings 0.

## 0.9.96
* **The assembler of the compiler is 7 times faster** (0.8 s -> 0.11 s for the compiler itself; the whole compile 4.3 s -> 3.6 s): the text is read once (before: twice), the labels are found through a hash table (before: a linear search through up to 32,768 names for every branch), and a branch to a label that is not defined yet is patched at the end. The bytes it writes are the same: 371 programs (tests, examples, benchmarks) were compared byte by byte with the release before.
* `-xtime` (hidden): the time of each stage of the compiler on the error output. First step of `docs/design/10-structured-pipeline.md` (the plan to go from text to records).
* Measured with it: reading the program 1.0 s, IR 1.5 s, register pass 1.0 s, rest 0.3 s: the next targets.

## 0.9.95
* **Big blocks go back to the system:** a block of 256 KB or more from `Mem::alloc` has pages of its own (`mmap`) and `Mem::free` gives them back (`munmap`) at once; before, the memory stayed in the heap of the program for ever (a program that made 64 MB blocks 400 times ended with the resident size of the biggest, but the address space of the heap only grew). Smaller blocks are as before (chunks of 1 MB, size classes, free lists, joined neighbours). At most 64 such blocks live at a time; more use the old way. Test `t335_big_block`.
* The compiler is a little faster: the live analysis of the register pass works out the jumps and the candidates of each line once (before: at every turn of the loop), and the kept functions of the inliner are found through a hash table. Measured where the time of the compiler goes (compiling jcmp itself, 4.3 s on the phone): reading and checking the program 0.95 s, IR passes 1.3 s, register pass 0.9 s, assembler 0.8 s; inlining itself is 20 ms.
* Tests: the suite (358).

## 0.9.94
* **Constants: more of them become immediates.** The pass that follows known numbers now goes on from a block into the single block that follows it (the body of an inlined function is such a block: the arguments of the call are known inside it) and **folds an operation on two known numbers** (`32 - 6` is `26`). A shift by a known number is `lsl x0, x0, #26` (before: the number was made in a register first).
* **`and` / `orr` / `eor` with a bitmask immediate**: `x & 4294967295`, `x & 255`, `x | 0x8000...` are one instruction (`and x0, x0, #4294967295`); the assembler encodes the bitmask immediates (checked against llvm-mc, 13 more lines in `test/asm_check_core.txt`, 0 differences).
* New benchmarks (with C twins, the same results): `sha256`, `hashmap`, `strings` (J2K / clang -O2: 1.7x, 1.4x, 1.3x; sha256 was 2.0x before this release).
* Tests: the suite (357), 300 random programs.

## 0.9.93
* **`-d`: guard pages.** In a `-d` build every block of `Mem::alloc` (up to 12,000 live blocks) lives in pages of its own and ends exactly where a page that nobody may touch begins. A read or a write **one byte past the end of a block** is a fault at once (before: not found), and a block that was freed is made untouchable, so a **read or a write after free** is a fault at once (before: a read was not found; a write was found later, when the block left the quarantine). A second `free` of the same block says `free of a block that is not alive: freed twice`. The fault message of a `-d` build says what it can be: `null pointer, stack overflow, or a memory block used after free or past its end`, with the address and the place of the code.
* The exit code of a write after free is 139 now (a fault; before 134 at the time the quarantine was checked): `t274` follows.
* Tests: `t333_dbg_overflow`, `t334_dbg_read_after_free`.
* Not changed: programs without `-d` (no cost), blocks of a program with more than one thread (the old checks), more than 12,000 live blocks (the old checks for the rest).

## 0.9.92
* **`import` without `#` is an error** (it was a warning): `import must be written with a # at the start` with the help `write  #import <stdlib>  or  #import "file"`. The tests, examples and sources of the repository are changed. Test `t332_fail_import_without_hash`.
* `bootstrap.sh` gives the frozen seed compiler a copy of each test with the old spelling (`import`), so the comparison of the two compilers goes on.

## 0.9.91
* **A number stored in a pointer is an error** (it was accepted silently): `char^ p = 5;`, `p = 5;`, `return 5;` in a pointer function and `g(5)` for a `char^` parameter say `a number cannot be stored in a pointer (0 or null is fine; write (char^)n if the number is an address)`. Casts (`(char^)4096`), `0` and `null` are not affected. A number that is a variable (`char^ p = a;`) is still accepted: the compiler does not follow pointer types of expressions yet.
* **A text passed to an `int` parameter is an error** (`g("hi")` with `void g(int n)`): the same message as for a variable.
* Tests: `t328`..`t331`.

## 0.9.90
* **A missing `)` or `]` at the end of a line is reported with all the others** (like the missing `;` of 0.9.87): `expected ')' at the end of line 9 (it is missing there)`; the parser goes on as if it was written, and the `;` that follows the same line is not reported a second time. Test `t327_fail_missing_paren_lines`.

## 0.9.89
* **The raw mode `#!library`** (owner's marker, `docs/syntax-design.md` 66.5): a file with this line gets nothing added - no start code, no helpers, no runtime, no `main` needed; the first instruction of the first function is the entry and every function of the file is written. A system call program is 188 bytes. An unknown `#!name` is an error.
* Tests: `t325_bare_library`, `t326_fail_unknown_marker`.

## 0.9.88
* **Leaf functions without a frame:** a function that makes no call and keeps all its variables in caller-saved registers has no prologue and no epilogue any more (no `sub sp`, no save of `x29` / `x30`): `int sq(int a, int b)` is four instructions and `ret`.
* **More variables in registers in a leaf function:** the caller-saved registers cost nothing there, so a variable that is used twice (one store, one load) takes one too (before: only the ones used three times or more).
* Tests: the whole suite (347), 600 random programs with `-noir`, `-noinl`, `-d`.

## 0.9.87
* **More than one error at a time:** a `;` missing at the end of a line no longer stops the compiler at the first one. Every such place is shown (up to 10), the parser goes on as if the `;` was written, and the end says `3 errors generated.` Other errors (a wrong type, an unknown name) still stop at the first, as before.
* **`using ...` must end with `;`** (owner's decision, 2026-10-13): `using stdlib;`, `using std::fs;`, `using cpu::thread;`, `using enum Color;`. Without it: `expected ';' at the end of line N (it is missing there)`. **A program written for 0.9.86 or older that has `using stdlib` without `;` must add it** (tests, examples, docs and tools of the repository are changed).
* Tests: `t323_fail_many_missing_semicolons`, `t324_fail_using_without_semicolon`.

## 0.9.86
* **Leaf functions use more registers:** a function that makes no call that comes back keeps its variables also in the caller-saved registers that its own text does not mention (nothing to save, nothing to restore). The registers for a leaf are taken before `x19 .. x25`.
* **The value of a `void` call is an error:** `int a = f();` where `f` is `void` was accepted and stored garbage; now `this function returns nothing (it is void), so there is no value to store`. The hint `(use a comparison for a bool, or a cast)` of a type mismatch is only written when a bool was wanted.
* Fixed (found while reading the stash): a pinned `x18` no longer gives a negative index into the table of saved registers.
* **`cout` / `cin` need no import and no `using`** (owner's decision, `docs/syntax-design.md` 64): the `[-Wstd]` warning that 0.9.85 still wrote is gone.
* Test `t322_fail_void_value`. The private repository also keeps a copy of the assistant memory (`memory-backup/`, never published).
## 0.9.85
* **A function that can reach its end without a value is an error**: `function 'f' can reach its end without returning a value` (a path of `if` / `else if` without a final `else`, or a `while` with a condition, at the end of the body). The check is careful: `while true`, `switch`, `try`, calls such as `exit`, and a final `return` / `throw` count as ending, so a correct program is never refused (the run-time check of the old message stays for the cases the compiler cannot see; test `t204`).
* **A literal index outside a fixed array is an error at compile time**: `index 5 is out of range: the array has 3 elements (the indexes are 0..2)`, also for each dimension of `m[2][4]`. Variable indexes are still checked by `-d`.
* **Hints:** `int[3] a;` says `help: write  int a[3];`; an unknown name, function or library says `help: did you mean 'count'?` when a known name is one edit away (two for names of five letters or more).
* **The assembler never speaks to the user:** an error of the built-in assembler is now `internal error: the assembler could not read this line of the code written by jcmp: ...  This is a bug in jcmp, not in your program` with the line of the generated text (before: `j2k_asm: error at line N` of a text the user never sees). Hidden flag `-xbadasm` makes the test `t317` possible.
* **`cout` / `cin` need no import** (owner's answer, `docs/syntax-design.md` 64): nothing changes in the compiler.
* `docs/error-messages-plan.md`: the cases still open (a text passed to an `int` parameter, both types in a return mismatch, ownership messages) and the order of work.
* Tests: `t312_fail_missing_return_path`, `t313_fail_const_index`, `t314_fail_const_index_2d`, `t315_return_paths_ok`, `t316_fail_missing_return_if`, `t317_internal_asm_error`, `t318_fail_array_style`, `t319`..`t321` (did you mean).

## 0.9.84
* **Error messages: two mistakes that were not reported well.** A program without `main` now says `error: no main function found in 'file.jk'` with the help line `every program needs void main() or int main()` (before: `j2k_asm: error at line 698 ... parse or I/O error`, a message of the assembler about generated text). A call with the wrong number of arguments is an error: `'add' takes 2 arguments, but 1 was given` (methods are written `Struct::name`); before, the program compiled and the missing value was garbage, and extra values were dropped without a word.
* **A text stored in an int is an error** (`int a = "hi";`, `return "hi";` in an `int` function, `a = "hi";`): `a text cannot be stored in an int (declare the variable as char^ or String)`; before it compiled. **A value returned from a `void` function is an error**: `a void function cannot return a value`. (Pointers and `(int)` casts are not affected.)
* Tests: `t309_fail_text_to_int`, `t310_fail_void_return_value`, `t311_fail_return_text_int`, `t305_fail_no_main`, `t306_fail_too_few_args`, `t307_fail_too_many_args`, `t308_fail_method_args`; the new helper `run_fail_msg NAME "text"` in `run_all_tests.sh` checks the text of the message, not only that the program is rejected.

## 0.9.83
* **A round of bug hunting** with new tools (all in `tools/`, the first three also run in `run_all_tests.sh`): `fuzz.py` makes random programs (integers, doubles, arrays, structs passed and returned by value, calls, loops with break / continue, pointers to variables and array elements, && || !), runs them in a Python interpreter of the same language and compares: 2,200 programs built with 5 sets of options (default, -noir, -noinl, -d, -noregs, -irclr 32768) found **no wrong code**; `garbage.py` cuts and changes the test programs at random and checks that the compiler answers with a message (no crash, no hang): 3,200 broken programs, **0 bad**; `diffcheck.sh` builds every test with 8 sets of options and compares the output with the default build: the only differences are the ones that are meant (the leak report of `-d`, an out-of-range read); `asm_check.py` compares the machine words of the assembler with `llvm-mc` (116 instructions).
* **Found and fixed:** `examples/wc.jk` did not compile since the modules `Sys` and `File` both have `read` and `close` (written `File::read` now). The test suite compiles every program of `examples/` from now on.
* Reserved names: `Bit`, `Cpu`, `Atomic`, `Cache` and `Mem` are structs of the prelude; a program cannot define a struct with one of these names (documented in `docs/LANGUAGE.md`).

## 0.9.82
* **`frame`: a record of registers** (plan step 7): `frame Context { x19..x30; sp; d8..d15; }`; inside naked functions and register blocks `Context::save(x0);` writes the registers of the list to the memory at the address in x0 (`stp` pairs, `sp` through `x17`), `Context::restore(x1);` reads them back; `Context::size` is the size in bytes. A coroutine switch is a naked function of two lines (test `t302_context_switch`: two stacks, a coroutine that is resumed six times, running at user level).
* **`interrupt` functions**: `interrupt void on_timer() { ... }` saves `x0 .. x18` in its frame, runs the body as any function, gives them back and ends with `eret`. No parameters. (The floating point registers are not saved: an interrupt handler must not use doubles.) It cannot run in a program (`eret` is for the kernel), so the test (`t303_interrupt`) looks at the text.
* **`align(N)` before a function** (a power of two, 4 .. 4096): the function starts at an address that is a multiple of N (vector tables want 128 or 2048).
* **`@no_reorder { ... }`** (plan step 8): every instruction of the block is written after a marker, so no pass of the compiler moves, merges or removes it (the function is not lifted and keeps its variables in the frame). Test `t304_no_reorder` (two divisions that the optimiser would make one stay two).
* The assembler: `stp` / `ldp` with an offset and without write back, `[xN]` with offset 0 (checked against llvm-mc: 116 instructions, 0 differences).

## 0.9.81
* **Registers you keep for yourself** (plan step 6): `#reserve x18, x19` (x18 and x19 .. x25) - the compiler never gives them to a variable; `Reg::x18 = p;` and `int q = Reg::x18;` read and write a reserved register (and x18) in normal code; `register { x1 = [x0 + 8]; x1 += 1; ... }` runs the statements of the low level inside a normal function with the bare register names (a function with such a block keeps its variables in the frame; a block that leaves a callee-saved register x19 .. x28 changed and not reserved gets a warning).
* **Pinned variables**: `int n @ x19 = 0;` lives in that register (x18 or x19 .. x25) for the whole function, also across calls (x19 .. x25 are saved and given back by the function; x18 is never used by the compiler). It must be a whole number, pointer, bool, char or enum; its address cannot be taken; two variables cannot share a register in one function; not possible in a program that has try / catch. The register pass honours the pin or the compiler says why it could not.
* Tests: `t296_register_block` (reserved registers, a block with a loop and labels, an optimised function that must not touch x19), `t297_pinned` (pins across calls, x18, a pin in main), and four tests that must be rejected (`t298`-`t301`: a pin to x5, the address of a pinned variable, two pins on one register, `Reg::x5` in normal code).

## 0.9.80
* **`device`: hardware registers as data** (plan step 5): `device Uart @ 0x0900_0000 { data: u32 @ 0x00; flags: u32 @ 0x18 { txfull: 5; mode: 8..10; } }`; then `Uart.data = 'A';` is one store of the size of the register, `Uart.flags` a load (not signed), `Uart.flags.bit(5)` and `Uart.flags.txfull` are bools, `Uart.flags.mode` the bits 8..10 as a number, `Uart.flags.mode = 3;` reads, changes those bits and writes, `Uart.ctrl |= 1;` (`|= &= += -=`) reads, changes, writes. Every access is made where it is written, as often as it is written. Registers of 8, 16, 32 and 64 bits.
* **`Sys::name` in every function**: `int t = Sys::cntvct_el0;` is `mrs`, `Sys::tpidr_el0 = p;` is `msr`, `Sys::daifset = 2;` the PSTATE form. 35 names (lower or upper case) and the general form `s3_0_c12_c0_0`. An unknown name is an error with a hint.
* **Digit separators in numbers**: `0x0900_0000`, `1_000_000`, `0b1010_0101`.
* Tests: `t292_device` (a page mapped at the address of the device: all four sizes, bit fields, read-modify-write, a loop that reads the device each turn), `t293_sys`, `t294_fail_sys_name`, `t295_fail_device_field`.

## 0.9.79
* **`abi`: a calling convention for a trap instruction** (plan step 3): `abi Syscall { number: x8; args: x0..x5; result: x0; via: svc 0; }` declares where the values go; `Syscall::call(64, 1, buf, n)` computes the values like the arguments of any call, moves them into the registers (a cycle of moves is broken with `x17`), writes the instruction `via` (`svc N`, `hvc N`, `smc N`, or `bl function`) and leaves the result in `x0`. The first value is the number when the abi has a `number:`. Error messages for a register that is not one, an unknown field, more values than registers.
* Tests: `t290_abi` (a system call write + getpid, an abi whose moves make a cycle, an abi with a number and a call to a naked function), `t291_fail_abi_too_many`.

## 0.9.78
* **The groups of the CPU** (plan step 4): `Cpu::` (`wait` = wfi, `event` = wfe, `send_event`, `pause` = yield, `nop`, `isb`, `counter` = the system counter with no system call, `frequency`, `id` = the number of the core), `Mem::barrier()` / `barrier_read()` / `barrier_write()` / `barrier_full()` (dmb ish / ishld / ishst, dsb sy), `Cache::` (`clean invalidate clean_invalidate zero clean_code invalidate_code` = dc cvac / ivac / civac / zva / cvau, ic ivau), and `Atomic::` (`load` = ldar, `store` = stlr, `add sub swap cas bit_and bit_or bit_xor`; they return the value the word had before; sequentially consistent). Each one is the instruction where the call is, no call is made. They work in every function (not only naked ones).
* The assembler knows `dc` and `ic` (checked against llvm-mc: 104 instructions, 0 differences).
* Test `t289_cpu_atomic` (every operation on one thread; then four threads add to a counter and take a spin lock made of `cas` / `store` 24,000 and 2,000 times).

## 0.9.77
* **The low level begins: `naked` functions** (`jcmp/jc_low.j`, plan step 1-2 of `docs/syntax-design.md` 63.4). A `naked` function has no prologue, no epilogue, no saves; the body is written with register statements, one statement for one instruction (`Reg::x8 = 64; svc(0); ret;`), with labels, `goto`, `if R == R2 goto`, bit tests, loads and stores of 8 to 64 bits, `Sys::name` (system registers), `Cpu::` (`wait event send_event yield nop isb dsb dmb eret brk inst`) and `Bit::`. Registers are `Reg::x0`.., `Reg::sp`, `Reg::lr`, the roles `Reg::arg0..arg7`, `Reg::ret`, and (inside naked functions) bare `x0`... See `docs/LANGUAGE.md` and `docs/design/09-low-level-examples.md`. The text passes do not touch the body (marker lines `;N`, taken away by the last pass); a naked function is not lifted to the IR and not aligned.
* **The assembler knows much more** (checked against `llvm-mc`, the new test `tools/asm_check.py` with `test/asm_check_basic.txt` and `test/asm_check_core.txt`, 189 instructions, 0 differences): `nop wfi wfe sev sevl yield eret isb dsb dmb` (with the options `sy ish ld st ishld ...`), `br cbz cbnz tbz tbnz`, `mvn tst bic orn eon ands adds subs adc adcs sbc sbcs umulh csel cset`, `ldrh strh ldrsh ldar stlr ldarb stlrb`, the atomics of ARMv8.1 `swp ldadd ldclr ldset ldeor` with the `a l al` forms, `brk hvc smc`, `mrs` / `msr` with 35 system registers by name and the general form `s3_0_c12_c0_0` (also `msr daifset, #3`), `xzr` and `lr` as registers, `fmov dN, #2.0` (a decimal literal that fits in 8 bits).
* **Bugs found by that test:** a number written with `#` (`cmp x0, #5`, `mov x0, #7`) was read as 0 without a message; a missing number was read as 0; hexadecimal (`0x7FF0`) and binary (`0b101`) numbers were not read at all. Now `#`, `0x` and `0b` work and a missing number is an error.
* Error messages for the low level say what is wrong (`this is not a register (the registers are x0 .. x30)`, `this label is used but never defined`).
* Tests: `t286_naked` (a system call stub, arithmetic, a loop with labels, a load, `Bit::popcount`), `t287_fail_naked_label`, `t288_fail_naked_register`, and the encodings test in `run_all_tests.sh`.

## 0.9.76
* **Struct temporaries in the frame become variables** (scalar replacement, `op_sroa` in `jcmp/jc_opt.j`). A pointer that is the frame pointer plus a number (also through copies, sums and stack cells) is followed along each chain of blocks; a load or store through it becomes a direct access at the offset from the frame pointer. A frame object (from the hint line of the register pass) that is not used by its address any more and is only touched by whole 8-byte words, is written to the hint line as plain words: value numbering forwards its stores to its loads, stores that nobody reads are removed, and the register pass can keep each word in a register. Objects whose address is still used (a call argument, `@x`, an index that is a register) are not touched, and the hint of an object that is plain in the hint line but has its address taken is corrected now (the IR passes depended on the hint; the register pass checked the text by itself).
* **Dead stores to stack cells** are removed, **stores forwarded to loads** by a register copy, a second operand that is a known small number is an immediate (the text pass `mov x1, N` / `cmp x0, x1` -> `cmp x0, N` does not ask whether `x1` is needed later: with an immediate there is no such pair).
* **Layout of the blocks:** a block is followed by the block it jumps to (the false side of a branch first) when that is not written yet, the exit block last: after inlining the copies of the callee sit right behind the call.
* **Functions start at addresses that are multiples of 32 bytes** (`.align 32` in the assembler text; the assembler pads with `nop`; `-noalign` switches it off). Measured: the speed of `fib` changed between 68 and 83 ms only by moving the function by a few instructions (16 words in a row, period of 32 bytes); aligned it is always the fast one.
* Hidden switches to find which pass broke something: `-irdbg N` ORs bits in, `-irclr N` clears bits (4 cleaning, 8 value numbering, 128 threading, 4096 copy inline, 8192 inlining, 32768 SROA ...), `-irdbg 2097152` prints the IR before it is written, `-irdbg 262144` says which frame objects were turned into words.
* Test `t285_sroa` (structs passed and returned by value, a pointer to a local given to a function, a local array filled by a function and read with a variable index; checked against Python).
* Measured (best of 7, 0.9.75 -> 0.9.76): **vec3 119 -> 86 ms** (C: 50), fib 70 -> 67, matmul 35 -> 37, nbody 205 -> 199, gcd 308 -> 300, alloc 135 -> 118, mandel 49 -> 50, sieve 78, qsort 160 -> 158, loop 847.

## 0.9.75
* **Inlining of small functions on the IR** (`jcmp/jc_opt.j`, `ir_collect` in `jc_lift.j`; off with `-noinl`, off in `-d` builds because the stack of calls is what the leak report and the fault message walk). Before any function is written, every function with less than 160 lines of code is lifted, gets the usual passes and is kept if it has at most 60 instructions that do something. A call to a kept function is replaced by a copy of its blocks: the block of the call is cut in two, the slots of the callee's frame and its stack cells get new places in the frame of the caller (the hint line for the register pass is extended), its temporaries get new vregs, its returns jump to the second half. The arguments are in `x0..x7` at the call already, the result is in `x0`. After that the caller gets all the passes, so value numbering and dead code work across the old border (the copy of a by-value struct parameter, the result copied out).
* Where: a callee of at most 8 instructions anywhere; one of at most 60 only in a block that is in a loop; not recursive; not into a function that is already bigger than 2,500 instructions; at most 12 calls per caller.
* The lifter accepts `bl f` followed by `add sp, sp, #N` when `f` is a runtime helper (`j2k_...`) or has at most 5 parameters and no array parameter (it is a pop of a pushed value, not arguments on the stack): `main` of a program with struct operators is lifted now.
* The assembler knows `fmovi` and the IR knows `fconst` since 0.9.71; here `IR_NOP`, `IR_FCONST` are copied too.
* Test `t284_inline` (clamp with three returns, a struct passed and returned by value, a callee with a loop, nested calls, a double, a recursive function that must not be inlined; checked against Python).
* Measured (best of 5, 0.9.74 -> 0.9.75): **vec3 196 -> 120 ms** (C: 50), the rest unchanged within the noise: fib 67 -> 68, sieve 71 -> 69, matmul 33 -> 32, mandel 45 -> 45, gcd 308 -> 308, nbody 200 -> 198, qsort 155 -> 159. The price: the compiler has 210,000 lines of text instead of 181,000 and compiles itself in 4.1 s instead of 3.1 s (the compiler itself runs about 10 % faster when built with inlining).

## 0.9.74
* **Small copies of structs are loads and stores** (IR pass `op_copy_inline`): `bl j2k_copy` with a size that is known and at most 128 bytes becomes pairs of `ldr` / `str` (a `vec3` is three pairs, not a call with a loop). It runs for the copy of a by-value parameter, the copy of the result, assignments of structs.
* `std/vector.j`: the operators of `vec2 / vec3 / vec4` build the result in place (`vec3 r; r.x = ...; return r;`) instead of calling `vec3::make` (a call with four stores of arguments). `make` stays for users.
* New benchmarks in `tools/bench` with C twins: `qsort` (1,000,000 numbers, J2K 167 ms / C 157 ms) and `vec3` (operators on `vec3`, 3,000,000 steps: **323 -> 197 ms**, C 59 ms; the rest is the cost of the calls and of the struct temporaries: see the plan in `docs/PLAN.md`). Both are in `perf_check.sh` and `run.sh`.

## 0.9.73
* **Three new rules of the text pass** (`jcmp/jc_regs.j`, `pt_rules`), found by reading the inner loop of the n-body benchmark:
  * `fmov dA, dB` followed by lines that read `dA` (at most 4, no write of `dB`): they read `dB`, the `fmov` goes (the same as for `mov xA, xB` since 0.9.72, now also for doubles);
  * an operation that writes `d0` followed by `fmov dK, d0` (and `d0` not needed afterwards): it writes `dK` directly;
  * `add xD, xS, #N` followed by loads and stores through `[xD, #0]` (up to 10 lines, `xS` not written): they use `[xS, #N]`, the `add` goes. (A load that overwrites `xS` itself is the last use.)
* The inner loop of `nbody` went from 100 to 79 instructions.
* Test `t283_copies` (an array of structs of doubles, pairs, compound assignments on fields; checked against Python).
* Measured (best of 7, 0.9.72 -> 0.9.73): **nbody 287 -> 199 ms (-31 %)**, **mandel 56 -> 47 (-16 %)**, fib 72 -> 70, sieve 79 -> 76, matmul 38 -> 41 (noise), gcd 309 -> 311, loop 845 -> 849, alloc 139 -> 138.

## 0.9.72
* **What is known on the way into a block stays** (value numbering over chains of blocks: a block that only one block leads to goes on with the numbers, the stack cells and the facts of the block before it). Two results: (1) **a check that is already known is not made again** (`while b != 0 { a % b }` does not test `b` against 0 for the division by zero a second time; a branch on a value that an earlier branch decided is a plain jump), (2) values and cells are shared over a whole `if` chain.
* **`mul` + `sub` / `add` of a register is one `msub` / `madd`** when nobody reads the product afterwards (before: only for temporaries). The inner loop of `gcd` is 7 instructions now: `cmp`, `b.eq`, `sdiv`, `msub`, `mov`, `mov`, `b`.
* Labels are written only for blocks that a jump goes to (so the text passes see longer runs of plain code: `mov x0, x19` / `mov x1, x20` / `sdiv x2, x0, x1` / `msub x21, x2, x1, x0` becomes `sdiv x2, x19, x20` / `msub x21, x2, x20, x19`). New text rule: `mov xA, xB` is replaced in up to four following lines that read it.
* `b.cc L1` / `b L2` / `L1:` becomes `b.!cc L2` (also when more labels stand between). Without it `fib` was 23 % slower after the other changes (two jumps in a row).
* Hidden: `-irdbg N` ORs bits into the pass mask (256: no chains, 512: no `msub` of registers, 1024: all labels, 2048: no decided branches) to find which part broke something.
* Tests: `t282_facts` (the check of a divisor that is changed between the check and the use, `if` chains on the same value, collatz, nested comparisons; checked against Python).
* Measured (best of 7, 0.9.71 -> 0.9.72): gcd 374 -> 314 (-16 %), fib 73 -> 70, matmul 35 -> 36, mandel 52 -> 53, nbody 284 -> 283, loop 846 -> 850; the compiler has 167,000 instructions instead of 171,600 and compiles itself in 2.9 s.

## 0.9.71
* **Jump threading on the IR:** the boolean that `&&` and `||` make with `mov x0, 1` / `mov x0, 0` and then test again (`cmp x0, 0` / `b.eq`) is gone: a jump goes straight to the right target when the block before it has just set the register to a constant. Blocks that only jump are skipped, and blocks that nobody reaches are not written. `fib` 88 -> 70 ms (-20 %).
* **Double constants in one instruction:** `fmov dN, #imm` for the constants that the instruction can make (2.0, 0.5, 3.5, 31.0 ... eight bits: sign, four bits of fraction, exponent from -3 to 4). In the assembler it is written `fmovi dN, imm8`. New IR operation `fconst`.
* The register pass sees again that a variable is a double when the load is not right in front of the `fmov` (the IR moved things): `mandel` is back to the speed of the code without the IR.
* The assembler knows `stp` / `ldp` with pre- and post-index; the pass that uses them for the frame is OFF (`-stp`): measured 9 % slower on the Cortex-A55 than `sub sp` + two `str`.
* Tests: `t281_thread` (&&, || with side effects, comparison of doubles, bool variables, a loop with two conditions; double constants that fit in 8 bits and some that do not; checked against Python).
* Measured (best of 5, without the IR -> with): fib 88 -> 70, nbody 366 -> 286, matmul 38 -> 37, mandel 55 -> 55, gcd 368 -> 374, sieve 76 -> 82 (noise), loop 851 -> 847.

## 0.9.70
* **Every function that can be lifted is now written from the IR** (before: only when the IR made it smaller). Fewer instructions overall: the compiler has 171,6xx instead of 179,3xx instructions (-4.3 %); compiling it takes 4.7 s instead of 3.6 s (lifting and writing back the text).
* Jumps: when the true branch of a conditional jump is the next block, the jump is made on the opposite condition and the extra `b` is not written (also for double compares: a not-a-number still goes the right way).
* Value numbering does not replace a load of a frame cell by a copy of a register any more (the register pass could not then use the register of the promoted variable directly: `matmul` was slower).
* Round trips `fmov xN, dM` ... `fmov dK, xN` (a double that waits in a whole number register while the code between writes `dM`) are copies between double registers now.
* Measured (best of 5): `nbody` 363 -> 286 ms (-21 %), `matmul` 46 -> 38, `alloc` 138 -> 134, `gcd` 370 -> 362, `fib` 87, `sieve` 79 -> 75; `mandel` 54 -> 61 (the code of the inner loop is the same; probably the alignment of the jumps), `loop` 843 -> 849 (noise).
* Hidden switches: `-noir` (no IR at all), `-irtrip` (lift and write back, no passes).

## 0.9.69
* **The IR optimiser is on by default** (switch it off with the hidden `-noir`). Every function that can be lifted goes through the IR; the result is written back only when it is smaller (fewer instructions) than the text it came from. What the IR does now:
  * **value numbering inside a block** (`jcmp/jc_opt.j`): the same operation on the same values is one value. A value that a register still holds becomes a copy of that register; a repeated **heavy** value (a multiplication, division, square root, or anything made of them: the address `b + i * 56` of an element of an array of structs) is computed once and read from a new stack cell afterwards (the register pass keeps the cell in a register when it can). Frame cells that are plain 8-byte values are numbered by version, so a store followed by a load is seen. `fmov x, d` + `fmov d, x` round trips are removed. This is the first optimisation that the text passes could not do.
  * copies are read through, small constants become immediates, dead instructions are removed (liveness over the registers), constants that need two or more instructions are moved out of loops (`-irlicm`), an allocator on webs exists (`-irra`, hidden, off).
  * `-irtrip` (lift and write back every function, no passes) is kept for tests.
* Measured (best of 5, this phone): `nbody` 330 -> 257 ms (-22 %); `matmul` 45 -> 41; the other benchmarks and the compiler itself are unchanged within the noise (the compiler compiles itself in 3.9 s instead of 3.2 s: the lifting costs time). The code of the compiler has 178,310 instructions instead of 178,466.
* Test `t280_cse` (an array of structs, indexes that change between uses, a call that writes into the array, doubles; checked against Python).
* Performance test: `tools/bench/perf_check.sh` (also `PERF=1 ./run_all_tests.sh`) with a new baseline.

## 0.9.68
* **IR: the first pass on the IR** (`jcmp/jc_opt.j`, switch `-irlicm`, hidden, off by default): the graph of blocks (predecessors, post order, immediate dominators), the loops (a back edge goes to a block that dominates its source) and **constants out of loops**: a whole number constant that needs two or more instructions (such as the 64-bit multiplier of a division by a constant) and is made inside a loop is stored once in a stack cell by a new block in front of the OUTERMOST loop, and the loop loads the cell (the register pass keeps the cell in a register when one is free). Only the functions that the pass changed are written again from the IR.
* The lowering (IR -> text) is better: `mul` + `add`/`sub` of a temporary is one `madd` / `msub`, the block with the exit of `main` is written last (the hint line for the register pass is in the range of `main` now, so the locals of `main` stay in registers after a round trip), and the frame stays a multiple of 16 bytes when extra stack cells are added (it was possible to get a bus error).
* Test `t279_licm` (nested loops, a call in a loop, an early exit, constants used after the loop, doubles; the numbers were checked with Python with 64-bit wrap-around) and the `-irlicm` runs of seven other tests in `run_all_tests.sh`.
* Measured: on this phone (in-order Cortex-A55) the benchmarks do not get faster from this pass (`loop` 855 ms with and without, a division loop 1.47 s with and without): they wait for the multiply/shift chain, not for the constants. The pass is the base for the next ones (inlining, strength reduction, unrolling), so it stays off until it pays.

## 0.9.67
* **`Bit::` — the instructions of the CPU as names of the language** (the first step of "J2K instead of assembly", `docs/syntax-design.md` section 58): `Bit::clz(x)` (bits 0 in front of the first 1), `Bit::ctz(x)`, `Bit::popcount(x)`, `Bit::rotl(x, k)`, `Bit::rotr(x, k)`, `Bit::bswap(x)`. The compiler puts the instruction at the call (`clz`, `rbit` + `clz`, a count of bits, `ror`, `rev`): no call is made. The assembler knows `clz rbit rev ror popcnt neg` now (`popcnt` is four instructions with a vector register). The IR has the operations too (`clz rbit bswap rotr popcnt`) and lifting and lowering work with them. Test `t278` (19 numbers and 6 rotations, checked against Python). The name of the group (`Bit`) is the default of the first version, the owner may still change it.
* Known limit found on the way: the smallest whole number cannot be written as a literal (`-9223372036854775808` reads as 0): write `-9223372036854775807 - 1`.

## 0.9.66
* **The IR is made from the compiler's own code (`jcmp/jc_lift.j`, design: `docs/design/03-ir.md` section 8):** a function that the compiler wrote as assembler text is read into the IR (blocks, three-address instructions, stack temporaries as fixed cells of the frame, a compare and its jump as one jump) and can be written back (`-irtrip`, hidden; `-irstat` says which functions can be lifted, `-irdump` prints the IR). 64 of 67 functions of a typical program can be lifted (the rest: atomics, 32-bit floats, `defer`, calls with more than 8 arguments). With `-irtrip` the whole test suite and the compiler itself work (the compiler built this way passes all tests). Nothing changes in the normal code yet: this is the base for the passes that follow.
* **Fixed (an old fault found by this work):** a local struct that has a `String` or a dynamic array in it (`P p; p.name = "bob";`) did not start as zeros, so assigning a field freed what the stack held before (a crash when the stack was dirty); it starts as zeros now (also arrays of such structs and structs inside them). Test `t277`.
* `./run_all_tests.sh` uses the newest compiler (`bin/jcmp`) when `JCMP` is not given (it used the frozen assembly compiler, of which only the first tests work); `SEED=1` still runs the old one.
* A `-d` program that stops with a segmentation fault now also says the address, the place of the instruction (`pc`) and the caller.
* Fixed: a negative number in the output of the register pass (`rg_int`).

## 0.9.65
* **The IR (first step, `docs/design/03-ir.md`):** `jcmp/jc_ir.j` holds the intermediate representation of the compiler's second generation of passes: functions as basic blocks of three-address instructions on virtual registers (whole numbers and doubles), explicit `load` / `store` with a width, slots for the frame, calls with their arguments, jumps with conditions; a printer and a checker (every block ends with exactly one jump or return, every operand exists, double and whole-number operations get the right class). A hidden `jcmp -irtest` builds two functions, checks and prints them (test `t276`). Nothing in the generated code changes yet.

## 0.9.64
* **`-d` finds more:** a block that is **freed twice** (or a pointer that did not come from `alloc`) stops the program with a stack trace; a block that is **written after it was freed** is found (freed blocks are filled with 221 and kept for a while: a changed byte is reported when the block leaves); the **leak report names the function** that made each block (`leak: 64 bytes made in leak`). Tests `t273`, `t274`.
* **`-Wmoved` also for `p[i]` and `p^` after `move(p)`** (before: only when the variable itself was read). Test `t272` (with `-st`).
* **Pools reuse the pieces that were given back:** `free[b]` of a piece in the middle makes its room available to the next `alloc[pool[n] >> int^ q]` (first fit). Test `t275`.
* **Fixed (found by the new checks):** `ks.push(Node::Name("x"))` — a struct that frees itself, made by a call and pushed into an array — copied the struct and then freed the temporary, so the array held freed memory; it moves now. An array of structs that free themselves (`Node[] ks`) frees every element when it is freed (before: only the array, the elements' memory leaked); the copy that a data enum makes of such an array moves the elements.
* A `-d` program checks the size of `free[p = n]` with a separate call (the variable is made null as before).

## 0.9.63
* **The bracket forms of memory** (chosen by the owner, `docs/syntax-design.md` 57): `alloc[int^ p = 32];` (a pointer declaration with its number of elements), `alloc0[int^ p = 32];` (zeroed), `free[p];` / `free[p = 32];`, `grow[p = 64];` (a bigger block with the old content), `arr[n]` (= `arr(n)`), and **pools**: `alloc[int^ pool = 32];` then `alloc[pool[12] >> int^ a];` takes 12 elements from the pool into `a`; `free[a];` gives back only that piece; `free[pool];` everything. The forms with parentheses stay. Test `t271`.
* `Mem::alloc0`, `Mem::take`, `Mem::grow_slot`, `Mem::free_checked` in the prelude.

## 0.9.62
* **The mascot:** the shadow of the Moon on the Earth is the shape of the letter J when the Moon is the letter J (before: a round spot). The ray to the Sun is followed to the plane of the flat letter and the place where it meets the plane is looked up in the letter; a full Moon still gives a round shadow.

## 0.9.61
* **A new heap allocator** (`std/prelude.j`, `struct Mem`; design: `docs/design/04-memory.md`, option M2): blocks of up to 2048 bytes have **size classes** (a list of free blocks for each size: `alloc` and `free` take a few instructions); bigger blocks are on one list ordered by address, a block is **split** when the rest is at least 64 bytes and a freed block is **joined** with the free blocks next to it. Before: one list, first fit, no splitting and no joining (a program with many frees got slower and slower). A benchmark of 3 million mixed `alloc` / `free` (`tools/bench/alloc.jk`): 0.18 s -> 0.11 s; with many live blocks of different sizes the difference is much bigger.
* **No lock before the first thread:** the heap is locked only after `Thread::create` or a `#multithread` loop started a thread (the lock was the biggest part of the cost of one `alloc`).
* **A literal index is an offset:** `p[1]`, `a[3]` is one load with a constant offset (`ldr x0, [x0, #8]`); before it was calculated at run time.
* Tests: `t270` (40000 random allocations of all sizes, every block checked for overlap); `t140` asks for the same size class when it expects the block to be reused.

## 0.9.60
* **`Mem::copy` and `Mem::set` work 8 bytes at a time** (they worked one byte at a time): copies and fills of `String`, `T[]` and everything built on them are faster. Test `t269` (every length 0..40 from every alignment).

## 0.9.59
* **Calls with two to four arguments do not use the stack for the arguments** when the code that makes them is plain (no call, no stack): the earlier values wait in `x10`..`x14` (or `x5`..`x7`) and are moved into `x0`, `x1`, ... just before the call, and the optimiser then often leaves only the moves that are needed (`mov x1, x22 / mov x0, x20 / bl gcd`). Before: every argument was pushed and loaded again. Test `t268`.
* **Functions that own memory** (a `String`, `alloc`, a struct that frees itself) can now keep their other locals in registers too; only a function with `defer` (and a program with `try`/`catch`) is left alone.
* The search for "this register is not needed afterwards" knows that a call does not read `x8`..`x15` and does not touch `d8`..`d15`.

## 0.9.58
* **A real register allocator** (`jcmp/jc_regs.j`): a live variable analysis (a backward dataflow over the lines and jumps of a function), the live interval of every local, and a **linear scan** over the intervals. Locals whose lives do not meet share a register, so more than seven locals can live in registers over a function; if the registers are all taken, the local that is used least stays in memory. Whole numbers and pointers go to `x19`..`x25`, doubles to `d8`..`d15`.
* **Doubles stay in floating point registers:** the left operand of a float operation waits in `d16`, `d17`, ... (before: in an x register or on the stack), the operands of an operation go to `d0` and `d1` without a trip through x0, and the optimiser (value numbering of registers, copy forwarding, removing moves that nothing reads, `ldr dN, [..]` / `str dN, [..]` instead of a load and a move) removes most of the moves between x and d registers. The assembler knows `fmov dN, dM`, `ldr dN, [..]` and `str dN, [..]`.
* **More plain code is kept in registers:** the left operand also waits in a register when the right operand is a path through a struct (`b[j].x`, `p.pos.y`) and a call of `__fsqrt` / `__ffloor` / `__fceil` / `__ftrunc`; `add xA, xA, #N` before a load or store goes into the address (`ldr x0, [x0, #8]`); a dead `add x0, x29, #N` in front of a load is not an address-taken slot any more.
* **Fixed (an old gap):** `b.len` on an array parameter of structs (`void f(Body b[])`) did not compile ("this value has no fields").
* **The mascot:** when the Moon is the letter J its shadow on the Earth is a J too (before: a circle).
* Measured (ms, `clang -O2` in brackets): `fib(35)` 87 -> 72 (61), a sieve of 5 million 60 (76), a 200 x 200 matrix product 36 -> 30 (28), a Mandelbrot set 72 -> 49 (47), n-body 593 -> 321 (115), gcd 339 -> 347 (262). Test `t267` (n-body on an array of structs, checked against a C program).

## 0.9.57
* **Faster floats and array access:** a float literal is worked out when the program is compiled (`0.5` is one `mov` of its bits, before: five instructions at run time; checked against Python bit by bit, test `t266`). The left operand of an operator waits in a register also when the right operand is an array element, a float, a cast or a group of plain things (before: pushed on the stack). The base address of a global or local array with a big offset is added after the index (no push). 
* **Register pass, second step:** the old value of a register is saved in the frame slot of the variable that moved (no change of `sp`); a variable needs 4 weighted uses (was 6); the moves that are left are removed more often (a copied register is used directly: `mov x1, x20 / mul x0, x0, x1` becomes `mul x0, x0, x20`, `cmp` on registers), and the search for "not needed afterwards" follows up to 400 lines.
* Measured (ms, `clang -O2` in brackets): `fib(35)` 99 -> 87 (65), 300 million `s = s + i % 7` 767 -> 747 (200), a sieve of 5 million 98 -> 60 (75), a 200 x 200 matrix product 62 -> 36 (30).

## 0.9.56
* **Faster code, third step: a register pass** (`jcmp/jc_regs.j`, `-noregs` switches it off). In a function, the whole-number locals that are used most (weighted by how deep in loops they are used, at most seven) live in the registers `x19`..`x25` instead of the stack frame; the registers are saved at the start and given back at the end of the function. The compiler tells the pass which locals are plain 8-byte values; a local whose address is taken, a function with owners/`defer` (the cleanup chain), with a `#multithread` loop, and every program with `try`/`catch` are left alone. A second part removes the moves that are left (`mov x0, x19 / mov x10, x0` becomes `mov x10, x19`, `cmp` on registers, `add x20, x10, x0`) after finding out that the register is not needed afterwards by following the code. Test `t265`.
* Measured (ms, `clang -O2` in brackets): `fib(35)` 105 -> 99 (65), 300 million `s = s + i % 7` 881 -> 767 (200), a sieve of 5 million 143 -> 98 (79), a 200 x 200 matrix product 85 -> 62 (28).

## 0.9.55
* **`jcmp -space` is the pixel picture now** (colour, half-block pixels). The compiler looks at the terminal (`COLORTERM=truecolor` or `24bit`) and, if there is no 24-bit colour, shows the ASCII picture instead. `jcmp -space ascii` forces the characters, `jcmp -space pxg` gives white, grey and black pixels; a speed number can follow.
* The J is a little smaller and has the colour of the Moon; the orbit line is gone: only the Earth and the Moon (and the stars) are left.

## 0.9.54
* **The mascot in pixels (two ways to compare):** `jcmp -space px` draws it with half-block pixels in colour (blue sea, green land, white clouds, warm city lights, a gold J, a blue air glow); `jcmp -space pxg` draws the same picture in white, grey and black. Plain `jcmp -space` is still the ASCII picture. A speed number can follow (`jcmp -space px 600`). Needs a terminal with 24-bit colour.

## 0.9.53
* **The mascot's Moon follows its phase:** at a full Moon there is no letter; as the Moon wanes or waxes the J fades in on the surface, and from a half Moon down to a thin crescent the Moon itself becomes the letter J (drawn flat, facing us, glowing).

## 0.9.52
* **`examples/solar.jk` is in colour now** and no longer dull: every ball is lit by the sun and has its own surface (continents, clouds and ice caps on the Earth, bands and the red spot on Jupiter, the rusty Mars, the grey Mercury and Moon, the cream clouds of Venus), the rings of Saturn go behind and in front of the ball, a sun with a limb and a corona, faint orbits, an asteroid belt, twinkling coloured stars, glow and vignette. It uses `Screen` (like the black hole) and takes the size of the terminal. Test `t242`.
* **The mascot (`jcmp -space`)** has an air glow round the lit edge of the Earth and the lights of the cities on its night side.

## 0.9.51
* **`str(x)`** makes a `String` from a number, a character, a `bool` or another String: `str(42)`, `str(-7)`, `str(2.5)`, `str(1.5e20)` (`1.5e+20`), `str('x')`, `str(true)`, an unsigned `u64` up to 18446744073709551615. Floating point numbers print with up to 15 significant digits and no zeros at the end. Test `t262`.
* **Any number of array parameters, in any place:** `int dot(int a[], int b[])`, `void scale(int a[], int k, int out[])` (before, one array parameter and it had to be the last). Methods too. Test `t263`.
* **`move(ps[i])` on an element of an array** of a struct that frees itself: the element goes to a new owner and the array slot is emptied (`Person t = move(ps[1]);`). Test `t264`.
* **Fixed:** a local array of structs that free themselves now starts as zeros, so `ps[0] = make(...)` no longer frees garbage.

## 0.9.50.1
* **Docs:** the status tables of `README.md` and `README.th.md` (they still said that dynamic arrays, `cin` and threads were missing) and a section "The standard library at a glance" in `docs/LANGUAGE.md` now describe what the language and the libraries really have.

## 0.9.50
* **Two functions with the same name are an error** ("this function is defined twice"). Before, the second one silently replaced the first, which hid a fault in 0.9.49 (a new library function got the name of an old one and three tests failed). Test `t261`.
* Faster `x += e`, `x -= e`, ... on a plain variable: the peephole pass makes the six lines into four (300 million `s = s + i % 7`: 1030 -> 882 ms).

## 0.9.49
* **Strings can be ordered:** `a < b`, `a > b`, `a <= b`, `a >= b` on a `String`, a text, or a mix (by the codes of the bytes, like `strcmp`; a capital letter comes before a small one, `"é"` after `"z"`). Sorting a `String[]` with `<` works (test `t256`).
* **Fixed:** `@name` where `name` is a variable bound in a `switch` to a struct that frees itself (`Result::Ok(doc)`) is now the pointer to that struct (before, the address of the binding itself); so `total(@doc, ...)` works.
* The trace of a panic shows library names without the leading underscores (`Arr::nullerr`, was `::Arr::nullerr`).
* **Four larger test programs** whose output was checked against Python (8 queens and the longest Collatz chain, word counts and text functions, numerical integration and a determinant, generics with JSON and exceptions): `t257` - `t260`.

## 0.9.48
* **Fixed (an old fault):** a loop `for i in lo..hi` with a **variable** at the start of the range did not compile ("this value has no fields"), only a number worked (`for i in 0..hi`). `for i in lo..hi`, `for i in lo + 1..hi + 1`, `for i in 0 - r..r` work now (test `t255`).
* **gfx, drawing and effects on `Screen`:** `line` (Bresenham), `rect`, `fill_rect`, `circle`, `fill_circle`, `blend` (mix a colour into a dot), `gradient_v`; effects on the whole picture: `vignette`, `scanlines`, `brightness`, `invert`; `lit()` counts the dots that are not black. Checked by counting (a diagonal of 20 dots, a rectangle of 24, a filled circle of radius 5 of 81 dots, a circle border of 28).

## 0.9.47
* **More of the math library** (parts chosen as before with `using math::NAME;`; `using math;` takes all): **`quat`** (rotations as quaternions: `quat::from_axis_angle`, the product `q * r` (turn by `r`, then by `q`), `conj`, `normalize`, `rotate(vec3)`, `slerp`), **`complex`** (`cplx`: `+ - * /`, `-z`, `==`, `conj`, `abs`, `arg`, `exp`, `powi`, `from_polar`) and **`stats`** (`Stats::sum mean min max variance stddev median` on a `double[]`). Checked by hand: a quarter turn about y turns (1, 0, 0) into (0, 0, -1), (1 + 2i)(3 - i) = 5 + 5i, e^(i pi) = -1, (1 + i)^4 = -4.

## 0.9.46
* **Fixed (an old fault):** an index that contains `.len`, like `a[a.len - 1]`, gave the address of the element instead of the element (for a String, a `T[]`, and a fixed array): the `len` inside the index left the "finished" mark of the outer lvalue on. `v[v.len - 1]`, `s[s.len - 1]` and `m[m.len - 1][2]` work now (test `t252`).
* **Standard library:** `Path` (`join name parent ext stem`), `Hex` (`encode`, `decode` as a `Result`) and `Base64` (`encode`, `decode` as a `Result`), checked against `base64` and `xxd`.
* A clearer message when `self` is used in a method that does not have it as its first parameter (`int name(self) { ... }`).

## 0.9.45
* **Faster code, second step:** a **peephole pass** (`jcmp/jc_peep.j`, `-nopeep` switches it off) shortens the assembler text of the whole program: a store followed by a load of the same place, a push that is popped at once, `mov x1, N` + `add/sub/cmp`, a comparison used as a condition (`cmp` + one conditional branch instead of making 0 or 1 and testing it), a jump to the next line, a store with its address worked out first, and the left operand that waited in a register. **Loops** have a better shape: the condition at the bottom (`for i in a..b` and the C form), one jump a turn instead of three. **Array elements**: the index is worked out first and the base address is added after (no push), a power-of-two element size is a shift; the **address of the target of an assignment** waits in a register when the right side has no call. A division by a literal does not load the divisor any more.
* Measured (ms, best of 3; `clang -O2` in brackets): `fib(35)` 211 -> 93 (71), 300 million `s = s + i % 7` 1554 -> 1030 (232), a sieve of 5 million 276 -> 144 (72), a 200 x 200 matrix product 130 -> 80 (28).

## 0.9.44
* **Faster code (first step of the speed work):** the left operand of a binary operator no longer goes through the stack when the right operand is made of plain numbers and variables: it waits in a register (`x10`..`x14`), and a right operand that is one number or one variable is loaded straight into `x1`; a variable is read with one instruction (`ldr x0, [x29, #N]`, not an address and a load); assigning to a plain variable no longer pushes its address; `/` and `%` by a whole-number literal use a multiplication (`smulh`) and a shift instead of the slow `sdiv` (checked against `sdiv` on 164 000 values, edges of 64 bits included). New instructions in the assembler: `msub`, `madd`, `smulh`, and `lsl/lsr/asr` with a number.
* Measured against `clang` on this phone (best of 3, ms): `fib(35)` 211 -> 136, a loop of 300 million `s = s + i % 7` 1554 -> 1105, a sieve of 5 million 276 -> 186, a 200 x 200 matrix product 130 -> 89 (`clang -O2`: 71, 232, 72, 28). The programs are in `tools/bench` (private).
* The results are the same as before: a test with many forms of expressions (precedence, calls with side effects in operands, floats, chars, arrays) must give the same output as the old compiler.

## 0.9.43
* **A call can go on after a value in parentheses:** `(a + b).dot(c)`, `(s + t).len`, `(u * 2.0).z`, `(a + b).length()`.
* **`-v` on a struct** calls its `operator ... neg(self)`; `vec2/3/4` have it.
* **`2.0 * v`** is the same as `v.mul(2.0)` (a number on the left of `*` and a struct on the right); a number on the left of `/` is still an error that says so.
* Docs: a section on operator methods and the math libraries in `docs/LANGUAGE.md`.

## 0.9.42
* **The mascot is real ASCII art:** the shading uses a rich ramp of 66 different characters, letters and signs, from light to dense (`.'`^",:;Il!i><~+_-?][}{1)(|/tfjrxnuvczXYUJCLQ0OZmwqpdbkhao*#MW&8%B@$`), not only a few dots; and the **edges** of the Earth and the Moon are drawn with characters that follow the line, chosen by which quarters of the cell the shape covers: the right limb of a ball is `)`, the left `(`, the top `"`, the bottom `_`, the diagonals `/` and `\`.

## 0.9.41
* **The mascot is smoother and more real:** four rays for every character (2 x 2, averaged) so that the edges of the Earth and the Moon and the steps of light are smooth; a **dither** (a fine 4 x 4 pattern of Bayer) chooses between the two nearest characters of the ramp, so a slow change of light looks like a smooth gradient; the edge between day and night is soft; the Earth has **lands with shores, clouds that drift faster than the ground**, ice at the poles and a bright spot of the Sun on the sea; the Moon has **craters** (a darker floor, a lighter rim) besides its dark seas.

## 0.9.40
* **The mascot (`jcmp -space`) redone as asked:** the **Earth** in the middle (a ball with sea, lands, ice at the poles, turning on its axis), the **Moon** going round it and **the letter J on the Moon**: the J is raised from the Moon's surface and turns with the Moon about the Moon's own axis (a turn in 40 s of the film; there is a J on the front and one on the back so that one of them is always turned to us; the J glows a little, like a logo, even where the Sun does not light the Moon). The shading is the ramp ` .:-=+*#%@` by the angle between the surface and a **fixed Sun** (from the left and the front); what the Sun does not light is left black, so the Moon shows its phases.
* **Slower:** the default is `1 s = 30 min` of real time (x1800; before x7200); the Earth turns in 48 s, the Moon goes through its phases in 23.6 minutes; `jcmp -space N` sets N. The Moon starts where the **real Moon is now** (its phase is computed from the clock of the computer: a new moon was on 2000-01-06 18:14 UTC, the month is 29.530588853 days) and the **real UTC clock and date** are shown, next to how much time has passed in the film.
* **The lines under the picture:** the real time, the time scale (`1 s = 30.0 min (x1800)`, the turn of the Earth, the cycle of the Moon in the film), the phase of the Moon and the real light times (Sun 8 min 19 s, Moon 1.28 s), and the **scale** of the picture (`1 row = 855 km`; the Moon is drawn at 1.70 Earth radii with the radius 0.62, real 60 and 0.27, so that it fits and the J can be read).
* **Sizes:** 50 x 20 characters, or finer in a bigger terminal: 60 x 24 (62 columns, 29 rows), 76 x 30 (78 x 35), 100 x 40 (104 x 46); zoom the terminal out (smaller letters) to get a bigger picture.

## 0.9.39
* **Finer picture where the terminal is big enough:** the mascot is 50 x 20 characters in a small terminal, **60 x 24** from 62 columns and 28 rows, and **76 x 30** from 78 columns and 34 rows. The globe and the Moon are the same size compared with the picture, but every character is smaller, so there is more detail.
* **The Moon is made of digits** (`1 7 3 5 2 9 6 0 8 @`), the Earth of letters, so that they can be told at a glance, and the word `MOON` stands under the Moon. **What the Sun does not light is left black**: a crescent or a half moon shows only the lit part (no earthshine and no rim on the dark side).

## 0.9.38
* **The Earth is fuller and the Moon easy to see:** the shading uses a ramp of letters only (`. : - + c v u n x z X Y U J C L Q 0 O Z m w q p d b k h a o M W & 8 % B @ $ #`, no thin punctuation) and a curve that lifts the middle tones; the sea and its lines are brighter, the grey of the characters starts higher, there is more light on the night side. The Moon is bigger (radius 0.40 of the Earth's, a little more than real 0.27, still not to scale), brighter, its dark side shows the light of the Earth, and its edge is lined so that the whole disc can be seen even as a crescent.
* The lines under the picture are shorter (`x7200  Earth 11.9 s  Moon 5.4 min`, `UTC 14:29:23  +27.7 min`).

## 0.9.37
* **The mascot (`jcmp -space`) is the Earth with the Moon, with real times.** The ring is gone. The Earth (with the letter J raised on it, in black, white and grey) **turns on its axis** (west to east, the axis leans its real 23.44 degrees) and **goes round the Sun**, and the **Moon** goes round the Earth (its orbit leans 5.14 degrees) and **shows its phases**: new, crescent, half (quarter), gibbous, full, waxing or waning, from the real angle between the Sun and the Moon. When the J turns to the far side only the plain globe is seen; on the night side it is dark. The Moon and the Earth throw shadows on each other (eclipses). The times are real: one turn of the Earth 23.93 h (86 164.1 s), one turn of the Moon 27.32 days, one year 365.26 days; the film is `N` times faster than real time (`jcmp -space N`, default 7200: the Earth turns in 12 s, the Moon in 5.4 min) and the lines under the picture say the times for this speed, the Earth time (UTC clock and how much time has passed in the film), the phase of the Moon and the real **time the light needs**: Sun to Earth 499 s (8 min 19 s, from 149 597 870.7 km / 299 792.458 km/s), Moon to Earth 1.28 s; the Sun that lights the Earth is where it was 499 s before. The Moon is drawn nearer and a little bigger than real (not to scale) so that it fits.

## 0.9.36
* **The mascot is a globe with the letter J on it** (the J as the world), in **black, white and grey only** (no more orange): a ball shaded with the sun on one side and a grey night on the other, with fine lines of latitude and longitude, a white letter J raised from the surface (the shading bends at the edges of the letter so that it stands out), a glow at the rim, a spot of reflected light on the sea. The sun goes slowly round the globe so the light and the shadow move over the J; the globe rocks a little so that the letter seems to be on its surface. A thin ring leans round it like the axis of the Earth (23.44 degrees); its gas goes round with Kepler's law and the real mass of the Earth (GM = 398 600 km^3/s^2, 1.2415e-3 rad/s at the surface, 1500 times faster in the film), the globe throws its shadow on the ring and the ring on the globe, and the sun glints on it here and there in whitish grey. Without a 24-bit colour terminal it is plain characters.
* Less clutter than 0.9.35: no belts, small moons or ringlets.

## 0.9.35
* **Fixed (serious, my mistake in the release of 0.9.34):** the source of 0.9.34 on GitHub had a half-written change in `jcmp/jc_logo.j` and could not be compiled (the released binary `jcmp` was fine). This release has a source that builds (`./bootstrap.sh` passes) and the finished change: 
* **The mascot, more detail:** the J hangs lower, so that the plane of the rings crosses its upper part and its tail shows below; finer shading with a long ramp of 68 characters; belts of clouds on the planet that turn with it; fine ringlets in the rings, the thin F ring and the Encke gap; three small moons that run beside the rings at their real distances (Prometheus, Pandora, Janus) with Kepler speeds; **shadows are grey** (the night side, the shadow of the rings and of the planet), and the sun **glints on the rings** here and there in whitish grey.

## 0.9.34
* **The mascot is 50 x 20 characters** and shows **Earth time** under the picture: the clock of the computer now (UTC, `HH:MM:SS`) and how many hours have passed on the planet in the film (`film = 12.4 h`, from the speed N).

## 0.9.33
* **The mascot looks like a lit planet:** with a 24-bit colour terminal (`COLORTERM=truecolor`, as in Termux) the characters get colours: the J has a day side (warm gold), a night side (dark blue) with a soft edge between, a bluish glow at its rim where the atmosphere is seen edge-on, and a small bright spot of reflected light; the rings are sand-coloured (the C ring greyer); the shadow cast by the rings and by the planet is bluish dark; stars are pale blue-white. Without that variable it stays plain characters.
* **`jcmp -space N`:** N is how many times faster than real time the planet and rings go (default 1500; 4000 was too fast to read the letter). The line under the picture says it. Saturn's real ring radii, Kepler speeds from its real mass, its 10.56 hour day and its 26.73 degree tilt are used at any speed.

## 0.9.32
* **The mascot with real physics (Saturn's numbers):** the rings have their real radii (C ring 74 658 - 92 000 km, B ring to 117 580 km, the Cassini division to 122 170 km, A ring to 136 775 km, the planet 60 268 km) and their gas goes round with Kepler's law and Saturn's real mass (GM = 3.793e7 km^3/s^2: omega = 4.16e-4 rad/s at one planet radius, falling with radius^-1.5). The planet turns once in its real 10.56 hours, and its axis leans its real 26.73 degrees. The film runs 4000 times faster than real time (written under the picture). The view does not swing any more: all the motion is real motion, so the J turns as the planet does.
* Array lists (`double a[3] = {1.0, 2.0, 3.0};`) are confirmed by the owner (docs/syntax-design.md section 56).

## 0.9.31
* **The mascot is Saturn:** the solid J is the planet; it has rings like Saturn's (a faint inner ring, a bright broad ring, a dark gap, an outer ring) whose gas goes round by Kepler's law (the inner part is faster, in clumps that move from left to right in front). Light and shadow: the J is lit from above, the rings throw a shadow on the lower part of the J, and the J throws its shadow on the rings. The view swings and breathes with two slow motions that do not repeat together, so the turning no longer looks stiff.

## 0.9.30
* **The mascot (`jcmp -space`) in 3D (isometric):** a solid J (an extruded letter) seen from above at the isometric angle, lit from above so that its top faces, front and sides get different characters (`.:-=+*#%@`), with four small balls that go round it on dotted ellipses by Kepler's laws (the J is at a focus; a ball is faster near the J; period ~ radius^1.5). The view turns a little to and fro, which makes the picture look solid; the J and the balls hide the orbit dots behind them. Every character is one ray into the scene (ray marching with distance functions), written in J2K inside the compiler.
## 0.9.29
* **The mascot (`jcmp -space`) like Saturn:** the J is the planet and four thin rings (with a gap, like Saturn's) lean 45 degrees round it, a little slanted. The ring stays where it is; its gas goes round, the inner rings faster, as clumps of brighter characters. A cleaner, slimmer J with a hook that curls up. Under the picture: `created by J2k-studio`, and how to stop.

## 0.9.28
* **The mascot:** `jcmp -space` shows the J2K logo in ASCII style until you press Ctrl-C or Enter: a J drawn with shaded characters (`.:-=+*#%@`) and a soft halo, a ring that leans 45 degrees and turns round it (in front of and behind the letter), twinkling stars, 24 frames a second. It reads the size of the terminal first and shows a small picture (48 x 18 characters) in the middle. It is written in J2K inside the compiler without any library (`jcmp/jc_logo.j`). `-spcae` and `-speac` do the same; it is not listed in `-help`. Plain characters: it works in any terminal (at least 50 x 20).
## 0.9.27
* **Example `examples/logo.jk`:** the J2K logo: a glowing J, a ring tilted 45 degrees that turns around it (with two beads running on it), twinkling stars, 24 frames a second (paced by the clock). Small and of a fixed size (64 x 40 dots, about 25 KB of memory).
* `Screen.add(x, y, r, g, b)` adds light to a dot.

## 0.9.26
* **Array lists:** `double dist[3] = {12.0, 18.0, 25.0};`, `int primes[] = {2, 3, 5};` (size counted), also for global arrays (constants). Values not given are zero. One dimension, not structs yet (docs/syntax-design.md section 56, waiting for the owner's confirmation of the form).
* **Colour in gfx:** `using gfx::screen;` gives `Screen::make(w, h)`: a picture of rgb dots (`set`, `set_packed`, `get`, `clear`, `glow` = bloom, `frame`, `show`, `begin`, `end`); two dots in each character cell with 24-bit colour codes. `Screen::rgb(r, g, b)` packs a colour. `using gfx::canvas;` still gives the character `Canvas`; `using gfx;` gives both.
* **Terminal (stdlib):** `Term::cols()`, `Term::rows()`, `Term::key_pressed()` (a line + Enter typed; nothing is waited for and the terminal is not changed). The examples stop on Ctrl-C or Enter.
* **Examples:** `examples/blackhole.jk` is the colour version (hot red-orange gas, bluer where it comes towards us, the thin blue ring of light that went round the hole, glow, stars; it takes the size of the terminal); the character version is `examples/blackhole_ascii.jk`. `Math::min_int`, `Math::max_int`.
* **Docs:** conditions have no parentheses and `{` ends them (no ambiguity); array lists.
* **Housekeeping:** `ship.sh` refuses to release while untracked files lie in the folder (a binary and private files had been committed by mistake in 0.9.20 - 0.9.25).

## 0.9.25
* **Examples run until Ctrl-C** when no number of frames is given (`solar`, `blackhole`; `solar 300` stops after 300 frames). Before, they stopped by themselves after a fixed number of frames.
* **Solar system:** every orbit fits the screen; planets move on ellipses by Kepler's law and are lit by the sun (the side away from the sun is dark); moons, the ring of Saturn, an asteroid belt, twinkling stars.
* **Black hole:** the disk is hotter inside (T ~ r^-3/4), turns faster inside, the side that comes towards us is brighter (Doppler boost) and light that climbs out of the hole loses energy; two rays per character smooth the edges; the view nods slowly.
* **gfx:** `Canvas.ball_lit(centre, radius, ramp, to_light)` lights a ball from a given direction; the shadow side still shows the faintest character.

## 0.9.24
* **gfx library:** `#import <gfx>` once, then `using gfx::canvas;` (loads `math::vector` too). `Canvas::make(w, h)`, `clear`, `put`, `get`, `text`, `plot(vec3, char)` (perspective, nearest wins), `line`, `ball(centre, radius, ramp)` (shaded ball), `frame`, `show`, `clear_screen`, `free`. Fields `view` and `wide` set the perspective and the character shape.
* **Examples:** `examples/solar.jk` is shorter with the Canvas; new `examples/blackhole.jk`: every character follows a ray of light bent by gravity (the disk around the hole shows up bent over the top).

## 0.9.23
* **Example `examples/solar.jk`:** an animated ASCII solar system (sun, five planets, orbits, shading, perspective, z-buffer) written with `vec3`, `mat3` and operators. Run: `jcmp examples/solar.jk -o solar && ./solar` (needs a terminal of 100 x 37).

## 0.9.22
* **`vec`:** `vec pos = {1.0, 2.0, 3.0};` is a `vec3` (the number of values says which: 2, 3 or 4). Elsewhere (parameters, fields, results) write `vec2`, `vec3`, `vec4`.
* **Swizzle:** `v.xy`, `v.zyx`, `v.xxyy`, `c.rgb` make a new vector from some components of a `vec2/3/4` (letters of `xyzw` or of `rgba`, not mixed); a single letter (`v.r`, `v.y`) is the component itself and can be assigned. A swizzle with several letters is read only.

## 0.9.21
* **JSON (stdlib):** `Json::parse(text)` gives a `Result<JsonDoc, Error>` (an error says what and at which byte); a `JsonDoc` is a table of nodes (a node is a number, -1 = none): `root get at len has name_of text number integer boolean is_null kind_of dump`. `Json::quote(s)` and `Json::num_text(x)` make JSON text. Strings are decoded (`\n`, `\u00e9`, surrogate pairs to UTF-8).
* **Fixed:** a data enum member with a parameter named `s` (`Name(String s)`) clashed with a name made by the compiler.
* **Fixed:** `return v;` of a name bound in a case to a struct that frees itself (for example `Result<JsonDoc, Error>::unwrap`) is a move now: the struct is copied out and the enum's copy is emptied. Before, `Result<T, E>` with such a `T` did not compile.
* Warnings about passing a large struct by value are not given for generic instances.

## 0.9.20
* **Operator methods:** a struct method declared with the word `operator` can be used with an operator: `+` calls `add`, `-` calls `sub`, `*` calls `mul`, `/` calls `div`, `==` / `!=` call `eq`; `a += b` (also `-= *= /=`) is `a = a.add(b)`. Example: `operator vec3 add(self, vec3 o) { ... }`, then `p = a + b * 2.0;`. A struct on the left only (`v * 2.0`); `2.0 * v` is an error that says so. A method without `operator` is never called by an operator.
* **Renamed:** the math types are `vec2 vec3 vec4 mat3 mat4` (lower case), and their `add sub mul div eq` are operators.

## 0.9.19
* **One import for the math library:** `#import <math>` once, then `using math::vector;`, `using math::matrix;` or `using math;` choose the parts (only those are compiled in). This replaces `#import <vector>` / `#import <matrix>` of 0.9.18.

## 0.9.18
* **Math libraries:** `#import <vector>` gives `Vec2`, `Vec3`, `Vec4` (make, zero, splat, add, sub, mul, div, neg, dot, cross, length, distance, normalize, lerp, min, max, abs, reflect, eq); `#import <matrix>` gives `Mat3`, `Mat4` (identity, scale, rotate_x/y/z, mul, mul_vec, transpose, and for `Mat4` translate, point, direction, project, perspective, look_at). Operators (`a + b`, `pos += vel * dt`) and swizzle come later (docs/syntax-design.md section 55).
* Warnings inside the built-in libraries are no longer shown to the user.

## 0.9.17
* **`Sha256`:** `Sha256::hex(text)` and `Sha256::file(path)` (a `Result`) give the SHA-256 digest as 64 hex digits. Checked against `sha256sum`, also on a 1 MB binary.

## 0.9.16
* **`Proc`:** `Proc::run(cmd, args)` runs a program and returns its exit code; `Proc::output(cmd, args)` returns what it printed. The program is looked for in `PATH` unless its name has a `/`; 127 means it could not be started.

## 0.9.15
* **UTF-8 text:** `s.count()` (characters), `s.chars()` (a `String[]`, one character each), `s.char_at(i)`; `upper()` / `lower()` handle Latin-1, Latin Extended-A, Greek and Cyrillic. `len` still counts bytes.

## 0.9.14
* **`Num::parse_int(s)` / `Num::parse_double(s)`** return a `Result<…, Error>` (kind `Parse`) instead of throwing, so `int n = Num::parse_int(s)?;` works.

## 0.9.13
* **A panic prints where it happened:** after `panic: <what>` the running functions follow, innermost first (`  at inner`, `  at outer`, `  at main`; methods as `Type::name`).
* **`using enum` works for data enums:** after `using enum Shape`, `switch` can use the short member names (`Circle(r):`).
* The limit of structs in one program is 256 (was 80).
* New in the assembler/compiler: `.quad`, `.asciz`, and the built-in `__fp()` / `__fntab()` (used by the trace).

## 0.9.12.1
* **Methods and `.len` on any String / array expression:** `"  text ".trim().len`, `s.trim().upper()`, `Env::args().len`, `words().join("+")`, `"MiXed".upper()` (before, only on variables and on the result of a call).
* A moved value that is used again by a method call (`b = a; a.len()`) gets the `-Wmoved` warning, like a plain read.

## 0.9.12
* **`Math` is complete:** `exp log log2 log10 pow sin cos tan asin acos atan atan2 sinh cosh tanh cbrt hypot fmod round sign clamp lerp radians degrees pi tau e inf nan is_nan is_inf powi from_bits to_bits`. Checked against known values to 12 digits.
* **Changed:** `Math::pow(x, y)` takes two decimals (like C). The old `pow(x, n)` with a whole-number exponent is now `Math::powi(x, n)` (and fast: by squaring, negative n allowed).
* **Fixed:** a decimal literal with an exponent beyond 18 (for example `0.00004539992976248485`, which is 4539992976248485e-20) gave a wrong value; it is exact now (to e22).
* **Fixed:** a forward call that returns a decimal could not be mixed with a decimal in an expression (`0.0 - f()` with `f` written later).

## 0.9.11
* **Fixed (serious):** names of functions longer than 23 characters were cut short by the assembler, so two functions whose names start the same way (for example `Result__String___Error__Ok` and `...__free`) could be taken for one. Names up to 63 characters are exact now (a longer one is an error).
* **Standard library:** `Fs` (read_text, read_lines, write_text, append_text, exists, size, remove, rename), `Dir` (exists, make, make_all, remove, list, current), `Env` (get, args), `Time` (now_ms, mono_ns, sleep_ms), `Random` (seed, next, range, unit).
* The value a call returns is looked at directly: `Env::get("HOME").is_some()`, `f().trim()`. A value that frees itself and is not used is freed at the end of the statement.
* `(Name::call() + 1)` in parentheses is not mistaken for a cast; `(char^)p` is a text.

## 0.9.10
* **Bugs are panics:** dividing by zero, a null/freed array or String, a position out of range, `pop` of an empty list, `unwrap` of `None`/`Err`, a function that ends without `return`, no memory: `panic: <what>` and exit code 134; `try`/`catch` cannot catch them. New: `panic("text")`, `assert(condition, "text")` (std), `Map.try_get(k)` (an `Option`).

## 0.9.9
* **`defer`:** `defer statement;` / `defer { ... }` runs when the block is left (end, `return`, `break`, `continue`, or a `throw` passing through), last defer first, with the variables as they are then.

## 0.9.8
* **`Option<T>` and `Result<T, E>`** (std) with the standard `Error` (`kind`, `message`) and **`expr?`**: an `Err` / `None` returns from the function at once, the content of an `Ok` / `Some` is the value. Methods `is_ok is_err is_some is_none unwrap or`.
* **Values that free themselves are moved:** a struct with `free(self)` (and a data enum that holds a String, an array or such a struct) is moved by `=`, by a by-value parameter and by `return`; a fresh value from a call is taken over.
* In a `switch` a member that frees itself is named by a pointer. The cleanup of a `throw` and the end of a function also free the parameters of that kind.

## 0.9.7
* **Enums that carry values:** `enum class Shape { Circle(double r), Rect(double w, double h), Empty; ...methods };`, built with `Shape::Rect(2.0, 3.0)`, taken apart with `switch s { Shape::Rect(w, h): ... }`. They can be generic (`enum class Maybe<T> { Some(T value), Nothing }`). The first step of the error model (`Option`, `Result`, `?` follow).

## 0.9.6
* **More String methods:** `trim`, `upper`, `lower`, `replace`, `repeat`, `starts_with`, `ends_with`, `contains`, `to_int`, `to_double`, `split` (gives a `String[]`) and `join` on a `String[]`.

## 0.9.5
* **Where the program goes:** `jcmp sub/test.jk -o sub/` (or `-o sub` when `sub` is a folder) writes `sub/test`; `jcmp test.jk sub/test` also names the program (a second name that ends in `.jasm` still means only the assembler text).

## 0.9.4
* **`-o` is optional:** `jcmp test.jk` writes the program `test` (the name of the source without `.jk` / `.j`, in the current folder). `-o name` still chooses the name.

## 0.9.3
* **A missing `;` is reported where it is missing:** `expected ';' at the end of line 4 (it is missing there)` with the `^` right after the last token of that line (before, the message pointed at the next line and talked about `<<`).
* **A program file that cannot be written has a clear message:** `cannot write the program file 'test' (a folder with that name, a program that is running, or no permission?)` (before: `j2k_asm: error at line 155 ... parse or I/O error`).

## 0.9.2
* **A generic function finds its types from the arguments:** `largest(3, 9)`, `swap(@x, @y)`, `first(names)`. Numbers, chars, texts, variables, `@variable` and arrays are understood; anything else, a mix of types (`largest(1, 2.5)`) or a `T` that no parameter shows must be written with `<type>`. A struct (`Box<int>`) is still always written.

## 0.9.1
* **A lambda is written like a function without a name** (the way functions are declared: result type first, no `->`): `int(int a, int b) { return a + b; }`, `void() { ... }`. The form of 0.9.0, `(int a, int b) -> int { ... }`, still works with a warning.

## 0.9.0
* **Lambdas:** a function without a name where you use it: `(int a, int b) -> int { return a + b; }`, `() -> void { ... }`. It gives a function pointer, so it can be passed to a function or kept in `int(int, int)^ f = ...;`. It cannot use the variables around it (a clear message says so).
* `->` is a token now.

## 0.8.1
* **A `throw` frees what the left functions owned:** arrays, Strings, `alloc` blocks, Strings made inside a statement and structs with `free(self)` are freed on the way to the `catch` (innermost first). Before, they leaked. Cost: about ten instructions when an owner is made.
* Warnings are bright yellow now (a fixed colour that does not depend on the terminal theme).

## 0.8.0
* **`#import`** (with the `#`, like `#define`): `#import <stdlib>`, `#import "file"`. A plain `import` still works with a warning `[-Wimport]`; a later version makes the `#` required.
* **`cout` and `cin` handle every type**, decimals included. `coutf` and `cinf` still work with a warning `[-Wdeprecated]`.
* **A function that must return a value but has no `return` at all is an error** (`make it void, or return something`). A path that reaches the end without `return` still throws at run time (0.7.1).
* New warnings: `-Wunused` (a local variable that is declared and never used).
* Removed the check "cout cannot print a float" (floats print with `cout` now).

## 0.7.1
* **A function that ends without `return`** (and returns a value) now throws `a function ended without returning a value` instead of giving a junk number. A normal `return` costs nothing extra. `main` without `return` still gives 0, as in C.
* A missing `<<` in `cout` (or `>>` in `cin`) is explained: `expected ';' or '<<' here (is a '<<' missing between two values?)`.

## 0.7.0
* **`import <library>`** for libraries and **`import "file"`** for your own files. A library is looked up in `-I`, `J2K_PATH`, `~/.j2k/lib` and the `lib` folder next to the compiler.
* **`std` is now `stdlib`:** `import <stdlib>`, `using stdlib`, `using stdlib::math`. `cpu` is `import <cpu>`. The old forms (`import std`, `using std`, a bare `import cpu`) still work with a warning (`[-Wdeprecated]`, `[-Wimport]`).

## 0.6.0
* **Collections:** `Map<K,V>` (`put get has remove len keys_list values_list`), `Set<T>` (`add has remove len items_list`) in the standard library; keys can be numbers, chars, pointers or Strings. `get` throws `key not found`.
* **`String[]`**: an array of Strings (it owns them). **List methods** on every dynamic array: `insert`, `remove`, `sort`, `contains`, `index_of`.
* **`for x in list { }`** over a dynamic array, a `String[]`, a String (its characters), a fixed array or a list returned by a call.
* **A struct with a method `free(self)` is freed by the compiler** at the end of the block of a local variable (also on `return`, `break`, `continue`). It starts zeroed and cannot be copied, passed or returned by value.
* Warnings are yellow (they were orange).

## 0.5.0
* **Names of the decimal types:** `float` (32 bit) and `double` (64 bit), as in C. `f32` and `f64` still work, with a warning `[-Wdeprecated]`.
* **`cout`, `coutf`, `cin`, `cinf` need `import std` and `using std`.** A program without them gets the warning `[-Wstd]` (a later version makes it an error). Update your programs: put `import std` and `using std` at the top.
* `using std` makes `Sys`, `Mem`, `Str`, `Math` and `File` usable without the prefix; a name that is in two of them (`write`) is an error that tells you to write `File::write`.

## 0.4.0
* **`String`**: text that grows. `String s = "hi";`, `a + b`, `a == b`, `s += x`, `s.len`, `s[i]`, `push pop append clear find slice c`, `cin >> s`. `String b = a;` makes a copy; Strings are freed at the end of their block, and a String made by an expression is freed at the end of the statement.
* **Generics** (since 0.3.1) are described in the tour (`docs/LANGUAGE.md`) and the tutorial (lessons 12 and 13).
* Functions that return `char^` (a text) can be printed with `cout`.

## 0.3.3
* **Fixed:** declaring a name twice in a block (or a local with the name of a global) reported the error at the *next* statement; it now points at the name that is declared again.

## 0.3.2
* **Division by zero throws** `"division by zero"` (catchable with `try`/`catch`) instead of silently giving 0. A literal divisor other than 0 costs nothing.
* **A crash tells why:** a null pointer or a stack overflow prints `runtime error: segmentation fault (null pointer or stack overflow)` and exits with 139.
* **New warning `-Wuninit`:** a variable declared without a value is read before anything was written to it.
* **Messages are easier to read:** errors in red, warnings in yellow (only when the output is a terminal; `-color` / `-nocolor` choose), and the source line has its line number: ` 12 | code` with a `^` under the place.

## 0.3.1
* **Fixed:** calling a function that does not exist (for example `alloc` without `import std` / `using std::mem`) ended with a message from the assembler; it is now `error: unknown function 'name'` at the call.
* **Fixed:** `cout << f()` printed a number when `f` returns `char`.
* The limit of structs is 80 (was 64); generic instances count. An error inside a generic instance points at the place of the use.
* **Generics**: `T max<T>(T a, T b)`, `struct Box<T>`, `struct Pair<A, B>`; the type is written at every use (`max<int>(1, 2)`, `Box<f64> b;`). A generic must be written before its first use.

## 0.3.0
* **Threads**: `import cpu` gives `Thread` (create, join, detach) and `Mutex` (futex based). Every thread has its own `try`/`catch` state and its own 1 MB stack; the heap (`alloc`/`free`) is safe to use from several threads.
* **`#multithread`** in front of `for i in a..b { ... }`: the iterations are shared among the CPU cores and the loop ends when all of them are done. `break`, `return` and a nested `#multithread` inside the body are errors.
* Built-in atomic helpers used by the library (`__cas`, `__xchg`, `__fetch_add`).

## 0.2.2
* The release files are named `jcmp` and `j2k_asm` (no more `-linux-arm64` in the name of the program); the bundle is still `jcmp-<version>-linux-arm64.tar.gz`. `install.sh` also installs older releases.
* New release file `jcmp.tar.gz` (only the program, with its executable bit): `curl -fL .../jcmp.tar.gz | tar xz -C ../bin`.
* `jcmp -version` and `jcmp -help` (one or two dashes: `-version`, `--version`, also `-v`, `-h`); the help is a short list of the options.

## 0.2.1
* Fixed: a character literal (`'J'`) that came after a decimal literal (`2.5`) was taken for a decimal number.
* New: a step-by-step tutorial, `docs/TUTORIAL.md` (and `docs/TUTORIAL.th.md` in Thai); every program in it is compiled and run.

## 0.2.0
* **Dynamic arrays**: `T[] x = arr(n)` with `len cap push pop resize clear free`, indexing (bounds-checked with `-d`), struct and pointer elements.
* **Memory that frees itself**: a local variable declared from `alloc(...)` / `arr(...)` is freed at the end of its block (also on `return`, `break`, `continue`); `move(p)`, warnings `-Wleak` and `-Wmoved`, and a leak report in `-d` builds.
* **Input**: `cin >> a >> b;` and `cinf >> x;` (the type of the variable decides what is read; bad input throws text).
* **Function pointers** (`int(int, int)^ op = add;`), unsigned types (`u8 u32 u64`), `sizeof`, `try`/`catch`/`throw`, `T^^`, 16 parameters, structs returned by methods.
* Smaller programs: functions that `main` cannot reach (most of `std`) are left out.
* `install.sh` options `--dir`, `--version`, `--with-assembler`.


## 0.1.0 — first release
* The compiler is written in J2K and compiles itself (self-hosting).
* One command from source to an ARM64 Linux executable (the assembler is built in).
* Language: `int i32 i8 u8 u32 u64 char bool f32 f64`, arrays (3 dimensions), pointers, `T^^`, function pointers,
  structs with methods, enums, `switch`, `for`/`while`, `try`/`catch`/`throw`, `sizeof`, `#define`, imports (`.j` components).
* Dynamic arrays `T[] x = arr(n)`; memory owned by local variables is freed automatically at the end of the block.
* Standard library: `Sys`, `Mem`, `Str`, `Math`, `File`.
* Messages like `file:line:col: error: ...` with the source line; warnings and `-st`; `-d` array bounds checks.
