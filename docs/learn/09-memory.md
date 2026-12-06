# 9. Memory: owning and protecting

Memory is a long row of bytes with addresses. Two problems for a kernel: **who owns which bytes** (allocation), and **how to stop one program from reading another's** (protection).

## Allocation
The simplest manager keeps a map of the blocks. To allocate, find a run of free blocks; to free, mark them free again. `#` is used, `.` is free:

```jex
// A memory manager in a few lines: 16 blocks of memory, a map that says which are used, "allocate" finds a free run.
fnv show(bool[] used) {
    for i = 0 < used.len; i++ { if used[i] { jout << "#"; } else { jout << "."; } }
    jout << "\n";
}

i64 alloc(bool[] used, i64 want) {                 // the first run of `want` free blocks, or -1
    i64 run = 0;
    for i = 0 < used.len; i++ {
        if used[i] { run = 0; } else { run += 1; }
        if run == want {
            i64 start = i - want + 1;
            for j = start < (i + 1); j++ { used[j] = true; }
            return start;
        }
    }
    return 0 - 1;
}

fnv release(bool[] used, i64 start, i64 n) { for j = start < (start + n); j++ { used[j] = false; } }

fnv main() {
    bool[] used = arr(16);
    for i = 0 < 16; i++ { used.push(false); }
    i64 a = alloc(used, 4);  show(used);
    i64 b = alloc(used, 6);  show(used);
    release(used, a, 4);     show(used);
    i64 c = alloc(used, 5);  show(used);          // 5 blocks do not fit in the hole of 4: they go after b
    jout << "a=" << a << " b=" << b << " c=" << c << "\n";
}
```
Output:
```
####............
##########......
....######......
....###########.
a=0 b=4 c=10
```
After `release(a)` there is a hole of 4 blocks at the start. The request for 5 does not fit in it and goes after `b`: the hole stays. This is **fragmentation**: enough memory in total, but not in one piece. Real allocators use other ways (lists of free pieces, sizes in classes, a buddy system) for this reason.

## Protection: virtual memory
Each program gets its own **virtual** address space. The CPU has a unit (the MMU) that translates every address with a **page table** that the kernel fills in. Memory is cut in pages (4096 bytes is common). A virtual address is a *page number* and an *offset* in the page:

```jex
// Virtual memory: a program uses virtual addresses; the CPU looks the page up in a table and finds the real (physical) place.
fnv main() {
    i64 page_size = 4096;
    i64[] table = arr(4);              // virtual page -> physical page (-1: not there: a "page fault")
    table.push(7); table.push(2); table.push(0 - 1); table.push(5);
    i64[] ask = arr(4);
    ask.push(100); ask.push(4096 + 8); ask.push(2 * 4096 + 1); ask.push(3 * 4096 + 4095);
    for i = 0 < ask.len; i++ {
        i64 v = ask[i];
        i64 page = v / page_size;
        i64 offset = v % page_size;
        if table[page] < 0 { jout << "virtual " << v << ": page fault (the kernel must bring page " << page << ")\n"; }
        else { jout << "virtual " << v << " -> physical " << (table[page] * page_size + offset) << "\n"; }
    }
}
```
Output:
```
virtual 100 -> physical 28772
virtual 4104 -> physical 8200
virtual 8193: page fault (the kernel must bring page 2)
virtual 16383 -> physical 24575
```
* Two programs can use the same virtual address 100 and reach different real memory, because each has its own table. This is the protection.
* A page that is not in the table gives a **page fault**: the CPU stops the program and calls the kernel. The kernel may load the page from the disk, make a new one, or end the program (the "segmentation fault" you saw).
* The table also has **bits** for each page: may it be written, may it be executed, may a user program touch it. The kernel keeps its own pages out of reach.

## Questions
1. Which virtual address goes to physical 8200? What is its page and offset?
2. In `alloc.jex`, what request would not fit anywhere after the last step?
3. Why is a page fault not always an error?
