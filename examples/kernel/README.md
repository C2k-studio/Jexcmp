# A kernel for the machine `virt`, written three ways

The same small kernel (print text and numbers on the serial port, end the machine) in two files that you can open side by side:

| folder | start | what you write by hand | what you get |
|---|---|---|---|
| `raw/kernel.jex` | **no `#target`**: `#!library` + `#start boot` + an `asm { }` block | the stack pointer, the call of `kmain`, the end | nothing is done for you: no global with a start value, no string literal, no `jout`, no heap |
| `target/kernel.jex` | `#target virt { ... }` | only `main` | the stack, the global area with start values, string literals, `jout`, `alloc`, arrays, `String` |
| `regs/kernel.jex` | `fnos` with `start kmain;` | the switch of two tasks: `frame Context`, `ctx_switch` (lesson 22) | the registers `x19` .. `x30` and `sp` kept by hand; prints `AbAbAbAb` |
| `common/uart.j`, `common/machine.j` | | | the serial port and the exit device, used by both (they use only the registers of the devices, so they work with no start code) |

## Build and run

```
sh build.sh              # all three: builds them (raw and regs with -nostd) and runs them on the emulator of simucli (the machine virt)
sh build.sh raw          # only the raw one
JCMP=path/to/jexcmp SIMU=path/to/simucli sh build.sh
```

By hand, one kernel: `cd raw && jexcmp -nostd -I ../common kernel.jex -o kernel.elf && simucli boot kernel.elf`.
**An OS is compiled with `-nostd`** (no runtime, no heap, no string literal): the words of the machine (`Cpu::`, `Atomic::`, `Bit::`, `Cache::`, `Mem::barrier`) stay, because they are single instructions (the core layer, in the version after 1.2.49.2). The `target/` kernel uses `jout` and the heap, so it needs the runtime.
The `-I ../common` folder is where `#import "uart"` finds `uart.j` (an `#import "name"` looks next to the file and in the `-I` folders).

## How a large kernel is built

1. **One folder per part, one `.j` file per job** (`uart.j`, `timer.j`, `mem.j`, `sched.j`, ...): a `.j` file is a component with no `main`; the kernel file imports the ones it needs. Put the parts that both builds share in `common/`.
2. **Keep the hardware words in the leaf files.** A register of a device is a name at an address (`char uart_dr @ 0x09000000;`); only `uart.j` knows the address. The rest of the kernel calls `uart_put(c)`.
3. **The start is one small file** (`boot` in `raw/`, or the `#target` block in `target/`). Everything after the first call is ordinary code.
4. **Choose the depth per file**, not per project (docs/BARE.md section 1): most of a kernel is depth 1 and 2 (ordinary code and names at addresses); the interrupt entry and the task switch are depth 4 to 7 (`naked`, `asm { }`).
5. **Libraries for kernels** (the friend's set, from-friend/libs): `kuart`, `kirq` (GICv2 + timer), `kmem` (page allocator), `kproc` (tasks and the switch), over the logic libraries `sched` and `buddy`. They are separate files you import when you need them: they are not in the standard library, so ordinary programs do not carry them.
6. **Test on the emulator first** (`simucli boot kernel.elf`: registers, `/step`, `/break` in the prompt), then on QEMU (`qemu-system-aarch64 -M virt -kernel kernel.elf`).

## The two differences you must know

* **Raw has no global area.** A global with a start value (`i64 boots = 3;`) and a string literal need the start code that stores them. In `raw/` print bytes (`uart_bytes`) or numbers; in `target/` write `jout << "text"`.
* **`jout` is buffered.** In `target/` the text of `jout` reaches the port when the buffer is flushed (at the end of `main`), but `uart_put` writes at once, so the lines of the two can come in another order than the source order.

## What `#target` does not cover (you do it yourself, in either way)

The page tables and the MMU (write the system registers with `Cpu::write_sysreg`), more than one core, the caches, the drivers of the devices (a disk, a network card, a screen: see the kernel libraries), and the CPUs other than ARM64 (the `#target` start code is ARM64; ARM32 and x86-64 have no `#target` machine yet).
