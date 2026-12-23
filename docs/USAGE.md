# Using Jexcmp

## Compile and run

```bash
bin/jcmp program.jex -o program      # source -> executable (one step)
./program
```

Requirements: Linux **ARM64** (a phone with Termux works). Nothing else: the assembler
and the ELF writer are inside the compiler.

### Command line

```
jexcmp input.jex [-o output] [-l] [-d] [-st] [-I dir] [--emit-asm file.jasm]
jexcmp input.jex output                    (the second name is the program; if it ends in .jasm only the assembler text is written)
```

| Option | Meaning |
|--------|---------|
| `-o file`          | write the ARM64 executable; without `-o` it is named like the source without `.jex` / `.j`, in the current folder (`jexcmp test.jex` makes `test`). `-o folder/` (or an existing folder) puts it there with that name: `jexcmp sub/test.jex -o sub/` makes `sub/test` |
| `--emit-asm file`  | also (or only) write the assembler text, to read what the compiler generated |
| `-color` / `-nocolor` | coloured messages (errors red, warnings yellow); the default is on when the messages go to a terminal |
| `-st`              | strict: every warning becomes an error |
| `-words`           | print the words of Jex (keywords, types, names that are built in, directives), one a line with a tag (`kw`, `ty`, `fn`, `drt`), for a tool such as a highlighter or the editor fcode to read |
| `-I dir`           | where `#import "name"` also looks (after the folder of the importing file) |
| `-version`, `-help` | print the version / a short list of the options (one or two dashes: `--version`; also `-v`, `-h`) |
| `-asm NAME`        | write the assembler text of the function NAME and the number of its instructions (`-asm all`: the whole program); `-show NAME` is the same |
| `-jh FILE [-o OUT]` | print the interface of a file (its declarations without the bodies), or write it as a `.jh` file with `-o`; `-api NAME` does it for a library |
| `-progress FILE`    | write the percent of the compile into FILE (`makej` shows it as a bar) |
| `-mc NAME`         | write the machine code of the function NAME (ARM64): the address, the word in hex (as the CPU reads it) and the assembler line, e.g. `400970  d65f03c0  ret` |
| `-show NAME`       | write the code of the function NAME as it is in the program (ARM64) and the number of its instructions, then stop (nothing else is written) |
| `-l`               | make a shared library (`.so`) instead of a program: the functions written with `export` in front are its entry points. See "Shared libraries" in LANGUAGE.md |
| `-dyn`             | make a *dynamic* executable: the loader of Android starts it with `libdl.so` and `libc.so`, so the program can load the libraries of the phone (`libvulkan.so`, `libEGL.so`, `libGLESv3.so` ...) with the library `<native>`. Tutorial lessons 61 to 66 |
| `-novec`           | do not use NEON vector loops (the result must be the same; use it to check a fault in the optimiser) |
| `-nofp`            | a kernel build: no FP / SIMD register at all; a float in the code is an error, vector loops are off, and the start code of a machine does not switch the unit on (a kernel must not touch the FP state of a task) |
| `-nopeep`          | switch off the small rewrites of the final assembler text (same use) |
| `-noir`            | skip the optimiser that works on the intermediate form (same use) |
| `-norot`           | do not move the test of a loop to the bottom (for looking for a fault) |
| `-target arm32`    | write a 32-bit ARM program (ELF32) instead of an ARM64 one; `-target arm64` is the default. See "32-bit ARM" below |
| `-nostd`           | the program is the language only: no runtime, no library (`#import` is an error; `jout`, `String`, `arr`, `try`, `throw` say that they need the standard library). The file can say the same with `#!nostd` or `#target bare` as its first lines. A program of 7 lines is under 1 KB; it ends with the exit code that `main` returns, and a division by zero or a function that ends without a result stops it with the code 254 / 252. See `docs/BARE.md` |
| `-target x64`      | (experimental) write a program for Linux on x86-64 (ELF64, no libc); it runs on a PC, or on `qemu-x86_64` / `simucli` on a phone. The code is plain (no register allocation yet) |
| `-d`               | debug build: array index checks. A bad index prints `runtime error: index out of bounds, array size is N` and the program exits with code 134 |

Exit code of `jexcmp`: 0 = success (warnings may have been printed), 1 = error.
The generated programs exit with the value returned by `main` (or `Sys::exit(n)`).

### 32-bit ARM (`-target arm32`)

```bash
jexcmp -target arm32 hello.jex -o hello32
./hello32          # runs on a 64-bit ARM Linux that runs 32-bit programs (an Android phone does)
```

`int` is still 64 bits (a pair of registers), so a program gives the same answer on both targets. Most of the language runs: functions,
loops, 64-bit arithmetic, `double` and `float`, `jout`, strings, dynamic arrays, structs, the heap, `try` / `catch` / `throw`, threads,
atomics, lambdas, function pointers, `defer`, `#multitask` loops, SIMD vectors (`f64x2`, `f32x4`, `i32x4` ... with NEON), files,
processes and the clock. Not yet (the compiler stops with the name of the function, or says so): `-d` (the checks of memory and bounds),
the `register { }` blocks and other machine-specific code (naked / abi functions, the `Cpu` atomics), `#pragma read`. This version has no register allocation, so the
programs are much slower than the ARM64 ones; `a * b + c` is not fused into one instruction as it is on ARM64, so the last bit of a
floating-point result can differ. The tests of the repository run with it (`tools/a32sweep.sh`).

### Assembler on its own

`bin/j2k_asm_j2k text.jasm output` turns assembler text into an executable
(the same assembler that is inside `jexcmp`).

## Rebuild the compiler with itself

```bash
./bootstrap.sh
```

Stage 0 is the committed `bin/jcmp`; it compiles `jcmp/jcmp.jex` into `jcmp1`, `jcmp1`
compiles it into `jcmp2`, `jcmp2` into `jcmp3`. Success means `jcmp2` and `jcmp3` are
byte-for-byte identical. The script then builds every test program with `jcmp3` and with the
old assembly compiler and checks that they behave the same.

```bash
./bootstrap-from-binary.sh          # the short check: stage1 == stage2 == bin/jcmp
cp _test_out/boot/jcmp3 bin/jcmp    # after a change that you want to keep as the new starting point
```

After editing `std/*.j` run `./gen_std.sh` first (it regenerates `jcmp/jc_std.j`).
The assembler binary is rebuilt with `bin/jcmp j2k_asm.jex -o bin/j2k_asm_j2k`.

The compiler is always rebuilt from the committed binary `bin/jcmp` (the very first compiler, written
in assembly, is not part of this repository).

## Examples

```bash
for e in hello fib shapes heap; do bin/jcmp examples/$e.jex -o /tmp/$e && /tmp/$e; done
```

## The standard library

`#import <stdlib>` puts the library in front of your program; `using stdlib` lets you call its functions without the prefix
(or only one module: `using stdlib::mem`, `str`, `sys`, `math`, `fs`). `jout`, `jin` and `jerr` need no import and no `using`; the rest of the library needs `#import <stdlib>` (or one part: `<files>`, `<data>`, `<number>` ...), and `using stdlib` is only for dropping the prefix. Its source is `std/*.j`.
See [LANGUAGE.md](LANGUAGE.md).

### Where the library lives, and `jexcmp -update`
The library is not inside the `jexcmp` file: it is the folder `Library/` (one file for each part: `net.j`, `text.j` ...; `jexcmp -showlib net` writes one), published and
installed together with the compiler. The compiler looks for it in the folder named in `JCMP_LIB`, then `Library` next to `jexcmp`, then `../Library/jexcmp` (or the old `../Library/jcmp`) and `../Library` next to it. The compiler and its library are a **pair**:
`Library/VERSION` must be the version of the compiler, or the compiler stops and tells you to install them again; when the folder is missing the compiler says so. `#import <net>` is a library of the language;
`#import "dir/file.jex"` is your own file.
`jexcmp -update` replaces the compiler and its library together with the latest release (`jexcmp -update 0.9.176` for a given one);
`install.sh` installs the library files with the compiler.

### Libraries that come with jexcmp, and libraries you download
`Library/` has what comes with the compiler: the standard library (`stdlib`), `math` (`vector`, `matrix`), `cpu`. `simd`, `quat`, `complex`, `stats`, `canvas` and `screen` (so `gfx`) are separate libraries in
[Jcmp-libs](https://github.com/C2k-studio/Jexcmp-libs): `jex install simd` puts one in `~/.j2k/Library`; the compiler says so when a program imports one that is missing.

### `jex` and `cgate`: separate tools
`jex` is the command of the language: `jex install NAME` fetches a library, `jex update` updates the libraries that are here (the compiler: `cnf update jexcmp`), `jex doctor` looks for problems. `cgate LINK` downloads a file (with a progress bar; options written for `curl` work). Both are tools of [cnf-pkg](https://github.com/C2k-studio/cnf-pkg) (a repository of its own, because the tools are useful without the compiler too); install them with
`curl -fsSL https://raw.githubusercontent.com/C2k-studio/cnf-pkg/main/install.sh | sh -s -- jex cgate`
(or without the names: the installer shows a menu). On a phone with the cmf app: `cnf install jex`. A library that `jex install NAME` puts in `~/.j2k/Library/NAME.j` is found by `#import <NAME>`.
The part of its work that is done by the library of the compiler is `Net::http.download(url, file, 1)` (HTTP over TCP, DNS by name) and `Net::dns.lookup(name)`.

### https
`Net::http.get(url)` and `Net::http.download(url, file, show)` speak **https://** too: TLS 1.3 written in Jex (see the library, struct `Crypto`). The server is checked: the chain of certificates, the name, the dates and a trusted root. The trusted
roots are read from the file named in `J2K_CA` (or `SSL_CERT_FILE`), else from the usual places (`$PREFIX/etc/tls/cert.pem`, `/etc/ssl/certs/ca-certificates.crt`, `/etc/ssl/cert.pem`, Android's `/system/etc/security/cacerts`). The cipher suites
offered are ChaCha20-Poly1305 and AES-128-GCM with X25519; servers that only know TLS 1.2 or older are not reached. This code is new and has not been audited.

### `-cache DIR` (experimental)
The cache is **on by default** for a program that is big enough to gain: the folder is `~/.j2k/cache` (it stays under `J2K_CACHE_MAX_MB`, default 512; the files that were not used for the longest time are deleted first). `J2K_CACHE=` (empty) or `-nocache` turns it off.
`J2K_CACHE=build/cache` in your shell (or `-cache build/cache` for one build; `-nocache` to refuse it; `jexcmp -clean build/cache` to empty it). `jexcmp prog.jex -cache build/cache` keeps the final code of every function in the folder `build/cache` and uses it the next time for the functions that did not change
(and for everything that they call); only the changed functions go through the optimiser and the register pass again. The program is the same, byte for byte, as without
`-cache`. The key of a function includes the version of the compiler and the options, so an old cache is never used by another compiler or other options. The folder can
be deleted at any time. This saves about a third of the time for big programs (the compiler itself: 11.7 s to 7.9 s); small programs do not need it.

## Should the documentation be a website?

Markdown files are shown nicely by GitHub, and `README.md` is the front page. A website
(GitHub Pages built from `docs/`) is worth doing later, when the language settles.

## Limits of the compiler

| What | Limit |
|------|-------|
| local variables in one function | 8,192 |
| global variables / functions | 16,384 each |
| struct types / enum types | 384 / 64 (the instances of a generic struct count; the type codes share one number space) |
| struct fields (all structs) / enum members (all enums) | 8,192 each; at most 2,048 members in one enum |
| `#define` names / imported files | 2,048 / 512 |
| parameters of a function / arguments of a call | 128 (a function used as a value, a lambda and an `export` function: 8) |
| array dimensions / pointer levels (`T^^`) | 3 / 2 |
| source file size | 512 KB per file, imports nested 15 deep |
| name length / a text literal | 63 characters / 8,000 characters |
| blocks inside each other | 63 and more (the C99 minimum is 63) |
| program size | 8 MB of generated assembler text |

A program that reaches a limit gets a clear `error: too many ...` message.


## The formatter: `jexcmp fmt`

    jexcmp fmt prog.jex lib.j        write the files back, formatted (a file that is formatted is not touched)
    jexcmp fmt -c prog.jex           only check: says "would change" and stops with 1 (for a test or a hook before a commit)
    jexcmp fmt -p prog.jex           print the formatted text

It changes **white space only**, never the meaning: line ends are `\n`, no space or tab at the end of a line, a tab at the start of a line is four spaces, at most one empty line in a row and none at the start of the file, one `\n` at the end. Doing it twice changes nothing. Re-indenting by the braces and breaking long lines come in later versions (they need decisions about the style).
