# Outside lessons: booting and writing a kernel

> **These pages are not ours.** They are links to lessons made by other people, collected here so that you do not have to search. Our own lessons are in [the learn hub](../LEARN_HUB.md); where we add something on top of an outside lesson, the box **Our supplement** names it. Only links: check the licence of a page before you copy anything from it. **(searched 2026-12-06)** = found by a web search that day and read as a title and a summary; **(known)** = a well known free text that was not re-checked.

## Books and courses
| page | what it gives | our lesson that comes with it |
|---|---|---|
| [Operating Systems: Three Easy Pieces](https://pages.cs.wisc.edu/~remzi/OSTEP/) (searched) | a free book: virtualization, concurrency, persistence | [8 What an OS does](../learn/08-os-idea.md), [9 Memory](../learn/09-memory.md) |
| [xv6 book (MIT)](https://pdos.csail.mit.edu/6.828/2018/xv6.html) (searched) | a small Unix-like kernel read line by line: traps, system calls, interrupts, drivers, locking, scheduling | [10 To your own kernel](../learn/10-boot-and-kernel.md) |
| [xv6 for RISC-V (book)](https://xv6-guide.github.io/xv6-riscv-book) (searched) | the same book for a modern machine | same |
| The OSDev wiki (osdev.org) (known) | the pages that hobby kernel authors use: boot, memory, interrupts, drivers | 10 |
| "Writing an OS in Rust" by Philipp Oppermann (known) | a kernel written step by step in a modern language (x86-64): the same steps as our ladder | 10, [Bare metal in depth](../BARE.md) |
| "Linux Device Drivers" (LDD3, free online) and the kernel documentation (kernel.org/doc) (known) | how drivers talk to devices, memory-mapped registers, interrupts | 14 Drivers and devices (to write) |

**Our supplement:** [8 What an OS does](../learn/08-os-idea.md), [9 Memory](../learn/09-memory.md), [10 To your own kernel](../learn/10-boot-and-kernel.md), [BARE](../BARE.md) (programs with no operating system, `-nostd`, `#target bare`), [11 Files and calls](../learn/11-files-and-calls.md), and the tool `simucli` with its empty machine (`#target virt`) to try a kernel without a phone. Lessons 16 (the MMU), 17 (interrupts), 18 (drivers) are to write: see [the map](../learn/MAP.md).
