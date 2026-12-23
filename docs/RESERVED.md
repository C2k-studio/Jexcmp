# The reserved words of Jex

Made by `tools/make_reserved.py` from the list that the compiler itself prints (`jexcmp -words`); a test fails when a word of the compiler is not here. A **reserved word** cannot be the name of a variable, a function or a struct. Four groups: the words of the language (`kw`), the types (`ty`), the names that are built in (`fn`; do not use them as your own names) and the lines that begin with `#` (`drt`). A word that only counts in one place (`reg` before `<`) is said so.

## Words of the language (`kw`, 58)

| Word | Meaning |
|---|---|
| `pool` | `pool<T> name;` a pool of fixed-size objects (the library struct `Pool<T>`) |
| `if` | condition |
| `else` | the other branch of `if` |
| `while` | loop while a condition is true |
| `for` | counting loop, `for i in 0..n` |
| `in` | part of `for x in ...` |
| `return` | leave a function with a value |
| `break` | leave a loop |
| `continue` | next turn of a loop |
| `switch` | choose by a value |
| `case` | one choice of `switch` |
| `default` | the other choice of `switch` |
| `struct` | a value type with fields and methods |
| `enum` | a list of named values |
| `class` | reserved, not used: there is only `struct` |
| `itf` | an interface (methods without a body) |
| `using` | bring a name or a layer into scope |
| `module` | reserved for a module |
| `import` | take another file (`#import` is the usual form) |
| `defer` | run a statement when the block ends |
| `try` | start of error handling |
| `catch` | handle the error of `try` |
| `throw` | raise an error |
| `new` | make an object |
| `delete` | free an object |
| `true` | the value yes |
| `false` | the value no |
| `null` | no pointer |
| `sizeof` | the size of a type in bytes |
| `export` | a function other files and programs may use |
| `operator` | an operator method, `operator vec3 add(self, vec3 o)` |
| `loop` | an endless loop |
| `local` | a name that only its own file may use |
| `fn` | function that returns `int` |
| `fnv` | function that returns nothing |
| `fnf` | function that returns `float` |
| `fnd` | function that returns `double` |
| `move` | hand an owned value to another owner |
| `view` | a read-only look at a value |
| `xor` | bit xor (the owner's word; there is no `^` for it) |
| `shl` | shift left |
| `shr` | shift right |
| `self` | the object of a method |
| `test` | a test block |
| `naked` | a function with no prologue or epilogue (you write all of it) |
| `frame` | a record of saved registers, `frame Context { x19..x30; sp; }` |
| `interrupt` | a function that the CPU calls on an interrupt (saves x0..x18, ends with `eret`) |
| `align` | `align(N)`: place a function or a value at a multiple of N |
| `abi` | your own calling convention for system calls |
| `device` | hardware registers as data |
| `register` | `register { }`: a block that uses the registers itself |
| `clobber` | the registers an `asm` block changes |
| `raw` | `raw<u32>[0x...]`: a machine word written as it is |
| `asm` | `asm { }`: lines of assembly |
| `reg` | a register name, only before `<` (`reg<int x19>`) |
| `goto` | jump to a label |
| `fnos` | `fnos NAME { ... }`: the block of an operating system |
| `packed` | `packed struct`: no filling between the fields |

## Types (`ty`, 29)

| Word | Meaning |
|---|---|
| `int` | 32-bit whole number |
| `i64` | 64-bit whole number |
| `i32` | 32-bit whole number |
| `i16` | 16-bit whole number |
| `i8` | 8-bit whole number |
| `u8` | unsigned 8-bit |
| `u16` | unsigned 16-bit |
| `u32` | unsigned 32-bit |
| `u64` | unsigned 64-bit |
| `double` | 64-bit float |
| `float` | 32-bit float |
| `flt` | old name of `float` |
| `f32` | old name of `float` (deprecated) |
| `f64` | old name of `double` (deprecated) |
| `bool` | true or false |
| `char` | one byte of text |
| `void` | no value |
| `str` | text in a program that has no runtime |
| `String` | text that can grow |
| `f32x4` | 4 floats in one SIMD register |
| `f64x2` | 2 doubles in one SIMD register |
| `i32x4` | 4 ints in one SIMD register |
| `i64x2` | 2 i64 in one SIMD register |
| `i8x16` | 16 bytes in one SIMD register |
| `vec2` | 2 floats |
| `vec3` | 3 floats |
| `vec4` | 4 floats |
| `mat3` | 3x3 matrix |
| `mat4` | 4x4 matrix |

## Names that are built in (`fn`, 20)

| Word | Meaning |
|---|---|
| `jout` | print |
| `jin` | read |
| `jerr` | print to the error output |
| `nl` | a new line |
| `stg` | a number as text |
| `arr` | make a growing array |
| `alloc` | get memory |
| `free` | give memory back |
| `Mem` | memory words (barriers, copy) |
| `Fs` | files |
| `Dir` | folders |
| `Env` | environment and arguments |
| `Sys` | system calls and the machine |
| `Reg` | registers |
| `Syscall` | a system call |
| `Bit` | bit words (count, scan, rotate) |
| `Cpu` | words of the CPU (wait, isb, counter, irq) |
| `Atomic` | atomic operations |
| `Cache` | cache words |
| `Pool` | a pool of objects |

## Lines that begin with `#` (`drt`, 10)

| Word | Meaning |
|---|---|
| `#import` | take a file or a library |
| `#if` | compile only when a condition is true |
| `#reserve` | keep registers for your own use |
| `#multitask` | run a loop as tasks |
| `#multithread` | run a loop on threads |
| `#target` | the block of a machine (the same as `fnos`) |
| `#start` | the function where the program starts |
| `#define` | a name for a value or a text |
| `#!library` | this file makes a library |
| `#!nostd` | no runtime in this file |

## New words (so that an old name does not clash)

`fnos` (1.2.49.2, the block of an operating system) and `packed` (1.2.49.4, `packed struct`) were added lately; a variable called `packed` or `fnos` in an older program must be renamed. `class` and `module` are reserved and not used yet. See `docs/syntax-design.md` for the decisions behind each word.


## What the compiler does today (checked with jexcmp 1.2.49.12, 2026-12-23)

* **A reserved word is not yet refused as a name.** `int if = 1;` and `int struct = 2;` compile and run (106 of the 107 words; only `sizeof` is refused). The list means "do not use these as names: the language may use them"; whether the compiler must refuse them is a decision of the language owner (open question).
* **Words that are reserved but do nothing yet as a statement:** `case`, `default`, `goto`, `new`, `delete`, `view`, `test`, `class`, `module` (the compiler answers `unknown name`, `a constant was expected` or `a type was expected`). They are kept for the future; use `switch` with `Name:` arms, `Mem::alloc` / `Mem::free`, and `fn` / `struct`.
* **Built-in names that need an import:** `Dir` and `alloc` need `#import <stdlib>` (and `using stdlib;` for `alloc`).
* `local int x = 5;` at the top of a file is not seen by `main` of the same file (`local fn` works): use a function or a global without `local`.
* `#end` closes `#if` (there is no `#endif`).
