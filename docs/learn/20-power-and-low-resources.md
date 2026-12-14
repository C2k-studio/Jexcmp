# 20. Power and low resources

A phone, a board in a toy car and a server share one rule: **the energy used is the work done plus the cost of being awake**, and memory that is not there cannot be used. A language that is "small, fast, close to the machine" earns its place here, because it shows these costs instead of hiding them.

## Four places where energy goes
1. **Work.** Fewer instructions, fewer cache misses, fewer bytes moved. A faster program is almost always a cheaper one.
2. **Waking up.** A processor that sleeps (`Cpu::wait()`, the instruction `wfi`) uses very little; every wake-up has a fixed cost. Many small wake-ups cost more than one large one.
3. **Waiting by polling.** The loop of [lesson 18](18-drivers.md) keeps the core awake. An interrupt ([lesson 13](13-interrupts.md)) lets it sleep until the device is ready.
4. **Devices left on.** The screen, the radio, the GPU: the biggest items on a phone, and software can only switch them off.

## A model you can run
```jex
#import <stdlib>

// a model of energy: waking the processor costs 50 units, each item of work costs 1.
// the same 1000 items, handled one at a time or in batches
i64 energy(i64 items, i64 batch) {
    i64 wakes = (items + batch - 1) / batch;       // one wake-up per batch
    return wakes * 50 + items;
}

fnv main() {
    jout << "one at a time: " << energy(1000, 1) << " units\n";
    jout << "batches of 100: " << energy(1000, 100) << " units\n";
    jout << "batches of 1000: " << energy(1000, 1000) << " units\n";
}
```
The same 1000 items cost 51000 units one at a time and 1500 in batches of 100: the work is the same, the wake-ups are not. (The numbers are a model, not a measurement.) The rule: **collect work, do it in one go, then sleep.**

## Memory when there is little
* **Ask once.** A stock of equal places made at the start (`pool<T> p(n);`, [LANGUAGE](../LANGUAGE.md)) never asks the system again and never fragments; its size is a number you chose.
* **Know the size.** In `-nostd` or in [raw mode](../BARE.md) the program is under a kilobyte and has no heap unless you ask for one: `ram` and `stack` in the `#target` block are the whole budget ([TARGET](../TARGET.md)).
* **Small types.** An array of `char` is a quarter of an array of `int`; a table of 1000 numbers of 8 bits is 1 KB.
* **Do not keep what you can compute** (and do not compute what you can keep): the trade is always time against memory.

## Measure, do not guess
* Time: `Cpu::counter()` and `Cpu::frequency()` ([lesson 12](12-registers-and-simulator.md)).
* Instructions: `simucli stats PROGRAM` counts the kinds of instruction a program ran.
* Memory: the compiler's `-d` mode finds leaks; `ex` and the system tools show the size of a running program.
* Energy on a phone: many Android phones show the battery current in `/sys/class/power_supply/battery/current_now` (the name and unit differ by phone; read it a few times, with the screen off, before and after).

## Exercise
Take a program of yours that checks something in a loop with a pause. Change it to do the work once every second instead of every 50 milliseconds, and measure the difference with the battery file or with the model above.
