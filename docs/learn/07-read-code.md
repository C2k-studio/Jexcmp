# 7. Reading code you did not write

To analyse a program is to answer four questions, in this order: **where does it start, what data does it keep, what does it do with that data, and what does it call.** You do not need to understand every line to answer them.

## The method
1. **Find the entry.** In Jex it is `main`. In a program with a `#target` it is the `#start` function (chapter 10). `grep -n "main" *.jex` finds it.
2. **List the data.** Look for `struct`, `enum` and the variables declared outside functions. The shape of the data is the shape of the program.
3. **Find the verbs.** List every function with its signature: `grep -n "^[a-zA-Z0-9_\[\]]* [a-z_]*(" file.jex`. The names that appear most in `main` are the main verbs.
4. **Follow one case by hand.** Pick one input, write the values of the variables on paper, and step through. This is the same as `jout << x << "\n";` in the middle of the code: print, run, read.
5. **Ask the compiler.** A function you do not trust: `jexcmp prog.jex -show name` shows its machine code; `-mc name` shows the address and the 32-bit word of every instruction (chapter 4). A tool that has no source: `drago disasm FILE` (`cnf install drago`) shows the ARM64 instructions of a program that is already built.
6. **Change one thing and predict.** Before you run the changed program, write down what you expect. A wrong prediction is the exact place where your picture of the code is wrong.

## Practice: one small program
```jex
i64 collatz(i64 n) {
    i64 steps = 0;
    while n != 1 {
        if n % 2 == 0 { n = n / 2; } else { n = 3 * n + 1; }
        steps += 1;
    }
    return steps;
}

fnv main() {
    for n = 1 < 8; n++ { jout << n << ": " << collatz(n) << " steps\n"; }
}
```
Entry: `main`. Data: one number `n` that changes. Verbs: `collatz`. By hand, `n = 3`: 3, 10, 5, 16, 8, 4, 2, 1 is 7 steps. Run it and see if your count is right.

## Reading the machine code of the same function
`jexcmp collatz.jex -show collatz` shows a loop. Find the three things every loop has: a **compare** (`cmp`) that ends it, a **branch back** (`b`) that repeats it, and the registers that hold `n` and `steps`. `n % 2` is not a division in the code: the compiler uses a cheaper way. How does it know `n` is even? (Look at the lowest bit: chapter 1.)

## Bigger programs
* Read the **tests** first: they are examples of use.
* Read the **public names** (`export`, the functions in `.jh` or the `-jh` interface: `jexcmp -jh file.jex -o out.jh` writes the declarations without the bodies).
* Make a drawing of who calls whom, with boxes and arrows, for the 5 most important functions. Do not draw all of them.

## Questions
1. Where is the entry of the biggest `.jex` file you have? What is the first thing it does?
2. In `collatz`, what is the largest number of steps for `n` below 8? Predict it, then run it.
3. Find in the machine code the instruction that adds 1 to `steps`.
