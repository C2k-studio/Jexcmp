# Jexcmp target support

> A target is supported as far as its compiler and runtime behaviour was **verified by running programs**, not because an executable can be written. Each status below says what was run, where, and when.

Last audit: **2026-12-24** (compiler 1.2.49.14 plus the work for 1.2.49.15). The numbers are those of the test programs of this repository (`test/`, about 800 programs with an expected output) and the commands in "How each status was found".

## Matrix

| Architecture | OS | Binary format | Status | Evidence in one line |
|---|---|---|---|---|
| ARM64 | Linux | ELF | **Stable** | the whole suite (about 1,090 checks) runs natively; the compiler builds itself to the same bytes |
| ARM32 | Linux | ELF32 | **Stable** (tested subset) | the ARM32 programs of the suite run; the compiler built by the ARM32 compiler builds the ARM64 compiler (`selfhost32`) |
| x86-64 | Linux | ELF | **Stable** (tested subset) | 409 of 409 programs of `test/x64_list.txt` give the ARM64 output on qemu; 406 of 410 on real x86-64 machines (2026-12-22) |
| x86-64 | Windows | PE | **In progress** | 398 of 410 on a real Windows runner (2026-12-22); the rest are Linux-only by design or open |
| RISC-V 64 | Linux | ELF | **In progress** | `-target rv64`: 406 of 409 programs of `test/x64_list.txt` give the ARM64 output on qemu-riscv64 (2026-12-24; the other 3 are thread tests that hang one run in four on two cores under qemu-user, see below); integer, floats, atomics, exceptions, vectors (lane by lane), threads, `defer`, global `init()`, SIGSEGV message |
| RISC-V 32 | Linux / bare | ELF | **Planned** | no back end; the RV64 encoder is the start |
| x86-32 | Linux / Windows | ELF / PE | **Planned** | no back end (the x86-64 back end is a model for it); nothing to verify yet |
| Xtensa (ESP32) | bare | ESP image | **Planned** | a table of the IR operations (`docs/design/06c`); no code, and no emulator here to check it |

## What the labels mean

- **Stable**: working code generation and executable output, and the documented behaviour is covered by repeatable tests that run the programs (not only compile them). A *tested subset* names what is not covered (below).
- **In progress**: parts are made and run; important features or checks are missing. The missing ones are listed.
- **Planned**: on the roadmap; not usable.

A target is never called Stable because it compiles. Compile-only checks are named as such.

## Verification checklist (what was run)

`x` = verified by a test that runs programs, `~` = partly, empty = not verified.

| Check | ARM64 | ARM32 | x86-64 Linux | x86-64 Windows | RV64 |
|---|:-:|:-:|:-:|:-:|:-:|
| Target selection (`-target ...`) | x | x | x | x | x |
| Executable format and headers (loads and starts) | x | x | x | x | x |
| Instruction encoding and relocations | x | x | x (`tools/x64enc_check.py`: 294 instructions against llvm-mc) | x | x (`tools/rvenc_check.py`: 100 instructions read back by capstone) |
| Integer arithmetic and control flow | x | x | x | x | x |
| Floating point (double and float) | x | ~ | x | x | ~ (made; checked by the first runs) |
| Pointer size, alignment, data layout | x | x | x | x | x |
| Function calls and return values | x | x | x | x | x |
| Calling convention of the compiler (arguments on the stack, result in the first register) | x | x | x | x | x |
| Stack alignment, registers kept over calls | x | x | x | x | ~ (no registers are kept: every value is in the frame) |
| Global variables and static data | x | x | x | x | x |
| Start of the program and exit | x | x | x | x | x |
| Standard library (strings, arrays, files, threads) | x | ~ | x | ~ | ~ |
| Exceptions (`try`, `throw`) | x | x | x | x | x (since 2026-12-24) |
| Linking with external functions (libraries `.so`) | x | | ~ | | |
| Regression and integration tests | x | x | x | x | ~ (`tools/rv_check.sh`) |
| Executed on the target environment or an emulator | phone | phone | qemu and real runners | real runner | qemu-riscv64 |

## Per target

### ARM64 Linux (ELF) - Stable
- Hosted: the runtime is a small library inside the program; `-nostd` (language only), `#target NAME { }` (machine) and raw files also work (`docs/TARGET.md`).
- ISA: ARMv8-A, NEON used by the vectoriser for integer and `float` loops; doubles in `d` registers.
- Calling convention: the compiler's own (arguments on the stack for the generated functions; the ARM64 registers inside a function); `abi` functions follow a declared convention.
- Known limits: speed is 1.1 to 2.0 times gcc -O2 on the benchmarks (`docs/bench-2026-12-21.md`); the target is 1.2.
- Test: `./run_all_tests.sh` (all PASS), `./bootstrap.sh` (`BOOTSTRAP OK`).

### ARM32 Linux (ELF32) - Stable, tested subset
- Back end made from the IR (`docs/design/15-arm32.md`); runs where the machine runs 32 bit programs.
- Verified: `t472_arm32_basic` and the other ARM32 tests of the suite; `tools/selfhost32.sh` (the ARM32 compiler compiles the compiler).
- Limits: slower than ARM64 on some programs (4 to 20 times, measured 2026-12-12, not measured again); vectors are partly done; no x86 or RISC-V code path is shared with it except the IR.
- Test: `./run_all_tests.sh` (the ARM32 lines), `tools/selfhost32.sh`.

### x86-64 Linux (ELF) - Stable, tested subset
- ABI: the compiler's own convention (arguments on the stack, result in `rax`), `syscall` with the numbers of the ARM64 table translated; no libc.
- Back end: linear-scan registers `rbx rbp r12-r14` (and `rsi rdi r8-r11` between calls), `xmm8-xmm13` for doubles; multiplication by a constant in one `imul`.
- Verified: `tools/x64_check.sh` runs `test/x64_list.txt` (409 programs) on qemu-x86_64 and compares with the ARM64 output; real machines (GitHub Actions, 2026-12-22): 406 of 410 (the differences: `t290_abi` is ARM-only by design; the rest were runner details).
- A big program: the compiler itself runs as an x86-64 program (checked 2026-12-24 on qemu-x86_64, under emulation on a phone): `bin/jcmp -target x64 jcmp/jcmp.jex -o jcmp_x64` takes 33 s; `qemu-x86_64 jcmp_x64 jcmp/jcmp.jex -o jcmp_x64_gen2` takes 10 min 34 s and `cmp jcmp_x64 jcmp_x64_gen2` finds the same bytes (3,493,888); the x86-64 compiler also builds `tools/bench/vec3.jex` for x86-64 and the program returns 186 as on ARM64. Not done on a real x86-64 machine yet.
- Not covered: programs that need a GPU, a network or a keyboard; `abi` functions whose result is not in the first register (refused with a message).
- Test: `sh tools/x64_check.sh bin/jcmp`.

### x86-64 Windows (PE) - In progress
- `-target win64` writes a PE exe; the system calls of the runtime go to the Windows API (WriteFile, ReadFile, VirtualAlloc, threads, crypt32 for the certificate store).
- Verified: 398 of 410 programs on a real Windows machine (2026-12-22); five tests are Linux-only by design.
- Open: the failing programs of that run are listed in the development notes; no Windows run since the speed work of 2026-12-24.
- Test: the workflow `x86.yml` of the development repository (a real Windows runner); `simucli` (a simulator with a Windows layer) runs the exe on a phone.

### RISC-V 64 Linux (ELF) - In progress
- `-target rv64`: one ELF with the integer core, doubles and floats (F/D), atomics (A: `amo*`, `lr`/`sc`), exceptions (`j2k_try_enter`, `j2k_try_leave`, `j2k_throw`), system calls with the Linux numbers (RISC-V uses the generic table of ARM64).
- Plain first version: every value lives in a cell of the frame; no register allocation, so the code is slow. ISA made: RV64IMAFD (no C and no V in the code the compiler makes; the simulator `simu-rv64` reads C too). Vector operations are done lane by lane with scalar instructions. `clz`, `popcnt`, `bswap`, `rbit`, `rotr`, `crc32` are short runs of base instructions. The library uses the table of the generic Linux ABI (the words of ARM64, `ARCH` = "rv64"); `renameat` is turned into `renameat2`.
- Known limits: `t178_multithread`, `t714_multithread_new_loop`, `t823_multitask` pass about three runs in four and hang the others when two cores or more run them under qemu-riscv64 (qemu-user writes the thread id of `CLONE_PARENT_SETTID` after the child may have ended and cleared the same word; a real kernel stores it before the child can run: not checked on real hardware). The frequency of the counter is measured over 20 ms (RISC-V does not tell it). Not made: RV32, the C and V sets in the code, a register allocator.
- Verified: hello world and exit codes; 100 instructions of the encoder read back by capstone; `tools/rv_check.sh`: 286 of 409 programs give the ARM64 output on `qemu-riscv64` (a run before exceptions; a newer run is pending).
- Missing: vector (SIMD) operations (about 26 programs), `init()` of global structs, a few instructions of the CPU (`crc`, `rdtsc`), `defer`.
- Test: `sh tools/rv_check.sh bin/jcmp`, `python3 tools/rvenc_check.py bin/jcmp`.

### RISC-V 32, x86-32, Xtensa - Planned
No back end yet. The plan and the table of every IR operation for RV64 and Xtensa are in `docs/design/06-riscv-xtensa.md`, `06b`, `06c`. Xtensa cannot be checked on the machine of the author (no decoder or emulator): that needs a decoder or a core in the simulator first.

## Maintenance rules

1. Update the matrix when support materially changes; write the date of the audit.
2. Give the evidence: the test, the number, the machine.
3. Say **compile**, **link** and **execution tested** apart; compile-only never raises a status.
4. List what is not supported (instruction extensions, runtime parts).
5. Keep README and `docs/TARGET.md` consistent with this page.

## Continuous checks (what exists and what is missing)

| Target | Compile | Link | Executed |
|---|---|---|---|
| ARM64 Linux | every test of the suite | every test | every test (on the phone) |
| ARM32 Linux | suite | suite | suite (when the machine runs 32 bit) |
| x86-64 Linux | `x64_check.sh` | `x64_check.sh` | qemu-x86_64 and a real runner (GitHub Actions) |
| x86-64 Windows | real runner | real runner | real runner |
| RV64 Linux | `rv_check.sh` | `rv_check.sh` | qemu-riscv64 (not in the automatic suite yet; `rvhello` in `run_all_tests.sh` is) |
| RV32, x86-32, Xtensa | none | none | none |

Where there is no native runner an emulator is used and named; a compile-only job is not counted as a run.

## How each status was found

```
./run_all_tests.sh                               # ARM64 and ARM32 (and the whole language)
sh tools/x64_check.sh bin/jcmp                   # x86-64 on qemu-x86_64
sh tools/rv_check.sh bin/jcmp                    # RISC-V 64 on qemu-riscv64
python3 tools/x64enc_check.py bin/jcmp           # the x86-64 encoder against llvm-mc
python3 tools/rvenc_check.py bin/jcmp            # the RISC-V encoder against capstone
```
