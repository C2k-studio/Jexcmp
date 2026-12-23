[What can you make with Jex? (page 0)](00-what-you-can-make.md)

# Learn how a computer works, from the bit up to your program

This is a path for a person who writes code and wants to understand what happens under it. Each chapter is short, has a program you can run, and ends with questions. You need a phone or a computer with `jcmp` (`cnf install jcmp`).

| # | chapter | the question it answers |
|---|---|---|
| 1 | [The computer and the bit](01-computer-and-bits.md) | what is a bit, a byte, a number, a letter, a picture inside the machine |
| 2 | [The CPU](02-cpu.md) | what does the processor do, what is a register, a cache, a core |
| 3 | [The GPU](03-gpu.md) | why does the graphics chip do some jobs 20 times faster |
| 4 | [Binary and assembly](04-binary-and-assembly.md) | what is machine code, and what does `jcmp` write for your line |
| 5 | [Layers: the stack of a program](05-code-structure.md) | from the source file to the electricity; and how to lay out your own project |
| 6 | [Putting your project on GitHub](06-github.md) | how to keep, share and release what you wrote |
| 7 | [Reading code you did not write](07-read-code.md) | how to analyse a program: entry, data, verbs, machine code |
| 8 | [What an operating system does: sharing](08-os-idea.md) | the scheduler, the timer, the context switch |
| 9 | [Memory: owning and protecting](09-memory.md) | an allocator, fragmentation, pages, page faults |
| 10 | [From power-on to your own kernel](10-boot-and-kernel.md) | boot, bare metal, and the ladder of steps to a kernel |
| 10b | [Bare metal: programs with no OS](../BARE.md) | the raw mode: `#target`, addresses, registers of the hardware, where the numbers come from |
| 11 | [Files and system calls](11-files-and-calls.md) | how a program asks the kernel: files, processes, pipes, signals |
| 12 | [Registers and a simulator](12-registers-and-simulator.md) | the system registers of ARM64, and simucli to look inside |
| 13 | [Interrupts and exceptions](13-interrupts.md) | how the kernel is entered: the vector table, the switches, a critical section |
| 14 | [A processor that is a program](14-cpu-emulator.md) | fetch, decode, execute: a small emulator, and the three ways to make it faster |
| 15 | [A JIT](15-jit.md) | write machine code into memory and run it: the cache, the permission, the translated block |
| 16 | [The MMU](16-mmu.md) | virtual and physical addresses, the page table, the page fault, the TLB |
| 17 | [x86-64 in bytes](17-x86-64-bytes.md) | the build of an instruction (REX, ModRM, SIB), read from a real program, and a small decoder |
| 18 | [Drivers and devices](18-drivers.md) | registers at addresses, polling / interrupt / DMA, a serial-port driver |
| 19 | [The GPU from the driver up](19-gpu-from-the-driver.md) | layers, the ring and the doorbell, the fence; where the drivers are closed |
| 20 | [Power and low resources](20-power-and-low-resources.md) | where energy goes, batching, memory when there is little, how to measure |
| 21 | [`fnos`: the whole machine in one block](21-fnos.md) | where the file is loaded, what memory, which CPU; the top word of the language |
| 22 | [The registers in a kernel](22-registers-in-a-kernel.md) | what the compiler keeps in each register, the boot, the switch of tasks |
| | [**Build your own OS: the path**](OS-PATH.md) | what to learn, in order, and where each step starts |

The tutorial `docs/TUTORIAL.md` (lessons 76 to 82) goes further into numbers, floating point, gates, a tiny CPU and ARM64 encoding. Read the chapters in order the first time; later, use them as a reference.

How to read: run every program, change one thing, predict the output before you run it. If your prediction was wrong, that is where you learn.


## More chapters on the language side
* [Using the compiler](using-the-compiler.md) (Teach / Read / Show: compile, read an error, `-d`, another machine, look inside, count instructions).
* The syntax table: [SYNTAX](../SYNTAX.md); the reserved words: [RESERVED](../RESERVED.md); the whole language course (Parts 1-9, with a table of contents) is being built in the libraries repository (`docs/learn/README.md` there) and by the simulator window.
