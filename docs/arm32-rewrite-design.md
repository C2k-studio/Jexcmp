# ARM32 back end rewrite: design (2026-12-13, owner order "ทำ arm 32 ใหม่")

Why: a loop `s = s + k` is about 25 ARM32 instructions (clang: 1). The causes are in the first-step design of `jcmp/jc_a32.j` (measured; small local changes gave no gain, see plan-parts "ARM32 experiments"):
every IR value is a 64-bit pair in an 8-byte frame cell; 32-bit operations are done as pairs (adds/adc, asr for the high word, `ext 32`); scratch vregs go through the frame; only 3 pairs are homed in registers.

## Principle
Work out what each IR value needs, and give it the smallest form: a 32-bit value lives in ONE register and is worked with ONE instruction.

## Stages (each: build, run a32sweep, the whole suite, measure; no stage is kept without a measured gain or a simpler code)
1. **Width analysis** (pass over the IR, shared with ARM64 as an analysis only): for every vreg, `narrow` = every definition produces a sign-extended 32-bit value (ext 32 of something, a load of `int`, a constant that fits, add/sub/and/or/xor/shl/mul of narrow values followed by the ext) and every use needs only 32 bits (or sign-extends). Output: `a32_narrow[v]`. Check: a debug dump (`-irstat`) lists the narrow share per test program; expected: most `int` code.
2. **One-register values**: a narrow vreg has a home of ONE register (or a 4-byte frame cell); `a32_ih`/`a32_load`/`a32_store` give the register, and the high word is the sign of the low word when it is needed (made on use, not stored).
3. **Narrow instruction selection**: add/sub/and/or/xor/shl/shr/mul/cmp/branch on narrow values are one ARM instruction on the registers (`add rd, ra, rb`; `cmp`; `bge`), the `ext 32` that follows a narrow operation is dropped (the result already is 32-bit sign-correct: `add` overflow wraps, which is the language's `int`), memory access of 4 bytes direct (`ldr`/`str`).
4. **Scratch vregs in registers inside a block**: a vreg defined and used in the same block (measured: v2..v12 never cross a block) lives in r0-r3/r12 or a free home, not in the frame.
5. **Homes by interval**: webs of variables get r4-r9 (6 single registers instead of 3 pairs) for the part of the function where they are alive (the plan of 2026-12-12: webs, interval allocator).
6. **64-bit values** keep the pair path (unchanged), so correctness of `i64` is not at risk.

## Gate
Every stage: bootstrap on ARM32 (self-hosting), `a32sweep`, the whole suite, `tools/bench/a32.sh` numbers in plan-parts. A stage that does not give a gain is removed (as the two experiments were). Target: `i32_*` benchmarks near 1.0-1.5x of C (now 4-20x).

## Order of work
Stage 1 first (analysis only, no code change in the output: the assembly must stay identical). Then stages 2+3 together (they cannot be separated), then 4, 5.
