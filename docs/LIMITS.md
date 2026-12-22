# Known limits

What jexcmp does not do, or does less well, today. A limit that has a workaround says so. This page is kept up to date with every release.

## Targets
* **Linux ARM64** is the main target: the whole language, the whole library, the checks of `-d`.
* **Linux ARM32** (`-target arm32`, ELF32, EABI 5): runs on a 64-bit ARM Linux machine that runs 32-bit programs (an Android phone does). The same source builds for both. It needs a CPU with the integer divide instructions and VFP/NEON (ARMv7-A and newer, every ARMv8 phone).
  * Not on ARM32: the checks of `-d` (the compiler says so), `Cpu::inst` of an instruction that is not in the list of docs/syntax-design.md section 84 (`ubfx`, `udiv`, `umull`, `ldrex` ... are), the system registers `Sys::name`, `Cache::clean / invalidate / zero` (privileged), `#pragma read` (read-only data), instructions of ARM64 written as text. `raw<u32>[...]` takes the machine words of the target you build for.
  * Speed: ARM32 programs run at about 1.7x to 11x of the ARM64 time on the benchmarks of tools/bench: from 1.7x (mandel), gcd 2.4x, fib 2.7x, matmul 2.9x, nbody 3.5x, loop 4.8x, arrays 5.6x, up to qsort about 7x and sha256 about 11x; the slowest are the ones that work on 64-bit whole numbers all the time (qsort about 7x, sha256 about 11x), because the CPU has 32-bit registers. See tools/bench/baseline32.txt.
  * A multiply and an add are not fused into one instruction on ARM32 (`fma`), so the last bit of a floating-point result can differ from ARM64.
  * The numbers above come from `tools/bench/baseline32.txt`; the main reason is that there is little register allocation on ARM32 yet.
* **Linux x86-64** (`-target x64`, ELF64, no libc) is experimental: the programs of `test/x64_list.txt` (350) give the same output as on ARM64 under qemu; run natively on a PC all but three of them (that need files of the project) are the same. It is **slow**: every value of a function lives in a cell of the stack (there is no register allocation yet), and on a Ryzen 7 7445HS the programs of `bench/vs_c` took 4 to 15 times the time of `gcc -O2` (one run, 2026-12-08; short runs include the start of the process). Not on x86-64: what is written in ARM instructions by hand (`asm`, `Cpu::inst` of an ARM instruction). In the development branch (next release): the file of the compiler is 6 MB instead of 527 MB, `-d` works, and a segmentation fault is told and ends with 139.
* No Windows or macOS target yet (a Windows program can only be made by a tool outside the compiler; the plan is a PE writer for x86-64).

## Numbers and speed (ARM64)
* `int` is a 32-bit number (`int + int` wraps around at 32 bits, `i32` is another name of it); `i64` is the 64-bit number. An address that is turned into a number needs `i64` (`(i64)p`), because `(int)p` cuts it.
* The benchmarks of the repository are within 1.5 times of `clang -O2`, except a loop that divides the counter by a constant (3.6 times): clang proves that the counter fits in 32 bits and vectorizes the division.
* Measured on the phone against `clang -O2` (interleaved, the phone changes speed with its load, so only ratios count; the numbers are from 2026-11-05 on the development branch, not yet released): updating a float array 0.8x, integer sum about 1.1x, sieve 0.9x, small arrays 1.5x, matrix multiply (`c[i*n+j] += a*b`, row form) about 1.9x and the plain triple loop about 1.6x to 2.5x, because Jex does not yet use several independent accumulators; struct temporaries (`vec3`) about 1.5x. Loops over arrays are vectorised with NEON when the compiler can show that the arrays do not overlap or can test it at run time.
* A function whose local array is bigger than 64 KB gets no registers for the variables declared after the array (every use goes through the frame): keep big arrays global or on the heap.
* Training a model on the phone: use `<xtorch>` (`matmul_fast`, float32, threads) for the heavy part; plain loops are slower than a tuned kernel.

## Language
* No separate compilation: a program is compiled from all its sources into one executable (the cache keeps the code of the functions that did not change).
* A `#multitask` loop cannot be nested, and its body may not use `try`.
* Interfaces (`itf`): a struct has one base or one interface, not both and not several (planned).
* **The type of a pointer does not include its depth:** `T^` and `T^^` (and two structs of the same size) are not told apart when an argument is checked, so `f(@p)` with `p` already a `T^` given to a parameter `T^` compiles and reads garbage. Be careful with `@` of a pointer variable (the checks of the types of arguments are being moved into the tree of the compiler).
* **A struct that holds a `String` or an array and has no `free(self)` does not free what it holds** (the memory of its fields is lost when the variable ends). The compiler warns about it (`-Wstruct-no-free`, in the next release). Add `void free(self) { ... }`; the struct is then moved, not copied, and a function that only looks at one takes a pointer.
* **A struct cannot give a `Result` (or an `Option`) of itself from its own functions** (`static Result<Point, Error> parse(...)` inside `struct Point` stops with `a type was expected, but found 'Point'`). Workaround: a second struct holds the functions that make the value (`WebSocket` and `Ws::connect`, `DateTime` and `Dt::parse`).
* **A global `String` cannot have an initial value** (`String name = "";` at file level is an error): write `String name;` and give it its value in `main` before you read it.
* **A function cannot take a `String` by pointer** (`String^` is not a type): return the new String, or keep it in a struct, or use a `String[]`.
* **`unwrap()` and `take()` of a `Result<String, Error>` or an `Option<String>` lose 48 bytes under `jexcmp -d`** (a bug that is being fixed): read the value through `switch` (`Result::Ok(s): { ... }`) when you want a clean `-d` run.
* **A text literal is at most 8,000 characters;** a longer text is built from pieces with `+` or read from a file. **A function takes at most 128 parameters** (a function used as a value, a lambda and an `export` function: 8). **At most 384 structs in one program** (the instances of generic structs count) and 2,048 members in one enum; the whole list is in USAGE.md, "Limits of the compiler".
* The operator `?` needs a `Result` or an `Option` in front of it, and the function that uses it must give a `Result` or an `Option` itself.
* The two forms of the `for` loop (`for i = 0 < n; i++ { }` and `for x in a..b { }`) cannot be mixed in one loop; a loop with two counters is written with a `while` or a nested loop.
* No `async` / `await` yet; threads are in `<cpu>` (`Thread`, `Mutex`, `Atomic`).

## Library
* Network: IPv4 only. `https` is TLS 1.3 with the check of the certificate chain; there is no server side of TLS.
* The libraries `simd`, `quat`, `complex`, `stats`, `canvas` and `screen` are downloaded with `jex install NAME` (the index is the repository `Jcmp-libs` on GitHub; the checksum is checked before a file is installed). Libraries of other authors are not listed yet.
* [API.md](API.md) lists every function of every library; some are helpers of the library (the steps of a hash, for example) that the compiler does not hide yet.

## Tools
* `jexcmp -d` (memory and bounds checks) is for ARM64 programs (not for ARM32; for x86-64 it works in the development branch, in the next release).
* The debugger is not written yet. The formatter exists: `jexcmp fmt` (see USAGE.md).
