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
| [Libraries and their lessons](https://github.com/C2k-studio/Jcmp-libs/tree/main/lessons) | one lesson per library: xtorch (tensors, training, GPT, layers), stats, png, qr, simd, web ... |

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
| [11 Files and system calls](learn/11-files-and-calls.md) | how a program asks the kernel: files, processes, pipes, signals |
| [12 Registers and a simulator](learn/12-registers-and-simulator.md) | the system registers of ARM64, and simu86 to look inside |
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
| [exshell guide](https://github.com/C2k-studio/exshell/blob/exshell/docs/GUIDE.md) | the terminal app: windows, settings, the keys |
| [ex-pkg guide](https://github.com/C2k-studio/ex-pkg/blob/main/docs/GUIDE.md) | install and use the tools (`ex install`, `jurl`, `fcode`, `airn`, `airc`) |
| [Install](https://github.com/C2k-studio/ex-pkg/blob/main/docs/INSTALL.md) · [Errors](https://github.com/C2k-studio/ex-pkg/blob/main/docs/ERRORS.md) | getting it running, and what a message means |

If a lesson is missing here, it is a bug of this page: the checker `tools/hubcheck.py` fails when a linked file of this repository does not exist.
