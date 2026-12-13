# The plan, LOCKED (owner, 2026-12-13: "lock it, do not re-order it")

From this line the order below does not change. A new order from the owner goes to **Round 2** (the end of this file) and is taken after the item in hand; only the owner moves an item. (Same rule as the locked plan v3 of release 1.)

## Round 1 — the assistant (language, compiler front end, ARM64 / ARM32, tools, standard libraries)
Ordered by value for the effort and by what each item makes easy afterwards (owner 2026-12-13). **In every step a small piece of the front end moves too** (owner: "move / change the front end in each step, a little at a time"): the tree computes one more aspect and COMPARES it with the text path (the oracle); an aspect is switched over only when the whole suite agrees and the generated assembly stays identical (issue #54, ownership of the plan 2026-12-09). Never a big rewrite.
| # | Item | Why here | Front end piece in this step | Gate |
|---|---|---|---|---|
| 1 | Close the work in hand: the whole suite green, commit, push `private dev`, snapshot for the friend | the friend waits for it | write the list of the aspects (types with pointer depth, ownership, frame, diagnostics, constants) in `docs/design/` with the state of each | suite 100 % PASS |
| 2 | Release: simucli 0.6.3 with `simucli_wingui.exe`; `ex` 0.16.14; `top`; the compiler only when the owner names the version (1.2.50 held) | users get what is done | - | the owner's word |
| 3 | The phase timer `-time` and the file size (runtime functions that `main` never reaches, print helpers only with `cout`, segv optional) | every later speed or size item is measured, not guessed | the timer also shows the cost of the text path against the tree | `compare.sh` |
| 4 | `int r @ BASE + OFFSET;`, the offset per field `int ctl @ 0x04;`, then single-width access (4A) | the kernel libraries and the devices of `fnos` get the short form | **constants**: one evaluator of constant expressions in the tree, used by `@`, `ram`, `entry` | tests + doc |
| 5 | The layers of `fnos`, one at a time (`level`, `vectors`, `cores`, `mmu`, `cache`, `region`, devices, `#irq #fault #syscall`, presets last) | an OS in one block; the x86 start code (friend A6) uses the same keys | **one reader** of the block `#target` / `fnos` (the keys read once, checked with the old reader) | one layer = one step |
| 6 | The inliner (the friend writes it by the owner's policy; I review and merge) | a gain for every back end | - (it is in the IR) | suite, bootstrap, size and speed not worse |
| 7 | ARM32 back end rewrite, stages 1-6, the width analysis first | the biggest gap to C (4-20x) | **types and widths in the tree** (an `int` is 32 bits, `i64` 64: the input of the width analysis) | each stage measured, no gain = removed |
| 8 | ARM64 instruction scheduling (mandel 1.57x of C) | the last known gap of ARM64 | **ownership** (the events of free / move) computed in the tree and compared with the parser | bench |
| 9 | Libraries: merge the friend's gamelib patch (a), review `kall`, audio family after the design note | games and kernels get their libraries in one place | **diagnostics**: the messages and the place of an error come from the tree for one more kind of error | doccheck + tests |

## Round 1 — the friend (x86-64, Windows, the simulator, kernel and game libraries)
A1-A6 (patches, skip lists, the Windows suite, the inliner, the x86 start code of `fnos`), B1-B12 (simucli: the `/` list and the picker, the disassembler, the split simu64 / simu86 / simu32 / siwin, the window app, the disk with partitions, the Limbo-like direction, first run / setup / uninstall / update (b)), C1-C4 (kernel libraries, `kall`), games (gamelib patch, audio design, ecs design). The list: `from-owner/TASKS-2026-12-13.md`.

## Held (not in Round 1)
Compiler 1.2.50; the front end rewrite (after the speed target); widening the asm subset (`bl name`, `ldr w`, `movz ... lsl`: only the clear error was ordered); the rest of `docs/gaps-2026-12-13.md` (database, markdown, zstd, mail, clipboard ...).

## Round 2 (new orders go here, in the order they come)
(empty)
