# Calling Jex from other languages (shared libraries, `.so`)

A Jex file with `export` functions and no `main` becomes a shared library (`.so`) that a C program, a Java program (JNI) or Python
(`ctypes`) can load. Everything on this page was built and run on a phone (Linux ARM64) with Jexcmp 1.2.41.10 on 2026-12-01.

## 1. Write the library

```jex
// mylib: functions that C, Java and Python can call
export int add(int a, int b) { return a + b; }
export i64 add64(i64 a, i64 b) { return a + b; }
export double half(double x) { return x / 2.0; }
export float third(float x) { return x / 3.0; }
export int count_char(char^ s, char c) {
    int n = 0;
    int i = 0;
    while s[i] != 0 {
        if s[i] == c { n += 1; }
        i += 1;
    }
    return n;
}
export int sum_ints(int^ p, int n) {
    int t = 0;
    for i = 0 < n; i++ { t = t + p[i]; }
    return t;
}
export void scale_doubles(double^ p, int n, double k) {
    for i = 0 < n; i++ { p[i] = p[i] * k; }
}
export int fill_squares(int^ out, int n) {
    for i = 0 < n; i++ { out[i] = i * i; }
    return n;
}
```

Build it with `-l` (the name of a library usually starts with `lib`):

```
jexcmp mylib.jex -l -o libmy.so
```

## 2. What crosses the border

| Jex type | C type | Python (ctypes) | Java (JNI) |
|---|---|---|---|
| `int` (32 bits) | `int32_t` | `c_int32` | `int` |
| `i64` | `int64_t` | `c_int64` | `long` |
| `double` | `double` | `c_double` | `double` |
| `float` / `flt` | `float` | `c_float` | `float` |
| `char` | `char` | `c_char` | |
| `int^`, `double^`, `char^` | pointers | `POINTER(...)`, `c_char_p` | arrays need the JNI environment calls |
| `String`, arrays, structs | not yet | not yet | |

* The caller owns the buffers it passes; the library has its own globals and its own heap.
* At most 8 parameters for an exported function. Only the functions marked `export` are seen from outside.

## 3. From C: `dlopen`

Linking with `-lmy` does **not** work: the file has no symbol table for the linker (`ld.lld: error: undefined symbol: add`). Load it while
the program runs, with `dlopen`, which reads the part the loader uses:

```c
#include <stdio.h>
#include <dlfcn.h>
#include <stdint.h>
int main(void) {
    void *h = dlopen("./libmy.so", RTLD_NOW);
    if (!h) { printf("dlopen: %s\n", dlerror()); return 1; }
    int32_t (*add)(int32_t, int32_t) = dlsym(h, "add");
    int64_t (*add64)(int64_t, int64_t) = dlsym(h, "add64");
    double (*half)(double) = dlsym(h, "half");
    float (*third)(float) = dlsym(h, "third");
    int32_t (*count_char)(const char *, char) = dlsym(h, "count_char");
    int32_t (*sum_ints)(int32_t *, int32_t) = dlsym(h, "sum_ints");
    void (*scale_doubles)(double *, int32_t, double) = dlsym(h, "scale_doubles");
    int32_t (*fill_squares)(int32_t *, int32_t) = dlsym(h, "fill_squares");
    int32_t nums[5] = {1, 2, 3, 4, 5};
    double ds[3] = {1.0, 2.5, 4.0};
    int32_t sq[6] = {0};
    printf("add %d\n", add(2, -7));
    printf("add64 %lld\n", (long long)add64(5000000000LL, 1));
    printf("half %g\n", half(5.0));
    printf("third %.3f\n", third(1.0f));
    printf("count %d\n", count_char("banana", 'a'));
    printf("sum %d\n", sum_ints(nums, 5));
    scale_doubles(ds, 3, 2.0);
    printf("scaled %g %g %g\n", ds[0], ds[1], ds[2]);
    fill_squares(sq, 6);
    printf("squares %d %d %d\n", sq[0], sq[3], sq[5]);
    return 0;
}
```

```
clang main_dl.c -o main_dl -ldl && ./main_dl
```

Output:

```
add -5
add64 5000000001
half 2.5
third 0.333
count 3
sum 15
scaled 2 5 8
squares 0 9 25
```

## 4. From Python: `ctypes`

```python
import ctypes
from ctypes import c_int32 as i32, c_int64 as i64, c_double, c_float, c_char, c_char_p, POINTER
lib = ctypes.CDLL("./libmy.so")
def f(name, res, *args):
    fn = getattr(lib, name); fn.restype = res; fn.argtypes = list(args); return fn
add = f("add", i32, i32, i32); add64 = f("add64", i64, i64, i64)
half = f("half", c_double, c_double); third = f("third", c_float, c_float)
count_char = f("count_char", i32, c_char_p, c_char)
sum_ints = f("sum_ints", i32, POINTER(i32), i32)
scale = f("scale_doubles", None, POINTER(c_double), i32, c_double)
squares = f("fill_squares", i32, POINTER(i32), i32)
print("add", add(2, -7)); print("add64", add64(5000000000, 1))
print("half", half(5.0)); print("third", round(third(1.0), 3))
print("count", count_char(b"banana", b"a"))
nums = (i32 * 5)(1, 2, 3, 4, 5); print("sum", sum_ints(nums, 5))
ds = (c_double * 3)(1.0, 2.5, 4.0); scale(ds, 3, 2.0); print("scaled", ds[0], ds[1], ds[2])
sq = (i32 * 6)(); squares(sq, 6); print("squares", sq[0], sq[3], sq[5])
```

```
python3 -I lib_ctypes.py
```

The output is the same as the C program's, with `scaled 2.0 5.0 8.0`.

## 5. From Java: JNI

The name of the exported function is the JNI name of the Java method: `Java_<package>_<class>_<method>`, with the dots of the package
written as `_`. JNI passes the environment and the class first (two 64-bit values: `i64`).

```jex
export int Java_com_jaric_app_Core_add(i64 env, i64 cls, int a, int b) { return a + b; }
```

```java
package com.jaric.app;
public class Core {
    static { System.loadLibrary("jnimy"); }
    public static native int add(int a, int b);
    public static void main(String[] args) { System.out.println("add " + add(2, 3)); }
}
```

```
jexcmp jnimy.jex -l -o libjnimy.so
javac com/jaric/app/Core.java
java -Djava.library.path=$PWD -cp . com.jaric.app.Core          # prints: add 5
```

For an Android app that loads the library with `System.loadLibrary`, see [APP_PACKAGING.md](APP_PACKAGING.md).

## 6. Pitfalls

* **Sizes:** `int` is 32 bits, `i64` is 64 bits (until 1.2.30.0 `int` was 64 bits: an old example that uses `c_longlong` for `int` is wrong).
* **Strings:** pass a `char^` (a C string, `b"banana"` in Python). A `String` does not cross.
* **Memory:** never free in the caller what the library allocated, nor the other way round.

## See also

* [BUILDING.md](BUILDING.md) every way to build a program
* [LANGUAGE.md](LANGUAGE.md) "Shared libraries: `export` and `-l`"
* [SYSTEMS.md](SYSTEMS.md) pointers and the heap
