# 18. Drivers and devices: registers at addresses

A **device** (a serial port, a timer, a screen, a motor driver) is controlled through a few **registers**: numbers that sit at fixed *physical addresses*. Writing to one is not storing a value; it is **giving an order** to the hardware. Reading one is asking it a question. A **driver** is the code that knows the registers of one device and makes them easy to use.

## Registers are not memory
Three rules that ordinary variables do not have:
1. **Every access counts.** Reading a status register twice is two questions; writing twice is two orders. The compiler must never join, drop, repeat or reorder them. In Jex a variable placed `@ ADDRESS` is exactly that: *every read and every write in the text is one access, in that order* ([raw mode](../BARE.md), section 5).
2. **The width counts.** A 32-bit register must be read and written as 32 bits: the type of the variable (`int`, `char`, `i16`, `i64`) is the width of the access.
3. **Order against other memory counts.** Fill a buffer, *then* tell the device to read it: on a processor that reorders writes this needs a barrier (`barrier()` after `using stdlib::mem;`, [MEMORY](../MEMORY.md)).

## A driver for the serial port
The machine `virt` has a PL011 serial port at `0x09000000`: a data register (write a byte to send it) and a flag register at offset `0x18` (bit 5: the queue is full).
```jex
#target virt { entry 0x40000000; ram 0x40100000 1M; stack 64K; exit 0x09100000; }
#start kernel_main

// a driver for the serial port (PL011) of the machine `virt`: two registers of the device, at fixed addresses
int uart_data @ 0x09000000;         // write: send a byte;  read: receive one
int uart_flags @ 0x09000018;        // bit 5 = the transmit queue is full;  bit 4 = nothing received

void uart_put(int c) {
    while (uart_flags & 32) != 0 { }    // wait until the queue has room (read the register again every turn)
    uart_data = c;                      // one write = one byte sent
}

void uart_text(char^ s) {
    i64 i = 0;
    while s[i] != 0 {
        uart_put(s[i]);
        i += 1;
    }
}

fn kernel_main() {
    uart_text("driver says hello\n");
    return 0;
}
```
Run it on the empty machine of the simulator: `jexcmp prog.jex -o prog.elf` then `simucli boot prog.elf`; it prints `driver says hello`. The loop `while (uart_flags & 32) != 0 { }` is **polling**: ask again and again until the device is ready. It is the simplest driver, and the only one that needs no interrupts.

## Three ways to wait for a device
| Way | How | Costs |
|---|---|---|
| **Polling** | read the flag in a loop (above) | the processor does nothing else, and burns power while it waits |
| **Interrupt** | the device raises an interrupt when ready; a handler ([lesson 13](13-interrupts.md)) runs | a handler and a table; the processor can sleep (`Cpu::wait()`) |
| **DMA** | the device moves a whole block to or from memory by itself and interrupts at the end | the buffer must stay still, and the caches must be cleaned and invalidated (`Cache::clean`, [lesson 15](15-jit.md)) |

## The same pattern for any device
A motor driver board is the same kind of thing: a register that sets a **duty cycle** (PWM: how long of each period the pin is high) and another for the direction. The driver is a small function `motor_speed(int percent)` that writes one number. Which register, at which address, is written in the manual of the *board*, not in the language. (The language has no board table yet: see [the map of the modes](../TARGET.md).)

## Exercise
Add `uart_get()`: wait until bit 4 of the flag register (nothing received) is clear, then return the data register. Then write `uart_num(int n)` that prints a number in decimal using `uart_put`.
