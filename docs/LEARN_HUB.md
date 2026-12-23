# Learn hub: where every lesson is

One page that points to every tutorial of the project, in the order a person would read them. The lessons live in four repositories of [C2k-studio](https://github.com/C2k-studio); the files of this repository are linked relatively, the others by address. Thai: [LEARN_HUB.th.md](LEARN_HUB.th.md).

## 1. Start here (never wrote code)
| lesson | what it gives |
|---|---|
| [LEARN](LEARN.md) (Thai) | one line from zero, with no jumps |
| [BASICS](BASICS.md) · [ไทย](BASICS.th.md) | the first programs: print, numbers, text, `if`, loops |
| [CHEATSHEET](CHEATSHEET.md) | the whole language on one page |
| [FAQ](FAQ.md) | the questions people ask first |

## 2. The language
| lesson | what it gives |
|---|---|
| [TUTORIAL](TUTORIAL.md) · [ไทย](TUTORIAL.th.md) | about 150 lessons, every example compiles and runs |
| [COOKBOOK](COOKBOOK.md) | recipes: files, text, JSON, the network |
| [LANGUAGE](LANGUAGE.md) | the reference of the language |
| [Standard library](LIBRARIES.md) | what `#import <stdlib>` and the other libraries give |
| [Libraries and their lessons](https://github.com/C2k-studio/Jexcmp-libs/tree/main/lessons) | one lesson per library: xtorch (tensors, training, GPT, layers), stats, png, qr, simd, web ... |

## 3. The machine, from the bit to the kernel
| lesson | what it gives |
|---|---|
| [What can you make? (0)](learn/00-what-you-can-make.md) | a map of what the language reaches |
| [1 The computer and the bit](learn/01-computer-and-bits.md) | bits, bytes, numbers, letters |
| [2 The CPU](learn/02-cpu.md) | registers, cache, cores |
| [3 The GPU](learn/03-gpu.md) | why some jobs are 20 times faster |
| [4 Binary and assembly](learn/04-binary-and-assembly.md) | machine code, what the compiler writes |
| [5 Layers](learn/05-code-structure.md) | from the source file to the electricity |
| [6 GitHub](learn/06-github.md) | keep, share and release your work |
| [7 Reading code](learn/07-read-code.md) | analyse a program you did not write |
| [8 What an OS does](learn/08-os-idea.md) | the scheduler, the timer, the context switch |
| [9 Memory](learn/09-memory.md) | allocation, pages, page faults |
| [10 To your own kernel](learn/10-boot-and-kernel.md) | boot, bare metal, the ladder of steps |
| [**10b Bare metal: programs with no OS**](BARE.md) | **the raw mode**: `#target`, addresses, registers of the hardware, where the numbers come from (section 12) |
| [11 Files and system calls](learn/11-files-and-calls.md) | how a program asks the kernel: files, processes, pipes, signals |
| [12 Registers and a simulator](learn/12-registers-and-simulator.md) | the system registers of ARM64, and simucli to look inside |
| [13 Interrupts](learn/13-interrupts.md) | faults, system calls and interrupts: the vector table, the switches, a critical section |
| [14 A processor that is a program](learn/14-cpu-emulator.md) | fetch, decode, execute: write a small emulator; interpreter, decode once, JIT |
| [15 A JIT](learn/15-jit.md) | write machine code into memory and run it: the cache, the permission, the translated block |
| [16 The MMU](learn/16-mmu.md) | virtual and physical addresses, the page table, the page fault, the TLB |
| [17 x86-64 in bytes](learn/17-x86-64-bytes.md) | the build of an instruction (REX, ModRM, SIB), read from a real program, and a small decoder |
| [18 Drivers and devices](learn/18-drivers.md) | registers at addresses, polling / interrupt / DMA, a serial-port driver |
| [19 The GPU from the driver up](learn/19-gpu-from-the-driver.md) | layers, the ring and the doorbell, the fence; where the drivers are closed |
| [20 Power and low resources](learn/20-power-and-low-resources.md) | where energy goes, batching, memory when there is little, how to measure |
| [21 `fnos`: the whole machine in one block](learn/21-fnos.md) | where the file is loaded, what memory, which CPU; the top word of the language |
| [22 The registers in a kernel](learn/22-registers-in-a-kernel.md) | what the compiler keeps in each register, the boot, the switch of tasks |
| [23 The words for the bottom of the machine](learn/23-device-words.md) | a variable at an address (works today); `Mem::read32`, `section`, `isr` (chosen, not built yet) |
| [**Build your own OS: the path**](learn/OS-PATH.md) | **what to learn, in order, and where each step starts** (for a person who has never built an OS) |
| [The teaching map](learn/MAP.md) | **one table from the first program to the kernel, the GPU, the CPU and an emulator**: our lesson, the library and what is still to be written |
| [Outside lessons](outside/README.md) | **not ours, kept apart:** free lessons of others for the machine, booting a kernel, the emulator and the JIT, the GPU and drivers, each with the lesson of ours that comes with it |
| [Targets and modes](TARGET.md) · [ไทย](TARGET.th.md) | the map: hosted, language only, machine (`#target`), raw file; what each gives and lacks |
| [Bare metal in depth](BARE.md) · [ไทย](BARE.th.md) | programs with no operating system |
| [Glossary of `Sys`](GLOSSARY.md) · [ไทย](GLOSSARY.th.md) | every name of the system layer and of the ARM64 system registers, in plain words |
| [The GPU in depth](GPU.md) | compute shaders and the GPU path |

## 4. The paths (what to learn in which order)
| page | what it gives |
|---|---|
| [CS path](CS_PATH.md) · [ไทย](CS_PATH.th.md) | the topics of a computer-science course matched with these lessons |
| [Path 0-100](learning-path-th.md) (Thai) | from writing code to building a system |
| [The book](book/README.md) | chapters of the learning program, from zero |

## 5. The tools and the app
| page | what it gives |
|---|---|
| [cmf guide](https://github.com/C2k-studio/CMF-repo/blob/cmf/docs/GUIDE.md) | the terminal app: windows, settings, the keys |
| [cnf-pkg guide](https://github.com/C2k-studio/cnf-pkg/blob/main/docs/GUIDE.md) | install and use the tools (`cnf install`, `cgate`, `fcode`, `airn`, `airc`) |
| [Install](https://github.com/C2k-studio/cnf-pkg/blob/main/docs/INSTALL.md) · [Errors](https://github.com/C2k-studio/cnf-pkg/blob/main/docs/ERRORS.md) | getting it running, and what a message means |

If a lesson is missing here, it is a bug of this page: the checker `tools/hubcheck.py` fails when a linked file of this repository does not exist.

## 6. Writing for the project
Before you write a tool, an app or a library for this project, read [WORK-STANDARD](WORK-STANDARD.md) (in Thai: [WORK-STANDARD.th](WORK-STANDARD.th.md)): the form of the design, the names, a command line tool with a login, the library style, the documents, the delivery and the checklist. It is one file for everybody who writes for the project.
