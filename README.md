<p align="center"><img src="docs/banner.svg" alt="Jex and Jexcmp" width="100%"></p>

# Jex & Jexcmp

> **A small systems language that talks straight to the CPU, and its compiler, written in itself.**

**Jex** is a systems language close to the machine, with the comforts of a modern one (strings, arrays, generics, `try`/`throw`, threads, `spawn` / `await`). **Jexcmp** is its native compiler: it reads `.jex` / `.j` files and writes the executable directly (its own assembler and file writers: no LLVM, no GCC, no `as`, no `ld`). It is **self-hosting**: the compiler is written in Jex and rebuilds itself, byte for byte. Targets: Linux ARM64, Linux ARM32, Linux x86-64, Windows x86-64.

## Learn

One place for every lesson. **279 lessons and chapters in English** (each also in Thai where the Thai column says so), every program in them compiles and runs:

| Hub | Lessons | What you learn |
|---|---|---|
| [Tutorial](docs/TUTORIAL.md) ([Thai](docs/TUTORIAL.th.md)) | 182 | the language from `Hello` to tasks, channels, targets, tests and two whole projects |
| [How a computer works](docs/learn/README.md) | 27 | from the bit to your own kernel: CPU, GPU, memory, interrupts, MMU, JIT, drivers |
| [The libraries](https://github.com/C2k-studio/Jexcmp-libs/tree/main/docs/learn) (Thai too) | 57 | one chapter for each part of the standard and the extra libraries: files, text, JSON, pictures, networks, the UI |
| [Simulating a CPU](https://github.com/C2k-studio/simu-cpu/tree/main/docs/learn) | 10 | look inside a running program with `simucli`; other CPUs; the translator |
| [Tools of cnf-pkg](https://github.com/C2k-studio/cnf-pkg/tree/main/docs/learn) | 3 | first steps, files, the shell `cmsh` |

The tutorial has 182 lessons today; 200 is the next mark.

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/C2k-studio/Jexcmp/main/install.sh | sh
jexcmp --version
```

Windows, ARM32, Termux and the other ways: [docs/install](docs/install/README.md).

## A first program

```sh
printf 'fnv main() { jout << "hello\n"; }\n' > hello.jex
jexcmp hello.jex -o hello && ./hello          # hello
```

A little more: a struct, a method, a task.

```jex
#import <stdlib>
#import <tasks>
struct Point {
    int x;
    int y;
    int sum(self) { return self.x + self.y; }
}
async int work(int n) { return n * n; }
fnv main() {
    Point p; p.x = 3; p.y = 4;
    Task<int> t = spawn work(p.sum());
    jout << await t << "\n";                        // 49
}
```

## What it can do
* **A compiler of its own:** self-hosting, one file in and one executable out (a static file of a few KB, no loader); `-j N` for many cores; shared libraries for C and Python.
* **Safe by default, raw when needed:** ownership checks, `try` / `throw`, bounds checks with `-d`; raw pointers, registers, `asm { }` and a program with no operating system (`#target bare`) when you ask for them.
* **Modern pieces:** generics, interfaces (`itf`, default methods, bounds), data enums, lambdas, threads, `spawn` / `await` / `chan<T>`, SIMD.
* **A library and tools:** the standard library in the compiler, more than 80 libraries ([Jexcmp-libs](https://github.com/C2k-studio/Jexcmp-libs)), a package manager and the tools of the system ([cnf-pkg](https://github.com/C2k-studio/cnf-pkg)), a simulator for ARM64, x86-64 and PC images (simucli).
* **Not yet:** a scheduler for `spawn` with small stacks (a task is a thread today), `arena { }`, a Windows / macOS native tool set, separate compilation, a debugger. The speed of x86-64 code is about 3 to 12 times slower than `gcc -O2` on loops (ARM64 is closer): see [LIMITS](docs/LIMITS.md).

## What's new

The newest first; the full list of every change (functions, files, tests, numbers) is in [CHANGELOG.md](CHANGELOG.md) and [docs/RELEASE_NOTES.md](docs/RELEASE_NOTES.md).

* **1.2.49.15** (2026-12-24): three bugs fixed (a `String` made in a loop head, a zero byte in a text literal is an error, `Result` take/unwrap no longer leak), the counting loop `for i = a < b; i++` everywhere, x86-64 multiplications in one instruction, the warning `-Wreserved-name`.
* **Next, 1.2.49.16 (in the repository, not released yet):** a RISC-V back end (`-target rv64`, runs in `qemu-riscv64` and in the simulator `simu-rv64`), `docs/TARGET_SUPPORT.md` (what is tested on each target), lessons 176 to 178 (targets, tests, a whole project).

## Syntax at a glance
| You write | It does |
|---|---|
| `int n = 3;` | a variable (the type comes first) |
| `if n == 3 { ... } else { ... }` | choose (no `( )`) |
| `for i = 0 < 3; i++ { }` | repeat for 0, 1, 2 |
| `fn sq(int a) => a * a;` | a function that is one expression |
| `struct Box { int w; fn area(self) => self.w * self.h; }` | a record with methods |
| `Result<int, Error>` and `x?` | a value or an error; `?` passes the error up |
| `defer f.close();` | run this when the function ends |
| `await spawn work(5)` | run on its own thread, wait for the result |

The whole table with every form: **[docs/SYNTAX.md](docs/SYNTAX.md)**. If you are an AI that comes to work here: read **[AGENTS.md](AGENTS.md)** first and search the documents before you write.

## The three doors
* **[Tutorial](docs/TUTORIAL.md)** (also in [Thai](docs/TUTORIAL.th.md)): 182 lessons, each with a program that compiles and runs. The newest: 173 tasks (`spawn` / `await`), 174 channels (`chan`), 175 names that are words of the language, 176 one program for many machines (`-target`), 177 tests, 178 and 179 two whole projects (word count, a ledger), 180 to 182 the web (`url`, `html`, a server and a client that test each other).
* **[Learn](docs/learn/README.md):** lessons from zero (what a computer is, the language, the machine, a kernel).
* **[Use](docs/use/README.md):** how to do each thing and the reference, in alphabetical order.
* **[Install](docs/install/README.md):** one page for each platform.

All the documents in four ways (by reader, by task, by topic, by language): [docs/README.md](docs/README.md). The long text of the old cover (why it exists, the layout, how it was built): [docs/ABOUT.md](docs/ABOUT.md).

## Help, contributing, license
* Questions and mistakes: [FAQ](docs/FAQ.md); to report a problem, open an issue on GitHub.
* To help: [CONTRIBUTING](docs/CONTRIBUTING.md) and [DEVELOPING](docs/DEVELOPING.md).
* License: see [LICENSE](LICENSE). Author: C2K studio.
