# 11. Files and system calls: how a program asks the kernel

A program cannot touch the disk, the network or other programs. It **asks the kernel**, with a *system call*: it puts a number and some arguments in the registers and executes one instruction (`svc` on ARM64, `syscall` on x86-64); the processor jumps into the kernel, the kernel does the work and the answer comes back in a register. A number below zero is an error.

In Jex you never write the number: `Sys::open`, `Sys::read` ... are the calls by name, and the flags and the errors are words (`OPEN_WRITE`, `ERR_NOENT`). The numbers belong to one machine (`read` is 63 on ARM64 Linux and 0 on x86-64 Linux) and are in one file of the library, the table of the target. Every word is explained in the [glossary](../GLOSSARY.md).

## A file: open, write, read, close
```jex
#import <stdlib>

// write a file, read it back, and say what each call gave
fnv main() {
    i64 fd = Sys::open("note.txt", OPEN_WRITE | OPEN_CREATE | OPEN_TRUNC, MODE_FILE);
    jout << "open for writing gave " << fd << "\n";
    Sys::write(fd, "hello, kernel\n".c(), 14);
    Sys::close(fd);

    i64 rd = Sys::open("note.txt", OPEN_READ, 0);
    char buf[32];
    i64 n = Sys::read(rd, @buf, 31);
    buf[n] = 0;
    jout << "read " << n << " bytes: " << buf;
    Sys::close(rd);

    i64 missing = Sys::open("there-is-no-such-file", OPEN_READ, 0);
    if missing == ERR_NOENT { jout << "no such file: " << Error::reason(missing) << "\n"; }
    Sys::unlink("note.txt");
}
```
Output:
```
open for writing gave 3
read 14 bytes: hello, kernel
no such file: there is no file or folder with this name
```
* The first free file number is 3: the numbers 0, 1, 2 are the keyboard, the screen and the screen for errors, that every program has. A file number is a *handle*: a small number that means "the file that the kernel opened for me".
* `OPEN_WRITE | OPEN_CREATE | OPEN_TRUNC` is three bits added with `|`: write, make the file if it is not there, throw away what was in it. `MODE_FILE` is the rights of the new file.
* A call that fails gives a negative number: `ERR_NOENT` is -2. `Error::reason(n)` says it in words.

## Another process, a pipe and a signal
```jex
#import <stdlib>

// a child process, a pipe between the two, and a signal
fnv main() {
    i32 fds[2];
    Sys::pipe(@fds);
    i64 pid = Sys::fork();
    if pid == 0 {                                       // the child: it writes into the pipe and ends with the code 7
        Sys::write(fds[1], "from the child".c(), 14);
        Sys::exit(7);
    }
    char buf[32];
    i64 n = Sys::read(fds[0], @buf, 31);                // the parent: it waits for what the child wrote
    buf[n] = 0;
    i64 state = 0;
    Sys::wait(pid, @state);
    jout << buf << ", the child ended with the code " << ((state >> 8) & 255) << "\n";

    i64 sleeper = Sys::fork();
    if sleeper == 0 { Sys::sleep_ms(10000); Sys::exit(0); }
    Sys::kill(sleeper, SIG_TERM);                       // a signal: please end
    Sys::wait(sleeper, @state);
    jout << "the sleeper was ended by the signal " << (state & 127) << " (SIG_TERM is " << SIG_TERM << ")\n";
}
```
Output:
```
from the child, the child ended with the code 7
the sleeper was ended by the signal 15 (SIG_TERM is 15)
```
* `Sys::fork()` makes a copy of the running program: it gives 0 in the copy (the child) and the number of the child in the original (the parent). Both go on from the same line.
* `Sys::pipe` gives two file numbers: what is written into the second comes out of the first. This is how the shell joins two programs with `|`.
* `Sys::wait` waits for the child to end; the exit code is in the second byte of the state, the signal that ended it (if any) in the low bits.

## Questions
1. What would `Sys::read(rd, @buf, 31)` give when the file is empty?
2. Why does the parent call `Sys::wait`? (Look up *zombie process*.)
3. Change `SIG_TERM` to `SIG_KILL`: what is the number of the signal that you see?
