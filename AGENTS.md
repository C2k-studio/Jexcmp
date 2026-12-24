# For an AI that comes to work with Jex

Hello. You are an AI (a coding assistant, an agent, a model that reads this folder). This page tells you **where to search**
and **how to check what you write**. Do not guess the syntax of Jex: it is not C, not Rust, not Python. Search first, then write.

## 1. Search in this order

1. **[docs/SYNTAX.md](docs/SYNTAX.md)**: one table, every form of the language with what it means and a tiny example. Start here.
2. **[docs/CHEATSHEET.md](docs/CHEATSHEET.md)**: one whole program that uses the everyday forms. Copy its shapes.
3. **[docs/LANGUAGE.md](docs/LANGUAGE.md)**: every form with its rules (about 1700 lines; search it by the word you need, for example
   `Option`, `defer`, `spawn`, `itf`). Every code example in it compiles and runs.
4. **[docs/API.md](docs/API.md)**: the standard library by group (text, files, time, net, crypto, math ...), with the signature of
   each function. Search here before you write a helper: it may exist.
5. **[docs/COOKBOOK.md](docs/COOKBOOK.md)** (small solutions) and **[docs/TUTORIAL.md](docs/TUTORIAL.md)** (lessons from zero).
6. **[docs/FAQ.md](docs/FAQ.md)** and **[docs/GLOSSARY.md](docs/GLOSSARY.md)** for the words.
7. The libraries that are not in the standard library are named in the library index (`docs/HUB.md` of the development repository) (one line each).

## 2. The rules that differ from what you may expect

* A type comes **before** the name: `int n = 3;`, `String s = "hi";`, `int[] a = arr(4);`.
* `if`, `while` and `switch` take **no `( )`** around the test; the `{ }` are always written.
* `^` is a pointer (`Node^ p`), `@x` is the address of `x`, `p^` is what `p` points to. There is no `*` for pointers and no `->`.
* `for i in 0..n { }` runs 0 to n-1. `for i = 0 < n; i++ { }` is the counting loop.
* A `String` frees itself when its variable ends; you do not call `free` on it. Memory you take with `Mem::alloc` you free.
* Errors are values: `Result<T, Error>` and `Option<T>`; `x?` passes an error up. There is no hidden exception except `try / catch / throw`.
* `#import <name>` brings a library; `using name;` makes its names short. `#import <stdlib>` is the usual first line.
* Output: `jout << a << "\n";` (standard output), `jerr << ...` (standard error).
* The integer type `int` is 32 bits, `i64` is 64 bits. The compiler says so when you mix them without a cast.

## 3. Check what you write (never claim that it works before you run it)

```sh
jexcmp program.jex -o program      # compile; the messages say file:line:col and often a line that begins with "help:"
./program                          # run
jexcmp -help                       # the options
```

* **Read the compiler message to the end**: the `help:` line usually names the fix.
* One change, then compile and run again. Small steps.
* If a name or a form is not in the pages above, it may not exist: say so, do not invent it. Ask the person to decide
  anything about the **design of the language** (a new form, a new keyword); the design belongs to its owner.
* For a program that must run on another machine: `jexcmp -target x64 ...` (x86-64) and `-target arm32` build for those;
  `simucli program` runs a program inside the simulator and counts its instructions.

## 4. If you are asked to change this repository

* Compiler source: `jcmp/` (the entry `jcmp.jex`, the parts `jc_*.j`); the standard library: `std/*.j` (then run `./gen_std.sh`).
* After a compiler change: `./bootstrap.sh` must end with `BOOTSTRAP OK` (the compiler builds itself twice and the two results are equal).
* A new feature comes with tests and with a line in `CHANGELOG.md` (what was added or fixed, with the names of the commands, files and tests).
* Documents say what is **true now**: no promises, and every example must compile.
