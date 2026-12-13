// common/uart.j -- the serial port of the `virt` machine, used by both kernels (raw/ and target/).
// Only the registers of the device are used here: no global variable with a start value, no string literal, so it works with no start code at all.
char uart_dr @ 0x09000000;          // data register: write a byte to print it
char uart_fr @ 0x09000018;          // flags: bit 4 = nothing to read   (a name at an address: one load / store each time it is read or written)

fnv uart_put(i64 c) { uart_dr = (char)c; }

fnv uart_nl() { uart_put(10); }

// a number in decimal (no sign handling: kernels print counters and addresses)
fnv uart_dec(i64 n) {
    char digits[24];
    i64 k = 0;
    if n == 0 { uart_put(48); return; }
    while n > 0 { digits[k] = (char)(48 + n % 10); n = n / 10; k += 1; }
    while k > 0 { k -= 1; uart_put(digits[k]); }
}

// a number in hexadecimal with 0x in front
fnv uart_hex(i64 n) {
    uart_put(48); uart_put(120);
    i64 shift = 60;
    bool started = false;
    while shift >= 0 {
        i64 d = (n >> shift) & 15;
        if d != 0 || started || shift == 0 {
            started = true;
            if d < 10 { uart_put(48 + d); } else { uart_put(87 + d); }
        }
        shift -= 4;
    }
}

// a text that is written as bytes in a table (no string literal: a literal lives in the global area, which the raw kernel has not set up)
fnv uart_bytes(char^ p, i64 n) {
    i64 i = 0;
    while i < n { uart_put(p[i]); i += 1; }
}
