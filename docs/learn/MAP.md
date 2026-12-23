# The teaching map: from the first program to the kernel, the GPU, the CPU and an emulator

One table for a person who wants to **build his own machine software** (an operating system, a CPU emulator, a game that talks to the GPU) and learns it with this project. Each row is one thing to know, the lesson of ours that teaches it, the library or tool you use for it, and an outside lesson ([outside lessons](../outside/README.md), collected and kept apart from ours). **"to write"** means that our lesson does not exist yet: it is in the plan (`docs/plan-parts.md`), not a hidden gap.

| # | to know | our lesson | library / tool | state |
|---|---|---|---|---|
| 1 | write, build and run a program | [LEARN](../LEARN.md), [BASICS](../BASICS.md), [TUTORIAL](../TUTORIAL.md) | `jexcmp`, `fcode` | have |
| 2 | numbers, bits, bytes | [1 The computer and the bit](01-computer-and-bits.md) | `-nostd`, `<cpu>` | have |
| 3 | the CPU: registers, cache, cores | [2 The CPU](02-cpu.md) | `<cpu>`, `<simd>`, `simucli` | have |
| 4 | machine code and assembly | [4 Binary and assembly](04-binary-and-assembly.md) | `jexcmp -asm`, `jx86`, `simucli` | have |
| 5 | read a program of someone else | [7 Reading code](07-read-code.md) | `rg`, `fd`, `less`, `fcode` | have |
| 6 | **a CPU emulator**: fetch, decode, execute | [14 A processor that is a program](14-cpu-emulator.md) | `simucli` (ARM64 and x86-64 engine), `<cpu>` | have |
| 7 | **x86-64 instruction bytes** (prefixes, REX, ModRM) | [17 x86-64 in bytes](17-x86-64-bytes.md) | `-target x64`, `simucli trace`, the encoder `jcmp/jc_x64.j` | have |
| 8 | **a JIT** (guest code to host code in blocks) | [15 A JIT](15-jit.md) | `Sys::mprotect`, `Cache::`, the back ends of the compiler (`-target x64`, ARM32) | have (a translator of blocks: **to write**) |
| 9 | what an OS does: scheduler, timer, switch | [8 What an OS does](08-os-idea.md) | `Thread`, `<jobs>` | have |
| 10 | memory: allocation, pages, page faults | [9 Memory](09-memory.md) | `alloc`, `-d` ([MEMORY](../MEMORY.md)) | have |
| 11 | **the MMU and page tables** | [16 The MMU](16-mmu.md) | system registers ([glossary](../GLOSSARY.md)), `Sys::mmap` | have (building tables on a real board: **to write**) |
| 12 | **interrupts, exceptions** | [13 Interrupts](13-interrupts.md) | `Cpu::irq_*`, `Sys::vbar_el1`, `simucli` | have (timers: **to write**) |
| 13 | boot, bare metal, your own kernel | [10 To your own kernel](10-boot-and-kernel.md), [BARE](../BARE.md) | `-nostd`, `#target bare`, `simucli` | have |
| 14 | files and system calls | [11 Files and calls](11-files-and-calls.md) | `Sys` ([glossary](../GLOSSARY.md)) | have |
| 15 | registers of ARM64 and a simulator | [12 Registers](12-registers-and-simulator.md) | `simucli` | have |
| 16 | **drivers and devices** (memory-mapped registers, DMA) | [18 Drivers and devices](18-drivers.md) | `@ ADDRESS` registers, `simucli boot` | have (a real board: **to write**) |
| 17 | the GPU: why it is fast | [3 The GPU](03-gpu.md), [GPU](../GPU.md) | `<gpu>`, `<compute>`, `<xtorchgpu>` | have |
| 18 | **the GPU from the driver up**: command buffers, Vulkan, shaders, memory (Mali, Kirin: the interface is open) | [19 The GPU from the driver up](19-gpu-from-the-driver.md) | `<vulkan>`, `<opengl3>`, `<native>` | have (a driver of a real GPU: **to write**) |
| 19 | **power and resources**: battery, memory pressure, working at low resources | [20 Power and low resources](20-power-and-low-resources.md) | the battery and memory library (plan C6) | have (the battery and memory library: **to write**) |
| 20b | **the OS block `fnos`**: the machine and where the OS starts, in one block | [21 `fnos`](21-fnos.md) | `fnos` (= `#target`), spec 132 | have (the cpu key; the other layers are next) |
| 20c | **the registers in a kernel**: the map, the boot, the switch of tasks | [22 Registers](22-registers-in-a-kernel.md) | `frame`, `#reserve`, `fnos` | have (the interrupt switch `frame Full` is next) |
| 20 | threads, tasks, waiting (async, channels) | [Library lessons: jobs-tasks](https://github.com/C2k-studio/Jexcmp-libs/blob/main/lessons/jobs-tasks.md) | `<jobs>`, `<tasks>`, the plan of `async` (spec 130) | have (the language part is being built) |
| 21 | network and the web | [COOKBOOK](../COOKBOOK.md), [Library lessons](https://github.com/C2k-studio/Jexcmp-libs/tree/main/lessons) | `Net`, `<web>`, `<websocket>`, `airn`, `chardrop` (planned) | have |
| 22 | keep and share the work | [6 GitHub](06-github.md) | `git` (the real one: `cnf install git`) | have |

**How to use it.** Walk the rows from top to bottom; a row marked **to write** is where an outside lesson of [outside lessons](../outside/README.md) fills the place until ours is written. The owner's own projects (his operating system, his CPU emulator for x86 games, his game) are written by himself: the project gives the lessons, the libraries and the tools, not the project itself.
