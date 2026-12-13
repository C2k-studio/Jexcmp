# Handover to the friend (2026-12-13, owner's order): x86-64 and the simulator are yours

The owner gives these to you again. The assistant (wip) stops working on them. Read WORK-STANDARD and the plan in `docs/plan-parts.md` (the owner sees it).

## A. x86-64 back end (compiler `jcmp/jc_x64g.j`, `jc_lift.j`, `jc_x64*.j`)
State at 2026-12-13: bootstrap OK, suite 992 passed, 0 failed. Done today: `Cpu::crc32*` from any function, no AT_HWCAP check (t491 runs on x86-64 and Windows).
Open (yours):
1. t699: a `.out` per target (ARM64 / x86-64 differ).
2. Skip list item 0036 (`tools/win_skip.txt`).
3. FMA on x86 (t350 / t590): design note first (VFMADD213SD, a CPUID check or a fixed baseline: ask the owner).
4. The Windows suite: run `tools/win_test.ps1` on Windows and shrink `tools/win_skip.txt`.
5. A software crc32 would be a NEW feature (the compiler now encodes it bit by bit already).
Rules: tests in `test/` with `.out`; `JCMP=_test_out/boot/jcmp3 ./run_all_tests.sh` all PASS; `./bootstrap.sh` BOOTSTRAP OK; send a patch (not a push to dev).

## B. The simulator `~/simu86` (repo C2k-studio/simu-cpu, released 0.6.2)
State: `simu/simu.j` (ARM64 core), `simu/x86.j` (x86-64 core), `simu/win.j` (siwin, the Windows layer), `simucli.jex` (the CLI), `s86_line.j` (line editor), `s86_px.j` (NEW today: the prompt over x86-64 and siwin).
Open (yours):
1. The split ordered by the owner: simu64 / simu86 / simu32 (new) / siwin as separate parts that can be taken apart; the CLI only calls them (steps B-E in plan-parts: folders, entry interfaces, simu32, the build chooses parts).
2. siwin: more of Windows (now kernel32 only: ExitProcess, GetStdHandle, WriteFile, ReadFile, GetLastError, VirtualAlloc, VirtualFree); the name is **siwin** (never "wine").
3. The simucli window app (your plan simucli-gui.md).
4. The Windows and ARM32 files of the release were built but not run (no qemu-arm here, not Windows).
Rules: `sh test.sh` (45 pass) and `test_x86.sh`; release only on the owner's word.

## C. What stays with the assistant
The language, the compiler front end, ARM64 and ARM32 back ends, the tools, the libraries.
