# 19. The GPU from the driver up

[Lesson 3](03-gpu.md) said *why* a GPU is fast. This lesson is about **how a program talks to one**. A GPU is a device like the serial port of [lesson 18](18-drivers.md), but a program does not move its pixels one register write at a time. It builds a list of **commands** in memory and tells the GPU where the list is.

## The layers
| Layer | What it does | Where |
|---|---|---|
| The application | asks for work through an API (Vulkan, OpenGL ES, or `<gpu>` / `<compute>` in Jex, see [GPU](../GPU.md)) | your program |
| The **user driver** | turns each call into **commands in the format of that GPU**, and compiles the shader programs into the GPU's own instructions | a library (`libvulkan`, Mesa) |
| The **kernel driver** | owns the device: gives the GPU its memory and its page table, hands out the time, answers its interrupts, manages its power | the kernel |
| The hardware | reads commands, runs them, writes the result | the chip |

## The conversation: a ring and a doorbell
The CPU and the GPU share memory. The CPU writes commands into a **ring** (a queue in a loop) and moves the **head**; then it writes one register, the **doorbell**. The GPU reads from the **tail** to the head, and moves the tail. When a batch is finished it raises an interrupt ([lesson 13](13-interrupts.md)) or writes a **fence** number in memory that the CPU can read. The program below plays both sides with a pretend GPU that knows two commands.
```jex
#import <stdlib>

// a pretend GPU, to see how a driver talks to one: a ring of commands in shared memory and a doorbell
// command = op (8 bits) | x (8 bits) | y (8 bits) | size or colour (8 bits);   op 1 = fill a square, op 2 = set the colour
i64[] ring;                     // the ring: 8 commands
i64 head;                       // where the CPU writes next (the driver owns it)
i64 tail;                       // where the GPU reads next (the GPU owns it)
i64[] screen;                   // 8 x 8 pixels
i64 colour;

// the driver: put a command in the ring, or say the ring is full
bool submit(i64 op, i64 x, i64 y, i64 v) {
    if (head + 1) % 8 == tail { return false; }             // full: the GPU has not caught up
    ring[head] = (op << 24) | (x << 16) | (y << 8) | v;
    head = (head + 1) % 8;
    return true;
}

// the GPU: the doorbell was rung, read every command from tail to head
fnv gpu_run() {
    while tail != head {
        i64 c = ring[tail];
        i64 op = (c >> 24) & 255;
        i64 x = (c >> 16) & 255;
        i64 y = (c >> 8) & 255;
        i64 v = c & 255;
        if op == 2 { colour = v; }
        if op == 1 {
            for yy = y < y + v; yy++ {
                for xx = x < x + v; xx++ {
                    if xx < 8 && yy < 8 { screen[yy * 8 + xx] = colour; }
                }
            }
        }
        tail = (tail + 1) % 8;
    }
}

fnv main() {
    ring = arr(8);
    screen = arr(64);
    for i = 0 < 8; i++ { ring.push(0); }
    for i = 0 < 64; i++ { screen.push(0); }
    submit(2, 0, 0, 1);                                     // colour 1
    submit(1, 1, 1, 3);                                     // a 3 x 3 square at (1,1)
    submit(2, 0, 0, 2);                                     // colour 2
    submit(1, 5, 5, 2);                                     // a 2 x 2 square at (5,5)
    gpu_run();                                              // ring the doorbell: the GPU works
    for y = 0 < 8; y++ {
        String row = "";
        for x = 0 < 8; x++ { row = row + stg(screen[y * 8 + x]); }
        jout << row << "\n";
    }
}
```
It prints the picture of the two squares. Things that are only pretended here, and are the real work of a driver: the ring may be **full** (`submit` says so, and the driver must wait); the GPU runs **at the same time** as the CPU, so head and tail are owned by one side each; the memory the GPU reads must be **visible** to it (the caches of [lesson 15](15-jit.md)), and addressed through the GPU's **own MMU** ([lesson 16](16-mmu.md)).

## Where the closed parts are
The two upper layers exist in open form for some GPUs (the Mesa project: *Panfrost* for ARM Mali, *Freedreno* for Qualcomm Adreno) and only as closed binaries for others. On many phones the kernel driver and the user driver of the GPU (Mali in a Kirin chip, for one) are closed files from the maker, so a program of ours reaches the GPU **through the API of the maker** (`Vk::open()` in [GPU](../GPU.md)) and not through the registers. To write a driver of your own you need three things: the documentation or the reverse engineering of the command format, a kernel that lets you map the device, and a board whose GPU you may take. This is why the first GPU of the owner's own machine is better a *simulated* one.

## What this teaches for our language
`Vk::make_buffer` is shared memory that both sides see; `run(gx, gy, gz)` is a *submit and ring the doorbell*; waiting for the result is waiting for a **fence**. Knowing the ring tells you why many small calls are slow (each one is a submit) and why one big batch is fast.

## Exercise
Add a third command, `op 3`: clear the screen. Add a **fence**: a number the GPU sets to the count of commands it has done, and make the CPU loop until the fence equals the count it submitted.
