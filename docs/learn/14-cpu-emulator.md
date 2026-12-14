# 14. A processor that is a program: fetch, decode, execute

An **emulator** is a program that behaves as a processor. It holds the registers in variables, the memory in an array, and repeats three steps for ever: **fetch** the word at the program counter, **decode** which instruction it is, **execute** it. Everything a real processor does is a more complicated version of this loop. Writing a small one is the shortest way to understand what a processor is.

## A processor of five instructions
```jex
#import <stdlib>

// a processor that is a program: 4 registers, 16-bit words, 5 instructions
// word = op (4 bits) | reg a (2 bits) | reg b (2 bits) | number (8 bits)
fnv main() {
    i64[] code = arr(16);
    code.push((1 << 12) | (0 << 10) | 10);        // LOAD  r0, 10
    code.push((1 << 12) | (1 << 10) | 0);         // LOAD  r1, 0
    code.push((2 << 12) | (1 << 10) | (0 << 8));  // ADD   r1, r0
    code.push((3 << 12) | (0 << 10) | 1);         // SUB   r0, 1
    code.push((4 << 12) | 2);                     // JNZ   2   (jump to word 2 while r0 is not 0)
    code.push(0);                                 // HALT
    i64[] r = arr(4);
    for i = 0 < 4; i++ { r.push(0); }
    i64 pc = 0;
    i64 steps = 0;
    while true {
        i64 w = code[pc];                          // fetch
        i64 op = (w >> 12) & 15;                   // decode
        i64 a = (w >> 10) & 3;
        i64 b = (w >> 8) & 3;
        i64 n = w & 255;
        pc += 1;
        steps += 1;
        if op == 0 { break; }                      // execute
        if op == 1 { r[a] = n; }
        if op == 2 { r[a] = r[a] + r[b]; }
        if op == 3 { r[a] = r[a] - n; }
        if op == 4 { if r[0] != 0 { pc = n; } }
    }
    jout << "r1 = " << r[1] << " after " << steps << " steps\n";
}
```
It adds 10 + 9 + ... + 1 and prints `r1 = 55 after 33 steps`. The word is cut into fields with shifts and masks (`>> 12`, `& 15`): that is what the decoder of a real processor does with wires. `pc` is the program counter; a jump is only `pc = n`.

## What a real processor adds
* **More instructions and a wider word** (ARM64: 32 bits, x86-64: 1 to 15 bytes; the second is much harder to decode).
* **Flags and status registers**, so a compare can steer a later jump.
* **Memory with addresses**, loads and stores, and a stack.
* **Levels and exceptions** ([lesson 13](13-interrupts.md)): the loop checks, between instructions, whether an interrupt is waiting.
* **Speed tricks** (pipeline, caches, guessing the next branch). An emulator needs none of them to be *correct*; they change only how fast.

## The cost, and the three ways to make it faster
The loop above spends about a dozen real instructions to do one emulated instruction. That is the price of an interpreter, and the language shows it: `steps` is counted.
1. **Interpreter** (this lesson): simple, slow, exact; good for tests and for learning ([simucli](12-registers-and-simulator.md) is one).
2. **Decode once**: turn each word into a small record (`op`, `a`, `b`, `n`) before running, so the shifts are not repeated.
3. **Translate** (a JIT): turn blocks of emulated code into real machine code and run it. Fastest, and the hardest to get right: lesson 15.

## Exercise
Add `STORE` and `LOAD` of memory (an array of 256 numbers), then write the program that fills the memory with the squares 1, 4, 9 ... and check the 10th.
