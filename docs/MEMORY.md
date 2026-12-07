# Memory and the processor: the words of the standard library

Reference. The words that touch memory and the processor belong to the standard library: **no separate import**. `#import <stdlib>` brings them; `using` opens the names.

## Opening the names
```jex
#import <stdlib>
using stdlib::mem;          // the whole group: alloc, free, alloc0, barrier ...
using stdlib::alloc;        // or one function alone: the others of its group stay closed
using stdlib::cpu;          // the processor: counter, wait, irq_off, irq_on ...
```
A `using` inside a function closes at its end. Without `using` the full name always works (`Mem::alloc(64)`, `Cpu::counter()`).

## Memory
| Word | What it does |
|---|---|
| `alloc(n)` | `n` bytes, not cleared (null if there is none left) |
| `alloc0(n)` | `n` bytes, cleared |
| `free(p)` | gives a block back |
| `barrier()`, `barrier_read()`, `barrier_write()`, `barrier_full()` | the order of the memory accesses (`dmb`, `dsb`) |

The bracket forms `alloc[int^ p = 4];` and `free[p];` are a shorter way to write `alloc` and `free` ([SYSTEMS](SYSTEMS.md), section 3). A stock of equal places is `pool<T>` ([LANGUAGE](LANGUAGE.md)).

## The processor (`Cpu`)
`counter()` ticks since boot, `frequency()` ticks per second, `id()` the core, `wait()` sleep until an event, `irq_off()` / `irq_on()` / `irq_state()` / `irq_restore(s)` the interrupts of this core ([lesson 13](learn/13-interrupts.md)). The system registers are names in the `Sys::` space (`Sys::vbar_el1`, [glossary](GLOSSARY.md)).

## What it costs
Each word is a call to the allocator or one instruction. A small block (up to 2032 bytes) comes from a free list of its size class without a call; a large block is asked from the system. Nothing is hidden: `-nostd` has none of these words, and [raw mode](BARE.md) brings its own.
