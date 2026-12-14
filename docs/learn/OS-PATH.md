# Building your own operating system: what to learn, and where each part starts

For a person who has **never built an OS**. An OS is built in small steps, each one runs and shows a result in the simulator `simucli` (`jexcmp kernel.jex -o kernel.elf`, then `simucli boot kernel.elf`) before there is any board. Do the steps in order: each needs the one before. **Have** = a lesson of ours exists; **to write** = it does not exist yet (the page `outside/` has lessons of others that fill the place, [boot and kernel](../outside/boot-kernel.md)).

## The path
| # | Learn | Why the OS needs it | Where to start | You are done when |
|---|---|---|---|---|
| 0 | **The language**: variables, functions, arrays, structs, pointers | the kernel is a program like any other | [Basics](../BASICS.md) | you can write a program that fills an array and prints it |
| 1 | **Numbers in the machine**: binary, hex, bits, shifts and masks | every register and every table is made of fields of bits | [1 Computer and bits](01-computer-and-bits.md) | you can say what `(x >> 12) & 15` takes out of `x` |
| 2 | **The processor**: registers, the program counter, instructions | the kernel decides what the processor does next | [2 The CPU](02-cpu.md), [4 Binary and assembly](04-binary-and-assembly.md), [14 A processor that is a program](14-cpu-emulator.md) | you can follow three instructions by hand |
| 3 | **Memory and addresses**: the stack, the heap, a pointer is a number | the kernel gives memory out and takes it back | [9 Memory](09-memory.md), [MEMORY](../MEMORY.md) | you can say why a pointer to a variable that died is a bug |
| 4 | **Boot**: what runs first, where the program is loaded, the stack | before any kernel code, someone must set up a stack | [10 To your own kernel](10-boot-and-kernel.md), [Raw mode](../BARE.md) sections 1 to 4 and 12 (where the numbers like `0x40000000` come from; hex is explained there) | a `#target virt` program starts and ends |
| 5 | **Output: a first driver** (the serial port) | the only way to see what the kernel does | [18 Drivers](18-drivers.md) | your kernel prints its name |
| 6 | **Exceptions and interrupts**: the vector table, the switches | every entry into the kernel is one of these | [13 Interrupts](13-interrupts.md), [12 Registers and a simulator](12-registers-and-simulator.md) | a deliberate fault reaches your handler and prints the cause |
| 7 | **The timer and the scheduler** (to write: lesson 21) | several programs share one processor | now: [8 What an OS does](08-os-idea.md); outside: *OSTEP*, the chapters on scheduling | two functions take turns on the screen |
| 8 | **Virtual memory**: pages, the page table, the page fault | each program has its own addresses and cannot touch the others | [16 The MMU](16-mmu.md) | one page is read-only and a write to it is stopped |
| 9 | **User mode and system calls** (to write: lesson 22) | a program asks the kernel, it cannot just take | [11 Files and system calls](11-files-and-calls.md) | a user program prints through a system call |
| 10 | **Processes** (to write: lesson 23) | a program with its own memory, started and ended by the kernel | outside: *xv6 book*, chapters on traps and processes | two user programs run, each in its own space |
| 11 | **Storage and a file system** (to write: lesson 24) | programs and data live on a disk | [18 Drivers](18-drivers.md) for the block device; outside: *OSTEP*, the chapters on persistence | you write a file and read it back after a reboot |
| 12 | **A shell** (to write: lesson 28) | the first program a person can talk to | [11 Files and system calls](11-files-and-calls.md) | you type a command and it runs |
| 13 | **Later:** several cores, a network, a screen and a keyboard, security | grows the system | [GPU from the driver up](19-gpu-from-the-driver.md), [Power and low resources](20-power-and-low-resources.md) | decided when you get there |

## How to work
1. **One step, one program that runs.** Never add step n + 1 before step n shows its result.
2. **Look inside the simulator** when something is wrong: `simucli`, then `/boot kernel.elf`, `/break ADDRESS`, `/step`, `/regs`, `/mem`.
3. **Keep a log of what you learned** in your own words at the end of each step; it is the best test that you understood.
4. **Read one small real kernel** next to your own: the *xv6 book* is made for this ([outside lessons](../outside/boot-kernel.md)).

## What the language has today, and what is still hand work
* Have: `#target virt`, `-nostd`, variables at an address (`int uart @ 0x09000000;`), `asm { }`, the system registers by name, `Cpu::irq_*`, `barrier()`.
* By hand for now: the vector table (written with `asm { }`) and the page table (an array of numbers you fill). The words that would make them for you (`#irq`, `Mmu::map`, the `region` lines of `#target`) are designed and not built yet ([the map of the modes](../TARGET.md)).
* The simulator has a serial port, a timer, an MMU, a disk and a screen for ARM64. For x86-64 there is no bare machine yet.

## Start today
Write this, run it, and you have taken step 4 and 5:
```jex
#target virt { entry 0x40000000; ram 0x40100000 1M; stack 64K; exit 0x09100000; }
#start kernel_main
int uart_data @ 0x09000000;
fn kernel_main() {
    uart_data = 'O'; uart_data = 'S'; uart_data = 10;
    return 0;
}
```
`jexcmp os.jex -o os.elf` then `simucli boot os.elf` prints `OS`. Then open [lesson 18](18-drivers.md) and make it print a whole text.
