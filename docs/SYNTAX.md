# Syntax at a glance: what each form says and does

One line for each form. Every example below is in one program that is compiled and run by the tests
(`test/t882_syntax_table.jex`), so what you read here works. The long story of each form is in
[LANGUAGE.md](LANGUAGE.md); the same page as a program is [CHEATSHEET.md](CHEATSHEET.md).

| You write | It means | Example |
|---|---|---|
| `int n = 3;` | a variable with a type (`int`, `i64`, `double`, `bool`, `char`, `String` ...) | `double d = 2.5;` |
| `alias Name = Type;` | another name for a type | `alias Count = i64;` |
| `if c { } else { }` | choose (no `( )` around the test; the braces are needed) | `if n == 3 { jout << "three\n"; }` |
| `while c { }` | repeat while the test is true | `while k < 3 { k += 1; }` |
| `for i in 0..3 { }` | repeat for 0, 1, 2 (the end is left out) | `for i in 0..3 { jout << i; }` |
| `for i = 0 < 3; i++ { }` | the counting loop: start, limit, step | `for i = 0 < 3; i++ { }` |
| `switch x { A: ...; _: ...; }` | choose by value; `_` is "anything else" | `switch k { Kind::Plus: r = a + b; _: r = -1; }` |
| `fn f(int a) { return a; }` | a function whose type is worked out; `fnv` returns nothing | `fn add3(int a, int b = 10) { ... }` |
| `fn f(int a) => expr;` | a function that is one expression | `fn sq(int a) => a * a;` |
| `int b = 10` in a parameter | a default value: the caller may leave it out | `add3(1)` is `add3(1, 10, 100)` |
| `struct S { int x; fn m(self) { } }` | a record with methods (`self` is the value) | `b.area()` |
| `enum class K { A, B }` | names for a few values | `Kind::Plus` |
| `enum class E { C(double r), Empty; }` | an enum whose members carry values; `switch` takes them out | `Shape::Rect(2.0, 3.0)` |
| `itf I { int f(self); }` and `struct S impl I { }` | an interface: any struct that has the methods can be used through `I^` | `loud(@dog)` |
| `T f<T>(T a, T b)` | a generic function: one text, many types | `biggest<int>(3, 8)` |
| `Option<T>`, `Result<T, Error>` | "maybe a value" and "a value or an error" | `Result<int, Error>::Ok(1)` |
| `expr?` | on an error, return it from this function at once | `int x = parse(a)?;` |
| `defer stmt;` | run this when the function ends, whatever way it ends | `defer f.close();` |
| `int(int, int)^ f = fn(int a, int b) { ... };` | a function value (lambda) and a pointer to a function | `plus(2, 3)` |
| `@x` and `p^` | the address of `x`; what the pointer `p` points to | `loud(@dog)`, `x^.volume()` |
| `T[] a = arr(4);` | an array that grows (`push`, `len`, `a[i]`) | `a.push(10);` |
| `async` / `spawn f(x)` / `await t` | start a function on its own thread, wait for its result | `await spawn fetch(5)` |
| `chan<int> c(2);` | a queue between threads (`send`, `recv`, `close`) | `jobs.send(7).wait();` |
| `#import <name>` | use a library; `using name;` makes its names short | `#import <stdlib>` |
| `jout << x << "\n";` | write to the screen | `jout << sp << "\n";` |

## Reading the table

* A **type** comes before the name: `int n`, not `n: int`.
* **No `( )`** around the test of `if`, `while` and `switch`; the `{ }` are always needed.
* `^` is a pointer (`Speaker^`), `@` takes an address, `[]` after a type is a growing array.
* `;` ends a statement. A line `// ...` is a note for people.

## Where to go next

[LANGUAGE.md](LANGUAGE.md) (every form, with its rules) · [CHEATSHEET.md](CHEATSHEET.md) (one program) ·
[COOKBOOK.md](COOKBOOK.md) (small solutions) · [TUTORIAL.md](TUTORIAL.md) (lessons from zero).
