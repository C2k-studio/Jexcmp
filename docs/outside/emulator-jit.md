# Outside lessons: a CPU emulator and a JIT

> **These pages are not ours.** They are links to lessons made by other people, collected here so that you do not have to search. Our own lessons are in [the learn hub](../LEARN_HUB.md); where we add something on top of an outside lesson, the box **Our supplement** names it. Only links: check the licence of a page before you copy anything from it. **(searched 2026-12-06)** = found by a web search that day and read as a title and a summary; **(known)** = a well known free text that was not re-checked.

## Emulators, dynamic recompilers, binary translation
| page | what it gives | our lesson that comes with it |
|---|---|---|
| [emudev: getting started](https://emudev-org.pages.dev/getting_started) (searched) | a curated list of emulation lessons and tools | [12 Registers and a simulator](../learn/12-registers-and-simulator.md) |
| [General emulation resources (gist)](https://gist.github.com/VelocityRa/3b658164b17b5c3f0a34acd675c27c64) (searched) | a list: interpreters, dynarec, JIT articles | same |
| [A CHIP-8 emulator first (gist)](https://gist.github.com/Estus-Dev/8d5abb1ce49c06bd666208f108f9aa9d) (searched) | the usual first emulator: small, with a screen and keys | 12, then `simucli` |
| [Dynarec guide](https://github.com/marcosatti/Dynarec_Guide/blob/1db1c5ed3d03ac87d060dbd95ea994702c6db123/README.md) (searched) | the idea of a dynamic recompiler: blocks, a cache, a dispatcher | 13 A CPU emulator (to write) |
| [QEMU internals: translation blocks](https://stuff.mit.edu/afs/sipb/project/exokernel/OldFiles/share/doc/qemu/qemu-tech.html) (searched) | how a real emulator cuts the guest code into blocks and chains them (old, still the idea) | same |
| [v86: how it works](https://raw.githubusercontent.com/copy/v86/master/docs/how-it-works.md) (searched) | an x86 emulator that makes code for WebAssembly: a small, readable design | same |
| [Binary translation (Wikipedia)](https://en.wikipedia.org/wiki/Binary_translation) (searched) | static against dynamic translation, in one page | same |
| [x86 Assembly (Wikibooks)](https://en.wikibooks.org/wiki/X86_Assembly/Resources) (searched) | a book and courses on x86 | [4 Binary and assembly](../learn/04-binary-and-assembly.md) |
| The manuals of Intel (volume 2: the instruction set) and of ARM (the Architecture Reference Manual) (known) | the final word on every instruction and its bytes | `tools/x64enc_check.py` of the compiler checks our encoder against `llvm-mc` |

**Our supplement:** `simucli` (an ARM64 and x86-64 engine written in Jex: read it), the lifter and the back ends of our compiler (`-target x64`, ARM32: one program turned into the code of another CPU), [12 Registers and a simulator](../learn/12-registers-and-simulator.md). Lessons 13 (a CPU emulator), 14 (x86-64 in bytes), 15 (a JIT) are to write: see [the map](../learn/MAP.md).
