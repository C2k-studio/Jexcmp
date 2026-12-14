# 13. Interrupts and exceptions: how the kernel is entered

A processor runs one instruction after another. Three things break that line: a **fault** (a bad address, an unknown instruction), a **system call** (a program asks the kernel), and an **interrupt** (a device says "now": the timer ticked, a key was pressed). In all three the processor stops, saves where it was, and jumps to a **handler** chosen by a table. A kernel is, to a large part, the handlers of that table.

## The table and the switches
* `Sys::vbar_el1` holds the address of the **vector table**: 16 slots, 128 bytes each, chosen by the kind of event (fault, IRQ, FIQ, SError) and the level it came from.
* `Sys::esr_el1` tells *why* the last exception happened; `Sys::elr_el1` is the address to return to; `Sys::far_el1` is the bad address of a memory fault.
* `daif` holds four switches. `Cpu::irq_off()` holds back the interrupts of this core; `Cpu::irq_on()` lets them in. Keep the old state with `Cpu::irq_state()` and give it back with `Cpu::irq_restore(s)`, so a function works the same whether or not the interrupts were on.

## A critical section
```jex
#target virt { entry 0x40000000; ram 0x40100000 1M; stack 64K; console 0x09000000; exit 0x09100000; }

i64 ticks;                                   // changed by the timer handler, read by the program

// read a value that a handler changes: no interrupt may come between the two halves
i64 read_ticks() {
    i64 saved = Cpu::irq_state();
    Cpu::irq_off();
    i64 v = ticks;
    Cpu::irq_restore(saved);
    return v;
}

fn main() {
    i64 t = read_ticks();
    return t;                                // written to the exit device
}
```
The rule: a handler must be short, must not wait, and must leave every register as it found it. Long work goes into a queue that the main loop reads.

## What the language gives, and what it does not yet
The language reads and writes the system registers, switches the interrupts and lets you place code at an address. **The handler table itself you write by hand today** (with `asm { }` at the address in `vbar_el1`). A word that makes the handlers (`irq NAME { }`) is a proposal for `#target`, not built yet. See [the map of the modes](../TARGET.md) and [raw mode](../BARE.md).

## Exercise
Read `Sys::currentel` in a program on `simucli` and say at which level it runs. Then write down, in your own words, what must be saved before a handler may use a register.
