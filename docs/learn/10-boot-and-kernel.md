# 10. From power-on to your own kernel

## What happens when the machine starts
1. **Power on.** The CPU begins at a fixed address, where a small program in ROM (the firmware) lives.
2. **The firmware** tests the memory, finds a place to load from (a disk, a card) and loads the **boot loader** into RAM.
3. **The boot loader** loads the **kernel** and jumps to its first instruction.
4. **The kernel** sets up what it needs: a stack, the memory, the interrupts and the timer, the drivers. Then it starts the first program (a shell).

Before step 4 there is nothing: no `jout`, no files, no memory manager, nobody to end the program for you. This is **bare metal**, and Jex can write it: see [BARE](../BARE.md).

## Your first bare-metal program
The file says what the machine looks like (`#target`): where the program starts, how much memory, where the console is. Then the code is normal Jex:

```jex
#target virt {
    entry 0x40000000;
    ram 0x40100000 1M;
    stack 64K;
    heap 64K;
    console 0x09000000;
    exit 0x09100000;
}
#import <os>

fn main() {
    Console::line("hello, machine");
    Console::num(6 * 7);
    Console::put(10);
    return 0;                       // written to the exit device
}
```
`jexcmp hello.jex -o hello.elf` writes an ELF file. It needs the library `os` (`jex install os`). **Run it in the simulator: `simucli boot hello.elf`** (install it with `cnf install simucli`). Run as an ordinary program it crashes: it writes to the address of a device that only the simulated machine has. There is no operating system under this program: `Console::line` writes bytes to the address `0x09000000`, where the (emulated) serial device listens. **The console is just a memory address.** That is what a driver is: a few reads and writes at the addresses of a device.

## The ladder to a kernel
Build a kernel in small steps, each one a program that you can run and test before the next:

| step | you add | the idea |
|---|---|---|
| 1 | print to the console | talk to a device by its address |
| 2 | a timer interrupt | the CPU calls your function by itself (`interrupt fnv timer() { }`) |
| 3 | a heap | allocate memory with the code of chapter 9 |
| 4 | two tasks and a switch | save and restore registers (a `naked` function), the scheduler of chapter 8 |
| 5 | a page table | virtual memory, a page fault handler |
| 6 | system calls | a user program asks the kernel (`svc` on ARM64) to print or to end |
| 7 | a disk and a file system | blocks, names, folders |
| 8 | a shell | read a line, start a program |

Do steps 1 to 4 first; they already show what an OS is: *a program that runs other programs, one at a time, so fast that it looks like all at once.*

## Read and run a real one
The Jaric project builds its kernel in exactly such steps, in Jex. Read a small step, run it, change one thing and predict the result (chapter 7). Do not copy code you do not understand: write step 1 yourself, then compare.

## Questions
1. Why does a kernel need its own stack before it can call any function?
2. In step 2, what happens if the timer interrupt arrives while a function of the kernel is half done?
3. What is the smallest program that could be called an operating system?
