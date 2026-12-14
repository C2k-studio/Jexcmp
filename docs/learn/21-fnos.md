# 21. `fnos`: describe the whole machine in one block

## The question
When you write the first program of a kernel, three things are needed before a single line of your own runs: **where** the file is loaded, **what memory** may be written, and **which CPU** and devices are there. In C these live in a linker script, a start file in assembly and a header of numbers. In Jex they live in **one block** at the top of the file: `fnos`.

## The block
```jex
fnos mykernel {
    cpu arm64;                    // the CPU (arm64 is built; arm32 and x86_64 come with their start code)
    entry 0x40000000;             // where the file is loaded
    ram 0x40100000 1M;            // the memory that can be written: the global area at its start, the stack at its end
    stack 64K;
    heap 256K;                    // alloc, arrays and String take their memory here
    console 0x09000000;           // the byte register that jout writes to
    exit 0x09100000;              // the register that gets the result of main
}

fn main() {
    jout << "hello from my own machine\n";
    return 0;
}
```
`fnos` is the same block as `#target NAME { ... }` (which still works): the new name says what it is, **a function of the operating system: the machine and where the OS starts**. `NAME` is a label that you choose. Compile it as any program (`jexcmp kernel.jex -o kernel.elf`) and run it on the emulator: `simucli boot kernel.elf`.

## Why it is the top word
In the words of the language `fnos` and `asm` are the two at the top ([README](../../README.md#the-words-of-the-language-in-levels)): `asm` leaves the language for the CPU (lines of assembly as they are), and `fnos` leaves it for the whole machine. Everything between them (`naked`, `register { }`, `raw<>`, names at addresses) is the same ordinary language. So you can start at the top (`fnos`, a few lines) and go down one step at a time only where you need to: [BARE](../BARE.md) names the seven depths.

## What the compiler writes for you
The stack pointer, the global area (with its start values), string literals, the call of `main` and the write of its result to the exit device. Without `fnos` (and without `#target`) you write these by hand: see `examples/kernel/raw/kernel.jex` next to `examples/kernel/target/kernel.jex`.

## Compile an OS with `-nostd`
A kernel needs no heap and no `jout`: compile it with `jexcmp -nostd`. The words of the machine (`Cpu::`, `Atomic::`, `Bit::`, `Cache::`, `Mem::barrier`) stay in `-nostd`; `jout`, `String` and `alloc` do not. A kernel of 500 bytes is a normal result (the `fnos` example above, with a UART write instead of `jout`, is 532 bytes).

## What it does not do (yet)
The key `cpu arm64;` is accepted; the other CPUs, the MMU, several cores and the handlers (`#irq`, `#fault`, `#syscall`) are the next layers, one at a time (design: `docs/syntax-design.md` section 132). Page tables, caches and device drivers you write yourself or take from the kernel libraries.

## Questions
1. Which of the three needs of a first kernel (where, what memory, which CPU) does each key of the block answer?
2. Why can a string literal not be used in a file with no `fnos` and no `#target`? (Hint: where does the start code store it?)
3. Change `ram 0x40100000 1M` to `ram 0x40100000 64K` and `heap 256K`. What does the compiler say, and why?
