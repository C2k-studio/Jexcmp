# 12. The registers of the processor, and a simulator to look inside

Besides the 31 general registers that hold your numbers, an ARM64 processor has **system registers**: a place for the clock, for which processor this is, for the page table of the memory, for the interrupts. Jex reads and writes them by name: `Sys::cntvct_el0`. A program that is not a kernel may read only some of them; the others stop the program. [The glossary](../GLOSSARY.md) tells what each one holds and which may be read.

## Read some, and use the counter as a clock
```jex
#import <stdlib>

// read the registers of the processor that a program may read, and use the counter as a clock
fnv main() {
    i64 freq = Sys::cntfrq_el0;                          // ticks in one second
    i64 t0 = Sys::cntvct_el0;                            // the counter now
    i64 sum = 0;
    for i = 0 < 2000000; i++ { sum += i % 7; }                // some work to measure
    i64 t1 = Sys::cntvct_el0;
    i64 ticks = t1 - t0;
    jout << "the counter runs at " << freq << " ticks a second\n";
    jout << "the loop took " << ticks << " ticks = " << ticks * 1000000 / freq << " microseconds (sum " << sum << ")\n";
    i64 midr = Sys::midr_el1;                            // which processor: the maker is the byte 24..31, the model the bits 4..15
    jout << "maker code " << ((midr >> 24) & 255) << ", model code " << ((midr >> 4) & 4095) << "\n";
    jout << "this core is number " << (Sys::mpidr_el1 & 255) << "\n";
}
```
On one phone it printed:
```
the counter runs at 1920000 ticks a second
the loop took 11610 ticks = 6046 microseconds (sum 5999995)
maker code 72, model code 3392
this core is number 0
```
(Your numbers differ: that is the point: it is *your* processor.) `cntvct_el0` counts ticks since the machine started; dividing by `cntfrq_el0` gives seconds. The maker code `0x48` (72) in `midr_el1` is the code of HiSilicon; every maker has its own.

## The same program on a simulated processor
`simucli` runs the program on a processor that is itself a program: you can stop it at any instruction and look at the registers and the memory (chapter 4 shows the instructions).
```
simucli run prog              # run it
simucli stats prog            # and say what kinds of instructions it did
```
The simulator has no real clock: its counter counts what it did, so the same loop gives the same numbers every time: on one run it said `30000010` ticks and `maker code 0` (a simulated processor has no maker). A simulator is slower than the real processor, but **it is the same every time and you can look inside**, so it is the tool for learning, for tests, and for writing an operating system before there is a board to run it on.

## Questions
1. Run the program twice on the phone, then twice in `simucli`: which numbers change and which stay? Why?
2. Make the loop 10 times longer: how many microseconds now? Is it 10 times more?
3. Try `Sys::currentel` (the level of privilege). What happens, and why? (The glossary has the answer.)
