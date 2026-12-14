# Targets and modes: what a program runs on

A Jex program is written for one **target**: the machine and the system under it. The same source can be built for several targets; each target decides which parts of the language and of the libraries exist. This page is the map; the details are in [BARE](BARE.md) (programs with no operating system) and [USAGE](USAGE.md) (the options of the compiler).

## 1. The modes in one table

| mode | how it is chosen | what runs under the program | what you get | what is missing |
|---|---|---|---|---|
| **Hosted** (default) | nothing | Linux ARM64 | the language, the runtime (`jout`, `String`, `arr`, `try`), every library, files, threads, the network | nothing |
| **Hosted, other CPU** | `-target arm32`, `-target x64` | Linux ARM32 or x86-64 (x86-64: experimental, no libc) | the same, with the limits of that back end | see USAGE |
| **Language only** | `-nostd`, or `#!nostd`, or `#target bare` in the first lines | Linux, with no runtime | numbers, structs, arrays on the stack, pointers, functions, loops, `syscall`, the instructions of the machine; a program of a few lines is under 1 KB | `jout`, `String`, `arr`, `try`, `#import` (each says that it needs the standard library) |
| **Machine** | `#target NAME { ... }` | nothing: the program is loaded at an address and starts there | the language, a start code made by the compiler, `jout` through a console register, the library `<os>` | files, threads, the network, the clock: they answer "not implemented" |
| **Raw file** | `#!library`, `naked`, `asm { }` | a kernel, a loader or a board | the instructions of the CPU as they are | everything that the compiler would add |

The depth grows from the first row to the last: each row asks the programmer to know more and gives back more control (and fewer words that cost time or memory without being seen).

## 2. Hosted

The compiler writes an ELF file for Linux. The runtime is a small library inside the program: the allocator, the text and array types, the exceptions, the output of `jout`. A program that does not use a part of it does not carry it. `#import <stdlib>` opens the standard library; the layers above it (`sys_*`, the network, the screen) are libraries that are imported when needed.

## 3. Language only (`-nostd`)

The program is the language and nothing else: no runtime is linked, so nothing runs before `main` and nothing after it. `main` returns the exit code. A division by zero ends the program with the code 254, a function that ends without a result with 252. Memory is the stack and the global area; `syscall(...)` and the instructions of the machine are open. Use it for a loader, a tiny tool, a test of the code that the compiler writes, or as the first step of a kernel. See [BARE section 11](BARE.md).

## 4. Machine (`#target`)

```
#target virt { entry 0x40000000; ram 0x40100000 1M; stack 64K; console 0x09000000; exit 0x09100000; }
```

The block describes the machine in words the compiler needs: where the file is loaded (`entry`, a multiple of 64K), the memory that can be written (`ram ADDRESS SIZE`), the stack and the heap inside it, and the devices the language may use: `console` (the register that `jout` writes to), `input` (the UART that `jin` reads), `exit` (the register that receives the result of `main`). `format elf` or `format bin` chooses the file. The compiler writes the start code (it sets the stack, stores the first values of the globals and calls `main`, or the function of `#start NAME`). The compiler gives the program the names `TARGET_ENTRY`, `TARGET_RAM`, `TARGET_RAM_SIZE`, `TARGET_STACK`, `TARGET_STACK_TOP`, `TARGET_HEAP_START`, `TARGET_HEAP_SIZE`, `TARGET_CONSOLE`, `TARGET_EXIT`, so that the program does not repeat an address.

Run it without a board: `simucli` has an empty machine for this (`#target virt`), and `jemu --system` runs the ELF file on the machine of Jaric. The exit code is the result of `main`.

**Not built yet (waiting for the owner's decision):** devices as modes of the machine, each with its own way of working: a **screen** (a framebuffer in memory, the GPU), a **timer**, **interrupts**, a **disk**. Today these are written by the program as variables at an address (`char uart @ 0x09000000;`, [BARE section 5](BARE.md)). The words for them are being designed.

## 5. Raw file

`#!library` marks a file that is not a program: a part that is linked into a kernel or a loader. With `naked` functions (no prologue, no epilogue), `asm { }` blocks and `raw<u32>[...]` tables the programmer writes the code that the compiler would write. This is the level of a task switch, an interrupt vector, a boot sector.

## 6. Choosing

| you want | choose |
|---|---|
| a tool, a game, a server | hosted |
| the same tool for another CPU | hosted with `-target` |
| the smallest possible Linux program, or a test of the language itself | language only |
| your own kernel or a program for a board or for the emulator | machine, then raw files for the parts that need the instructions |
