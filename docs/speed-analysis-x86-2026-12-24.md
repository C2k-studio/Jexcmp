# Why the x86-64 code is 2 to 12 times slower than gcc (analysis, 2026-12-24)

Numbers are the reliable ones of `docs/bench-x86-2026-12-22.md` (median of 7 runs, two CI runs of `dev`, real x86-64 machines): ratio Jex / gcc -O2.

| program | Jex / gcc | what it does |
|---|---|---|
| i32_loop | 12.1 | counters of a loop of `int` |
| game | 11.7 | structs, arrays, floats |
| vec3 | 9.8 | structs of doubles, operators |
| sha256 | 7.2 | integer, shifts, rotates |
| matmul | 7.0 | arrays of doubles |
| nbody | 3.9 | doubles, structs |
| fib | 3.4 | calls |
| arrays | 3.2 | arrays |
| qsort | 1.8 | memory |

On ARM64 the same programs are 1.1 to 1.6 times clang (vec3 1.39, mandel 1.57, matmul 1.39, fib 1.17: `docs/PROJECT_SUMMARY.md`, 2026-12-12). So the speed work that is left is mostly on x86-64.

## What the code of the back end says (jc_x64g.j, read on 2026-12-24)
* Every vreg lives in a cell of the frame (`x64g_cell`); a register is given by `x64g_assign` (a linear scan over live intervals) to the class-0 vregs with **more than 3 uses**, that are not `x64g_mem` (a cell that is also read as memory) and are not v28 / v29 / v30, **five registers**: `rbx rbp r12 r13 r14` (`rsi rdi r8 .. r11` between calls in code without calls). Doubles: `xmm8 .. xmm13`, the six with most uses.
* An instruction is made as `load a -> rax; op rax, b; store rax -> d` when its operands are in cells: three memory accesses for one add. `i32_loop` has its counters in cells (the loop has more live values than five registers, and a vreg with `x64g_mem` never gets a register).
* ARM64 has an allocator at the level of the IR (`op_ra_run`, 28 registers, webs v64 ..); the x86-64 back end does not use its result: it allocates again for its own five registers, so the work of `op_ra_run` is lost on x86-64.

## Where the factor comes from (hypotheses to check, in this order)
1. **Too few registers** (5 integer, 6 double of the 16 + 16 that x86-64 has). The caller-saved ones (`rsi rdi r8-r11`, `xmm0-xmm7`, `xmm14-xmm15`) can hold values over the code between two calls: the loops of `i32_loop`, `sha256`, `matmul`, `vec3` have no calls in the hot part. Check: count the `mov [rsp + K]` / `mov rax, [rsp + K]` of the hot loop with `cstool` (this phone has no gcc / clang now: `libffi.so` missing).
2. **The `x64g_mem` vregs**: a cell that is also read as memory (an array or a struct of the frame, an address taken) keeps its register out. Struct copies of vec3 go through such cells.
3. **Three memory accesses per operation**: an instruction whose operands are already in registers should be one instruction (`add rbx, r12`), and a constant operand an immediate (done for `imul`, 2026-12-22).
4. **Calls**: `fib` 3.4: the convention puts every argument on the stack (`[rsp + 8k]`) and the result in `rax`; the first six arguments could go in registers (`rdi rsi rdx rcx r8 r9`) when the callee is a function of the program (the same compiler makes both sides).

## What to do (a plan that can be measured step by step, each with `tools/x64_check.sh` 409/409 and the CI run of the bench)
1. All sixteen integer registers (keep rsp, r15 = thread block, and one scratch): assign the caller-saved ones to the intervals that contain no call (`x64g_intervals` knows the instruction order; a call is an instruction of the IR). Expected: `i32_loop`, `sha256`, `matmul`.
2. Doubles in `xmm0-xmm7` and `xmm14-15` for the intervals without a call.
3. Operations on registers without the copy through `rax` (`add rbx, r12` instead of the three accesses).
4. Arguments in registers between functions of the same program.
Each step is a change of `jc_x64g.j` only (no change to the ARM64 path) and the Windows target shares it (`x_os == 1`): run the Windows runner too.
