// Sys: the operating system, one named function for each call (Linux ARM64 today).
//
// The program asks Sys, Sys asks the kernel. Nobody writes the number of a system call: the numbers (and the numbers of flags) belong to one machine,
// and are in this file only, so that a port to another machine changes this file and not the programs. The functions give the result of the kernel:
// a number >= 0, or the error as a negative number (-2 is "no such file", see Error::reason(n)). They check the arguments that would make the
// kernel read or write at a wrong place (a null buffer, a negative size, an address that is not a page) and give -14 (bad address) or -22
// (invalid argument) without calling it. A call that Sys does not have yet: Sys::call(number, ...) (the compiler warns about syscall(...) in a
// program; write  #allow syscall  at the top of a low level program to silence it).
// Designed by the assistant at the owner's request (2026-10-17, docs/syntax-design.md 82), adjustable.
struct Sys {
    // a bug in the program: print  panic: message  and stop (exit code 134); try/catch cannot catch it
    static void panic(char^ msg) {
        __panic(msg);
    }
    // stop with the message if ok is false
    static void assert(bool ok, char^ msg) {
        if !ok { __panic(msg); }
    }
    static i64 argc() {
        return argc();
    }
    static char^ arg(i64 i) {
        return arg(i);
    }
    // ---- a call that is not here yet
    static i64 call(i64 number, i64 a0, i64 a1, i64 a2, i64 a3, i64 a4, i64 a5) {
        return SysOs::call(number, a0, a1, a2, a3, a4, a5);
    }
    // ---- files
    // flags and mode are the numbers of this machine; open_read / open_write / open_append / open_dir need none
    static i64 open(char^ path, i64 flags, i64 mode) {
        if path == null { return ERR_FAULT; }
        return SysOs::open(path, flags, mode);
    }
    static i64 open_read(char^ path) { return Sys::open(path, OPEN_READ, 0); }
    // create or empty the file; mode 0644 (before the umask)
    static i64 open_write(char^ path) { return Sys::open(path, OPEN_WRITE | OPEN_CREATE | OPEN_TRUNC, MODE_FILE); }
    // create the file if it is not there; writes go to the end
    static i64 open_append(char^ path) { return Sys::open(path, OPEN_WRITE | OPEN_CREATE | OPEN_APPEND, MODE_FILE); }
    // a folder, to read with getdents
    static i64 open_dir(char^ path) { return Sys::open(path, OPEN_DIR, 0); }
    static i64 close(i64 fd) {
        if fd < 0 { return ERR_BADF; }
        return SysOs::close(fd);
    }
    // the data of the file is on the disk when it returns 0 (a negative number: the error); Windows: see sys_win.j
    static i64 fsync(i64 fd) {
        if fd < 0 { return ERR_BADF; }
        return SysOs::fsync(fd);
    }
    static i64 read(i64 fd, void^ buf, i64 n) {
        if n < 0 { return ERR_INVAL; }
        if n > 0 && buf == null { return ERR_FAULT; }
        return SysOs::read(fd, buf, n);
    }
    static i64 write(i64 fd, void^ buf, i64 n) {
        if n < 0 { return ERR_INVAL; }
        if n > 0 && buf == null { return ERR_FAULT; }
        __flush();
        return SysOs::write(fd, buf, n);
    }
    // whence: 0 from the start, 1 from here, 2 from the end
    static i64 lseek(i64 fd, i64 offset, i64 whence) {
        if whence < 0 || whence > 2 { return ERR_INVAL; }
        return SysOs::lseek(fd, offset, whence);
    }
    static i64 unlink(char^ path) {
        if path == null { return ERR_FAULT; }
        return SysOs::unlink(path);
    }
    static i64 rmdir(char^ path) {
        if path == null { return ERR_FAULT; }
        return SysOs::rmdir(path);
    }
    static i64 rename(char^ from, char^ to) {
        if from == null || to == null { return ERR_FAULT; }
        return SysOs::rename(from, to);
    }
    static i64 mkdir(char^ path, i64 mode) {
        if path == null { return ERR_FAULT; }
        return SysOs::mkdir(path, mode);
    }
    static i64 chmod(char^ path, i64 mode) {
        if path == null { return ERR_FAULT; }
        return SysOs::chmod(path, mode);
    }
    // the details of a file in buf (128 bytes); the mode is the 4 bytes at offset 16, the size the 8 bytes at offset 48
    static i64 stat(char^ path, void^ buf) {
        if path == null || buf == null { return ERR_FAULT; }
        return SysOs::stat(path, buf);
    }
    static i64 fstat(i64 fd, void^ buf) {
        if buf == null { return ERR_FAULT; }
        return SysOs::fstat(fd, buf);
    }
    static i64 readlink(char^ path, char^ buf, i64 n) {
        if path == null || buf == null { return ERR_FAULT; }
        if n <= 0 { return ERR_INVAL; }
        return SysOs::readlink(path, buf, n);
    }
    // the entries of a folder opened with open_dir (linux_dirent64)
    static i64 getdents(i64 fd, void^ buf, i64 n) {
        if buf == null { return ERR_FAULT; }
        if n <= 0 { return ERR_INVAL; }
        return SysOs::getdents(fd, buf, n);
    }
    static i64 getcwd(char^ buf, i64 n) {
        if buf == null { return ERR_FAULT; }
        if n <= 0 { return ERR_INVAL; }
        return SysOs::getcwd(buf, n);
    }
    // change the folder of the program (a virtual path is read as in open)
    static i64 chdir(char^ path) {
        if path == null { return ERR_FAULT; }
        return SysOs::chdir(path);
    }
    // is the file number a terminal? (the call TCGETS: 0 yes)
    static i64 isatty(i64 fd) {
        char t[64];
        return SysOs::ioctl(fd, TTY_GET, @t);
    }
    // the size of the terminal in buf (8 bytes: rows, columns, 2 more numbers of 16 bits)
    static i64 window_size(i64 fd, void^ buf) {
        if buf == null { return ERR_FAULT; }
        return SysOs::ioctl(fd, 0x5413, buf);
    }
    static i64 pipe(void^ fds) {
        if fds == null { return ERR_FAULT; }
        return SysOs::pipe(fds);
    }
    static i64 dup2(i64 old, i64 fresh) {
        return SysOs::dup2(old, fresh);
    }
    // ---- memory
    // n bytes of fresh zeroed memory from the system (null on failure)
    static void^ mmap(i64 n) {
        if n <= 0 { return null; }
        i64 r = SysOs::mmap(n);
        if r < 0 { return null; }
        return (void^)r;
    }
    static i64 munmap(void^ p, i64 n) {
        i64 a = (i64)p;
        if a == 0 || (a & 4095) != 0 || n <= 0 { return ERR_INVAL; }
        return SysOs::munmap(a, n);
    }
    // prot: 0 nothing, 1 read, 2 write, 4 execute (added)
    static i64 mprotect(void^ p, i64 n, i64 prot) {
        i64 a = (i64)p;
        if a == 0 || (a & 4095) != 0 || n <= 0 || prot < 0 || prot > 7 { return ERR_INVAL; }
#if OS == "win"
        return -38;
#else
        return syscall(SYS_MPROTECT, p, n, prot);
#end
    }
    // ---- the program and its processes
    static void exit(i64 code) {
        __flush();
        SysOs::exit(code & 255);                      // exit_group: the whole program, all threads
    }
    static i64 getpid() { return SysOs::getpid(); }
    static i64 gettid() { return SysOs::gettid(); }
    // send a signal to ONE process (pid > 0); the calls that reach a whole group of processes (pid <= 0) are refused here: use Sys::call for them
    static i64 kill(i64 pid, i64 sig) {
        if pid <= 0 || sig < 0 || sig > 64 { return ERR_INVAL; }
#if OS == "win"
        return -38;
#else
        return syscall(SYS_KILL, pid, sig);
#end
    }
    // a new process like this one (fork): 0 in the child, the id of the child in the parent
    static i64 fork() {
        __flush();
#if OS == "win"
        return -38;
#else
        return syscall(SYS_CLONE, SIG_CHILD, 0, 0, 0, 0);
#end
    }
    static i64 execve(char^ path, void^ argv, void^ envp) {
        if path == null || argv == null { return ERR_FAULT; }
        __flush();
        char vb[4096];
#if OS == "win"
        return -38;
#else
        return syscall(SYS_EXEC, SysVr::vroot(path, (char^)@vb), argv, envp);
#end
    }
    // wait for the child pid; its state goes to *status
    static i64 wait(i64 pid, i64^ status) {
#if OS == "win"
        return -38;
#else
        return syscall(SYS_WAIT, pid, status, 0, 0);
#end
    }
    static i64 sleep_ms(i64 ms) {
        if ms < 0 { return ERR_INVAL; }
        i64 ts[2];
        ts[0] = ms / 1000;
        ts[1] = (ms % 1000) * 1000000;
        return SysOs::nanosleep(@ts);
    }
    static i64 yield() {
        return SysOs::yield();
    }
    // sleep for the time in ts (ts[0] seconds, ts[1] nanoseconds)
    static i64 nanosleep(i64^ ts) {
        if ts == null { return ERR_FAULT; }
        return SysOs::nanosleep(ts);
    }
    // the fast user lock of the kernel: op 128 waits while *addr == val, 129 wakes val waiters (the "private" kinds); 0 waits (shared)
    static i64 futex(i64^ addr, i64 op, i64 val) {
        if addr == null { return ERR_FAULT; }
#if OS == "win"
        // no futex: a wait sleeps a moment and the caller tests the word again
        if op == 0 || op == 128 { i64 ts[2]; ts[0] = 0; ts[1] = 1000000; SysOs::nanosleep(@ts); }
        return 0;
#else
        return syscall(SYS_FUTEX, addr, op, val, 0, 0, 0);
#end
    }
    // wait until one of the n file numbers in fds (struct pollfd, 8 bytes each) is ready, or the time in ts has passed (ts null: no limit)
    static i64 ppoll(void^ fds, i64 n, void^ ts) {
        if fds == null || n < 0 { return ERR_INVAL; }
#if OS == "win"
        return -38;
#else
        return syscall(SYS_PPOLL, fds, n, ts, 0, 8);
#end
    }
    // 0 when the file or folder can be seen (it exists), else the error
    static i64 access(char^ path) {
        if path == null { return ERR_FAULT; }
        char vb[4096];
#if OS == "win"
        char sb[144];
        return rt_stat(path, (char^)@sb);
#else
        return syscall(SYS_ACCESS, FD_HERE, SysVr::vroot(path, (char^)@vb), 0, 0);
#end
    }
    // the clock: which = 0 the time of day, 1 a clock that only goes forward; the seconds and the nanoseconds go to ts[0] and ts[1]
    static i64 clock_gettime(i64 which, i64^ ts) {
        if ts == null { return ERR_FAULT; }
        return SysOs::clock_gettime(which, ts);
    }
    // n random bytes from the system
    static i64 random(void^ buf, i64 n) {
        if buf == null || n < 0 { return ERR_INVAL; }
#if OS == "win"
        // BCryptGenRandom(0, buffer, bytes, the system generator): 0 when it is done
        if (syscall(W_BCRYPTGENRANDOM, 0, buf, n, 2) & 4294967295) != 0 { return -5; }
        return n;
#else
        return syscall(SYS_RANDOM, buf, n, 0);
#end
    }
    // ---- sockets (IPv4)
    static i64 socket_tcp() {
#if OS == "win"
        return SysOs::socket_new(1, 6);
#else
        return syscall(SYS_SOCKET, NET_IP, NET_STREAM, 0);
#end
    }
    static i64 socket_udp() {
#if OS == "win"
        return SysOs::socket_new(2, 17);
#else
        return syscall(SYS_SOCKET, NET_IP, NET_DGRAM, 0);
#end
    }
    static i64 socketpair(void^ fds) {
        if fds == null { return ERR_FAULT; }
#if OS == "win"
        return SysOs::pair(fds);
#else
        return syscall(SYS_SOCKETPAIR, NET_LOCAL, NET_STREAM, 0, fds);
#end
    }
    static i64 bind(i64 fd, void^ addr, i64 len) {
        if addr == null || len <= 0 { return ERR_INVAL; }
#if OS == "win"
        return SysOs::net_result(syscall(W_BIND, fd, addr, len));
#else
        return syscall(SYS_BIND, fd, addr, len);
#end
    }
    static i64 listen(i64 fd, i64 backlog) {
#if OS == "win"
        return SysOs::net_result(syscall(W_LISTEN, fd, backlog));
#else
        return syscall(SYS_LISTEN, fd, backlog);
#end
    }
    static i64 connect(i64 fd, void^ addr, i64 len) {
        if addr == null || len <= 0 { return ERR_INVAL; }
#if OS == "win"
        return SysOs::net_result(syscall(W_CONNECT, fd, addr, len));
#else
        return syscall(SYS_CONNECT, fd, addr, len);
#end
    }
    static i64 accept(i64 fd) {
#if OS == "win"
        return SysOs::accept_one(fd);
#else
        return syscall(SYS_ACCEPT, fd, 0, 0, 0);
#end
    }
    static i64 getsockname(i64 fd, void^ addr, i64^ len) {
        if addr == null || len == null { return ERR_FAULT; }
#if OS == "win"
        return SysOs::net_result(syscall(W_GETSOCKNAME, fd, addr, len));
#else
        return syscall(SYS_SOCKNAME, fd, addr, len);
#end
    }
    static i64 setsockopt(i64 fd, i64 level, i64 name, void^ value, i64 len) {
        if value == null || len <= 0 { return ERR_INVAL; }
#if OS == "win"
        return SysOs::sockopt(fd, level, name, value, len);
#else
        return syscall(SYS_SETSOCKOPT, fd, level, name, value, len);
#end
    }
    // wait for data at most ms milliseconds on a socket: the receive time out
    static i64 set_receive_timeout(i64 fd, i64 seconds) {
        i64 tv[2];
        tv[0] = seconds;
        tv[1] = 0;
#if OS == "win"
        return SysOs::sockopt(fd, 1, 20, @tv, 16);
#else
        return syscall(SYS_SETSOCKOPT, fd, NET_SOCKET, NET_RCVTIME, @tv, 16);
#end
    }

    // wait to send at most this many seconds on a socket (a connect counts too): the send time out
    static i64 set_send_timeout(i64 fd, i64 seconds) {
        i64 tv[2];
        tv[0] = seconds;
        tv[1] = 0;
#if OS == "win"
        return SysOs::sockopt(fd, 1, 21, @tv, 16);
#else
        return syscall(SYS_SETSOCKOPT, fd, NET_SOCKET, NET_SNDTIME, @tv, 16);
#end
    }

    // ---- the terminal (termios: the way the keyboard and the screen work; and the size of the window)
    // any request of the terminal or of a device; the named ones below are the ones that programs need
    static i64 ioctl(i64 fd, i64 request, void^ arg) {
        return SysOs::ioctl(fd, request, arg);
    }
    // the settings of the terminal (a struct termios, 60 bytes or more) go to buf
    static i64 tty_get(i64 fd, void^ buf) {
        if buf == null { return ERR_FAULT; }
        return SysOs::ioctl(fd, TTY_GET, buf);
    }
    // the settings of the terminal are the ones in buf (a copy of tty_get that was changed)
    static i64 tty_set(i64 fd, void^ buf) {
        if buf == null { return ERR_FAULT; }
        return SysOs::ioctl(fd, TTY_SET, buf);
    }
    // the size of the terminal window: buf is a struct winsize (rows, columns, 0, 0: 16 bits each); the program on the other side gets SIGWINCH
    static i64 tty_resize(i64 fd, void^ buf) {
        if buf == null { return ERR_FAULT; }
#if OS == "win"
        return -38;
#else
        return syscall(SYS_IOCTL, fd, TTY_RESIZE, buf, 0, 0, 0);
#end
    }
    // the terminal fd becomes the controlling terminal of this session
    static i64 tty_claim(i64 fd) {
#if OS == "win"
        return -38;
#else
        return syscall(SYS_IOCTL, fd, TTY_CLAIM, 0, 0, 0, 0);
#end
    }
    // ---- a pseudo terminal: the master side (the program that holds it types and reads), unlock, and the number of the slave (/dev/pts/N)
    static i64 pty_open() { return Sys::open("/dev/ptmx", OPEN_RDWR | OPEN_NOCTTY, 0); }
    static i64 pty_unlock(i64 master) {
        i64 zero = 0;
#if OS == "win"
        return -38;
#else
        return syscall(SYS_IOCTL, master, PTY_UNLOCK, @zero, 0, 0, 0);
#end
    }
    static i64 pty_num(i64 master, i64^ n) {
        if n == null { return ERR_FAULT; }
#if OS == "win"
        return -38;
#else
        return syscall(SYS_IOCTL, master, PTY_NUM, n, 0, 0, 0);
#end
    }
    // ---- processes
    // the new process is the leader of a new session (and of a new group): no terminal, and the whole group can be stopped by kill_group
    static i64 detach() {
#if OS == "win"
        return -38;
#else
        return syscall(SYS_SETSID, 0, 0, 0, 0, 0, 0);
#end
    }
    static i64 parent_id() {
#if OS == "win"
        return -38;
#else
        return syscall(SYS_GETPPID, 0, 0, 0, 0, 0, 0);
#end
    }
    static i64 user_id() {
#if OS == "win"
        return -38;
#else
        return syscall(SYS_GETUID, 0, 0, 0, 0, 0, 0);
#end
    }
    static i64 group_id() {
#if OS == "win"
        return -38;
#else
        return syscall(SYS_GETGID, 0, 0, 0, 0, 0, 0);
#end
    }
    // a signal to every process of the group pgid (a group of 2 or more: the calls for pid 0 and 1 are refused)
    static i64 kill_group(i64 pgid, i64 sig) {
        if pgid <= 1 || sig < 0 || sig > 64 { return ERR_INVAL; }
#if OS == "win"
        return -38;
#else
        return syscall(SYS_KILL, 0 - pgid, sig, 0, 0, 0, 0);
#end
    }
    // wait(pid) that does not wait: 0 when the child is still running, the pid when it has ended (status has its state), pid -1 means any child
    static i64 try_wait(i64 pid, i64^ status) {
#if OS == "win"
        return -38;
#else
        return syscall(SYS_WAIT, pid, status, WAIT_NOW, 0, 0, 0);
#end
    }
    // what to do with a signal: act is a struct sigaction (handler, flags, restorer, mask: 32 bytes); the old one goes to old (null: not wanted)
    static i64 on_signal(i64 sig, void^ act, void^ old) {
        if sig <= 0 || sig > 64 { return ERR_INVAL; }
#if OS == "win"
        return -38;
#else
        return syscall(SYS_SIGACTION, sig, act, old, 8, 0, 0);
#end
    }
    // ---- files
    // read or write n bytes at the place offset of the file, without moving the place of the file
    static i64 read_at(i64 fd, void^ buf, i64 n, i64 offset) {
        if buf == null && n > 0 { return ERR_FAULT; }
        if n < 0 || offset < 0 { return ERR_INVAL; }
        return SysOs::pread(fd, buf, n, offset);
    }
    static i64 write_at(i64 fd, void^ buf, i64 n, i64 offset) {
        if buf == null && n > 0 { return ERR_FAULT; }
        if n < 0 || offset < 0 { return ERR_INVAL; }
#if OS == "win"
        return -38;
#else
        return syscall(SYS_PWRITE, fd, buf, n, offset, 0, 0);
#end
    }
    // symlink: name is a name that leads to target (a symbolic link); link: a second name of the same file
    static i64 symlink(char^ target, char^ name) {
        if target == null || name == null { return ERR_FAULT; }
        char vb[4096];
#if OS == "win"
        return -38;
#else
        return syscall(SYS_SYMLINK, target, FD_HERE, SysVr::vroot(name, (char^)@vb), 0, 0, 0);
#end
    }
    static i64 link(char^ from, char^ to) {
        if from == null || to == null { return ERR_FAULT; }
        char vb[4096];
        char vb2[4096];
#if OS == "win"
        return -38;
#else
        return syscall(SYS_LINK, FD_HERE, SysVr::vroot(from, (char^)@vb), FD_HERE, SysVr::vroot(to, (char^)@vb2), 0, 0);
#end
    }
    // the file system of a path: buf (120 bytes) gets the block size at 8, the number of blocks at 16, the free blocks at 24
    static i64 disk_info(char^ path, void^ buf) {
        if path == null || buf == null { return ERR_FAULT; }
        char vb[4096];
#if OS == "win"
        return -38;
#else
        return syscall(SYS_STATFS, SysVr::vroot(path, (char^)@vb), buf, 0, 0, 0, 0);
#end
    }
    // the second file number dup_to gives to the same file: fresh is the number that is wanted
    static i64 dup_to(i64 old, i64 fresh, i64 flags) {
        if old < 0 || fresh < 0 { return ERR_BADF; }
#if OS == "win"
        return -38;
#else
        return syscall(SYS_DUP3, old, fresh, flags, 0, 0, 0);
#end
    }
    // ---- memory: n bytes of the file fd (from the place offset) or, with fd -1 and the flag 32 (anonymous), of fresh memory. prot: 1 read, 2 write, 4 run;
    // flags: 1 shared with the file, 2 a private copy, 32 anonymous, 0x4000 the memory is not counted before it is used. null when the system says no
    static void^ map(i64 n, i64 prot, i64 flags, i64 fd, i64 offset) {
        if n <= 0 { return null; }
#if OS == "win"
        i64 r = -38;
#else
        i64 r = syscall(SYS_MMAP, 0, n, prot, flags, fd, offset);
#end
        if r < 0 && r > -4096 { return null; }
        return (void^)r;
    }
    // the file number never waits: a read or a write that cannot go on at once says -11 (try again) instead
    static i64 nonblock(i64 fd) {
#if OS == "win"
        return -38;
#else
        return syscall(SYS_FCNTL, fd, 4, OPEN_NONBLOCK, 0, 0, 0);
#end
    }
    // ---- sockets, the rest: a socket of the system (AF_UNIX), stop sending or receiving, send and receive with an address, and an option read back
    static i64 socket_local() {
#if OS == "win"
        return -38;
#else
        return syscall(SYS_SOCKET, NET_LOCAL, NET_STREAM, 0, 0, 0, 0);
#end
    }
    static i64 shutdown(i64 fd, i64 how) {
#if OS == "win"
        return SysOs::net_result(syscall(W_SHUTDOWN, fd, how));
#else
        return syscall(SYS_SHUTDOWN, fd, how, 0, 0, 0, 0);
#end
    }
    static i64 sendto(i64 fd, void^ buf, i64 n, i64 flags, void^ addr, i64 alen) {
        if buf == null && n > 0 { return ERR_FAULT; }
#if OS == "win"
        return -38;
#else
        return syscall(SYS_SENDTO, fd, buf, n, flags, addr, alen);
#end
    }
    static i64 recvfrom(i64 fd, void^ buf, i64 n, i64 flags, void^ addr, void^ alen) {
        if buf == null || n < 0 { return ERR_FAULT; }
#if OS == "win"
        return -38;
#else
        return syscall(SYS_RECVFROM, fd, buf, n, flags, addr, alen);
#end
    }
    static i64 getsockopt(i64 fd, i64 level, i64 name, void^ value, void^ len) {
        if value == null || len == null { return ERR_FAULT; }
#if OS == "win"
        return -38;
#else
        return syscall(SYS_GETSOCKOPT, fd, level, name, value, len, 0);
#end
    }
}

// Signal: what a program does when it is told to stop (Ctrl-C, `kill`), without writing a sigaction by hand.
//   Signal::watch(SIG_TERM); Signal::watch(SIG_INT);          // from now on these signals do not kill the program
//   while !Signal::caught(SIG_TERM) && !Signal::caught(SIG_INT) { ...work... }     // caught() tells once, then clears
//   ...save, close, leave.
// Signal::ignore(sig) lets the signal pass without effect (SIG_PIPE: a write to a closed pipe gives an error, not a death);
// Signal::restore(sig) puts the usual behaviour back. SIG_KILL and SIG_STOP cannot be caught. A waiting call (read, sleep) is
// cut short by a watched signal: it comes back with an error (ERR_INTR), so the loop above is reached.
i64 std_sig_seen[65];                                   // 1 when the signal came and was not asked for yet
void std_sig_mark(i64 sig) { if sig > 0 && sig <= 64 { std_sig_seen[sig] = 1; } }
struct Signal {
    static i64 watch(i64 sig) {
        i64 act[4];
        act[0] = (i64)std_sig_mark; act[1] = 0; act[2] = 0; act[3] = 0;
        return Sys::on_signal(sig, (void^)@act, null);
    }
    static i64 ignore(i64 sig) {
        i64 act[4];
        act[0] = 1; act[1] = 0; act[2] = 0; act[3] = 0;
        return Sys::on_signal(sig, (void^)@act, null);
    }
    static i64 restore(i64 sig) {
        i64 act[4];
        act[0] = 0; act[1] = 0; act[2] = 0; act[3] = 0;
        return Sys::on_signal(sig, (void^)@act, null);
    }
    static bool caught(i64 sig) {
        if sig <= 0 || sig > 64 { return false; }
        if std_sig_seen[sig] == 0 { return false; }
        std_sig_seen[sig] = 0;
        return true;
    }
}
