# Building programs: every way

`jexcmp` writes the program itself: no linker, no C compiler. `jexc` and `jcmp` are other names of the same program. Checked with Jexcmp
1.2.41.10 on a phone (Linux ARM64) on 2026-12-01.

## The ways

| You want | Command | Notes |
|---|---|---|
| a program | `jexcmp app.jex -o app && ./app` | a static program: copy it to any Linux ARM64 machine and run it |
| find mistakes while running | `jexcmp app.jex -d -o app` | array bounds, memory never freed, freed twice |
| warnings stop the build | `jexcmp app.jex -st -o app` | |
| a program for 32-bit ARM | `jexcmp app.jex -target arm32 -o app32` | also runs on this phone; slower code than ARM64 (docs/PERFORMANCE.md) |
| a **shared library** (`.so`) | `jexcmp lib.jex -l -o libx.so` | `export` marks what is seen outside; C, Python, Java: [INTEROP.md](INTEROP.md) |
| use the phone's libraries (OpenGL, Vulkan) | `jexcmp app.jex -dyn -o app` | a dynamic program; the library `<native>` |
| no operating system (a kernel, a board) | `#target ...` in the file | [BARE.md](BARE.md) |
| see the machine code | `-asm main`, `-asm all`, `-mc main`, `-emit-asm file.jasm` | |
| build again faster | `-cache build/cache` (or `J2K_CACHE=dir`) | keeps the code of functions that did not change; `-clean dir` empties it |
| use more or fewer cores to compile | `-j 4`, `-j 1` | |
| files from another folder | `-I folder` | for `#import "name"` |

## Files and libraries

* `#import "other"` reads `other.jex` (or `.j`, `.jk`) next to your file. A folder: `#import "game.map"` is `game/map.jex`.
* `#import <stdlib>` the standard library (`jout`, `jin`, `jerr` need none).
* Other libraries: `jex lib install NAME`, then `#import <NAME>`; the list is in [LIBRARIES.md](LIBRARIES.md).

## A project with many files

The build tool `makej` (`ex install makej`) builds a project, shows a bar, and can make an Android app: `makej init`, `makej`, `makej apk`.
Android apps in detail: [APP_PACKAGING.md](APP_PACKAGING.md).

## Keeping code tidy and up to date

| Command | Does |
|---|---|
| `jexcmp fmt file.jex` | formats the white space (`-c` only checks, `-p` prints) |
| `jexcmp migrate file.jex` | renames old words (`cout` to `jout`) |
| `jexcmp -update` | gets the newest compiler and its library (`ex update` does it for the tools too) |
| `jexcmp -version`, `jexcmp -help` | the version, every option |

## When a build fails

The message says `file:line:column: error:` and often `help:` with the way to write it. A silent wrong result is the worst kind of bug: build
with `-d` first, and if two builds of the same program disagree (`-noir` switches the optimiser off), please report it with the program.
