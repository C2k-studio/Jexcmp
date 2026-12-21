# 23. The words for the bottom of the machine: device registers, sections, interrupt handlers

**Status of this page (2026-12-20):** two parts work today: a variable bound to an address, and **`Mem::read8/16/32/64` and `Mem::write8/16/32/64` (built the same day)**. `isr` is built too (test t834: it is the same word as `interrupt`). `section` and `align` for variables are **decided but not built yet**: their examples are marked and do not compile yet. Do not copy them into a program until the page says "built".

## 1. What works today: a variable at an address
A register of a device is not memory: a read can start something, a write can be the whole message. Lesson 18 shows the idea; here is the smallest program (it runs on simucli, the simulator of the project):

```jex
#target virt {
    entry 0x40000000;
    ram 0x40100000 1M;
    stack 64K;
    console 0x09000000;
    exit 0x09100000;
}

char uart @ 0x09000000;          // a byte written here appears on the screen

fnv main() {
    char^ text = "bytes to the hardware\n";
    int i = 0;
    while text[i] != 0 { uart = text[i]; i += 1; }
}
```
`char uart @ 0x09000000;` says: the variable `uart` is the byte at that address. Build and run: `jexcmp uart.jex -o uart && simucli run uart` (the file is `examples/uart.jex` of simucli). The machine is the board `virt` of QEMU, which simucli models.

## 2. Why the compiler must be told: volatile
A compiler removes a read whose value it already knows, merges two writes of the same value and moves reads. For ordinary memory this is right and fast. For a register it is wrong: two reads of a status register can give different numbers, two writes of the same byte send two bytes. An access that must happen exactly as written is called **volatile**.

## 3. Decision 134.1 (owner, 2026-12-20): named operations (BUILT, test t833)
```jex
#import <stdlib>
using stdlib;
using stdlib::mem;

i64 main() {
    i64 a = (i64)alloc(16);                 // any address works: here a block of memory
    Mem::write32(a, 0x01020304);            // one 32 bit store
    i64 low = Mem::read8(a);                // one 8 bit load: 4 (the machine is little endian)
    jout << Mem::read32(a) << " " << low << "\n";   // 16909060 4
    return 0;
}
```
Also `read16`, `read64`, `write8`, `write16`, `write64`. Every function reads or writes exactly its width (a value is stored cut to the width, a value that is read is a whole number without sign) and returns a whole number. They are for addresses that you compute (a register of a table of devices, an address that you read from a file); a variable `@ address` stays for fixed ones. **What is checked today:** the compiler keeps every access through an address where it is: a loop that reads a status register reads it at every turn, and two reads in a row are two loads (looked at in the assembly, and the test t833 gives the same numbers on the phone and on simucli as ARM64, x86-64 and Windows). There is no special "volatile" mark in the compiler: if an optimization that moves loads is added later, these functions must keep their promise, and the test must grow.

## 4. Decision 134.2: where a function or a variable lives (NOT BUILT)
The boot code must be at the address where the machine starts, the table of vectors at an aligned place. Two words before a declaration, like `naked` today:
```text
section("boot") naked void start() { ... }
align(64) i64 table[8];
```
The names of the sections and their addresses are kept out of the code, in a file of the board that the compiler reads: `jexcmp prog.jex -layout board.map`, for example the line `boot = 0x4000_0000`. The same program then goes to another board by changing one file.

## 5. Decision 134.3: interrupt handlers, the word `isr` (BUILT: same word as `interrupt`, test t834)
An interrupt is the hardware saying "now": the processor stops what it does, runs a short function, and goes back. The word is `isr` (interrupt service routine):
```text
isr void timer() {
    ticks += 1;
    Mem::write32(0x0900_0044, 0x7ff);     // tell the device that it was heard
}
```
The compiler writes the entry and the exit (it keeps the registers that the body uses and returns with the instruction of the machine: `eret` on ARM64, `iret` on x86-64). Rules: be short; no heap (`Mem::alloc`), no `String` in a handler; a variable that the handler and the main code share is changed by one volatile access. What `isr` means on each target is told in the page of the target (an exception of ARM64, a handler of Cortex-M, a gate of x86-64).

## 6. Exercises
1. Run the program of section 1. Change the text. Why does the program not call a function to print?
2. Write down, in words, which of the two reads of a status register a compiler may remove if the register were an ordinary variable, and what would go wrong.
3. (When section 3 is built) read a status register until a bit is set; why does the loop need a volatile read?

## 7. How the three words are checked when they are built
For each step: one small test on the phone (a program that runs there) and one on simucli (the board `virt` has the serial port `pl011` and a timer); the generated instructions are compared with the expected ones, and a wrong program (a handler with `Mem::alloc`) must be refused with a message. See `docs/design/54-volatile-sections-interrupts.md`.
