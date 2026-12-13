# `using`: short names for what you use

A name in Jex has its **place**: `Math::sqrt`, `Fs::read_text`, `Kind::Plus`. `using` lets you write the short name (`sqrt`, `read_text`, `Plus`). It is only a short way to write: the program is the same.

## The forms
| you write | you get | when to use it |
|---|---|---|
| `using stdlib;` | the names of all the modules of the standard library without the prefix | a short script |
| `using stdlib::str;` (also `::mem`, `::math`, `::cpu`) | the names of one group only | a bigger program: the group says what you use |
| `using cpu::thread;` `using cpu::mutex;` | one part of a library you imported (`#import <cpu>`) | threads and locks |
| `using enum Kind;` | the members of an enum: `Plus` for `Kind::Plus` | a `switch` on an enum |
| `using Util;` | the `static` functions of a struct: `twice(21)` for `Util::twice(21)` | a struct that is a bag of functions |
| `using Math, stdlib;` | the same as `using Math; using stdlib;` | several at once |

`jout`, `jin`, `jerr`, `nl`, text (`String`), arrays (`arr`, `push`) and `stg(x)` need **no import and no `using`**.

## A program you can run
```jex
#import <stdlib>
using stdlib::str;
using stdlib::math;
enum class Kind { Plus, Minus };
using enum Kind;
struct Util { static int twice(int x) { return x * 2; } }
using Util;
int main() {
    Kind k = Plus;
    jout << twice(21) << " " << sqrt(16.0) << " " << (k == Plus) << "\n";
    return 0;
}
```
It prints `42 4.000000 true`.

## Rules to keep
1. **Take the smallest group.** `using stdlib::math;` is better than `using stdlib;`: a reader of a long file sees where `sqrt` comes from, and two groups with the same name do not meet.
2. **Two names that are the same** (`write` is in `Sys` and in `Fs`) are an error when you use the short name: write the prefix (`Fs::write`) for one of them.
3. **`using` is for the use, not for the library.** A library never writes `using` for its users: the person who imports it chooses the short names.
4. **A library that wants short names for its parts** gives its groups a name (`using kall::mem;`, `using stdlib::str;`): one name for one job, listed in its README.

## See also
`docs/LANGUAGE.md` (the language), `docs/LIBRARY-STANDARD.md` (how a library names its groups), lesson [learn 05](learn/05-code-structure.md) (how a project is laid out).
