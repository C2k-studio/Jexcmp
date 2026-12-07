# 15. From guest code to host code: a JIT

The emulator of [lesson 14](14-cpu-emulator.md) reads each guest instruction again and again. A **JIT** (just in time) translator reads a block of guest code **once**, writes the machine code of the *host* that does the same, and then jumps into it. The loop of 33 steps becomes a few real instructions. The gain is large; the price is that the program now **writes code and runs it**.

## The smallest JIT
This program (ARM64) writes four machine instructions into memory and calls them as a function: `f(x) = x * 3 + 1`.
```jex
#import <stdlib>

// a tiny JIT: write the machine code of  f(x) = x * 3 + 1  into memory, make the memory runnable, call it
fnv main() {
    void^ page = Sys::mmap(4096);                       // fresh memory: readable and writable, not runnable
    int^ code = (int^)page;
    code[0] = (int)0x52800061;                          // mov  w1, #3
    code[1] = (int)0x1B017C00;                          // mul  w0, w0, w1
    code[2] = (int)0x11000400;                          // add  w0, w0, #1
    code[3] = (int)0xD65F03C0;                          // ret
    Cache::clean(page);                                 // the data cache holds the new words; push them to memory
    Cache::invalidate_code(page);                       // and drop the old copy of this place from the instruction cache
    Cpu::isb();
    Sys::mprotect(page, 4096, 5);                       // read + run (no write: 1 = read, 2 = write, 4 = run)
    int(int)^ f = (int(int)^)page;
    jout << "f(5) = " << f(5) << "\n";                  // 16
    jout << "f(10) = " << f(10) << "\n";                // 31
}
```
It prints `f(5) = 16` and `f(10) = 31`. Four things had to be done, and each is a rule of every JIT:
1. **Fresh memory** (`Sys::mmap`) is readable and writable, but not runnable.
2. **Write the words** of the code (here each is one 32-bit instruction; [lesson 4](04-binary-and-assembly.md) shows how they are made).
3. **Make the processor see them.** The new words sit in the data cache, the instruction fetch reads another cache: `Cache::clean` then `Cache::invalidate_code`, then `Cpu::isb()`. Without this the processor may run the *old* bytes of that place.
4. **Change the permission** with `Sys::mprotect` from write to run (`5` = read + run). A page that can be written *and* run is the first thing an attacker looks for, so a good JIT never leaves one.

The pointer to the page is then a function pointer: `int(int)^ f = (int(int)^)page;`.

## From the emulator to a JIT
A real JIT does the same in a loop: take a **block** of guest instructions (up to a jump), emit the host instructions for each (`ADD r1, r0` becomes one `add`), end with a jump to the next block, and keep the result in a table by guest address, so a block is translated once. Three costs decide whether it pays: the time to translate, the memory for the code, and the work to keep it **correct** when the guest writes into its own code (the table is cleared). Rare code is better interpreted; **hot** code is translated.

## What this program does not do
It is for ARM64 only (on x86-64 the words and the cache rule are different), it makes one fixed function, and it does not free the page. A translator for the processor of lesson 14 is the exercise.

## Exercise
Change the program to compute `x * 5 - 2`. Hint: `mov w1, #5` (`0x528000A1`), `mul`, then `sub w0, w0, #2` (`0x51000800`). Check that `f(4)` is 18.
