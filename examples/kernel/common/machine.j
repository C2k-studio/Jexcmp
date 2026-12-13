// common/machine.j -- what a kernel does with the machine itself: the exit device, the system counter, the wait.
char exit_dev @ 0x09100000;         // write the exit code here and the (emulated) machine stops

fnv machine_exit(i64 code) { exit_dev = (char)code; }

// the system counter: ticks since boot (the instruction `mrs x0, cntvct_el0`)
i64 machine_ticks() { return Cpu::counter(); }

// the CPU waits for an event or an interrupt (nothing else to do)
fnv machine_halt() { while true { Cpu::wait(); } }
