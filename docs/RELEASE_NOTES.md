# Jexcmp 1.2.49.16

**1.2.49.16: faster code on every target, and the RISC-V back end (`-target rv64`).** Measured (instructions, not wall time, unless said): RISC-V instructions executed -50 to -69 percent (a register allocator and operand forms: fib 2.20M -> 1.10M, sha256 20.8M -> 6.36M, matmul 5.62M -> 1.91M; 409 of 409 programs agree with ARM64 on qemu-riscv64, the 3 thread tests only within the retries of `rv_check.sh`: a qemu race); x86-64 guest instructions under qemu -31 to -60 percent (fib 711k -> 389k, matmul 3.20M -> 1.37M, sha256 6.92M -> 3.99M, vec3 18.1M -> 9.66M; `int` locals are promoted to registers: i32_loop 1590 -> 398 ms under qemu, an emulation); ARM64 vec3: the hot loop 61 -> 31 instructions, 44 ms -> 26 ms on this phone (dead frame stores, copies on the back edge, constants out of loops, loads of just-stored cells). Also: `docs/TARGET_SUPPORT.md`, lessons 176 to 182, `tools/x64_check.sh` in parallel. Not measured: real x86 and real RISC-V machines, Windows (not run since these changes). Details: CHANGELOG.md.

**1.2.49.15: three bugs fixed, the counting loop everywhere, x86-64 multiplications in one instruction.** C13 (a `String` made in the head of a `for` loop was freed inside the body: `jexcli_test` failed in the optimised build), C3 (a text with `\0` was cut without a word: now an error), C9 (`take()` / `unwrap()` / `or()` of a `Result` or `Option` with a `String` leaked 48 bytes); `for i = a < b; i++` takes a text or a character in its bound; the whole project is written in the counting loop of the owner; `-Wreserved-name` (off by default); x86-64: `imul reg, reg, number` and no copies through `rax`; the RISC-V encoder `jc_rv.j` and a first program on `qemu-riscv64` (not a back end yet); the tutorial has lessons 173 to 175.

**1.2.49.14: `spawn` / `await` / `chan` need no library, `alias`, exact float literals, x86-64 loops are a third shorter.** `spawn`, `await`, `async` and `chan<T>` work without `#import <tasks>` (the library comes with the compiler); `alias Name = Type;`; `spawn` takes `double` arguments and no arguments; `Sys::fsync(fd)`; decimal float literals are the nearest double (`1.0e300` was one bit off, `1.7976931348623157e308` became infinity; the exponent limit is -360..330, a literal too big is an error); on x86-64 the plain local variables of a function live in registers (a test loop: 68.1 million instructions -> 46.1 million, counted by the simulator) and a wrong live interval of the allocator after block merging is fixed. Documents: a 60-line `README.md`, `docs/SYNTAX.md` (every form in one table, checked by a test), `AGENTS.md` (for an AI that works with Jex), `docs/learn/using-the-compiler.md`, the reserved words with what the compiler really does. Not fixed yet: an optimizer bug found by the library tests (`jexcli_test`: the text of an error is lost in a loop whose bound calls a function with a temporary String).

**1.2.49.12:** x86-64 code keeps more values in registers (live intervals, six more registers in call-free code; the speed gain is measured once at up to 3.6x but a repeat gave none: see CHANGELOG); `spawn`, `await`, `async`; a new index of the documents.

Jexcmp is a self-hosting compiler for the Jex language that writes Linux ARM64 executables directly.

**1.2.49.11: wrong code from the optimizer is fixed, the tables of the compiler grow with the program, the C99 minimum limits are met.** After `i += 1`, a condition `if i < n && p[i] == c` could index with a stale register (the peephole rule dropped a write that the line after the jump still read): fixed, with the test `t860`. The 989 fixed tables of the compiler are now reserved tables that the system fills page by page (a program that needs more rows just uses more pages). A function takes 128 parameters (was 16) on ARM64, ARM32, x86-64 and Windows; a text literal 8000 characters (was 1000); an enum 2048 members (was 64); 63 nested blocks (the compiler died silently at 23); 384 structs (was 256). The compiler is now checked on real x86-64 machines (Linux and Windows) by `xr/`.

**1.2.49.10: more ownership checks, a time out on network sockets, one type for an HTTP answer.** The compiler warns (`-Wown`) when a function returns the address of its own local (`return @x;`), when a pointer that was only lent is stored in a field or a global, and when a pointer into an array is used after the array grew (`push`). A program that waits for a server that never answers no longer waits for ever: a network client socket gives up after 30 seconds, and the error says `timed out`. The answer of an HTTP request is one type, `HttpResponse` (status, headers, body), with `Net::request`; the library `web` uses it (`web` 0.1.4 needs this version).

**1.2.49.9: a function that is only lent a pointer cannot free it.** The compiler now warns (`-Wown`) when a pointer parameter without `own` is given to `Mem::free`; take it with `own` and call `f(own(p))`. Of the six audit programs of the ownership system, three (m1, m2, m3) now give their warning. The test kit for x86-64 (409 Linux and 404 Windows programs) is a file of the release; the project tests it on real machines first.

**1.2.49.8: ownership, step one; four complete packages.** New: a parameter can take the ownership of a pointer (`void eat(own int^ x)`, called as `eat(own(p))` or `eat(move(p))`): the function frees it, so the block that `eat(move(p))` used to leak with a plain parameter is freed; a plain `eat(p)` for an `own` parameter is an error; `unsafe { }` blocks are accepted; the new warning `-Wown` says that `int^ q = p;` makes a second name for a block that `p` owns. The release now has four complete packages with the compiler, the library, the source and a bootstrap script: Linux ARM64, Linux ARM32, Linux x86-64 and Windows x86-64 (the older loose files stay until 1.2.50). Tests: the name searches for all 53 first characters (t840-t845) and the ownership steps (t846-t850).

**1.2.49.7: the compiler builds a program about 17 % faster.** The build of a program that imports the whole standard library takes 235 ms instead of 282 ms: the search of `#define` names answers "no" at once for a name that no define starts with, seven more searches (structs, fields, enums, locals, templates, the IR and the AST tables) compare the first character before they call `str_eq`, and `hint_add` does not scan its whole buffer for every entry. The output of the compiler is the same byte for byte. `bootstrap.sh` now uses `-j 4` (the label numbers of the assembler text depend on the number of worker processes). New: `tools/mkx86kit.sh` (the test kit for x86-64 Linux and Windows).

**1.2.49.6: words for a kernel, a line table, two x86-64 fixes.** `Mem::read8..64` / `Mem::write8..64`, `section("name")` / `align(N)` with `-layout FILE`, the word `isr`, `-xlines FILE` (the source line of each range of code), and two x86-64 fixes (`init()` of global structs runs before `main`; the copy of a packed struct).

**1.2.49.5: the progress bar leaves `std/net.j`.** The bar of a download (and its state and text helpers) is no longer in the standard library: `Net::http.download` / `try_download` still take the parameter `show`, but ignore it, so a program that passes it still compiles and downloads, without a bar. A program that wants a bar uses the library `cgate` (`#import <cgate>`: `Cgate::get`, `Cgate::get_many` for parallel downloads). The network work stays in `net.j`: TCP, HTTP and TLS. The suite: 1011 tests passed.

**1.2.49.4: `packed struct`.** `packed struct Name { ... }` has no filling between the fields, so the size is the sum and a field may sit at any byte (the layout of a device register block, a header, a packet); the assembler writes `ldur` / `stur` for an offset that is not a multiple of the size, and a copy of a struct whose size is not a multiple of 8 ends with 4, 2, 1 bytes so that nothing next to it is touched. ARM64 only so far; bit-fields (`u32 en : 1;`) are decided and come next.

**1.2.49.3: the core layer for an OS, `-nofp`, and the x86-64 / Windows set of the friend.** `-nostd` keeps the words of the machine (`Cpu::`, `Atomic::`, `Bit::`, `Cache::`, `Mem::barrier`), so an operating system is compiled with `-nostd`; `-nofp` builds a kernel without any FP / SIMD register; a clear error for an `asm { }` line the assembler does not know; fused multiply-add and doubles in xmm registers on x86-64, Windows trusts the system certificates; the example kernels (`examples/kernel/`), the lesson 22 and a check that fails when the documents name an old name.

**1.2.49.2: smaller programs and the block of an operating system.** Every program is about 1.7 KB smaller (the size classes of the heap are made by a function at the start, not stored: fib 6220 -> 4508 bytes). New: `fnos NAME { cpu arm64; start NAME; ... }`, the block that says what the machine is and where the OS starts (the same as `#target`, with an easier name); the start code of a machine turns the FP / SIMD unit on, so a plain loop does not die in a kernel; a line of an `asm { }` block that the assembler does not know is a clear error; `Native::poke32` / `poke64` are one store; `Cpu::crc32*` work on x86-64; a Windows program that calls USER32 / GDI32 opens no console window. The lesson 21 (`fnos`), `docs/USING.md`, the examples `examples/kernel/` and the chapter on kernels in BARE are new.

**1.2.49.1: a bug-fix version.** A `String` made in the body of a C-style `for` loop is not freed too early any more (it crashed when the loop did not run); x86-64 methods with more than 8 arguments work; more Windows system calls; a small ARM32 speed-up.

**1.2.49.0: this version adds `#multitask` (it replaces `#multithread`, which still works) and the Windows target** (`-target win64`: files, folders, threads, DLLs, sockets). Two old optimiser bugs fixed (a nested loop crash, a wrong exit code).

**1.2.48.0: this version adds Linux x86-64** (ARM64 is the same compiler with small fixes only). The compiler can be installed on Linux x86-64: `install.sh` takes `jcmp-linux-x86_64` there (the release has a file for each of ARM64 and x86-64), and a compiler built for x86-64 makes x86-64 programs by default (`--version` names the machine). Small fixes for every machine: an array that a function gives to another function (`n(mk())`) is freed at the end of the statement; a `bool` local in a loop stays in a register on ARM64 (a prime-counting loop 0.14 s -> 0.09 s); the message of a `for` that mixes the counting loop and the C style names the forms; `@x` of a String / array / bool and a text in a cast are made from the syntax tree.

**1.2.47.0:** please update: in a `-d` build on ARM64 a `while` loop over an array could crash (a peephole rule); `int n = 0; jin >> n;` left `n` as 0 (all earlier releases). New: the warning `-Wstruct-no-free`; more programs go through the tree (`T[][]`, `return [a, b]`, function pointer locals, lambdas, `a.clone()`); x86-64 keeps the busiest values in registers (the compiler for x86 is 4.7 MB, was 6.0); `Console::get()` in `<os>`; `-jh FILE -o OUT`; a clearer message for a `for` that mixes the two forms.

**1.2.46.0:** `Cpu::svc(n);` is the real `svc` instruction in a `#target` program (a kernel can raise a system-call exception); the list of words for editors is complete (`pool`, `alloc`, `#target` ...). `using stdlib::alloc;` opens one function of the standard library alone, and `using stdlib::cpu;` the words of the processor (as `using stdlib::mem;` did for memory): the memory and CPU words need no separate import. New reference `docs/MEMORY.md`. Eight new lessons in the learn hub (interrupts, a processor that is a program, a JIT, the MMU, x86-64 in bytes, drivers, the GPU from the driver up, power and low resources), each with a working example and a Thai twin.

**1.2.45.0:** new word `pool`: `pool<Bullet> bullets(1000);` is a fixed stock of equal places (`take`, `give`; a place never moves; a give twice is found). `#multithread` takes the new counting loop. The libraries `utf8` (count, chars, text_at, cols) and `qr` (makes QR codes) are in the compiler. The documents were brought up to the language: the counting loop `for i = 0 < n; i++` everywhere, no needless `using stdlib`; a map of the modes (`docs/TARGET.md`).
**1.2.44.0:** new `-nostd` (also `#!nostd` or `#target bare` at the top of a file): a program that is the language only, with no runtime and no library (under 1 KB; `jout`, `String`, `arr`, `try`, `#import` say they need the standard library). Fixed: `g = text.split("\n")` into a global array crashed with the optimiser (the known bug of 1.2.43.0).
**1.2.43.0:** `jexcmp -target x64` (experimental) writes Linux x86-64 programs without libc: 348 programs of the suite give the same output as on ARM64, and the compiler builds itself on x86-64 with the same bytes. A stack overflow has its own message; `Signal::watch / caught / ignore / restore` stop a program cleanly on Ctrl-C. A known bug: `g = text.split("\n")` into a global array can crash with the optimiser (write the split in a function).
**1.2.42.0:** `str(x)` is removed (write `stg(x)`). The numbers of the system calls and the values of flags, signals and errors are words now (`OPEN_WRITE`, `SIG_TERM`, `ERR_NOENT` ...), in one table of the target; `Sys` has plain names for the terminal, the pseudo terminal, the processes, the files and the sockets (see `docs/GLOSSARY.md`); `Term::raw_on` and `Term::key` read the keyboard key by key. A first step to x86-64 (an encoder checked against llvm-mc). A learn hub lists every lesson. Please update with the libraries of the project: they use the new words.
**1.2.41.14:** a list after `return` makes a new array for the caller: `return [a, b];`, `return [];`, rows `return [[1, 2], []];`.
**1.2.41.13:** please update: an imported file with a value in a text (`"{x}"`) near its end did not compile (all earlier releases). A `local` name now belongs to its file only (other files may use the same word). `jexcmp -update` and `install.sh` work with `jurl` (exshell).
**1.2.41.12:** the compiler is `jexcmp` everywhere (messages, help, install script, documents; the release also holds `jexcmp` and `jexcmp.tar.gz`). Source files are `.jex` (`.jk` is still read). A missing library says `jex install NAME`; the "library folder not found" message says what to do. Loops over global arrays of structs are faster. Libraries compile with one `#import`.
**1.2.41.11:** please update: a function that returned an array it had only been lent crashed a normal build (all earlier releases; the array was freed twice). New: arrays of arrays `int[][]` and `String[][]` (`push` copies, `push(move(row))` hands over). New guide to every way of building (`docs/BUILDING.md`), `docs/INTEROP.md` rewritten.
**1.2.41.10:** a memory leak is fixed: `T[] b = move(a);` and `int^ q = move(p);` now free the memory with the new name. New tutorial lessons 171-172 and the speed page with the numbers of today.
**1.2.41.9:** please update: a silent bug is fixed that could empty a String pushed to an array after an `if` / `else` that sets a number (also in 1.2.41.4 - 1.2.41.8), and counting loops are faster. lists and structs can be written in place (`int[] a = [1, 2, 3];`, `Point p = {x: 1, y: 2};`), `fdiv(a, b)` rounds down, an ARM32 build is quiet again. `flt` is the short name of `float`. a silent bug of the register pass is fixed: a repeated element load whose index register had changed in between was dropped, so a program could read the wrong element (found writing SHA-1). `Regex` is new inside: `^` and `$` work anywhere and no pattern can crash a program. 19 small libraries were added to Jcmp-libs (`ease`, `tween`, `astar`, `noise`, `savedata`, `keymap`, `dialog`, `ansi`, `args`, `url`, `table`, `timer`, `glob`, `digest`, `lists`, `ini`, `template`, `bigint`, `ring`, `uuid`).
**1.2.41.8:** `fnf` (a function that returns float) and `fnd` (double); the errors of a bad `for` head say how a good one looks.
**1.2.41.7:** the help of the compiler says what is true now (`jexcmp input.jex`, `ex lib install NAME` for a library that is not installed).
**1.2.41.5:** two silent bugs are fixed: the optimiser could make wrong code in a large function with long unrolled loops (a crash in a JPEG reader), and a `{` in a text with a value inside could be lost. The libraries `<npu>` (a network on the NPU of the phone) and `<native>` were made better.
**1.2.41.4:** a silent bug of 1.2.41.0 - 1.2.41.3 is fixed: the branch-free counter (`if a == x { n += 1; }`) was on by default and in some functions made a String that was pushed to an array afterwards come out empty; it is off by default now (`-ifconv` turns it on). Test t672.
**1.2.41.3:** `jout << a, " ", b << nl;` (a comma joins the next item in a chain), a `#target` program that does not print carries no printing routines (the demo kernel 6.7 KB -> 3.8 KB), a measuring tool for how short the same program is in Jex, C, Rust, Java, C# and Python (Jex is 25% shorter than C).
**1.2.41.2:** programs without an operating system: `#target` (the compiler writes the start code; `jout`, `jin`, `alloc`, arrays, `String` and `Arena` work on a lower layer that you can write yourself: `os_write`, `os_read`, `os_map`, `os_unmap`, `os_exit`), `#start`, variables at an address (`int reg @ 0x...;`), `asm { }` blocks, `Cpu::irq_*` and system registers, the library `<os>`, `fn`/`fnv` in struct methods, the guide `docs/BARE.md`.
**1.2.41.1:** the vectoriser reads comparisons (the tile map 2.75 -> 0.98 of C on a big core: 18 of 28 benchmarks within 1.10 of C -O2), values of struct fields kept across stores and loads, `cmeq` / `cmgt` / `cmge`.
**1.2.41.0:** a recursion that ends with a call of itself (`return f(n - 1) + f(n - 2)`, `return n * f(n - 1)`, `return gcd(b, a % b)`) makes the last call a jump (`fib` is as fast as C); conditions without jumps (`cinc`, `&&` and `||` as 0 or 1) and loads moved up for the little cores (the tile map 19 % faster there).
**1.2.40.0:** `=>` for a function of one expression, floats in the float registers with `fmadd` (particles 1.97 -> 1.34 of C), `<utf8>` (characters, columns, Thai marks), a faster `<profile>`, an ABI number between the compiler and its Library, `str(x)` is now `stg(x)` (the old name warns until 1.2.42.0), and a steadier way to measure speed.
**1.2.39.0:** `str` for `String`, `stg(x)` for text from a value, `int a, b = 5;` (one value for every name), a comparison kept in a variable no longer sends the function to the old path, a global `bool` prints `true`, fewer `sxtw` in `int` code, float copies between float registers, and a steadier way to measure speed (stable value and spread, docs/PERFORMANCE.md).
**1.2.38.0:** a crash fixed (a divisor in a loop that reads an array), the C `for` loop is made by the tree path (2.6 times faster in a pointer loop), `-asm NAME` and `-mc NAME` show the assembler and the machine code, the library `<draw2d>`.

**1.2.37.0:** `local` hides a function or a variable from the other files.

**1.2.36.0:** the counting loop `for i = 0 < n; i++ { }` (the bound is worked out once).

**1.2.35.0:** `int` arithmetic wraps at 32 bits everywhere (it was cut only at a store).

**1.2.34.0:** the ending `.jex` for programs and imports; the build bug of the compiler (buffers of 8 MB for a text of 10 MB) is fixed.

**1.2.33.0:** several declarations in one (`int a = 1, b = 2;`, also in a `for` head) and `using Math, stdlib;`.

**1.2.32.0:** a compare of floats and a float read from memory use the float registers directly (the particle benchmark is about 20 % faster); the repositories are now `Jexcmp` (this one) and `Jextool` (the old names are forwarded).

**1.2.31.0:** lambdas with `fn`/`fnv`, `alloc<int n>(50)` and `free<n>`, the line `#!using asm`; the result of a small-type function is cut at `return`; the tile-map scan is a little faster.

**1.2.30.0:** the types `i16` and `u16`; `fn` and `fnv` function headers; a warning for a `main` without `return`.

**1.2.29.0:** loops over `i % c` run in rounds of c turns (the `loop` benchmark 267 -> 139 ms, faster than clang -O2).

**1.2.28.0:** constants of locals written once, folding of `(x+c1)-c2`, `main` uses more registers (tile-map scan 2.2 -> 1.7 times clang -O2).

**1.2.27.0:** the optimiser keeps what it knows across an `if` (tile-map scan 2.4 -> 2.1 times gcc -O2).

**1.2.26.0:** loops over a few constants (`for dy in 0..3`) are unrolled completely (tile-map scan 127 -> 86 ms); new game-like benchmarks.

**1.2.25.0:** small structs in registers (vec2/vec3 code faster), bigger inlining, bigger assembler label table.

**1.2.24.0:** 32-bit `int` locals in registers, NEON for 32-bit reductions (`int` arrays 5 times faster).

**1.2.23.0 (breaking):** `int` is 32 bits, `i64` is 64 bits; `python3 tools/int2i64.py` converts a program; see docs/MIGRATION.md.

**1.2.22.0:** fixes a speed regression of 1.2.19-1.2.21 (arrays 609 -> 124 ms), peephole copies, bench gate.

**1.2.21.0:** wrapping counter for `i % c` (loop 759 -> 270 ms), call arity in the lifter (game 64 -> 56 ms).

**1.2.20.0:** fix: Channel of a struct crashed on a closed empty channel (1.2.19.0 regression); strength reduction of frame-cell element addresses.

**1.2.19.0:** struct locals in registers (vec3 faster than gcc -O2), channel receive zero fix.

**1.2.18.0:** heap-array matmul as fast as gcc -O2, lifter scratch register fix.

**1.2.17.0:** variable-stride strength reduction and wider array-check hoisting (groundwork, no measured speed change).

**1.2.16.0:** array checks hoisted out of counted loops (heap-array matmul 2.5 times faster).

**1.2.15.0:** unroll-and-jam for global and heap arrays (matmul -25 %), float copy folding (mandel -11 %), new learning book.

**1.2.14.0 (pre-release, in development):** vector `fmla` and a 4 x 8 register-blocked matrix kernel in `<neuron>` (14 GFLOPS on one thread, about 31 with four, the same as a C program with the same NEON kernel), vectorised loops over heap arrays and matrix indices, fixes for `String` fields in `{ }`, `sort_by<String>` and `String^`, and many new documents (a tutorial of 154 lessons, a beginner series, ten guides, a cheat sheet). The speed gate of 1.3.0 is not passed yet: see the CHANGELOG for what is not claimed.

**1.2.13.0:** loops over arrays are shorter again (the null check and the load of the header of an array move before the loop, constants too: sums of arrays run about 1.8 times faster, a float update about 1.35 times, the outputs are the same), a function of your program that has the name of a newer library function (`pad`, `fmt`) is yours again, the library `<ui>` 0.2.0 with a modern look and a sliding pill tab bar, the libraries `<font>` (real text, Thai too) and `<softcanvas>`, and a tutorial of 89 lessons.

**1.2.12.0:** shorter loops over arrays (the null checks of local arrays are gone, copies and float constants are folded, dead writes are not written), the library `<ui>` (buttons, switches, sliders for apps), the layout functions `fmt`, `tohex`, `pad` for `jout`, a cookbook of 15 runnable programs and three more tutorial lessons. Still not as fast as C: see `bench/vs_c`.

**1.2.11.0:** `jout`, `jin`, `jerr` (the new names of `cout`, `cin`, `cerr`; `jcmp migrate` moves a program to them), the library `<npu>` (a layer on the NPU of the phone), faster pushes and small arrays.

**1.2.10.0:** loops over arrays use 10-25 % fewer instructions (floats go straight into floating-point registers, register-offset loads and stores, repeated null checks and header loads are dropped). It is not yet as fast as C: see `bench/vs_c` and the plan in `docs/design/25-language-roadmap.md`.

**1.2.8.0:** `jcmp fmt` (the formatter: white space only, never the meaning; `-c` checks, `-p` prints), the language roadmap and the first comparison with C and C++ in the docs.

**1.2.7.0:** a `float` variable lives in a floating-point register and float arrays are read and written with one instruction (about 25% faster loops of floats), the library `neurongpu` (the matrix product on the GPU), `retrieve` (search in your own texts), `mlp` (train a small network in a few lines), `vulkan` 0.3.0 (compute from SPIR-V), `simd` 0.10.0.

**1.2.6.0:** `i8x16` and `a.dot(b)` (the int8 dot product, `SDOT`: quantised AI models run 2-3 times faster), arguments beyond the eighth are checked and converted, the libraries `neuron` 0.7.0 (a GPT that trains on the phone), `gguf`/`llama` (run GGUF models), `websocket`, the Gateway of `discord`, and a tutorial of 82 lessons (down to bits, a tiny CPU and ARM64 machine words).

**1.2.5.0:** the libraries `web` (HTTP client), `telegram` and `discord` (bots), `neuron` 0.2.0 with a matrix product 5-7 times faster, the first benchmark against C (`bench/`) and the plan to make loops fast.

**1.2.4.0:** a root like an OS (`JARIC_ROOT`: `/etc`, `/home`, `/u` for the programs made by jcmp), `Sys::chdir`, the library `qr` (reads QR codes), `Env` no longer crashes in a shared library (`-l`).

**1.2.3.0:** interfaces (`itf` / `impl`), `#import <native>` makes the program dynamic by itself (no `-dyn`), virtual methods fixed on ARM32, new libraries (`canvas2d`, `glcanvas`, `glapp`, `tasks`, OpenGL ES textures and instancing).

**1.2.2.0:** `jcmp -novec` (no NEON code), messages that name `jc lib install`, nine new game-engine libraries.

**1.2.1.0:** default arguments (`int add(int a, int b = 10)`), text with values inside (`"x = {x}"`), functions that return a value in raw `#!library` files.

**1.2.0.0:** inheritance (`struct Dog : Animal`, `virtual` / `override`), native GPU from Jex (`-dyn`, OpenGL ES 3.1, Vulkan), `jcmp -j N` (many cores) and `-progress`, `Fs::read.*`, a fix for `bool` fields of structs.

**1.1.0.0:** shared libraries (`jcmp file.jk -l -o lib.so` and `export` functions that C, Java (JNI) and Python can call), a bigger Regex (groups, `|`, `{n,m}`, lazy quantifiers, `find_all` / `replace` / `split`), and a fix for `return` of a String taken from an array.

**1.0.0.0:** the first stable release (see CHANGELOG.md). Programs built with jcmp may be sold and distributed freely, every update of jcmp 1.x is free, and a 1.x.x.x release keeps your programs working.

**0.9.206:** a bug fixed (a `double` in a register after a caught throw), LICENSE 1.2 (programs built with jcmp may be sold freely), the tutorial has 48 lessons.

**0.9.205:** a little more speed on ARM32 (immediates, shifts, multiplication by a power of two).

**0.9.204:** a much faster ARM32 target (registers for the most used doubles and numbers: nbody 14x to 3.5x of the ARM64 time, sha256 19x to 11x).

**0.9.203:** `#require cpu "crc32"` checks the CPU when the program starts; `read` knows more keys and has `key_timeout`, `password`, `decimal`; the tutorial has 44 lessons.

**0.9.202:** `reg<int x19> c` (a variable in a register), `Cache::prefetch`, `Cpu::speculation_barrier`, `#require cpu "crc32"` with `Cpu::crc32` / `crc32c`, the `read` module for the keyboard, and a longer tutorial (36 lessons).

**0.9.201:** `cout` prints a `bool` as `true` / `false` and a pointer as `0x...`; `cerr`; faster integer division on ARM32.

**0.9.200:** wide arithmetic in `Bit` (carry, 128-bit product, divide with remainder, saturating add) and `Flags::c` in register blocks.

**0.9.199:** `#expect instructions <= N` keeps the code of a function short (the compiler stops when it grows).

**0.9.198:** `Cpu::inst` instructions on ARM32, a faster ARM32 (10 to 25%).

**0.9.197:** `jcmp -show NAME` (the code of a function), NEON loops on ARM32, `docs/LIMITS.md` and `docs/API.md`.

**0.9.196:** the CPU level on ARM32 (atomics, barriers, `Cpu::`, register blocks, naked functions, raw words) and a faster ARM32.

**0.9.195:** loops of `float` with literals are vectorized (`widths` 6x -> 1x of clang); the examples of the documents are compiled by the tests.

**0.9.194:** the compiler runs as an ARM32 program and compiles itself there (the same result, byte for byte).

**0.9.193:** ARM32: SIMD vectors, `#multithread` loops (214 of 230 tests run the same as on ARM64).

**0.9.192:** ARM32: `defer`, `expr?` with a text or array content, unsigned to `double` (205 of 230 tests run the same as on ARM64).

**0.9.191:** ARM32: sleep, the clock and processes work (system calls adapted to the 32-bit structures); `expr?` made from the syntax tree.

**0.9.190:** ARM32: `jcmp -target arm32` writes 32-bit ARM programs (most of the tests run the same as on ARM64); the syntax tree makes 95% of the code.

**0.9.189:** the syntax tree builds more functions (methods on a text, `String[]` parameters, `assert` / `exit` as library functions); no change for programs.

**0.9.188:** the cache is on by default (`~/.j2k/cache`, `J2K_CACHE=` to turn it off); `jcmp -jh FILE` / `-api NAME` write the interface of a file or of a library.

**0.9.187:** the compiler brings the standard library, math, cpu and net; `simd`, `quat`, `complex`, `stats`, `canvas`, `screen` are downloaded with `jget -li install NAME`.

**0.9.186:** `Sys`: the system by names with checks; the library has no system call numbers; `syscall(...)` in a program warns, `#allow syscall`.

**0.9.185:** the cache is easy (`J2K_CACHE`, `-nocache`, `-clean`); pointer arithmetic from the syntax tree.

**0.9.184:** TLS also speaks AES-128-GCM (more servers are reached).

**0.9.183:** https from the library: TLS 1.3 with the check of the certificate chain, written in Jex (X25519, ChaCha20-Poly1305, RSA, ECDSA, X.509, DNS); `Crypto`.

**0.9.182:** `Net::http.download` (files to disk with a progress bar); `jget` moved to its own project, which downloads files, not only pages.

**0.9.181:** the library is the folder `Library` installed with the compiler (not inside it any more); `Dns` and `Http` in the library; `jget -h http://...` needs no curl.

**0.9.180:** `jget -h URL` fetches data from the web (like curl / wget), `jget -li install NAME` for libraries; the libraries inside the compiler need no install.

**0.9.179:** the compiler is about twice as fast (three slow places found with a profiler); the programs it makes are unchanged.

**0.9.178:** `jget` version 0: fetch libraries from an index with a SHA-256 check.

**0.9.177:** `-cache DIR` (experimental): the back end skips the functions that did not change; two hidden bugs of the optimiser fixed.

**0.9.176:** the library as files in `Library/` paired with the compiler (version checked), `jcmp -update`, `install.sh --with-lib`.

**0.9.175:** `Listener` / `Connection` for TCP, `jcmp -showlib NAME`, more of the compiler on the syntax tree.

**0.9.174:** internal: tables of 2-3 dimensions, `a.len` of fixed arrays, `split`, char-returning functions are made from the syntax tree.

**0.9.173:** internal: `for x in ...`, `move`, the memory brackets, String methods on new Strings, array methods and arrays of bool are made from the syntax tree.

**0.9.172:** internal: `argc()`, `arg(i)`, `str(x)` and `switch` on a call result are made from the syntax tree.

**0.9.171:** internal: structs with `init()` and the operators of structs are made from the syntax tree.

**0.9.170:** short names for `csv`, `toml`, `regex`, `hash`, `num`, `hex`, `base64`; the table of short names in `docs/STDLIB.md`.

**0.9.169:** big doubles are written as `1.9e+30`; float literals up to e308 and with long digits.

**0.9.168:** short names for `fs`, `dir`, `path`, `json`, `env`, `proc`, `term`, `time`, `random` (throw, `try_` for a Result); `nl`; a double-free fix for arrays returned out of a Result.

**0.9.167:** every mistake in a file is shown (up to 20), clearer messages for a statement outside a function, a missing ( ) after a function name and `=` in a condition; warning for "/n".

**0.9.166:** library names with three layers (`Net::tcp.listen`, `using Net;`, `using Net::tcp.listen;`); a module that is not open is an error that says how to open it.

**0.9.165:** input errors of `cin` say what was expected and what was found.

**0.9.164:** `module.function(...)` for every library (`fs.read_text`, `math.sqrt`), new module `tcp` (`tcp.listen(8080)`).

**0.9.163:** fix for Android: a program that accepts a network connection no longer dies with "Bad system call"; `using net;`; errors say why (unreadable file, file system and network errors).

**0.9.162:** internal: `__hash`, `__panic`, unsized char arrays and the constructors of Result / Option are made from the syntax tree; the member names in a "has no method" help line are printed.

**0.9.161:** internal: array parameters, `char w[N] = "text"` are made from the syntax tree. New warning `-Woldlen` for `name__len` (use `name.len`).

**0.9.160:** internal: `syscall` and text literals as `char^` are made from the syntax tree; `main` with a system call is optimised whole.

**0.9.159:** internal: data-enum `switch` and structs with `free(self)` by value are made from the syntax tree; more `help:` lines in error messages.

**0.9.158:** internal: `try` / `catch` / `throw`, arrays of pointers, returned arrays and arrays of Strings are made from the syntax tree.
**0.9.157:** internal: `main` is made from the syntax tree too; loops are written test, body, jump back.
**0.9.156:** vector loops use one pointer for arrays that are walked together (the `arrays` benchmark 187 -> 139 ms).
**0.9.155:** internal: Strings and arrays in struct fields and globals are made from the syntax tree as well.
**0.9.154:** internal: Strings (variables, joins, comparisons, methods, results) are made from the syntax tree as well.
**0.9.153:** internal: dynamic arrays of numbers (`int[] a = arr(4); a.push(3);` ...) are made from the syntax tree as well.
**0.9.152:** internal: memory made by `alloc` and freed by the compiler (and structs that free themselves) is handled in the code that is made from the syntax tree.
**0.9.151:** internal: `switch`, `sizeof(Type)`, the one instruction functions of `Bit` and `__fsqrt` and the others are made from the syntax tree as well.
**0.9.150:** internal: the compiler builds most functions from the syntax tree by default (hidden `-noast` goes back to the text); lists of initial values (`int a[4] = {1, 2, 3};`) are made from the tree.
**0.9.149:** internal: `cout` is made from the syntax tree as well (switch `-ast`, not on by default); the buffer for the assembly text of the compiler is 16 MB.
**0.9.148:** internal: structs (fields, arrays of structs, by-value parameters and results), enums and methods are made from the syntax tree as well (switch `-ast`, not on by default).
**0.9.147:** internal: `char` / `i32` values, arrays and pointers are made from the syntax tree as well (switch `-ast`, not on by default).
**0.9.146:** internal: functions with pointers and arrays are made from the syntax tree as well (switch `-ast`, not on by default).
**0.9.145:** internal: functions with `double` values are made from the syntax tree as well (switch `-ast`, not on by default).
**0.9.144:** internal: a first part of the code of the compiler is made from the syntax tree instead of the text (switch `-ast`, not on by default).
**0.9.143:** `#define` with an expression is kept in parentheses (`#define N 2+3`: `N * 2` is 10), array sizes may be constant expressions (`int a[N * 2 + 1];`).
**0.9.142:** double locals stay in double registers (no more moves through whole number registers in loops that carry doubles).
**0.9.141:** vector loops: what does not change is made once in front of the loop, four chunks in a turn (`float` / `i32` / `char` loops within 1.25x of clang -O2).
**0.9.140:** vector loops for `float`, `i32` and `char` arrays (5 times faster than the scalar loop) and for loops that have a number in the body (`a[i] * 2.0`).
**0.9.139:** clearer error messages: they say what was found (`an expression was expected, but found ';'`) and how to go on.
**0.9.138:** programs that use `throw` / `try` / `cin` (Map.get, unwrap, to_int ...) keep their variables in registers again: 25 - 45 % faster on the standard library; faster `alloc` / `free` and one allocation for a new array.
**0.9.137:** new in the standard library: `Fmt`, `Regex`, `Date`, `Csv`, `Toml`, `Log`, `Net` (TCP sockets), `Arena`.
**0.9.136:** error messages in plain sentences with the facts and a help line (the field list of a struct, both types of a mismatch, the import to write, the line of an unclosed block).
**0.9.135:** the standard library in categories (`#import <text>`, `<data>`, `<files>` ...); `Sys::write(...)` works again.
**0.9.134:** the syntax tree reads all 949 function bodies of the tests, benchmarks and examples (String, arrays, enums, switch, try, defer, methods, lambdas); generated code is the same.
**0.9.133:** the syntax tree has types on its nodes and can be printed (`-xastdump`); a fault in how the lists were chained is fixed.
**0.9.132:** the syntax tree probe reads structs and fields: 57 % of the function bodies are in the subset (generated code is the same).
**0.9.131:** the syntax tree probe reads pointers, arrays, doubles and `cout`: 39 % of the function bodies are in the subset (generated code is the same).
**0.9.130:** floating point loops over arrays are vectorised again (3 times faster than scalar in the measurement).
**0.9.129:** array addresses in counted loops are pointers that move on (strength reduction); the vector loop has one branch for each turn.
**0.9.128:** vector loops walk along arrays with pointers (an int copy of 2048 elements is 3 times faster); floating point loops stay scalar (measured: no gain on this core); fewer copies in the generated text.
**0.9.127:** a syntax tree per function body, first step: a probe that reads bodies into a tree (`-xast`); the generated code is the same.
**0.9.126:** the vectoriser: variables stay in registers (0.9.125 was slower than the scalar loop), four elements per turn, sums of whole numbers in two lanes.
**0.9.125:** the first vectoriser: loops over arrays (`c[i] = a[i] + b[i] * k`, copies, fills) run two elements per turn with NEON.
**0.9.124:** counted loops are recognised on the IR (the base of the vectoriser; the generated code is unchanged); the owner chose a syntax tree per function body (T1).
**0.9.123:** known ranges of whole numbers; the rotation of a 32-bit value is one `ror` (crypto code: `Sha256` and the like); the sign fix of `i % 7` / `i / 10` of a counter is gone.
**0.9.122:** functions with 32-bit `float` values (and `f32x4`) go through the IR optimiser too.
**0.9.121:** SIMD step S4: `sum()`, `min()`, `max()` of the lanes of `f64x2`, `i64x2`, `f32x4`, `i32x4`.
**0.9.120:** SIMD step S3: `f64x2::load(@a[0], i)`, `v.store(@a[0], i)`; vectors stay in NEON registers in loops (a loop of `acc += d * 2.0` is 6 times faster).
**0.9.119:** SIMD step S2b: functions with simd operators go through the IR (vectors as temporaries; copies and reloads are single 16-byte accesses).
**0.9.118:** SIMD step S2: `+ - * /` on `f64x2`, `i64x2`, `f32x4`, `i32x4` are one NEON instruction (a number on one side is used for every lane).
**0.9.117:** `#import <simd>`: the vector types `f64x2`, `i64x2`, `f32x4`, `i32x4` (step S1); a float field of a struct can start from a decimal literal.

**0.9.116:** `#pragma read`: global variables that cannot be written (compile time error, and not writable pages at run time).

**0.9.115:** `raw<u32>[...]` writes raw words / bytes inside low-level blocks.

**0.9.114:** `a[lo..hi]` is a view (`Span`) of a part of an array.

**0.9.113:** `a * b + c` with doubles is one `fmadd` (like C compilers do); `-nofma` keeps two roundings.

**0.9.112:** named low-level blocks `_.name { }` called with `_.name;`, and `_. { }` as a short `register { }`.

**0.9.111:** `orr` / `eor` / `and` with a shifted register (rotate idioms are shorter); a value that goes through a frame slot once is kept in a register (sha256 about 10 % faster).

**0.9.110:** a local variable that is set once to a number is that number in every use (loop bounds, products).

**0.9.109:** a double `Mem::free(p)` has its own message.

**0.9.108:** `Span<T>` (a view into an array) and `in` / `out` / `clobber` lines in `register { }` blocks.

**0.9.107:** dead moves into x15 - x17 are removed (small code saving in float struct code).

**0.9.106:** a missing file in `#import "name"` gives a clear message with help (and says when the extension should not be written).

**0.9.105:** `sort_by` (stable, with a comparator), `lower_bound` / `upper_bound` / `binary_search`, `Queue`, `Deque` and `Heap` in the standard library.

**0.9.104:** struct temporaries (`vec3` arithmetic) live in registers instead of stack cells (vec3 benchmark 85 -> 56 ms).

**0.9.103:** an invariant product or quotient in a loop (`i * n` in `a[i * n + k]`) is computed once before the loop.

**0.9.102:** a value that does not change in a loop (the address of `b[i]` in the loop over `j`) is computed once before it.

**0.9.101:** a register rule no longer treats the address of `blr xN` as unused; moves that nothing reads are removed.

**0.9.100:** a use of a variable after `Mem::free` of it is reported (warning; error with `-st`).

**0.9.99:** constants are made once before a loop (on by default); a slowdown of `Mem::alloc` / `free` found by the benchmarks is fixed.

**0.9.98:** `add xD, xN, xM, lsl #n` (shifted register operand): an array index costs one instruction less.

**0.9.97:** elements of the first global arrays are one instruction cheaper to reach; a repeated read of a global array element is made once.

**0.9.96:** the built-in assembler is 7 times faster (the compiler compiles itself in 3.6 s instead of 4.3 s); same output byte for byte.

**0.9.95:** a block of 256 KB or more is given back to the system by `free`; the compiler is a little faster.

**0.9.94:** constants fold and become immediates (shifts, `& 4294967295`, bitmask immediates); sha256 is 25% faster; new benchmarks sha256, hashmap, strings.

**0.9.93:** `-d` builds stop at once on a read or write past the end of a block or after free (guard pages).

**0.9.92:** `import` without the `#` is an error (write `#import <stdlib>`).

**0.9.91:** a number stored in a pointer (`char^ p = 5;`) and a text passed to an `int` parameter are errors.

**0.9.90:** a missing `)` or `]` at the end of a line is reported together with the other errors.

**0.9.89:** the raw mode: a file that starts with `#!library` gets no start code, no runtime and needs no `main` (the file is the program).

**0.9.88:** leaf functions have no frame (no prologue / epilogue) and keep more variables in registers.

**0.9.87:** several missing `;` are all reported (`3 errors generated.`); `using stdlib;` must end with `;` (add it to older programs).

**0.9.86:** leaf functions keep variables in more registers; using the value of a `void` call (`int a = f();`) is an error (it was accepted before); `cout` / `cin` need no import and no `using` (no warning).

**0.9.85:** a function that can reach its end without a value, and a literal index outside a fixed array, are errors; `did you mean 'x'?` for names, functions and libraries; a hint for `int[3] a;`; an error of the assembler is reported as an internal error of jcmp (with the line).

**0.9.84:** error messages: a program without `main` and a call with the wrong number of arguments are reported clearly (the second was accepted silently before); a text stored in an `int`, a value returned from a `void` function are errors too; `docs/error-messages-plan.md`.

**0.9.83:** a round of bug hunting with a fuzzer, a garbage test and an encoding test (no wrong code found in 2,200 random programs); one example fixed.

**0.9.82:** `frame` (`Context::save/restore`: a context switch in two lines), `interrupt` functions, `align(N)`, `@no_reorder { }`. The plan of `syntax-design.md` 63.4 is done.

**0.9.81:** `#reserve`, `register { }` blocks, `Reg::x18`, and pinned variables `int n @ x19`.

**0.9.80:** `device` declarations (hardware registers as data: `Uart.data = 'A';`), `Sys::name` system registers in every function, digit separators.

**0.9.79:** `abi` declarations: `Syscall::call(64, 1, buf, n)` with the registers of a convention you declare.

**0.9.78:** `Cpu::`, `Atomic::`, `Cache::` and `Mem::barrier*` groups: instructions of the CPU by name in every function.

**0.9.77:** the low level begins: `naked` functions written with register statements (`Reg::x8 = 64; svc(0); ret;`), a much bigger assembler checked against llvm-mc.

**0.9.76:** struct temporaries become variables (vec3 benchmark 119 -> 86 ms), functions start at multiples of 32 bytes (fib no longer depends on where it lands).

**0.9.75:** inlining of small functions and methods (vec3 operators 40 % faster); the compiler takes 1 s longer to compile itself.

**0.9.74:** small struct copies are loads/stores; vec operators build in place; vec3 benchmark 323 -> 197 ms.

**0.9.73:** three text rules for copies and addresses of doubles; nbody 31 % faster, mandel 16 % faster.

**0.9.72:** known checks are not made twice (division by zero in loops), `msub`/`madd` of registers, labels only where needed; gcd 16 % faster.

**0.9.71:** jump threading (no more booleans re-tested after && / ||; fib 20 % faster), double constants in one instruction.

**0.9.70:** every function goes through the IR; opposite-condition jumps; double round trips removed (nbody 21 % faster than before the IR optimiser).

**0.9.69:** the IR optimiser is on: value numbering (repeated `b + i * 56` is computed once), copy/constant propagation, dead code; `nbody` 22 % faster.

**0.9.67:** `Bit::clz ctz popcount rotl rotr bswap` — instructions of the CPU as names of the language (no call, no assembly).

**0.9.66:** the IR is made from the compiler's code (lifting and lowering, `-irtrip` passes every test and the compiler itself); locals with a String field start as zeros (an old fault); the test script uses the newest compiler; `-d` crashes say where.

**0.9.65:** the IR data structures, printer and checker (`jc_ir.j`; no change of the generated code yet).

**0.9.64:** `-d` finds double free and writes after free and names the function of every leak; `-Wmoved` for `p[i]`; pools reuse given-back pieces; two ownership faults fixed (push of a temporary struct, arrays of self-freeing structs).

**0.9.63:** the bracket forms of memory: `alloc[int^ p = n]`, `alloc0`, `free[p]`, `grow[p = n]`, `arr[n]`, and pools `alloc[pool[12] >> int^ a]`.

**0.9.62:** the mascot's shadow on the Earth is a J when the Moon is a J.

**0.9.61:** a new heap allocator (size classes, splitting and joining), no lock before the first thread, a literal index is an offset.

**0.9.60:** `Mem::copy` / `Mem::set` by words.

**0.9.59:** call arguments in registers instead of the stack (2 to 4 plain arguments); functions that own memory can use registers too.

**0.9.58:** a register allocator (live variable analysis + linear scan; doubles in d8..d15), floats stay in floating point registers (n-body 593 -> 321 ms, Mandelbrot 72 -> 49 ms); `b.len` on arrays of structs; the J-shaped shadow of the mascot's Moon.

**0.9.57:** faster floats (literals worked out at compile time) and array access, a better register pass (sieve 98 -> 60 ms, matmul 62 -> 36 ms).

**0.9.56:** faster code, third step: a register pass keeps the busiest locals of loops in x19..x25 (sieve 143 -> 98 ms, matmul 85 -> 62 ms).

**0.9.55:** `jcmp -space` shows the pixel mascot (ASCII if the terminal has no 24-bit colour); smaller J in the colour of the Moon; no orbit line.

**0.9.54:** `jcmp -space px` (colour pixels) and `jcmp -space pxg` (white, grey, black pixels): the mascot in pixels, two ways to compare.

**0.9.53:** the mascot's Moon is plain when full and becomes the letter J from a half Moon to a crescent.

**0.9.52:** the solar system example in colour (lit balls with surfaces, rings of Saturn, sun corona); the mascot has air and city lights.

**0.9.51:** `str(x)` (number to String); any number of array parameters; `move(ps[i])` on array elements.

**0.9.50.1:** the README status tables and the language tour are up to date.

**0.9.50:** two functions with the same name are an error; faster compound assignment.

**0.9.49:** `<` `>` `<=` `>=` on Strings; `@name` of a switch binding; four larger test programs checked against Python.

**0.9.48:** `for i in lo..hi` with a variable start (an old fault); `Screen` drawing (line, rect, circle, gradient) and effects (vignette, scanlines, brightness, invert).

**0.9.47:** math library: `quat`, `complex`, `stats`.

**0.9.46:** fixes `a[a.len - 1]` (an old fault); `Path`, `Hex`, `Base64` in the standard library.

**0.9.45:** faster code, second step: a peephole pass, better loops and array access (fib 211 -> 93 ms, sieve 276 -> 144 ms).

**0.9.44:** faster code: operands wait in registers instead of the stack, one-instruction variable reads, division by a literal without `sdiv` (fib 211 -> 136 ms, loop 1554 -> 1105 ms).

**0.9.43:** `(a + b).dot(c)`, `-v` and `2.0 * v` on structs with operator methods.

**0.9.42:** the mascot is real ASCII art: a rich ramp of 66 characters and edge characters that follow the line.

**0.9.41:** the mascot: smoother (4 rays per character, dither), clouds and shores on the Earth, craters on the Moon.

**0.9.40:** the mascot: the Earth with the Moon that carries the letter J, fixed Sun, real phase and clock, slower, with the scale.

**0.9.39:** the mascot: finer in a big terminal (60 x 24, 76 x 30), the Moon of digits with its name, the unlit part left black.

**0.9.38:** the mascot: a fuller Earth (letters-only ramp, brighter) and a bigger, clearer Moon; shorter captions.

**0.9.37:** the mascot is the Earth that turns and goes round the Sun, with the Moon and its phases and the real light times.

**0.9.36:** the mascot is a globe with a raised white J, in black, white and grey, with light and shadow and a thin Kepler ring.

**0.9.35:** fixes the source of 0.9.34 (it did not build); the mascot has more detail (a hanging J, belts, ringlets, small moons, grey shadows, glints on the rings).

**0.9.34:** the mascot is 50 x 20 and shows Earth time (UTC clock, and the hours that have passed on the planet).

**0.9.33:** the mascot in colour with a day/night side and rim glow; `jcmp -space N` sets the time speed (default 1500).

**0.9.32:** the mascot moves with Saturn's real numbers (ring radii, Kepler speeds, 10.56 h spin, 26.73 degree tilt; time x4000).

**0.9.31:** the mascot is a Saturn-like J with rings, light and shadows, and a less stiff turning.

**0.9.30:** the mascot's bodies orbit the J by Kepler's laws (like a solar system).

**0.9.30:** the mascot is a solid 3D (isometric) J with balls orbiting by Kepler's laws.

**0.9.29:** the mascot looks like Saturn (rings round the J) with a credit line.

**0.9.28:** `jcmp -space` shows the Jex logo in ASCII (the mascot).

**0.9.27:** example `logo.jk` (the Jex logo animation); `Screen.add`.

**0.9.26:** array lists (`double a[3] = {1.0, 2.0, 3.0};`), colour dots in gfx (`Screen`), `Term` (size, key press), a colour black hole.

**0.9.25:** the examples run until Ctrl-C; better solar system (Kepler orbits, sun-lit planets, moons, ring) and black hole (Doppler, redshift).

**0.9.24:** `#import <gfx>` with `Canvas` (ASCII drawing with a depth buffer); examples `solar.jk` and `blackhole.jk`.

**0.9.23:** example `examples/solar.jk`: an ASCII solar system.

**0.9.22:** `vec pos = {1.0, 2.0, 3.0};` and swizzles (`v.xy`, `c.rgb`).

**0.9.21:** JSON in the standard library (`Json::parse`, `JsonDoc`); `Result<T, E>` with an owning struct works (`unwrap`).

**0.9.20:** operator methods (`operator vec3 add(...)` makes `a + b` work); math types are `vec2/3/4`, `mat3/4`.

**0.9.19:** `#import <math>` and `using math::vector;` / `using math::matrix;`.

**0.9.18:** math libraries `<vector>` (Vec2/3/4) and `<matrix>` (Mat3/4).

**0.9.17:** `Sha256::hex` and `Sha256::file`.

**0.9.16:** `Proc::run` and `Proc::output` start other programs.

**0.9.15:** UTF-8 text: `count()`, `chars()`, `char_at(i)`; `upper`/`lower` for Latin, Greek and Cyrillic.

**0.9.14:** `Num::parse_int` / `Num::parse_double` return a `Result`.

**0.9.13:** a panic prints the chain of functions that were running; `using enum` for data enums; up to 256 structs per program.

**0.9.12.1:** methods can be chained on any String or array expression (`"text".trim().len`, `Env::args().len`); use of a moved value in a method call is warned.

**0.9.12:** the `Math` library is complete (exp, log, sin, cos, tan, atan2, pow with decimal exponents, ...); `pow(x, n)` with a whole exponent is now `powi`; decimal literals with exponents beyond 18 are right.

**0.9.11:** fixes names longer than 23 characters being cut short (two functions could be mixed up); new `Fs`, `Dir`, `Env`, `Time`, `Random` in the standard library.

**0.9.10:** bugs (divide by zero, null array, position out of range, ...) are panics that try/catch cannot catch; `panic`, `assert`, `Map.try_get`.

**0.9.9:** `defer`.

**0.9.8:** `Option<T>`, `Result<T,E>`, `Error` and `expr?` (an error goes back to the caller); values that free themselves move.

**0.9.7:** enums that carry values (`Circle(double r)`), `switch` that takes them apart, generic enums.

**0.9.6:** String methods `trim upper lower replace repeat starts_with ends_with contains to_int to_double split join`.

**0.9.5:** `-o folder/` puts the program in that folder under the name of the source; `jcmp test.jk sub/test` names it.

**0.9.4:** `jcmp test.jk` (without `-o`) makes the program `test`.

**0.9.3:** clearer messages for a missing `;` and for an output file that cannot be written (for example `-o test` when `test` is a folder).

**0.9.2:** a generic function finds its types from the arguments: `largest(3, 9)`.

**0.9.1:** a lambda is written like a function without a name: `int(int a, int b) { return a + b; }`.

**New in 0.9.0:** lambdas.

**0.8.1:** a `throw` frees the arrays, Strings and other owned memory of the functions it leaves (no more leaks); warnings are yellow.

**0.8.0:** write `#import <stdlib>` (with the `#`); `cout`/`cin` handle decimals (no more `coutf`/`cinf`); a function that must return a value but has no `return` is an error; new warning for unused variables.

**0.7.1:** a function that ends without `return` throws an error instead of returning a junk value; clearer message for a missing `<<`.

**0.7.0:** `#import <stdlib>` / `#import <library>` (libraries are searched in `-I`, `J2K_PATH`, `~/.j2k/lib`), `std` is now called `stdlib`.

**New in 0.6.0:** `Map<K,V>` and `Set<T>`, `String[]`, list methods (`sort`, `insert`, `remove`, `contains`, `index_of`), `for x in list`, and structs with a `free(self)` method that the compiler calls at the end of the block.

**0.5.0 changes how programs begin:** `float`/`double` replace `f32`/`f64`, and `cout`/`cin` need `import std` and `using std` at the top (a warning now, an error later).

**New in 0.4.0:** `String` (text that grows: `+`, `==`, `s.len`, `s[i]`, `slice`, `find`, `cin >> s`, freed automatically) and generics (`T max<T>(T a, T b)`, `struct Box<T>`).

**0.3.3:** the error for a repeated variable name points at the second declaration (it pointed at the next line).

**0.3.2:** division by zero throws instead of giving 0, a crash from a null pointer or a stack overflow prints a message, new warning `-Wuninit`, coloured messages (red errors, orange warnings) with line numbers.

**0.3.1:** generics (`T max<T>(T a, T b)`, `struct Box<T>`), a clear error for an unknown function (it used to end in an assembler error), a function that returns `char` prints a character, up to 80 structs.

**New in 0.3.0:** threads (`import cpu`: `Thread`, `Mutex`), `#multithread` loops that share their iterations among the CPU cores, a thread-safe heap, a separate try/catch state per thread.

**0.2.2:** the program files are called `jcmp` and `j2k_asm`; `jcmp -version` and `jcmp -help` work.
**0.2.1** fixes a lexer bug (a character literal after a decimal literal) and adds a step-by-step tutorial (`docs/TUTORIAL.md`).

**New in 0.2.0:** dynamic arrays (`T[] x = arr(n)`), memory owned by local variables is freed automatically at the
end of the block, `cin` / `cin`, function pointers, unsigned types, `sizeof`, `try`/`catch`/`throw`, smaller programs
(unused library functions are left out). Full list: CHANGELOG.md.

**Install:** `curl -fsSL https://raw.githubusercontent.com/C2k-studio/Jcmp/main/install.sh | sh`
(options: `--dir ../bin`, `--version 0.9.84`, `--with-assembler`), or download `jcmp` below, check it
against `SHA256SUMS` and `chmod +x` it. See the README.

**Use:** `jcmp hello.jk && ./hello`

Files: `jcmp` (the compiler), `j2k_asm` (stand-alone assembler),
`jcmp-0.9.84-linux-arm64.tar.gz` (both + README + LICENSE + examples + docs), `SHA256SUMS`.
Linux ARM64 only. See LICENSE for the terms of use.
