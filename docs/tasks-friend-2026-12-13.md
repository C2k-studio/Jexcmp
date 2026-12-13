# Tasks for the friend (2026-12-13), from the owner — read with HANDOVER-x86-simu-2026-12-13.md and PATCH-HOWTO.md

Work as before: a snapshot comes in `from-owner/snapshots/`, you send patches back (each with a test, docs th/en, CHANGELOG lines), the assistant merges after the whole suite and the bootstrap. Ask "snapshot please" in #22 when you need a new one. A task that touches the language syntax is the owner's: send options, do not lock.

## A. x86-64 and Windows (the compiler: jc_x64g.j, jc_lift.j, jc_x64*.j)
| # | task | done when |
|---|---|---|
| A1 | put your patches 0002 (FMA), 0003 (doubles in xmm), 0004 (load cache + branch inversion), 0037 (SendMessage), crc32 (rebased on dev: the assistant already made `Cpu::crc32*` reachable and removed the AT_HWCAP check on x86-64) on the new snapshot | bootstrap y2 == y3; suite on x86-64 and Windows: all PASS |
| A2 | skip list 0036 (`tools/win_skip.txt`: the linux/arm-only tests) | the Windows suite runs the rest |
| A3 | t699 `.out.x64` (the output per target) | run_all_tests.sh reads the file of the target |
| A4 | the Windows suite on Windows 11 (`tools/win_test.ps1`) with all of the above | the list of what still fails, with the reason |
| A5 | the **inliner** (an IR pass in `jc_opt`, shared with ARM64 / ARM32). Owner decided the policy (2026-12-13): inline (1) a function called from ONE place, (2) a small function whose body is not bigger than the call, (3) weight by loop depth (a call in a hot loop may be a little bigger). No keyword. Never inline under `-d` or the own-trace switch | design note updated to this policy, then the pass; gate: whole suite on ARM64, bootstrap, `tools/bench/perf_check.sh` and `compare.sh` (size) not worse |
| A6 | the x86-64 start code for the OS block `fnos` (below): boot from a multiboot / UEFI / raw image, the stack, the global area, `main`; ARM32 later | a design note first (which boot protocol), then `fnos pc { cpu x86_64; ... }` boots in simucli |

## B. The simulator `simucli` (repo C2k-studio/simu-cpu; local copy in the owner's phone ~/simu86; release 0.6.2)
New today: `s86_px.j` = the prompt (`/load /step /regs /mem /break /run /reset /info`) works on x86-64 and Windows programs.
| # | task | done when |
|---|---|---|
| B1 | the split ordered by the owner: simu64 (`simu/simu.j`), simu86 (`simu/x86.j`), simu32 (new, ARM32), siwin (`simu/win.j`) as parts that can be taken apart; the CLI only calls them. Steps B (folders), C (entry interfaces), D (simu32 core), E (the build chooses the parts) of plan-parts | each part builds alone; `sh test.sh` and `test_x86.sh` pass |
| B2 | **siwin** (never "wine"): more of Windows than kernel32 (now ExitProcess, GetStdHandle, WriteFile, ReadFile, GetLastError, VirtualAlloc, VirtualFree): the files, the console, the clock, USER32 / GDI32 for a window program (your wingui test programs are the test) | `simucli run` runs your wingui_example headless or in a window |
| B3 | the files of release 0.6.2 that were only built: `simucli-linux-arm32` (no qemu-arm here) and `simucli-win10_11.exe` (not Windows here): run `sh test.sh` / the Windows script and report | PASS / what fails |
| B4 | the window app of simucli (your plan simucli-gui.md) | a window with the registers, the memory, the console |
| B5 | boot a real kernel in the prompt and in `boot`: the ARM64 virt kernels of `examples/kernel/` (raw and target) already run; add the `pc` board (x86-64) for A6 | `simucli boot kernel.elf` for both CPUs |
| B6 | `/step` in the prompt shows the instruction as text for x86-64 (now the first 8 bytes) | a small x86 disassembler for the common instructions |
| B7 | **the prompt of simucli follows the central rule of the CLI standard** (`docs/CLI-STANDARD.md` section 9, owner 2026-12-13): `/` alone shows the list of commands (it narrows as you type); a command that has a choice of values (`/target`, `/ram`, `/set NAME`, `/load`, `/distro`) typed alone opens a **picker** (arrows, Enter, Esc, a letter jumps; the present value is marked; a line of text for each value); with a value it works at once; no picker without a terminal (the choices are told in one line, exit 2) | the three rules are tested in `test.sh` (a pseudo terminal) |
| B8 | the direction of simucli: **a program to try other machines and systems, like Limbo** (a PC emulator front end on a phone): choose a machine (`/target`), a disk image or a distro, a kernel; boot it; the window in the app (popup guide). Not now: design the steps, one at a time, after B1 - B7 | a short plan in docs, the first step chosen |
| B9 | **the CPUs are ours** (owner 2026-12-13): **simu32**, the ARM32 core (the CPU itself, not only a file that runs on an ARM32 machine), and the x86-64 core made stronger. A design note first (the order of the instruction groups, the test programs: the ARM32 programs of the suite are the first test), then the core in steps | `simucli run prog32` runs the ARM32 programs of `test/` that the compiler makes with `-target arm32`; x86-64: the Windows suite |
| B10 | **the system with parts: a disk with partitions** (the "disk path"): a disk image with a partition table (MBR / GPT), a path to it in the settings (`/set disk PATH`, a picker for the file), the partitions as devices the kernel sees (virtio-blk of the `virt` board, a second disk). A kernel written with the kernel libraries reads its partition | `simucli boot kernel.elf --disk img` and the kernel lists the partitions |
| B11 | **siwin: more of Windows, and `/step` in the window** (a program of the window type steps instruction by instruction in the prompt while its window is shown) | a wingui program runs in the window app and `/step` works on it |
| B12 | **release name of the window app: `simucli_wingui.exe`** (the file for Windows that opens a window; `simucli_one.exe` is the old name): the assistant builds and releases it as simucli 0.6.3 from the source in `from-friend/gui/` (patch 0038 is in `dev` now); you keep the source in step with the prompt rules (B7) | the release `simucli-0.6.3` has `simucli_wingui.exe` |

## C. Kernel libraries (yours, from-friend/libs: kuart, kirq, kmem, kproc, kpage next)
| # | task | done when |
|---|---|---|
| C1 | kpage (page tables, the MMU), then the check of `kmem` against `buddy` (bitmap: small and simple; buddy: contiguous blocks): say in each doc when to use which | docs en + th, tests on QEMU virt |
| C2 | one import for the whole set: `#import <kall>` (a file that imports kuart, kirq, kmem, kproc, kpage), with the groups by job so that `using kall::mem;` / `using kall::task;` / `using kall::irq;` / `using kall::uart;` give the short names (the same shape as `using stdlib::mem;`, spec 131.2); the single libs stay as files. Unused functions are not in the program (the compiler drops them), so one import costs no size. Not in the standard Library | `#import <kall>` + `using kall;` compiles; a program that uses only `kall::uart` is as small as one with `#import <kuart>`; the index page |
| C3 | when the compiler accepts `int r @ BASE + OFFSET;` (the assistant builds it, option A of the owner's choice) use it instead of the pointer per function in kuart / kirq | tests still PASS |
| C4 | `Native::poke32` is one store now (t826): if kuart used a workaround, remove it | |

## D. What stays with the assistant (do not start): the language and the front end (`@` expressions, `fnos`, syntax), ARM64 and ARM32 back ends, the tools, the libraries of the standard set.

## The OS block `fnos` (owner's decision 2026-12-13; spec section 132)
`fnos NAME { cpu arm64; entry A; ram A S; stack S; heap S; console A; exit A; ... }` is the same block as `#target` with a new name (the keys of #target and the layers of spec 131.1). The assistant builds it for ARM64; **A6 and B5 are the x86-64 side**.
