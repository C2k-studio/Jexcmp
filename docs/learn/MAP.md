# The teaching map: from the first program to the kernel, the GPU, the CPU and an emulator

One table for a person who wants to **build his own machine software** (an operating system, a CPU emulator, a game that talks to the GPU) and learns it with this project. Each row is one thing to know, the lesson of ours that teaches it, the library or tool you use for it, and an outside lesson ([outside lessons](../outside/README.md), collected and kept apart from ours). **"to write"** means that our lesson does not exist yet: it is in the plan (`docs/plan-parts.md`), not a hidden gap.

| # | to know | our lesson | library / tool | state |
|---|---|---|---|---|
| 1 | write, build and run a program | [LEARN](../LEARN.md), [BASICS](../BASICS.md), [TUTORIAL](../TUTORIAL.md) | `jexcmp`, `fcode` | have |
| 2 | numbers, bits, bytes | [1 The computer and the bit](01-computer-and-bits.md) | `-nostd`, `<cpu>` | have |
| 3 | the CPU: registers, cache, cores | [2 The CPU](02-cpu.md) | `<cpu>`, `<simd>`, `simu86` | have |
| 4 | machine code and assembly | [4 Binary and assembly](04-binary-and-assembly.md) | `jexcmp -asm`, `jx86`, `simu86` | have |
| 5 | read a program of someone else | [7 Reading code](07-read-code.md) | `rg`, `fd`, `less`, `fcode` | have |
| 6 | **a CPU emulator**: fetch, decode, execute | 13 A CPU emulator | `simu86` (ARM64 and x86-64 engine), `<cpu>` | **to write** |
| 7 | **x86-64 instruction bytes** (prefixes, REX, ModRM) | 14 x86-64 in bytes | the encoder `jcmp/jc_x64.j` and its check against llvm-mc | **to write** |
| 8 | **a JIT** (guest code to host code in blocks) | 15 From guest to host code | the lifter and back ends of the compiler (`-target x64`, ARM32) | **to write** |
| 9 | what an OS does: scheduler, timer, switch | [8 What an OS does](08-os-idea.md) | `Thread`, `<jobs>` | have |
| 10 | memory: allocation, pages, page faults | [9 Memory](09-memory.md) | `Mem`, `-d` | have |
| 11 | **the MMU and page tables** | 16 The MMU | `#target virt` of `simu86`, system registers ([glossary](../GLOSSARY.md)) | **to write** |
| 12 | **interrupts, exceptions, timers** | 17 Interrupts | `simu86`, bare programs ([BARE](../BARE.md)) | **to write** |
| 13 | boot, bare metal, your own kernel | [10 To your own kernel](10-boot-and-kernel.md), [BARE](../BARE.md) | `-nostd`, `#target bare`, `simu86` | have |
| 14 | files and system calls | [11 Files and calls](11-files-and-calls.md) | `Sys` ([glossary](../GLOSSARY.md)) | have |
| 15 | registers of ARM64 and a simulator | [12 Registers](12-registers-and-simulator.md) | `simu86` | have |
| 16 | **drivers and devices** (memory-mapped registers, DMA) | 18 Drivers and devices | `Sys::map`, bare programs | **to write** |
| 17 | the GPU: why it is fast | [3 The GPU](03-gpu.md), [GPU](../GPU.md) | `<gpu>`, `<compute>`, `<xtorchgpu>` | have |
| 18 | **the GPU from the driver up**: command buffers, Vulkan, shaders, memory (Mali, Kirin: the interface is open) | 19 The GPU from the driver up | `<vulkan>`, `<opengl3>`, `<native>` | **to write** |
| 19 | **power and resources**: battery, memory pressure, working at low resources | 20 Power and low resources | the battery and memory library (plan C6) | **to write** |
| 20 | threads, tasks, waiting (async, channels) | [Library lessons: jobs-tasks](https://github.com/C2k-studio/Jcmp-libs/blob/main/lessons/jobs-tasks.md) | `<jobs>`, `<tasks>`, the plan of `async` (spec 130) | have (the language part is being built) |
| 21 | network and the web | [COOKBOOK](../COOKBOOK.md), [Library lessons](https://github.com/C2k-studio/Jcmp-libs/tree/main/lessons) | `Net`, `<web>`, `<websocket>`, `airn`, `chardrop` (planned) | have |
| 22 | keep and share the work | [6 GitHub](06-github.md) | `jgit` | have |

**How to use it.** Walk the rows from top to bottom; a row marked **to write** is where an outside lesson of [outside lessons](../outside/README.md) fills the place until ours is written. The owner's own projects (his operating system, his CPU emulator for x86 games, his game) are written by himself: the project gives the lessons, the libraries and the tools, not the project itself.
