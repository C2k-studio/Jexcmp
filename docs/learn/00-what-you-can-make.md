# 0. What can you make with Jex?

Jex (the language of the compiler `jexcmp`, files `.jex`) is a language that is compiled to machine code for your processor. There is no virtual machine and no runtime under your program, so the same language reaches from a small script to the code under an operating system.

| you want to | what Jex gives you | where to read |
|---|---|---|
| print, read, count, small tools | `jout`, `jin`, strings, arrays, files, time, JSON | [TUTORIAL](../TUTORIAL.md), [COOKBOOK](../COOKBOOK.md) |
| a tool for the terminal | arguments, files, processes, the network (HTTPS) | [USAGE](../USAGE.md) |
| a fast program (numbers, images, sound) | vectors (`f32x4`), several cores, `float32`, no hidden cost | [LANGUAGE](../LANGUAGE.md) |
| a game or a window | the libraries `gfx`, `gamej`, `popupcanvas` | [LIBRARIES](../LIBRARIES.md) |
| use the graphics chip | the GPU path | [GPU](../GPU.md) |
| a program with **no operating system** | `#target`, interrupts, registers, `asm { }` | [BARE](../BARE.md) |
| understand how the machine works | these chapters | the next pages |

The path of these chapters: **1-6** the machine from the bit up; **7** how to read code you did not write; **8-9** what an operating system does for you (scheduling, memory); **10** from power-on to your own first kernel.

You need a phone or computer with `jexcmp` (`cnf install jexcmp`). Every program in these chapters compiles and gives the output shown.
