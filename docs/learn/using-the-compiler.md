# Using the compiler (Part 7, chapter: the tool that turns your text into a program)

Every command on this page was run on 2026-12-23 with `jexcmp 1.2.49.12` and the output is what it printed.

## Teach

1. **Write a program.** Save this as `hello.jex`:
   ```jex
   #import <stdlib>
   i64 main() {
       String name = "Jex";
       jout << "hello, " << name << "\n";
       return 0;
   }
   ```
2. **Compile it and run it.** One file in, one executable out:
   ```sh
   jexcmp hello.jex -o hello
   ./hello
   ```
   ```
   hello, Jex
   ```
   Without `-o` the program is named like the source. The program is one static file (about 13 KB for this one): nothing else has to be installed to run it.
3. **Make a mistake and read the message.** Save `bad.jex` with the line `int n = "text";` in `main`:
   ```sh
   jexcmp bad.jex -o bad
   ```
   ```
   bad.jex:3:19: error: a text cannot be stored in an int
    3 |     i32 n = "text";
      |                   ^
     help: declare the variable as char^ or String
   1 error generated.
   ```
   The first line says **file:line:column**, the kind, and what is wrong; then the line with a mark under the place; then `help:` with the fix. Read to the end: the `help:` line is where the answer usually is.
4. **Turn on the checks while you test.** An index outside an array is not noticed by a normal build (it reads whatever is there: here it printed `0`). With `-d`:
   ```sh
   jexcmp -d bounds.jex -o bounds
   ./bounds
   ```
   ```
   runtime error: index out of bounds, array size is 2
   ```
   `-d` also reports memory blocks that were never freed when the program ends. Use it for every test run; leave it out for the version you give to people.
5. **Build for another machine.** The same source, three machines:
   ```sh
   jexcmp -target x64 hello.jex -o hello_x64        # Intel / AMD, Linux
   qemu-x86_64 ./hello_x64                          # run it here with the emulator
   ```
   `-target arm32` builds for 32-bit ARM. The compiler writes the machine code itself: there is no other tool to install.
6. **Look at what it made.** `jexcmp -emit-asm hello.s hello.jex -o hello` also writes the assembler text (3,023 lines for this program, most of it the runtime); `jexcmp -asm main hello.jex -o hello` prints only the function `main`.
7. **Count what it does.** `simucli stats ./hello` runs the program inside the simulator and says how many instructions it ran and what kinds: the number does not change from run to run, so it is the way to compare two versions of a program.

## Read

* **The compiler is one program** (`jexcmp`) that reads your `.jex` file (and the files it `#import`s) and writes the executable. It has no separate linker, assembler or C compiler behind it; chapter 8 of this course (the translator) shows the steps inside.
* **A normal build is small and fast; a debug build (`-d`) is safe.** Checks such as the bounds of arrays cost time, so they are a flag, not always on. The rule of this language is that a check you did not ask for must not change what the program does.
* **Messages are for people.** They give the place, the problem, and a fix in a `help:` line. A warning does not stop the build (`-st` makes warnings errors: use it in a project that must stay clean).
* **`-target` is the only thing that changes for another machine.** Your source stays the same; only code that talks to a particular system (`#if OS == "win"`) differs.
* **Useful flags:** `-o file` (the output), `-d` (checks and leak report), `-st` (warnings are errors), `-I dir` (where to look for imported files), `-emit-asm file` (keep the assembler text), `-l` (make a shared library), `-target x64|arm32`, `-help` (all of them), `--version`.

## Show

| You type | You see |
|---|---|
| `jexcmp hello.jex -o hello && ./hello` | `hello, Jex` |
| `jexcmp bad.jex -o bad` | `bad.jex:3:19: error: a text cannot be stored in an int` and the line with `^` |
| `jexcmp -d bounds.jex -o b && ./b` | `runtime error: index out of bounds, array size is 2` |
| `jexcmp -target x64 hello.jex -o h && qemu-x86_64 ./h` | `hello, Jex` (the same program for Intel) |
| `jexcmp --version` | `jexcmp 1.2.49.12 (Jex compiler, Linux ARM64)` |

**Try it:** change `"text"` in `bad.jex` to `3` and compile again: the program builds. Then change `a[5]` in `bounds.jex` to `a[1]` and run it with and without `-d`.
