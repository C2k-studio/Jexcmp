# Chemora OS: the seed (milestones M0 and M1)

A kernel for the machine `virt` (ARM64) written in Jex with an `fnos` block: it boots, prints a banner and runs a small shell ("ksh") that reads typed lines from the serial port. It is the starting point of Chemora OS (the roadmap is in `ROADMAP.th.md`).

```
jex install os   # the library of the console (once)
sh build.sh      # builds _out/kernel.elf and _out/test_ksh       (JCMP=path of the compiler)
sh test.sh       # the two small tests of every step:
                 #   the phone:   test_ksh (the commands of the shell as a normal program)
                 #   simucli:     the kernel is booted on `virt` with typed lines
simucli boot _out/kernel.elf        # try it by hand (type help, ver, echo, mem, halt)
```

Files: `kernel.jex` (the machine and the line reader), `kmem.j` (the page allocator, `test_kmem.jex` on the phone), `ksh.j` (the commands; only `jout`, so it is the same file on the phone and in the kernel), `test_ksh.jex`, `expected_*.txt`.

What is built: boot, the serial port, `jout`, the heap, a shell, and (M1) a page allocator `kmem.j` (256 pages of 4 KiB, counted; shell commands `mem`, `palloc`, `pfree N`; it counts frames, it does not yet map real memory). What is not: interrupts, the MMU, user programs, the shell `cmsh` (milestones M2-M8 of the roadmap). The shell here is a placeholder that is replaced by `cmsh` when the kernel can load programs (M4-M8).
