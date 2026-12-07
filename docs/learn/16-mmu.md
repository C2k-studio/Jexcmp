# 16. The MMU: every program has its own addresses

An address in a program is not a place in the memory chips. The **MMU** (memory management unit), part of the processor, turns each **virtual** address into a **physical** one by looking it up in a **page table** that the kernel keeps. The memory is cut into **pages** (4096 bytes on ARM64 and x86-64). One table per program gives four things: programs cannot see each other, a page can be marked read-only or not runnable, a page may be absent until it is first used, and a file can appear as memory (`mmap`).

## A page table in 30 lines
A small machine: a 16-bit address is cut in three: 4 bits choose a slot of the **directory**, 4 bits an entry of a **table**, 8 bits are the place in the page. The entry holds the frame number and two flags.
```jex
#import <stdlib>

// a software MMU: a 16-bit virtual address = 4 bits (directory) | 4 bits (table) | 8 bits (offset in the page)
// an entry = (frame number << 2) | writable << 1 | present;   0 = not present
i64[] dir;                      // 16 entries: the number of a table (+1), or 0
i64[] tables;                   // 16 tables x 16 entries
i64[] ram;                      // the physical memory: 16 frames x 256 bytes

// the physical address of `va`, or -1 for a page fault
i64 translate(i64 va, bool write) {
    i64 d = (va >> 12) & 15;
    i64 t = (va >> 8) & 15;
    i64 off = va & 255;
    if dir[d] == 0 { return -1; }                           // no table: fault
    i64 e = tables[(dir[d] - 1) * 16 + t];
    if (e & 1) == 0 { return -1; }                          // not present: fault
    if write && (e & 2) == 0 { return -1; }                 // read-only: fault
    return (e >> 2) * 256 + off;
}

fnv main() {
    dir = arr(16);
    tables = arr(256);
    ram = arr(4096);
    for i = 0 < 16; i++ { dir.push(0); }
    for i = 0 < 256; i++ { tables.push(0); }
    for i = 0 < 4096; i++ { ram.push(0); }
    dir[0] = 1;                                             // directory slot 0 uses table 0
    tables[0] = (5 << 2) | 2 | 1;                           // page 0x0000: frame 5, writable
    tables[1] = (9 << 2) | 1;                               // page 0x0100: frame 9, read-only
    i64 pa = translate(0x0042, true);
    jout << "0x0042 -> " << pa << "\n";                     // 5 * 256 + 0x42 = 1346
    ram[pa] = 99;
    jout << "read back " << ram[translate(0x0042, false)] << "\n";
    jout << "write to 0x0105: " << translate(0x0105, true) << "\n";    // read-only: -1
    jout << "read of 0x0105: " << translate(0x0105, false) << "\n";    // 9 * 256 + 5 = 2309
    jout << "read of 0x3000: " << translate(0x3000, false) << "\n";    // no table: -1
}
```
The output shows the whole idea: `0x0042` is physical `1346`; a write to a read-only page and any address with no table give `-1`, which in a processor is a **page fault**, an exception to the kernel ([lesson 13](13-interrupts.md)). The kernel then decides: load the page, give a new one, or stop the program with the message `Segmentation fault`.

## The real thing on ARM64
* The table has 4 levels of 512 entries (9 bits each); `Sys::ttbr0_el1` holds the address of the table of the *programs*, `Sys::ttbr1_el1` the table of the *kernel*; `Sys::tcr_el1` says how to read it, `Sys::mair_el1` names the kinds of memory (normal, device, not cached), and one bit of `Sys::sctlr_el1` turns the MMU on ([glossary](../GLOSSARY.md)).
* The processor keeps recent answers in the **TLB**. After the kernel changes a table, the old answer must be thrown away (`tlbi`), or the processor uses a stale one: the same kind of mistake as the instruction cache in [lesson 15](15-jit.md).
* A hosted program meets all this through `Sys::mmap`, `Sys::mprotect` (who may read, write, run) and `Sys::munmap`.

## What the language gives, and what it does not yet
The registers above can be read and written by name. A word that builds the table (`Mmu::map(virt, phys, flags)` and the `region` lines of `#target`) is a proposal, not built yet; today the table is filled with ordinary stores to an array of numbers, as above, and the registers are set by hand. See [the map of the modes](../TARGET.md).

## Exercise
Make the page `0x0200` present, writable, in frame 3. Write 7 to its address `0x0210` and read it back. Then clear the present bit of the entry and show that the same read now faults.
