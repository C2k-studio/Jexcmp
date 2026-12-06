# Glossary of the system layer: `Sys::name`

Two kinds of names live behind `Sys::`:

1. **Calls of the operating system** (`Sys::open`, `Sys::tty_get` ...): one named function for each call, so that nobody writes the number of a system call. The numbers belong to one machine (Linux ARM64 today) and are written only in `std/sys.j`; a port changes that file and not the programs. A result below zero is an error: `Error::reason(n)` says it in words.
2. **System registers of ARM64** (`Sys::cntvct_el0`, `Sys::vbar_el1` ...): the registers of the processor itself, read and written by name (`i64 t = Sys::cntvct_el0;`). Most of them are for kernels.

The names are short and say what the thing is for. The second column is the plain meaning; the third is the name that a Unix programmer knows (for searching a book).

## 1. Calls of the operating system

### Files and folders
| name | plain meaning | known as |
|---|---|---|
| `open(path, flags, mode)` | open a file (flags say read, write, create ...) | open |
| `open_read` `open_write` `open_append` `open_dir` | the four common ways to open | open |
| `close(fd)` | give the file back | close |
| `read(fd, buf, n)` `write(fd, buf, n)` | take bytes from / put bytes into a file | read, write |
| `read_at(fd, buf, n, where)` `write_at(...)` | the same at a place of the file, without moving the place | pread, pwrite |
| `lseek(fd, where, how)` | move the place in the file | lseek |
| `stat(path, buf)` `fstat(fd, buf)` | size, kind and times of a file | stat, fstat |
| `rename` `unlink` `mkdir` `rmdir` `chmod` | rename, delete, make a folder, remove a folder, change the rights | rename, unlink ... |
| `symlink(target, name)` | a name that leads to another name | symlink |
| `link(from, to)` | a second name of the same file (some systems do not allow it) | link |
| `readlink(path, buf, n)` | where a symlink leads | readlink |
| `disk_info(path, buf)` | block size, blocks, free blocks of the disk | statfs |
| `getdents(fd, buf, n)` `getcwd` `chdir` | read a folder, say or change the folder you are in | getdents ... |
| `access(path)` | is it there | access |
| `pipe(fds)` | two ends: what goes into one comes out of the other | pipe |
| `dup2(old, new)` `dup_to(old, new, flags)` | a second file number for the same file | dup2, dup3 |
| `nonblock(fd)` | a read that finds nothing says "try again" instead of waiting | fcntl O_NONBLOCK |

### The terminal (`tty`) and the pseudo terminal (`pty`)
| name | plain meaning | known as |
|---|---|---|
| `isatty(fd)` | is this a terminal | isatty |
| `window_size(fd, buf)` | rows and columns of the window | TIOCGWINSZ |
| `tty_resize(fd, buf)` | tell a terminal its new size (the program in it gets the signal) | TIOCSWINSZ |
| `tty_get(fd, buf)` `tty_set(fd, buf)` | the mode of the terminal (raw or by line, echo on or off): read it, set it | tcgetattr, tcsetattr |
| `tty_claim(fd)` | make this terminal the one of the session | TIOCSCTTY |
| `pty_open()` | make a pseudo terminal: you hold the master side | open /dev/ptmx |
| `pty_unlock(master)` `pty_num(master, @n)` | let the other side be opened; its number (/dev/pts/N) | TIOCSPTLCK, TIOCGPTN |
| `ioctl(fd, request, arg)` | any other request to a device (the named ones above come first) | ioctl |

### Processes and signals
| name | plain meaning | known as |
|---|---|---|
| `fork()` `execve(path, argv, envp)` `exit(code)` | a copy of this process; replace it by another program; end | fork, execve, exit |
| `wait(pid, @status)` `try_wait(pid, @status)` | wait for a child to end / look without waiting (0: still running) | wait4 |
| `detach()` | a new session of its own: no terminal, a group of its own | setsid |
| `getpid` `gettid` `parent_id` `user_id` `group_id` | who am I, my thread, who started me, my user, my group | getpid ... |
| `kill(pid, signal)` | send a signal to one process (never to a group: the next one) | kill |
| `kill_group(group, signal)` | send a signal to every process of a group (group 0 and 1 are refused) | kill with a negative number |
| `on_signal(signal, action, old)` | say what happens when a signal comes | sigaction |
| `sleep_ms(ms)` `nanosleep(ts)` `yield()` | wait a while, give the turn to another | nanosleep, sched_yield |
| `ppoll(fds, n, ts)` | wait until one of several files is ready or the time is up | ppoll |
| `futex(addr, op, val)` | the lock of the kernel under threads | futex |
| `clock_gettime(which, ts)` `random(buf, n)` | the clock; random bytes | clock_gettime, getrandom |

### Memory
| name | plain meaning | known as |
|---|---|---|
| `mmap(n)` | n bytes of fresh memory (null when the system says no) | mmap |
| `map(n, prot, flags, fd, where)` | the same with a choice: a file in memory, shared memory | mmap |
| `munmap(p, n)` `mprotect(p, n, prot)` | give it back; change who may read, write, run | munmap, mprotect |

### The network
| name | plain meaning | known as |
|---|---|---|
| `socket_tcp()` `socket_udp()` `socket_local()` | an end of a conversation: over the net with a connection, over the net by letters, inside this machine | socket |
| `socketpair(fds)` | two ends already joined | socketpair |
| `bind` `listen` `accept` `connect` | wait for visitors at an address; take one; go to an address | same names |
| `sendto(...)` `recvfrom(...)` | send / receive with an address on every message | same names |
| `shutdown(fd, how)` | say that you send (or take) no more | shutdown |
| `setsockopt` `getsockopt` `set_receive_timeout` | a setting of a socket: put, read, a time limit for reading | same names |
| `getsockname` | the address of this end | getsockname |

### For the program itself
| name | plain meaning |
|---|---|
| `panic(msg)` `assert(ok, msg)` | a bug in the program: say it and stop (exit code 134) |
| `argc()` `arg(i)` | the words after the name of the program |
| `call(number, ...)` | **only** for a system call that `Sys` has no name for yet. It is the one place where a number may be written; the compiler warns about `syscall(...)` for the same reason |

Rule for all of them: a bad argument (a null buffer, a negative size) is refused with an error without calling the system.

## 2. System registers of ARM64 (`Sys::name`)

A system register is a place inside the processor. `Sys::name` reads it, `Sys::name = value;` writes it. A program that is not a kernel can read only some of them; the others stop the program (the signal SIGILL, exit code 132). This table was checked on a phone with Linux:

### A program may read these
| name | what it holds, in plain words |
|---|---|
| `cntvct_el0` | the ticks counted since the machine started: the fine clock (divide by `cntfrq_el0`) |
| `cntfrq_el0` | how many ticks make a second (the speed of that counter) |
| `tpidr_el0` | one number for each thread, free for the program to use (the "thread pointer") |
| `nzcv` | the four flags of the last comparison: negative, zero, carry, overflow (bits 31 to 28) |
| `fpcr` `fpsr` | decimal-number settings (rounding, what stops the program) and the flags it leaves (overflow, invalid ...) |
| `midr_el1` | which processor this is: the maker, the model, the revision |
| `mpidr_el1` | which core of the processor is running this |
| `id_aa64pfr0_el1` | what the processor has: decimal numbers, vector instructions, the levels of privilege |
| `id_aa64isar0_el1` | which instruction groups exist: cryptography, atomic instructions, checksums ... |
| `id_aa64mmfr0_el1` | how memory works: how many address bits, which page sizes |

### Kernels only (a program that reads them stops)
| name | what it holds, in plain words |
|---|---|
| `currentel` | the level of privilege now (0 program, 1 kernel, 2 hypervisor) |
| `daif` `daifset` `daifclr` | the four switches that hold back interrupts (Debug, SError, IRQ, FIQ): read; set a switch; clear a switch |
| `sctlr_el1` | the main control: memory translation on or off, the caches, the checks of alignment |
| `actlr_el1` | extra controls of the maker of the processor |
| `cpacr_el1` | may programs use decimal numbers and vector instructions |
| `ttbr0_el1` `ttbr1_el1` | where the page table is: for the low addresses (programs) and the high ones (the kernel) |
| `tcr_el1` | how the page table is read: the size of a page, how many address bits |
| `mair_el1` | the kinds of memory (normal, device, not cached) the table can name |
| `vbar_el1` | where the table of handlers starts: what to run for a fault, an interrupt, a system call |
| `esr_el1` | why the last exception happened (a code and some detail) |
| `far_el1` | the address that was wrong when a memory fault happened |
| `elr_el1` `spsr_el1` | where to go back to after the exception, and the state to go back with |
| `sp_el0` | the stack pointer of the program while the kernel runs |
| `tpidr_el1` `tpidrro_el0` | a number for the kernel's use; a number the kernel gives and the program may only read |
| `cntpct_el0` | the physical counter (a program may not read it here; use `cntvct_el0`) |
| `cntkctl_el1` | who may read the counters and timers |
| `cntp_tval_el0` `cntp_ctl_el0` | the physical timer: how long until it rings, and its switches |
| `cntv_tval_el0` `cntv_ctl_el0` | the same for the virtual timer (the one that a guest sees) |

For a general register that this list does not have, the form is `s3_0_c12_c0_0` (the five numbers of the register).

## 3. The words of the table (OPEN_*, MODE_*, SEEK_*, SIG_*, ERR_*, TTY_*, MEM_*, NET_*, SYS_*)

A program writes the **word**, never the number: `Sys::open(path, OPEN_WRITE | OPEN_CREATE | OPEN_TRUNC, MODE_FILE)`, `Sys::kill(pid, SIG_TERM)`. The numbers are in one file of the target, `std/sys_linux_arm64.j` (read in front of every program); a port to another machine is another file with the same words (`sys_linux_x64.j` ...). The values here are those of Linux on ARM64.

| word | value | plain meaning |
|---|---|---|
| `OPEN_READ` `OPEN_WRITE` `OPEN_RDWR` | 0 1 2 | open to read / to write / both |
| `OPEN_CREATE` | 64 | make the file when it is not there |
| `OPEN_EXCL` | 128 | with CREATE: fail when it is there already |
| `OPEN_TRUNC` | 512 | throw away what is in it |
| `OPEN_APPEND` | 1024 | every write goes to the end |
| `OPEN_NONBLOCK` | 2048 | a read that finds nothing does not wait |
| `OPEN_NOCTTY` | 256 | do not take this terminal as the one of the session |
| `OPEN_DIR` `OPEN_PATH` `OPEN_CLOEXEC` | 16384 2097152 524288 | must be a folder; only the name (also what cannot be read); close it when a new program starts |
| `MODE_FILE` `MODE_DIR` `MODE_PRIVATE` `MODE_PROGRAM` | 420 493 384 493 | the rights of a new file (rw-r--r--), folder (rwxr-xr-x), private file (rw-------), program (rwxr-xr-x) |
| `STAT_MODE_AT` | 16 (ARM64), 24 (x86-64) | the byte of the answer of `stat` where the type and the rights of a file are (a 32-bit number); the layout of that answer differs between machines |
| `SEEK_START` `SEEK_HERE` `SEEK_END` | 0 1 2 | count the place from the start / from where you are / from the end |
| `FD_HERE` | -100 | a name is counted from the folder you are in |
| `WAIT_NOW` | 1 | look at a child without waiting for it |
| `SIG_HUP` `SIG_INT` `SIG_QUIT` | 1 2 3 | the line was cut; Ctrl-C; quit |
| `SIG_KILL` `SIG_TERM` | 9 15 | end at once (cannot be refused); please end |
| `SIG_USR1` `SIG_USR2` `SIG_PIPE` `SIG_ALARM` | 10 12 13 14 | for the program's own use; nobody reads the pipe; a timer rang |
| `SIG_CHILD` `SIG_CONT` `SIG_STOP` `SIG_WINCH` | 17 18 19 28 | a child ended; go on; stop; the window changed its size |
| `ERR_PERM` `ERR_NOENT` `ERR_NOPROC` `ERR_INTR` `ERR_IO` | -1 -2 -3 -4 -5 | not allowed; no such file; no such process; interrupted; input/output error |
| `ERR_BADF` `ERR_NOCHILD` `ERR_AGAIN` `ERR_NOMEM` | -9 -10 -11 -12 | a bad file number; no child; try again; no memory |
| `ERR_ACCESS` `ERR_FAULT` `ERR_EXIST` | -13 -14 -17 | no right; a bad address; it is there already |
| `ERR_NOTDIR` `ERR_ISDIR` `ERR_INVAL` `ERR_NOTTY` | -20 -21 -22 -25 | not a folder; is a folder; a bad argument; not a terminal |
| `TTY_GET` `TTY_SET` `TTY_CLAIM` `TTY_SIZE` `TTY_RESIZE` | 21505 21506 21518 21523 21524 | requests of a terminal: read its mode, set it, make it the one of the session, ask its size, tell it a new size |
| `PTY_UNLOCK` `PTY_NUM` | | requests of a pseudo terminal: unlock the slave, ask its number |
| `MEM_READ` `MEM_WRITE` `MEM_RUN` | 1 2 4 | who may read, write, run the memory |
| `MEM_SHARED` `MEM_COPY` `MEM_ANON` `MEM_LAZY` | 1 2 32 16384 | shared with the file; a private copy; no file (fresh memory); not counted until it is used |
| `NET_LOCAL` `NET_IP` | 1 2 | a socket inside this machine; over the network (IPv4) |
| `NET_STREAM` `NET_DGRAM` | 1 2 | with a connection (TCP); letters (UDP) |
| `NET_SOCKET` `NET_RCVTIME` `NET_STOP_SEND` | 1 20 1 | the settings of a socket; the time limit of reading; stop sending |
| `NET_IF_NAME` `NET_IF_FLAGS` `NET_IF_ADDR` `NET_IF_MASK` `NET_IF_MTU` `NET_IF_MAC` | | questions to a network interface: its name, flags, address, mask, biggest packet, hardware address |
| `SYS_*` | | the number of each system call (`SYS_READ` 63, `SYS_WRITE` 64, `SYS_OPEN` 56 ...): only for `syscall(...)` inside `Sys` and the library |
