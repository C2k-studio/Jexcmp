# Writing fast Jex code

This page is for people who write numeric Jex code: loops over arrays, matrix products, small vector types. It says how the compiler makes such loops fast, what shape of loop it accepts, which types to use, and how to measure. Every program below was compiled and run with `jexcmp` before it went into this page.

**Status (2026-12-01, Jexcmp 1.2.41.9).** The vectoriser is in the released compiler. The newest measured numbers are in section 5.0; the older
sections keep the history of the measurements and say which version they belong to.

To compile any file on this page:

```sh
jexcmp file.jex -o out && ./out
```

## 1. How the compiler makes loops fast

The compiler works in layers (the table is from `docs/design/31-speed-structure.md`):

| layer | what it does for speed |
|---|---|
| front end | types, struct values, inline hints |
| IR passes | inlining, value numbering, cell promotion, counted loops, **vectoriser** (NEON), loop-invariant motion |
| lowering | IR to ARM64 text |
| register pass | slot-to-register assignment, peephole rules (fused multiply-add, forwarding of loads and stores, loop-invariant hoisting) |

Two things matter most for you as a programmer:

1. **The vectoriser.** A loop over arrays of `float` is turned into NEON code: four `float` values per instruction (`f32x4`). It only does this when the loop has the simple shape of section 2. Otherwise the loop stays scalar, and the scalar code is still correct.
2. **The overlap guard.** When the vectoriser cannot prove that two arrays (or two rows of one array) do not overlap, it writes a run-time test. If the test fails, the scalar loop runs. Results are the same either way.

To see what the vectoriser does with a program, use these switches (section 6): `-irdbg 4194304` prints one line per counted loop that it looks at, and says when it gives up and why (for example `calls 2` for a loop with calls in the body). `-emit-asm file.jasm` writes the ARM64 text, where vector code shows as `.4s` operands.

## 2. The loop shape the vectoriser accepts

From the summary and from the tests `test/t578_vec_heap.jex` (heap arrays, every length 0 to 69) and `test/t579_vec_rows.jex` (row offsets):

- **A counted loop** over an index, for example `while j < n { ...; j += 1; }` or `for i in 0..n`.
- **Arrays of `float`** (32 bits). Global arrays, local arrays and heap arrays (`float[] x = arr(n)`) are all accepted. Two different arrays are checked for overlap at run time; if they overlap the scalar loop runs.
- **Row offsets in locals.** `c[ci + j] = c[ci + j] + av * b[bk + j]` is vectorised when `ci` and `bk` are locals that do not change inside the loop. Write the row start (`i * n`, `k * n`) in a local before the loop, not inside it.
- **A scalar broadcast before the loop.** Read the scalar (`float av = a[i * n + k];`) before the inner loop, so that it is one value inside the loop body.
- **No calls inside the loop.** A call stops the vectoriser: in a test with a call `bump(s)` in the loop body, the loop got no vector code, and `-irdbg 4194304` printed `calls 2` for it. Move the call out of the loop, or write the body inline.
- **No 64-bit integer multiply.** NEON has no 64-bit integer multiply, so `int[] * int[]` stays scalar. The summary does not report a vectorised `int` loop.
- **Doubles.** The measured loops in the project are float loops. The summary does not report a vectorised `double` loop, so do not assume one.

When a loop does not match the list, check it with `-irdbg 4194304` before you rewrite it.

### 2.1 A loop that compares neighbours (1.2.41.1)

A loop over a row of `int` (32-bit) global arrays that **counts or selects with comparisons** is vector code too (four numbers at a time, `cmeq` / `cmgt` / `cmge`). The shape of the tile map (`tools/bench/tilemap.jex`) and the test `test/t656_vec_stencil.jex`:

```
for y in 1..h - 1 {
    for x in 1..w - 1 {
        int c = 0;
        if tiles[(y - 1) * w + x - 1] == 1 { c += 1; }
        if tiles[(y - 1) * w + x]     == 1 { c += 1; }
        if tiles[(y - 1) * w + x + 1] == 1 { c += 1; }
        ...
        if c == 3 || (self == 1 && c == 2) { next[y * w + x] = 1; } else { next[y * w + x] = 0; }
    }
}
```

What the vectoriser needs:
- the arrays are **global `int` arrays** (a heap array in the same function keeps the old rules); `tiles` and `next` are two different arrays, they may have different row offsets;
- the row offsets `(y - 1) * w` do not change in the `x` loop (the compiler moves them out; write them in a local if you like);
- an index is `x`, `x + k` or `x - k` plus a row offset;
- a local of the loop body (`c`) is written before it is read in every turn and nobody reads it after the loop;
- the conditions are `==`, `!=`, `<`, `<=`, `>`, `>=` of 32-bit numbers (or of a number and a constant); `&&` and `||` of them are `and` / `or` of 0 and 1;
- the stores are `store`s of 32-bit numbers to a global array. The last turns of the row (up to 3) run as plain code.

Result on the tile map: 2.75 times the time of C -O2 -> 0.98 (big core), 2.1 -> 0.8 (little core). Use `-irdbg 4194304` to see why a loop was not made into vector code.

## 3. `float` or `double`, and the SIMD types

- `float` is 32 bits. It is the type to use for array data where the precision allows it: it halves the memory traffic and gives four lanes per NEON register.
- `double` is 64 bits (two lanes per register). Use it where the precision matters, for example for sums of many small numbers.
- A decimal literal next to a `float` becomes a `float` (`2.0 * x` with `float x`).
- Library `<xtorch>` follows the same split: `Tensor` holds `double`s, `Tensor32` holds `float32` and is the fast one. The header of `Jcmp-libs/libs/xtorch.j` says that `Tensor::matmul_fast` packs the numbers to `float32`, so its last digits differ from `matmul`.

The vector types are in `<simd>` (`Jcmp-libs/libs/simd.j`): `f64x2`, `i64x2`, `f32x4`, `i32x4` and `i8x16`. The lanes are named `x y z w`. Each has `load(p, i)` (reads consecutive elements), `v.store(p, i)` (writes them back) and `sum()`. Operators `+`, `-` and `*` work lane by lane, and a scalar is broadcast when it is multiplied by a vector (`c00 + b0 * a0` in section 4). `i8x16` has `dot`, the SDOT instruction (the header says it is for quantised products). The matrix product in section 4 uses only `f32x4`.

## 4. The matrix product in three forms

All three forms compute `C = A * B` for `512 x 512` matrices of `float`. The first two are in `tools/bench/gemm/gemm.jex`. The program takes its form from the first argument: `./gemm 0` is the dot-product form (the default), `./gemm 1` is the row form. The third form is the 4x8 register block of section 4.3. Each program prints `c[12345]`. For the same inputs, forms 0, 1 and 4x8 print the same value (`1142.375000`); that was checked on this phone.

### 4.1 `ijk`: dot products

Every `c[i][j]` is a dot product, accumulated in one local. The reduction is one dependent chain of additions. The vectoriser does not touch this loop.

The whole file `tools/bench/gemm/gemm.jex` (forms 0 and 1 are the two loops):

```jex
#import <stdlib>
using stdlib;

// C = A * B for N x N float32 matrices: ijk (dot products), ikj (row updates, no dependent chain), and a 4-row version of ikj
int N = 512;

int main() {
    int n = 512;
    float[] a = arr(n * n);
    float[] b = arr(n * n);
    float[] c = arr(n * n);
    for i = 0 < n * n; i++ { a.push((float)(i % 13) * 0.5); b.push((float)(i % 7) * 0.25); c.push(0.0); }
    int which = 0;
    String[] av = Env::args();
    if av.len > 1 { which = av[1].to_int(); }
    if which == 0 {
        for i = 0 < n; i++ { for j = 0 < n; j++ {
            float s = 0.0;
            for k = 0 < n; k++ { s = s + a[i * n + k] * b[k * n + j]; }
            c[i * n + j] = s;
        } }
    } else if which == 1 {
        for i = 0 < n; i++ {
            for k = 0 < n; k++ {
                float av = a[i * n + k];
                int ci = i * n;
                int bk = k * n;
                int j = 0;
                while j < n { c[ci + j] = c[ci + j] + av * b[bk + j]; j += 1; }
            }
        }
    }
    jout << c[12345] << "\n";
    return 0;
}
```

The loop over `k` reads `b` with a stride of `n`, so `b` is not read in order. The summary measured this form at about 1.6 times the speed of `clang -O2` (section 5).

### 4.2 `ikj`: row updates

The loop order changes to `i`, `k`, `j`. The inner loop walks along one row of `c` and one row of `b`, so both are read in order. The row starts `ci` and `bk` are locals, and `av` is read once per `k` before the inner loop. This is the shape of section 2, so the vectoriser makes it NEON code. (Form 1 in the file above is this loop.)

The summary measured this form at about 1.9 times `clang -O2` after the vectoriser (section 5).

### 4.3 4x8 register block

This kernel keeps eight `f32x4` accumulators (4 rows of `C`, 8 columns) in registers. For every `k` it loads two vectors of `B` and four numbers of `A`, then does eight multiply-adds. The file header says: "C = A*B, 4x8 register block: 8 accumulators; per k: 2 loads of B (8 floats), 4 numbers of A, 8 multiply-adds".

The whole file (`mk.jex`, the same `main` as `gemm.jex`):

```jex
#import <stdlib>
using stdlib::mem;
#import <simd>
#import <time>
// C = A*B, 4x8 register block: 8 accumulators; per k: 2 loads of B (8 floats), 4 numbers of A, 8 multiply-adds
void kern(float^ a, float^ b, float^ c, int n) {
    int i = 0;
    while i < n {
        int j = 0;
        while j < n {
            f32x4 c00 = {0.0, 0.0, 0.0, 0.0}; f32x4 c01 = {0.0, 0.0, 0.0, 0.0};
            f32x4 c10 = {0.0, 0.0, 0.0, 0.0}; f32x4 c11 = {0.0, 0.0, 0.0, 0.0};
            f32x4 c20 = {0.0, 0.0, 0.0, 0.0}; f32x4 c21 = {0.0, 0.0, 0.0, 0.0};
            f32x4 c30 = {0.0, 0.0, 0.0, 0.0}; f32x4 c31 = {0.0, 0.0, 0.0, 0.0};
            int ai = i * n;
            int bj = j;
            for k = 0 < n; k++ {
                f32x4 b0 = f32x4::load(b, bj);
                f32x4 b1 = f32x4::load(b, bj + 4);
                float a0 = a[ai + k];
                float a1 = a[ai + n + k];
                float a2 = a[ai + 2 * n + k];
                float a3 = a[ai + 3 * n + k];
                c00 = c00 + b0 * a0; c01 = c01 + b1 * a0;
                c10 = c10 + b0 * a1; c11 = c11 + b1 * a1;
                c20 = c20 + b0 * a2; c21 = c21 + b1 * a2;
                c30 = c30 + b0 * a3; c31 = c31 + b1 * a3;
                bj += n;
            }
            c00.store(c, i * n + j); c01.store(c, i * n + j + 4);
            c10.store(c, (i + 1) * n + j); c11.store(c, (i + 1) * n + j + 4);
            c20.store(c, (i + 2) * n + j); c21.store(c, (i + 2) * n + j + 4);
            c30.store(c, (i + 3) * n + j); c31.store(c, (i + 3) * n + j + 4);
            j += 8;
        }
        i += 4;
    }
}
int main() {
    int n = 512;
    float^ fa = (float^)alloc(n * n * 4);
    float^ fb = (float^)alloc(n * n * 4);
    float^ fc = (float^)alloc(n * n * 4);
    for i = 0 < n * n; i++ { fa[i] = (float)(i % 13) * 0.5; fb[i] = (float)(i % 7) * 0.25; fc[i] = 0.0; }
    int t0 = Time::mono_ns();
    kern(fa, fb, fc, n);
    int t1 = Time::mono_ns();
    double ms = (double)(t1 - t0) / 1000000.0;
    double flops = 2.0 * (double)n * (double)n * (double)n;
    jout << ms << " ms  " << flops / ms / 1000000.0 << " GFLOPS  check " << fc[12345] << "\n";
    return 0;
}
```

Limits of this code, as written:

- It has no edge handling. The row loop steps by 4 and the column loop by 8, so `n` must be a multiple of 8.
- The file is `~/.tmpj/mk/mk.jex`. The summary says the kernel is on branch `n4` (work in progress). It is not merged into `dev`, and it is not in the test suite. Its timing was not measured on a quiet phone.

## 5. Measured ratios to C

## 5.0 Newest measurement (2026-12-01)

Ratio Jex time / `clang -O2` time on the development phone, lower is better. **Since this measurement `tools/bench/run.sh` takes off the time a
program needs to start** (a C program of the phone needs about 15 ms, a Jex program about 1 ms): earlier tables made short programs look better
than they are, so do not compare them with this one.

ARM64, one big core pinned (`BENCH_CPU=7`, 15 runs), compiler 1.2.41.9 before the branch-free counter came back:

| program | ratio | | program | ratio |
|---|---|---|---|---|
| tilemap | 2.78 (about 1.7 with the counter back) | | i32_arrays | 1.33 |
| particles | 1.75 | | arrays | 1.31 |
| strings | 1.53 | | i32_fib | 1.24 |
| i32_game | 1.47 | | i32_qsort | 1.23 |
| hashmap | 1.43 | | i32_matmul | 1.19 |
| mandel | 1.40 | | matmul | 1.09 |

The other programs of the table (fib, loop, sieve, gcd, nbody, qsort, vec3, sha256, widths, heapmm, soa and the rest) were at or under 1.10 in an
unpinned run of the same day; the phone is noisy, so a row is believed only after a pinned repeat.

ARM32 (`-target arm32`, CPU time): vec3 19, particles 13, tilemap 13, matmul 9.5, qsort 9.5, sha256 7.7, arrays 5.1, i32_arrays 3.9, fib 3.4,
sieve 3.2, soa 2.9, mandel 1.9, loop 1.35. About a third of the instructions in the inner loops of the ARM32 code are loads and stores of the
stack: that back end needs a register allocator.

**For your programs today:** write hot loops over arrays in order; keep calls and new Strings out of them; `if a[i] == 1 { c += 1; }` is turned
into code without a jump, and the vectoriser reads it.


Each line is a number that `docs/PROJECT_SUMMARY.md` states. I did not measure these again for this page. All of them are **measured on one phone, noisy**: the phone changes speed by up to 3 times with its load, so only the ratio is meaningful, and the load is given where the summary gives it. Ratio = Jex time / C time, lower is better.

| date (summary section) | loop | Jex / C | note |
|---|---|---|---|
| 2026-11-04 (status, 1.2.12 in dev) | float update | 2.2 (52 vs 24 ms) | measured on one phone, noisy, load 44 |
| 2026-11-04 (status, 1.2.12 in dev) | int sum | 1.2 (29 vs 24 ms) | measured on one phone, noisy, load 44 |
| 2026-11-04 (status, 1.2.12 in dev) | fib | 1.14 (74 vs 65 ms) | measured on one phone, noisy, load 44 |
| 2026-11-04/05 (1.2.13 section) | float sum | 0.75 | measured on one phone, noisy, C = clang -O2 |
| 2026-11-04/05 (1.2.13 section) | float update | 0.76 | measured on one phone, noisy, C = clang -O2 |
| 2026-11-04/05 (1.2.13 section) | int sum | 0.6 | measured on one phone, noisy, C = clang -O2 |
| 2026-11-04/05 (1.2.13 section) | sieve | 0.9 | measured on one phone, noisy, C = clang -O2 |
| 2026-11-04/05 (1.2.13 section) | fib(35) | 1.28 | measured on one phone, noisy, C = clang -O2 |
| 2026-11-04/05 (1.2.13 section) | 1M small arrays | 1.54 | measured on one phone, noisy, C = clang -O2 |
| 2026-11-04/05 (1.2.13 section) | vec3 | 1.55 | measured on one phone, noisy, C = clang -O2 |
| 2026-11-04/05 (1.2.13 section) | matmul | about 2.5 | measured on one phone, noisy, C = clang -O2 |
| 2026-11-04/05 (1.2.13 section) | mandel | about 1.8 | measured on one phone, noisy, C = clang -O2 |
| 2026-11-05 (`docs/LIMITS.md`) | float update | 0.8 | measured on one phone, noisy |
| 2026-11-05 (`docs/LIMITS.md`) | integer sum | about 1.1 | measured on one phone, noisy |
| 2026-11-05 (`docs/LIMITS.md`) | matrix multiply, row form | about 1.9 | measured on one phone, noisy |
| 2026-11-05 (`docs/LIMITS.md`) | plain triple loop | 1.6 to 2.5 | measured on one phone, noisy |
| 2026-11-05 (vec3 section) | vec3 with `vec3` variables vs plain `double`s | 1.47 (264 vs 180 ms; C 183 ms) | measured on one phone, noisy |
| 2026-11-05 night (matrixidx) | GEMM ikj (section 4.2) | about 1.9 (610 ms vs 300 to 340 ms) | measured on one phone, noisy |
| 2026-11-05 night (matrixidx) | GEMM ijk (section 4.1) | 1.6 | measured on one phone, noisy |
| 2026-11-05 late (matrixidx) | GEMM | 1.5 to 1.6 | measured on one phone, noisy, load 47, a rough ratio |

The entries do not agree everywhere: the 2026-11-04/05 section gives int sum 0.6, `docs/LIMITS.md` gives about 1.1 for the same day, and the matrix product is 2.5 in one entry and 1.9 in another. Both values are in the table because both are what the summary states. The newest entries for GEMM are the ones in the 2026-11-05 lines. The summary says that the ijk form still needs unroll-and-jam (design 31, lever L7); that work is not in any released version.

### 5.1 The table of 28 programs (1.2.41.1, big core, `tools/bench`)

Ratio Jex / C -O2 on one big core, best of 7 (the phone changes speed, so only the ratios count). **18 of 28 are within 1.10 of C**:

| within 1.10 | ratio |
|---|---|
| arrays, fib, gcd, i32_fib, i32_gcd, i32_loop, i32_matmul, i32_sieve, loop, matmul, nn, qsort, sha256, sieve, soa, tilemap, vec3, widths | 0.61 - 1.09 (tilemap 0.98) |

| over 1.10 | ratio |
|---|---|
| particles 1.38, strings 1.38, hashmap 1.27, heapmm 1.21, i32_game 1.21, game 1.19, nbody 1.19, i32_qsort 1.16, mandel 1.13, i32_arrays 1.12 | |

**Measured and rejected** (they did not make `particles` or `strings` faster, so they are not in the compiler): float constants kept in registers outside the loop, double variables in the caller-saved registers d24 - d31, `fccmp` for `a < 0.0 || a > 100.0` (one branch instead of two), the limit of a loop (`mov x, 4194304; cmp`) made once before the loop. A struct of 24 bytes instead of 20 is not the reason either (the C program with 24 bytes is as fast as with 20). The number of instructions is not what is left; ARM64 needs a profile (`perf` is not on the phone) or the pairing of loads (`ldp`) and a better schedule.

### 5.2 Temporary exceptions to the 1.10 limit (2026-11-27)

A program over 1.10 of C -O2 stays on the list until its cause is known and fixed. Accepted for now, with the reason:

| program | ratio (big core) | reason | what would end the exception |
|---|---|---|---|
| particles | 1.38 | code quality, **not memory**: with 500 particles (12 KB, inside the L1 cache) the ratio is the same (1.38); a struct of 24 bytes instead of 20 does not change the C program; the extra instructions, spills, `fccmp`, constants in registers were tried and did not help | `ldp` / `stp` pairs and a schedule made with a profile of the CPU (`perf` is not on the development phone) |
| strings | 1.38 | the same test: 32 KB buffers give 1.32 | the same |
| hashmap, heapmm, game, i32_game, nbody, i32_qsort, mandel, i32_arrays | 1.12 - 1.27 | not looked at one by one yet | each gets its own look; game and particles first (the pillar of the language) |

The rule stays: a new exception needs a measured reason in this table, and it ends when the cause is fixed.

## 6. Switches

Each switch is read by `jcmp/jcmp.jex`. `-nofma` is listed in `jexcmp -help`; the other three are accepted, and they are not in `-help`.

| switch | effect | use it to |
|---|---|---|
| `-novec` | no loop is made into NEON code | compare the vector and scalar code; run on a machine without NEON |
| `-nofma` | `a * b + c` is not fused into one `fmadd`/`fmla` | get the same bits as a build without fusion (fusion can change the last bit of a result) |
| `-nopeep` | the peephole rules of the register pass are off | find out whether a peephole rule changed a result |
| `-noir` | the IR passes are off (this includes the vectoriser) | compare with the simplest code the compiler makes |

Other switches that help with speed work: `-irdbg 4194304` (why the vectoriser gave up on a loop), `-irdbg 8388608` (the IR before the vectoriser), `-emit-asm file.jasm` (the ARM64 text), `-j N` (how many processes the compiler uses to compile; it is not a run-time switch), and `-d` (array bounds checks; a debug build, not for timing).

## 7. How to measure fairly

- **Interleave** the Jex program and its C twin. Run one, then the other, then the first again, and so on. Do not time one language in the morning and the other in the evening: the phone's speed changes with its load.
- Take the **best of N** runs (the summary used 5 to 7). Report the ratio and the load of the phone (`uptime`).
- Check `nproc` before a timing. The summary records a day when the shell got two cores instead of eight and everything was about six times slower; such a run is not a timing.
- Do not run the test suite or a diff check at the same time as a timing.
- Check the output as well: both programs must print the same value.
- Write down the switches used. A timing with `-novec` or `-noir` is a different measurement.
- **Use the stable value, not the best run.** `tools/bench/run.sh` times the programs in the same rounds (10 by default), drops the fastest and
  the slowest fifth of the rounds, and takes the middle of the rest. It prints the **spread** ((slowest - fastest) / stable value) of every line:
  a line with a spread over 30 % is noisy and must be measured again before it is believed. Measured on the development phone (4 little and
  4 big cores, 1.5 to 2.4 GHz): the same C program changed from 269 to 392 ms in 150 runs (max / min 1.46), and a quiet and a busy phone gave
  a table that differed by up to ten times. `tools/bench/selfhost.sh` measures the compiler compiling itself in the same way and checks that the
  program is the same in every round.

## Target of the speed work (decided 2026-11-27, scope reduced)
The goal is a program that is **not more than 1.10 times the time of the same C program** (`clang -O2`) on ARM64, and 1.00 where it can be.
Measured on a quiet phone (stable value, 2026-11-27): 22 of 26 benchmarks are at or under 1.05; `gcd` 1.02, `hashmap` 1.09; `particles` and
`tilemap` are 1.2 to 1.7 because C vectorises the count of the neighbours with NEON and Jex does not yet. These two are the only listed
exceptions. The order of work: ARM64 first (the `int` 32-bit code, then the vector idioms of `particles` and `tilemap`), then ARM32, then x86-64.
What is **not** in the target: beating C with `-O3 -march=native`, auto-parallel loops, link-time optimisation of other languages.

## 8. Threads

- **`#multitask`** before a `for i in a..b` loop shares the iterations among the cores (at most 16 parts). The body must not touch the same data from two iterations, or it must use a `Mutex`. It may not contain `break`, `return`, or another `#multitask`. The example is in `docs/LANGUAGE.md`.
- **Threads by hand:** `create(fn, arg)` starts a thread and `join()` waits for it. `Jcmp-libs/libs/xtorch.j` does this in `Tensor32::matmul` for big products: it makes up to four threads, each computes a range of rows (`create(mm_rows, (void^)t)`), and then it joins them.
- The thresholds in `Jcmp-libs/libs/xtorch.j` (read from the file): `Tensor32::matmul` runs on one thread below 2,500,000 multiply-adds (a 2-row kernel when `n` is a multiple of 4, else the plain loop). At or above that it packs the numbers and uses four threads, unless the product has fewer than 16 rows. `Tensor::matmul_fast` uses the plain loop below 32,768 multiply-adds.
- The file comment says that the threads give about 3.5 times the one-core speed (`bench/dot.jex`). That is the file author's measurement; it is not measured on this page.
- Threads and vectors work together: the threaded kernels use the same `f32x4` code.

## Speed against C (1.2.22.0)

Best of six runs on a phone (milliseconds; Jex against gcc -O2 compiled from the same program, `tools/bench/run.sh`):

| program | Jex | gcc -O2 | Jex / gcc |
|---|---|---|---|
| fib | 65 | 67 | 1.0 |
| loop | 268 | 213 | 1.3 |
| sieve | 52 | 69 | 0.8 |
| matmul | 22 | 28 | 0.8 |
| mandel | 34 | 36 | 0.9 |
| gcd | 269 | 271 | 1.0 |
| nbody | 128 | 124 | 1.0 |
| qsort | 117 | 128 | 0.9 |
| vec3 | 40 | 43 | 0.9 |
| sha256 | 68 | 72 | 0.9 |
| hashmap | 104 | 85 | 1.2 |
| strings | 70 | 58 | 1.2 |
| arrays | 123 | 114 | 1.1 |
| widths | 90 | 76 | 1.2 |
| heapmm (`double[]` matrix product) | 45 | 70 | 0.6 |
| game (3000 entities, collisions) | 54 | 47 | 1.1 |

The timings of a phone vary by a factor of two between runs; compare the ratios, not single numbers. `loop` is slower because gcc narrows the 64-bit sum to 32 bits and uses NEON for it; today `int` is 64 bits.
