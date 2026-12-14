# 22. The registers in a kernel

## The question
A normal program never asks which register holds what: the compiler decides. A kernel must know, because three things happen that no compiler can do for it: the **first instruction** runs with the registers the loader left, a **task switch** replaces the registers of one task by the registers of another, and an **interrupt** stops a task at any instruction. This lesson shows which registers the compiler uses (ARM64) and what a kernel must keep.

## The map (what the compiler does with each register)
| register | what it is | who keeps it |
|---|---|---|
| `x0` .. `x7` | the arguments of a call and the result | free at a call: the caller does not expect them back |
| `x8` .. `x15` | temporaries | free at a call |
| `x16`, `x17` | the compiler's scratch (and the linker's) | free |
| `x18` | the platform register: **the compiler never uses it** | yours (`#reserve x18` keeps it for a per-core pointer) |
| `x19` .. `x25` | the variables of the busy loops (`reg<int x19> c` pins one) | **a call must give them back**: callee-saved |
| `x27` | the block of this thread (the thrown text, the `try` handlers) | callee-saved |
| `x28` | the base of the global area: every global is `[x28 + offset]` | callee-saved |
| `x29` | the frame (the place of the local variables) | callee-saved |
| `x30` | the return address of the call | callee-saved |
| `sp` | the stack | one per task |
Everything that the compiler needs to run a task is in `x19` .. `x30` and `sp`: **13 words**. That is the record `frame Context { x19..x30; sp; }`.

## 1. The first instruction (the boot)
When the loader jumps to the kernel, `sp`, `x27` and `x28` are not set, and the global area is not zero. A program with no start code (a raw file, [BARE](../BARE.md) section 13) sets them by hand in an `asm { }` block. An `fnos` block does it for you: it sets the stack, `x28` and `x27`, makes the global area zero, stores the start values of the globals, turns on the FP / SIMD unit, and calls the function named by `start`. What it does **not** keep yet: the registers `x0` .. `x3` that the loader gave (`x0` is the address of the device tree). They are lost; keeping them in `TARGET_BOOT_X0 .. X3` is on the plan.

## 2. A switch that the task asks for (a cooperative switch)
When a task calls `ctx_switch(from, to)`, the compiler has already treated the call like any call: `x0` .. `x18` are free. So only the 13 words must be saved and restored. The whole kernel of the example `examples/kernel/regs/kernel.jex`:
```text
frame Context { x19..x30; sp; }

naked void ctx_switch(i64^ from, i64^ to) {
    Context::save(x0);          // the 13 words of this task go to the record `from`
    Context::restore(x1);       // the 13 words of the other task come back; x30 and sp change
    ret;                        // so this `ret` goes into the other task
}
```
A task that has never run gets a record that looks as if it had stopped in `ctx_switch`: a copy of the registers of the kernel (so `x27` and `x28` are right), then `x29 = 0`, `x30 = the first function of the task`, `sp = the top of its own stack`. Build and run it (`-nostd`: no runtime, the words of the machine stay):
```text
cd examples/kernel/regs
jexcmp -nostd -I ../common kernel.jex -o kernel.elf
simucli boot kernel.elf          # prints  AbAbAbAb  and  8
```

## 3. A switch from an interrupt (the next step)
An interrupt stops a task between two instructions of any kind, so **everything** must be kept: `x0` .. `x30`, the program counter, the flags. An `interrupt` function saves `x0` .. `x18` for you and ends with `eret`; a switch of tasks from the timer interrupt needs a larger record (`x0` .. `x30`, `sp`, `elr_el1`, `spsr_el1`). That record (`frame Full`) and the per-core register are in the plan of the kernel; the lesson of the interrupts is [learn 13](13-interrupts.md).

## 4. Registers of your own
`#reserve x18, x19` tells the compiler never to give these to a variable; `int acc @ x20 = 0;` (or `reg<int x20> acc`) keeps a variable in `x20` for the whole function; `register { x1 = x18; ... }` is a block of statements on the bare names; `naked` has no frame and no start or end ([BARE](../BARE.md) depth 4). The compiler's own `x27`, `x28`, `x29` are not to be touched.

## Questions
1. Why does `ctx_switch` not save `x0` .. `x18`? What would change if a task could be stopped by a timer instead?
2. What would go wrong if a new task started with `x28 = 0`?
3. Write the third task `task_c` and let the three take the CPU in turn (change `ctx_a`, `ctx_b`, the stacks and the `if turns >= 8` line).
