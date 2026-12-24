# Why the ARM64 vec3 loop is 2.5 times longer than the one of a C compiler (analysis, 2026-12-24)

Measured with `bin/jcmp tools/bench/vec3.jex -asm main` (1.2.49.15 and the dev of 1.2.49.16, the same code): the hot path of one turn of the loop
(`v = v + a * 0.5; p += v * 0.001; t += p.dot(v) * 0.000001; if i % 1000 == 999 { ... }`) is **62 instructions**; a C compiler (gcc / clang -O2) makes about 25
(measured earlier, 2026-12-21; this phone has no working C compiler now: `libffi.so` is missing, so the comparison was not repeated).

## Where the 62 instructions go (counted by `/data/.../ow/hot.txt`, a script over the asm of the loop)

| Instructions | What | Needed? |
|---|---|---|
| 16 | floating point work (`fmul`, `fmadd`, `fadd`, `scvtf`) | yes: about 14 are needed |
| 11 | the loop: `i % 7` and `i % 1000` by multiplication (`smulh`, `asr`, `msub`), `cmp`, branches, `add` | yes, a C compiler does the same |
| **15** | **copies between registers** (`fmov d12, d6`, `fmov d13, d0`, `fmov d3, d0`, `mov x6, x1` ...) | **no**: the values of `v` and `p` go round the loop through copies |
| **8 + 1** | **constants made again in every turn** (`mov x17, K; fmov d24, x17` four times, `fmovi d0, 96`) | **no**: they can be made once before the loop |
| **8** | **stores to the frame that nothing reads** (`str d4, [x29, #144]` ...) | **no** |
| **2** | loads of values that were just stored (`str d3, [x29, #576]` ... `ldr d1, [x29, #576]`) | no: the value is in a register |
| 1 | `b` (the jump over the block that runs every 1000th turn) | yes |

So 35 of the 62 are waste (15 + 9 + 8 + 2 + 1 of the copies of a constant); without them the hot path is 27 instructions, as long as the C code.

## What was tried (four experiments, none changed the 117 instructions of the whole `main`)
1. **Forwarding of stores to loads of the same slot in one block** (`op_cell_fwd2`): the result is right, but the code grew from 117 to 233 instructions: the inliner no longer inlined the operators of `vec3`, because the callees are optimised with the same passes before the caller inlines them.
2. The same pass **after** `op_inline`: still 233 (the callees are saved after `ir_passes_basic`, `jc_lift.j:2636`).
3. **`op_dead_cells` for every slot** when no address of the frame is used, and once more before `op_ra_run`: 117 (unchanged).
4. The IR (`-irdbg 549755813888`) after the cells are promoted still holds the loads of those slots (`v71 = load.8 [v30 + 144]`): the loads disappear later, in the stage that writes the text (the peephole `jc_peep.j` / the allocator), which leaves the stores behind. This is why the passes over the IR cannot remove them.

## What to do next (by gain / effort)
1. **Dead stores after the text stage** (8 + 2 instructions, small): after the peephole, in a function that has no `x29` or `sp` use other than `[x29, #K]` loads and stores, delete the `str ... [x29, #K]` of a slot that no `ldr` reads. Files: `jcmp/jc_peep.j` (a pass after `peep_run`), a test in `test/` with the asm of a vec3-like loop (`.asm` expected output).
2. **Constants out of the loop** (9 instructions): `op_licm_exprs` already treats `IR_FCONST` as pure; the constants stay because they are written to scratch registers of the loop; hoist them to registers `d16 .. d31` that the loop does not use (the allocator knows which are free). Files: `jcmp/jc_opt.j` (`lc_*`), `jcmp/jc_regs.j`. Risk: more registers live over the loop, so spills in big loops: check with `tools/bench/perf_check.sh` (it is part of the suite).
3. **Copies at the back edge** (15 instructions, the biggest, the hardest): `v` and `p` are updated in the loop and the new value is copied to the register of the old one; give the new value the register of the old one (coalescing of a loop-carried phi). Files: `jcmp/jc_opt.j` (`op_ra_run`), the web numbering of `v64 ...` registers. This is a change of the allocator: do it last, with `-xrepeat` and the whole suite.
4. The same three for x86-64 (`jc_x64g.j` keeps every value in a cell of the frame, so there the stores are real: a register allocator is the real task there; see `docs/TARGET_SUPPORT.md`).
