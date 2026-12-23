# About the project (the long text of the old cover)
The cover [README](../README.md) is short; this page keeps the long text: why it exists, what is done, where it is going, the layout of the repository, how it was built.

> **A language that talks straight to the CPU. Written in itself, built on a phone.**

**Jex** is a small systems language, designed from scratch and close to the machine.
**Jexcmp** is its native compiler: it reads `.jex` / `.j` source and writes a Linux ARM64 executable
directly (its own assembler and ELF writer: no LLVM, no GCC, no `as`, no `ld`).
It is **self-hosting**: the compiler is written in Jex and rebuilds itself, byte for byte.

> **The names.** The language is **Jex** (it was called J2K until 1.2.37) and its compiler is **Jexcmp** (it was Jcmp). The programs of the language end in `.jex`
> (`.jex` still works, and `.j` is a module). The compiler answers to three names, all the same program: `jexcmp`, `jexc` and the old `jexcmp`.
> `jex` manages libraries (`jex install NAME`), and `ex` is the shell side. `jout`, `jin` and `jerr` need no `#import`. Nothing you wrote breaks.

> **Start here.** [Learn hub](LEARN_HUB.md): every lesson in order, one section for each part (the language, the machine and the kernel, the libraries, the tools and the app) · [the teaching map](learn/MAP.md): from the first program to the kernel, the GPU and an emulator · [ภาษาไทย](LEARN_HUB.th.md)

## Why it exists

* **One person, one phone, no borrowed toolchain.** Every layer is ours: language, compiler, assembler, linker, standard library, the tools, the terminal app and the start of an operating system.
* **Close to the machine, with the comforts of a modern language:** pointers and raw registers when you want them; strings, generics, `Option`/`Result`, `defer`, lambdas, inheritance, default arguments and `"x = {x}"` text when you do not.
* **Fast by design:** the goal is output as fast as `clang -O2` (today about 1.5 to 4 times slower on loops and recursion, faster on some, and getting closer each release).

## What is done

| | |
|---|---|
| **Compiler** | self-hosting, Linux ARM64 and ARM32, `-j N` many cores, native GPU (`-dyn`), shared libraries for C / Java / Python (`export`, `-l`), 600+ tests |
| **Language** | structs, methods and operator methods, enums with data, generics, `try`/`throw`, threads, inheritance (`virtual` / `override`), default arguments, text with values inside |
| **Tools** ([cnf-pkg](https://github.com/C2k-studio/cnf-pkg)) | shell, package manager, editor, build tool, git, music player, small AI, an emulator that runs ARM64 programs and kernels |
| **Jaric** | an Android terminal app that is the first mode of **Jaric OS**; a kernel with processes, a file system, pipes and a real shell, started in the emulator, with its own boot screen |

## Where it is going

1. **Speed:** match `clang -O2` (division by constants, vector loops, better registers).
2. **More targets:** x86-64, then WebAssembly or Windows.
3. **Languages that meet:** Jex libraries that Java, C and Python call; tools that build Android apps from Jex.
4. **Jaric OS with a real screen:** phone mode (portrait) and desktop mode (landscape), apps for graphics, video and sound on the Jaric Engine.

```jex
// hello.jex
fnv main() {
    jout << "Hello from Jex!\n";
}
```

```console
$ bin/jcmp examples/hello.jex -o hello
$ ./hello
Hello from Jex!
```

> [ภาษาไทย → README.th.md](../README.th.md)

---

## Status

| Component                                   | State |
|---------------------------------------------|-------|
| Compiler written in Jex (`jcmp/`)           | **Working, self-hosting** (two generations are identical, byte for byte) |
| Assembler written in Jex (`jcmp/jc_asm.j`)  | Working, built into the compiler |
| Language                                    | Integers (`int` is 32 bits, `i64` is 64 bits, also `i8 bool`; `char` is one byte (a letter of the ASCII text, not a Unicode letter); `i32` is another name for `int`; unsigned `u8 u32 u64`), floats (`float double`), arrays (up to 3 dimensions, with lists `int a[3] = {1, 2, 3};`), pointers (`T^`, `T^^`), function pointers and lambdas (`int(int a) { ... }`), structs with methods and **operator methods** (`operator vec3 add(self, vec3 o)` makes `a + b`, `-a`, `2.0 * a` work), enums (also **with data**: `Shape::Circle(r)`), `switch` that takes a value apart, `Option<T>` / `Result<T, E>` and `?`, `defer`, `try`/`catch`/`throw`, panics with a stack trace, `sizeof`, dynamic arrays (`T[]`), `String` (UTF-8, `+`, `==`, `<`), generics with inference (`T max<T>(T a, T b)`, `struct Stack<T>`), `#define`, imports |
| Standard library                            | `#import <stdlib>` (`jout`, `jin`, `jerr`, text and arrays need no import): `Sys`, `Mem`, `Str`, `Math` (complete), `File`, `Fs`, `Dir`, `Env`, `Time`, `Random`, `Num` (parse), `Term` (size, key), `List` / `Map` / `Set`, `Json`, `Sha256`, `Proc` (run programs), `Path`, `Hex`, `Base64` |
| Math and graphics                           | `#import <math>` then `using math::vector;` (`vec2 vec3 vec4`, swizzle `v.xy`, `c.rgb`), `matrix` (`mat3 mat4`: rotate, perspective, look_at), `quat`, `complex`, `stats`; `#import <gfx>` then `using gfx::canvas;` (characters with a depth buffer) or `using gfx::screen;` (colour dots: lines, circles, gradients, glow, vignette) |
| Diagnostics                                 | `file:line:col: error/warning:` with the source line and `^`; `-st` makes warnings errors |
| Debug build (`-d`)                          | array bounds checks, a report of memory that was not freed |
| Memory                                      | `alloc`/`free`, dynamic arrays, automatic freeing of owned memory at the end of a block, structs that free themselves and move |
| Input                                       | `jin` (type decides what is read; bad input throws) |
| Threads                                     | `#import <cpu>`: `Thread` (create, join, detach), `Mutex` (futex based), `#multitask` loops |
| Speed                                       | about 1.5 to 4 times slower than `clang -O2` on loops and recursion (a peephole pass, operands in registers, division by a literal without `sdiv`); more is planned |
| Target                                      | Linux **ARM64**; Linux **ARM32** with `-target arm32` (first version, see USAGE.md) |

Release history: [CHANGELOG.md](../CHANGELOG.md).

---

## Tools, games and the Jaric app

Around the compiler there are tools written in Jex: [cnf-pkg](https://github.com/C2k-studio/cnf-pkg) (`jex`, `cgate`, `makej`, the shell `jsh`, `jbox`, the editor `coderin`, `zipj`, `tarj`, the player `mujic`, the task manager `jamanager`, the settings tool `jash`, the small AI tool `xtorch` with the assistant `xr`, and Python 3.14 with `pip` and `yt-dlp` for Android; the compiler itself is `cnf install jexcmp`) and the **Jaric app** for Android, a terminal that is the first mode of Jaric OS.

```console
$ makej init -pro mytool     # a project with the right structure: src/, tests/, , manifest.toml ...
$ makej init -game           # a game with Jaric Engine (jex install gamej) and five lessons
$ makej apk                  # the game as an Android app;  makej pack = a .jc;  makej dist = every system
```

**Many cores:** `makej -j 8` builds several programs at once; `#multitask` before a `for` loop splits it over the cores; the compiler itself uses one core today (`-cache DIR` makes a second build fast). Loops get their test at the bottom (`-norot` switches it off while looking for a fault).

## Install
See [install](install/README.md): one page for each platform.

## The language in one screen

```jex
#import <stdlib>                      // the standard library: Sys, Mem, Str, Math, File (jout and jin need no import)
using stdlib;                      // optional: its names without the prefix (sqrt instead of Math::sqrt)

enum class Color { Red, Green, Blue };

struct Point {
    double x;
    double y;
    double length(self) { return sqrt(self.x * self.x + self.y * self.y); }
}

fn sum(int a[]) {              // arrays arrive with their length: a.len
    int total = 0;
    for i = 0 < a.len; i++ { total += a[i]; }
    return total;
}

fnv main() {
    int numbers[4];
    for i = 0 < 4; i++ { numbers[i] = i * 10; }
    jout << "sum = " << sum(numbers) << "\n";

    Point p = {3.0, 4.0};
    jout << "length = " << p.length() << "\n";     // 5.000000

    Color c = Color::Green;
    switch c {
        Color::Red: jout << "red\n";
        Color::Green: jout << "green\n";
        _: jout << "other\n";
    }
}
```

Design goals: **fast and close to the CPU** (values live in registers, struct layout like C,
arithmetic at register width), **strict where it prevents bugs** (a `bool` is not an `int`,
an enum is not a number, `int` and `float` do not mix without a cast), **no hidden magic**
(no garbage collector, no pointer arithmetic — use `p[i]`).

---

## The words of the language, in levels

The words you meet in a program come in three levels. The colour is the one that the editor of the project (`fcode`) and the documents use: white for the common, green for the reserved, the top level apart.

| level | colour | what it is | the words |
|---|---|---|---|
| 0 | **white** | the ordinary words: the names you choose (variables, functions, your own types) and the names that the libraries give (`jout`, `Mem`, `Fs`, `Sys`, `Cpu`, ...). They can be used for anything else in another place: they are not reserved | `total`, `sum`, `Point`, `jout`, `Fs`, ... |
| 1 | **green** | the **reserved words**: they begin to have levels. Level 1a, the language: `if else while for in return break continue switch case default loop goto` `struct enum class itf using module import defer try catch throw new delete true false null sizeof export operator local fn fnv fnf fnd move view self test xor shl shr pool` and the types `int i64 i32 i16 i8 u8 u16 u32 u64 double float bool char void String vec2 vec3 vec4 ...`. Level 1b, the machine: `naked frame interrupt align abi device register clobber raw reg` | what the compiler reads as part of the grammar; you cannot use them as names |
| 2 | **top** | the two words that leave the ordinary language: **`asm`** (lines of assembly as they are: the CPU) and **`fnos`** (the block of a whole machine and its OS: the CPU, the memory, the devices, the start). Everything below them stays the same language | `asm { mov x0, 1  ret }`   `fnos mykernel { cpu arm64; ram 0x40100000 1M; ... }` |

`fnos NAME { ... }` is the same block as `#target NAME { ... }` (which still works) with an easier name; see `BARE.md` and `examples/kernel/`. The lists are printed by the compiler itself: `jexcmp -words` (one word per line: `kw`, `ty`, `fn` for the library names, `drt` for the `#` words), so a tool never has a list of its own that is out of date.

## Repository layout

```
Jexcmp/
├── README.md, README.th.md, LICENSE, VERSION, CHANGELOG.md
├── install.sh            download + check + install the latest release
├── bin/                  the compiler and assembler binaries (built by themselves)
│   ├── jexcmp              the compiler (Jex -> ARM64 ELF)
│   └── j2k_asm_j2k       the stand-alone assembler (.jasm -> ELF)
├── jcmp/                 the compiler's own source, in Jex
│   ├── jcmp.jex             entry point (main, command line)
│   ├── jc_base.j  jc_lex.j  jc_expr.j  jc_stmt.j   the four parts
│   ├── jc_asm.j            the assembler (a library)
│   └── jc_std.j            generated from std/ by gen_std.sh
├── std/                  the standard library (Jex): sys, mem, str, math, fs
├── examples/             small programs
├──                  language specification and guides
│   ├── syntax-design.md    the language specification (decisions are recorded here)
│   └── TUTORIAL.md  TUTORIAL.th.md  LANGUAGE.md  USAGE.md
├── j2k_asm.jex            command-line wrapper of the assembler
├── bootstrap.sh          rebuild the compiler with itself and compare
├── bootstrap-from-binary.sh   the short version of the same check
└── gen_std.sh            std/*.j -> jcmp/jc_std.j
```

---

## How it was built (bootstrapping)

The first assembler and compiler were hand-written in ARM64 assembly. The assembler was then
rewritten in Jex, then the compiler, in four parts. Today the compiler compiles itself:
`bootstrap.sh` starts from the committed `bin/jcmp`, builds three generations and checks that
the last two are byte-for-byte identical. The assembly versions are no longer part of this
repository.

---

## License

This project is **source-available** under its own license (version 1.2):

* **Programs you write in Jex and build with jexcmp are yours.** You may distribute them, sell them and use them commercially, without asking and without paying; no credit line is needed.
* **Every update of jexcmp 1.x is free of charge.** A new release never needs a new payment.
* You may read the compiler, run it, and study it. You may **not** modify it and redistribute it, redistribute the compiler or the library as such, or sell or offer the compiler itself as a product or a service. (A private copy may be changed for your own use if you never share it.)

See [LICENSE](../LICENSE) for the full terms (English + Thai summary).

## Author

**Jao** (C2k-studio) — Thailand. Contact for permission requests: the GitHub profile **C2k-studio**.
The project is developed by a single author; outside contributions are not accepted at this stage.
