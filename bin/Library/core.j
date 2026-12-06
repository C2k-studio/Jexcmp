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
        return syscall(number, a0, a1, a2, a3, a4, a5);
    }
    // is the first name (n letters) one of the real places of the system?
    static bool vr_system(char^ s, i64 n) {
        char^ names = "proc dev sys sdcard storage data system apex vendor product odm cache config acct linkerconfig metadata mnt oem init sbin d ";
        i64 i = 0;
        while names[i] != 0 {
            i64 e = i;
            while names[e] != ' ' { e += 1; }
            if e - i == n {
                i64 m = 0;
                while m < n && names[i + m] == s[m] { m += 1; }
                if m == n { return true; }
            }
            i = e + 1;
        }
        return false;
    }
    // ---- the virtual root of Jaric. When the environment has JARIC_ROOT (the folder of the app: files/ with home, usr, ... and the links bin, etc, tmp, lib, var),
    // a path that begins with / and whose first name is a folder of that place is read there: /etc/hosts is JARIC_ROOT/etc/hosts, / is JARIC_ROOT, /u is the
    // storage of the user (/sdcard). The real places of the system (/proc, /dev, /sys, /sdcard, /storage, /data, /system ...) and every path that does not
    // begin with / stay as they are. Without JARIC_ROOT nothing changes. The answer is written in buf (4096 bytes) or is the path itself.
    static char^ vroot(char^ path, char^ buf) {
        if path == null { return path; }
        if path[0] != '/' { return path; }
        i64^ gg = (i64^)__gl();
        if gg[0] == 0 { return path; }                            // a shared library (-l): no environment, no virtual root
        i64 i = argc() + 1;
        char^ root = null;
        while arg(i) != null {
            char^ e = arg(i);
            if e[0] == 'J' && e[1] == 'A' && e[2] == 'R' && e[3] == 'I' && e[4] == 'C' && e[5] == '_' && e[6] == 'R' && e[7] == 'O' && e[8] == 'O' && e[9] == 'T' && e[10] == '=' { root = e + 11; break; }
            i += 1;
        }
        if root == null || root[0] == 0 { return path; }
        i64 rl = 0;
        while root[rl] != 0 { rl += 1; }
        if rl > 3000 { return path; }
        // the first name of the path
        i64 nl = 0;
        while path[1 + nl] != 0 && path[1 + nl] != '/' { nl += 1; }
        i64 k = 0;
        if nl == 0 {                                              // "/" itself
            while k < rl { buf[k] = root[k]; k += 1; }
            buf[k] = 0;
            return buf;
        }
        // the places of the system are not hidden by a folder of the same name
        if Sys::vr_system(path + 1, nl) { return path; }
        if nl == 1 && path[1] == 'u' {                            // /u is the storage of the user
            char^ sd = "/sdcard";
            while k < 7 { buf[k] = sd[k]; k += 1; }
            i64 j = 2;
            while path[j] != 0 && k < 4000 { buf[k] = path[j]; k += 1; j += 1; }
            buf[k] = 0;
            return buf;
        }
        // the folder of that name in the root: is it there?
        k = 0;
        while k < rl { buf[k] = root[k]; k += 1; }
        buf[k] = '/'; k += 1;
        i64 j = 0;
        while j < nl { buf[k] = path[1 + j]; k += 1; j += 1; }
        buf[k] = 0;
        char st[128];
        if syscall(SYS_STAT, FD_HERE, buf, (char^)@st, 0) < 0 { return path; }
        // yes: the whole path in the root
        k = 0;
        while k < rl { buf[k] = root[k]; k += 1; }
        j = 0;
        while path[j] != 0 && k < 4090 { buf[k] = path[j]; k += 1; j += 1; }
        buf[k] = 0;
        return buf;
    }
    // the path of the real folder the other way: the answer of getcwd begins with JARIC_ROOT: it is shown as / ...
    static i64 vr_back(char^ buf, i64 n) {
        i64^ gg = (i64^)__gl();
        if gg[0] == 0 || n <= 1 { return n; }
        i64 i = argc() + 1;
        char^ root = null;
        while arg(i) != null {
            char^ e = arg(i);
            if e[0] == 'J' && e[1] == 'A' && e[2] == 'R' && e[3] == 'I' && e[4] == 'C' && e[5] == '_' && e[6] == 'R' && e[7] == 'O' && e[8] == 'O' && e[9] == 'T' && e[10] == '=' { root = e + 11; break; }
            i += 1;
        }
        if root == null || root[0] == 0 { return n; }
        i64 rl = 0;
        while root[rl] != 0 { rl += 1; }
        i64 m = 0;
        while m < rl && buf[m] == root[m] { m += 1; }
        if m < rl { return n; }
        if buf[rl] != 0 && buf[rl] != '/' { return n; }
        if buf[rl] == 0 { buf[0] = '/'; buf[1] = 0; return 2; }
        i64 k = 0;
        while buf[rl + k] != 0 { buf[k] = buf[rl + k]; k += 1; }
        buf[k] = 0;
        return k + 1;
    }

    // ---- files
    // flags and mode are the numbers of this machine; open_read / open_write / open_append / open_dir need none
    static i64 open(char^ path, i64 flags, i64 mode) {
        if path == null { return ERR_FAULT; }
        char vb[4096];
        return syscall(SYS_OPEN, FD_HERE, Sys::vroot(path, (char^)@vb), flags, mode);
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
        return syscall(SYS_CLOSE, fd);
    }
    static i64 read(i64 fd, void^ buf, i64 n) {
        if n < 0 { return ERR_INVAL; }
        if n > 0 && buf == null { return ERR_FAULT; }
        return syscall(SYS_READ, fd, buf, n);
    }
    static i64 write(i64 fd, void^ buf, i64 n) {
        if n < 0 { return ERR_INVAL; }
        if n > 0 && buf == null { return ERR_FAULT; }
        __flush();
        return syscall(SYS_WRITE, fd, buf, n);
    }
    // whence: 0 from the start, 1 from here, 2 from the end
    static i64 lseek(i64 fd, i64 offset, i64 whence) {
        if whence < 0 || whence > 2 { return ERR_INVAL; }
        return syscall(SYS_LSEEK, fd, offset, whence);
    }
    static i64 unlink(char^ path) {
        if path == null { return ERR_FAULT; }
        char vb[4096];
        return syscall(SYS_UNLINK, FD_HERE, Sys::vroot(path, (char^)@vb), 0);
    }
    static i64 rmdir(char^ path) {
        if path == null { return ERR_FAULT; }
        char vb[4096];
        return syscall(SYS_UNLINK, FD_HERE, Sys::vroot(path, (char^)@vb), 0x200);
    }
    static i64 rename(char^ from, char^ to) {
        if from == null || to == null { return ERR_FAULT; }
        char vb[4096];
        char vc[4096];
        return syscall(SYS_RENAME, FD_HERE, Sys::vroot(from, (char^)@vb), FD_HERE, Sys::vroot(to, (char^)@vc));
    }
    static i64 mkdir(char^ path, i64 mode) {
        if path == null { return ERR_FAULT; }
        char vb[4096];
        return syscall(SYS_MKDIR, FD_HERE, Sys::vroot(path, (char^)@vb), mode);
    }
    static i64 chmod(char^ path, i64 mode) {
        if path == null { return ERR_FAULT; }
        char vb[4096];
        return syscall(SYS_CHMOD, FD_HERE, Sys::vroot(path, (char^)@vb), mode, 0);
    }
    // the details of a file in buf (128 bytes); the mode is the 4 bytes at offset 16, the size the 8 bytes at offset 48
    static i64 stat(char^ path, void^ buf) {
        if path == null || buf == null { return ERR_FAULT; }
        char vb[4096];
        return syscall(SYS_STAT, FD_HERE, Sys::vroot(path, (char^)@vb), buf, 0);
    }
    static i64 fstat(i64 fd, void^ buf) {
        if buf == null { return ERR_FAULT; }
        return syscall(SYS_FSTAT, fd, buf, 0);
    }
    static i64 readlink(char^ path, char^ buf, i64 n) {
        if path == null || buf == null { return ERR_FAULT; }
        if n <= 0 { return ERR_INVAL; }
        char vb[4096];
        return syscall(SYS_READLINK, FD_HERE, Sys::vroot(path, (char^)@vb), buf, n);
    }
    // the entries of a folder opened with open_dir (linux_dirent64)
    static i64 getdents(i64 fd, void^ buf, i64 n) {
        if buf == null { return ERR_FAULT; }
        if n <= 0 { return ERR_INVAL; }
        return syscall(SYS_GETDENTS, fd, buf, n);
    }
    static i64 getcwd(char^ buf, i64 n) {
        if buf == null { return ERR_FAULT; }
        if n <= 0 { return ERR_INVAL; }
        i64 r = syscall(SYS_GETCWD, buf, n);
        if r > 0 { return Sys::vr_back(buf, r); }
        return r;
    }
    // change the folder of the program (a virtual path is read as in open)
    static i64 chdir(char^ path) {
        if path == null { return ERR_FAULT; }
        char vb[4096];
        return syscall(SYS_CHDIR, Sys::vroot(path, (char^)@vb), 0, 0, 0, 0, 0);
    }
    // is the file number a terminal? (the call TCGETS: 0 yes)
    static i64 isatty(i64 fd) {
        char t[64];
        return syscall(SYS_IOCTL, fd, TTY_GET, @t);
    }
    // the size of the terminal in buf (8 bytes: rows, columns, 2 more numbers of 16 bits)
    static i64 window_size(i64 fd, void^ buf) {
        if buf == null { return ERR_FAULT; }
        return syscall(SYS_IOCTL, fd, 0x5413, buf);
    }
    static i64 pipe(void^ fds) {
        if fds == null { return ERR_FAULT; }
        return syscall(SYS_PIPE, fds, 0);
    }
    static i64 dup2(i64 old, i64 fresh) {
        return syscall(SYS_DUP3, old, fresh, 0);
    }
    // ---- memory
    // n bytes of fresh zeroed memory from the system (null on failure)
    static void^ mmap(i64 n) {
        if n <= 0 { return null; }
        i64 r = syscall(SYS_MMAP, 0, n, MEM_READ | MEM_WRITE, MEM_COPY | MEM_ANON, -1, 0);
        if r < 0 { return null; }
        return (void^)r;
    }
    static i64 munmap(void^ p, i64 n) {
        i64 a = (i64)p;
        if a == 0 || (a & 4095) != 0 || n <= 0 { return ERR_INVAL; }
        return syscall(SYS_MUNMAP, p, n);
    }
    // prot: 0 nothing, 1 read, 2 write, 4 execute (added)
    static i64 mprotect(void^ p, i64 n, i64 prot) {
        i64 a = (i64)p;
        if a == 0 || (a & 4095) != 0 || n <= 0 || prot < 0 || prot > 7 { return ERR_INVAL; }
        return syscall(SYS_MPROTECT, p, n, prot);
    }
    // ---- the program and its processes
    static void exit(i64 code) {
        __flush();
        syscall(SYS_EXIT_ALL, code & 255);           // exit_group: the whole program, all threads
    }
    static i64 getpid() { return syscall(SYS_GETPID); }
    static i64 gettid() { return syscall(SYS_GETTID); }
    // send a signal to ONE process (pid > 0); the calls that reach a whole group of processes (pid <= 0) are refused here: use Sys::call for them
    static i64 kill(i64 pid, i64 sig) {
        if pid <= 0 || sig < 0 || sig > 64 { return ERR_INVAL; }
        return syscall(SYS_KILL, pid, sig);
    }
    // a new process like this one (fork): 0 in the child, the id of the child in the parent
    static i64 fork() {
        __flush();
        return syscall(SYS_CLONE, SIG_CHILD, 0, 0, 0, 0);
    }
    static i64 execve(char^ path, void^ argv, void^ envp) {
        if path == null || argv == null { return ERR_FAULT; }
        __flush();
        char vb[4096];
        return syscall(SYS_EXEC, Sys::vroot(path, (char^)@vb), argv, envp);
    }
    // wait for the child pid; its state goes to *status
    static i64 wait(i64 pid, i64^ status) {
        return syscall(SYS_WAIT, pid, status, 0, 0);
    }
    static i64 sleep_ms(i64 ms) {
        if ms < 0 { return ERR_INVAL; }
        i64 ts[2];
        ts[0] = ms / 1000;
        ts[1] = (ms % 1000) * 1000000;
        return syscall(SYS_NANOSLEEP, @ts, 0);
    }
    static i64 yield() { return syscall(SYS_YIELD); }
    // sleep for the time in ts (ts[0] seconds, ts[1] nanoseconds)
    static i64 nanosleep(i64^ ts) {
        if ts == null { return ERR_FAULT; }
        return syscall(SYS_NANOSLEEP, ts, 0);
    }
    // the fast user lock of the kernel: op 128 waits while *addr == val, 129 wakes val waiters (the "private" kinds); 0 waits (shared)
    static i64 futex(i64^ addr, i64 op, i64 val) {
        if addr == null { return ERR_FAULT; }
        return syscall(SYS_FUTEX, addr, op, val, 0, 0, 0);
    }
    // wait until one of the n file numbers in fds (struct pollfd, 8 bytes each) is ready, or the time in ts has passed (ts null: no limit)
    static i64 ppoll(void^ fds, i64 n, void^ ts) {
        if fds == null || n < 0 { return ERR_INVAL; }
        return syscall(SYS_PPOLL, fds, n, ts, 0, 8);
    }
    // 0 when the file or folder can be seen (it exists), else the error
    static i64 access(char^ path) {
        if path == null { return ERR_FAULT; }
        char vb[4096];
        return syscall(SYS_ACCESS, FD_HERE, Sys::vroot(path, (char^)@vb), 0, 0);
    }
    // the clock: which = 0 the time of day, 1 a clock that only goes forward; the seconds and the nanoseconds go to ts[0] and ts[1]
    static i64 clock_gettime(i64 which, i64^ ts) {
        if ts == null { return ERR_FAULT; }
        return syscall(SYS_CLOCK, which, ts);
    }
    // n random bytes from the system
    static i64 random(void^ buf, i64 n) {
        if buf == null || n < 0 { return ERR_INVAL; }
        return syscall(SYS_RANDOM, buf, n, 0);
    }
    // ---- sockets (IPv4)
    static i64 socket_tcp() { return syscall(SYS_SOCKET, NET_IP, NET_STREAM, 0); }
    static i64 socket_udp() { return syscall(SYS_SOCKET, NET_IP, NET_DGRAM, 0); }
    static i64 socketpair(void^ fds) {
        if fds == null { return ERR_FAULT; }
        return syscall(SYS_SOCKETPAIR, NET_LOCAL, NET_STREAM, 0, fds);
    }
    static i64 bind(i64 fd, void^ addr, i64 len) {
        if addr == null || len <= 0 { return ERR_INVAL; }
        return syscall(SYS_BIND, fd, addr, len);
    }
    static i64 listen(i64 fd, i64 backlog) { return syscall(SYS_LISTEN, fd, backlog); }
    static i64 connect(i64 fd, void^ addr, i64 len) {
        if addr == null || len <= 0 { return ERR_INVAL; }
        return syscall(SYS_CONNECT, fd, addr, len);
    }
    static i64 accept(i64 fd) { return syscall(SYS_ACCEPT, fd, 0, 0, 0); }
    static i64 getsockname(i64 fd, void^ addr, i64^ len) {
        if addr == null || len == null { return ERR_FAULT; }
        return syscall(SYS_SOCKNAME, fd, addr, len);
    }
    static i64 setsockopt(i64 fd, i64 level, i64 name, void^ value, i64 len) {
        if value == null || len <= 0 { return ERR_INVAL; }
        return syscall(SYS_SETSOCKOPT, fd, level, name, value, len);
    }
    // wait for data at most ms milliseconds on a socket: the receive time out
    static i64 set_receive_timeout(i64 fd, i64 seconds) {
        i64 tv[2];
        tv[0] = seconds;
        tv[1] = 0;
        return syscall(SYS_SETSOCKOPT, fd, NET_SOCKET, NET_RCVTIME, @tv, 16);
    }

    // ---- the terminal (termios: the way the keyboard and the screen work; and the size of the window)
    // any request of the terminal or of a device; the named ones below are the ones that programs need
    static i64 ioctl(i64 fd, i64 request, void^ arg) {
        return syscall(SYS_IOCTL, fd, request, arg, 0, 0, 0);
    }
    // the settings of the terminal (a struct termios, 60 bytes or more) go to buf
    static i64 tty_get(i64 fd, void^ buf) {
        if buf == null { return ERR_FAULT; }
        return syscall(SYS_IOCTL, fd, TTY_GET, buf, 0, 0, 0);
    }
    // the settings of the terminal are the ones in buf (a copy of tty_get that was changed)
    static i64 tty_set(i64 fd, void^ buf) {
        if buf == null { return ERR_FAULT; }
        return syscall(SYS_IOCTL, fd, TTY_SET, buf, 0, 0, 0);
    }
    // the size of the terminal window: buf is a struct winsize (rows, columns, 0, 0: 16 bits each); the program on the other side gets SIGWINCH
    static i64 tty_resize(i64 fd, void^ buf) {
        if buf == null { return ERR_FAULT; }
        return syscall(SYS_IOCTL, fd, TTY_RESIZE, buf, 0, 0, 0);
    }
    // the terminal fd becomes the controlling terminal of this session
    static i64 tty_claim(i64 fd) {
        return syscall(SYS_IOCTL, fd, TTY_CLAIM, 0, 0, 0, 0);
    }
    // ---- a pseudo terminal: the master side (the program that holds it types and reads), unlock, and the number of the slave (/dev/pts/N)
    static i64 pty_open() { return Sys::open("/dev/ptmx", OPEN_RDWR | OPEN_NOCTTY, 0); }
    static i64 pty_unlock(i64 master) {
        i64 zero = 0;
        return syscall(SYS_IOCTL, master, PTY_UNLOCK, @zero, 0, 0, 0);
    }
    static i64 pty_num(i64 master, i64^ n) {
        if n == null { return ERR_FAULT; }
        return syscall(SYS_IOCTL, master, PTY_NUM, n, 0, 0, 0);
    }
    // ---- processes
    // the new process is the leader of a new session (and of a new group): no terminal, and the whole group can be stopped by kill_group
    static i64 detach() { return syscall(SYS_SETSID, 0, 0, 0, 0, 0, 0); }
    static i64 parent_id() { return syscall(SYS_GETPPID, 0, 0, 0, 0, 0, 0); }
    static i64 user_id() { return syscall(SYS_GETUID, 0, 0, 0, 0, 0, 0); }
    static i64 group_id() { return syscall(SYS_GETGID, 0, 0, 0, 0, 0, 0); }
    // a signal to every process of the group pgid (a group of 2 or more: the calls for pid 0 and 1 are refused)
    static i64 kill_group(i64 pgid, i64 sig) {
        if pgid <= 1 || sig < 0 || sig > 64 { return ERR_INVAL; }
        return syscall(SYS_KILL, 0 - pgid, sig, 0, 0, 0, 0);
    }
    // wait(pid) that does not wait: 0 when the child is still running, the pid when it has ended (status has its state), pid -1 means any child
    static i64 try_wait(i64 pid, i64^ status) {
        return syscall(SYS_WAIT, pid, status, WAIT_NOW, 0, 0, 0);
    }
    // what to do with a signal: act is a struct sigaction (handler, flags, restorer, mask: 32 bytes); the old one goes to old (null: not wanted)
    static i64 on_signal(i64 sig, void^ act, void^ old) {
        if sig <= 0 || sig > 64 { return ERR_INVAL; }
        return syscall(SYS_SIGACTION, sig, act, old, 8, 0, 0);
    }
    // ---- files
    // read or write n bytes at the place offset of the file, without moving the place of the file
    static i64 read_at(i64 fd, void^ buf, i64 n, i64 offset) {
        if buf == null && n > 0 { return ERR_FAULT; }
        if n < 0 || offset < 0 { return ERR_INVAL; }
        return syscall(SYS_PREAD, fd, buf, n, offset, 0, 0);
    }
    static i64 write_at(i64 fd, void^ buf, i64 n, i64 offset) {
        if buf == null && n > 0 { return ERR_FAULT; }
        if n < 0 || offset < 0 { return ERR_INVAL; }
        return syscall(SYS_PWRITE, fd, buf, n, offset, 0, 0);
    }
    // symlink: name is a name that leads to target (a symbolic link); link: a second name of the same file
    static i64 symlink(char^ target, char^ name) {
        if target == null || name == null { return ERR_FAULT; }
        char vb[4096];
        return syscall(SYS_SYMLINK, target, FD_HERE, Sys::vroot(name, (char^)@vb), 0, 0, 0);
    }
    static i64 link(char^ from, char^ to) {
        if from == null || to == null { return ERR_FAULT; }
        char vb[4096];
        char vb2[4096];
        return syscall(SYS_LINK, FD_HERE, Sys::vroot(from, (char^)@vb), FD_HERE, Sys::vroot(to, (char^)@vb2), 0, 0);
    }
    // the file system of a path: buf (120 bytes) gets the block size at 8, the number of blocks at 16, the free blocks at 24
    static i64 disk_info(char^ path, void^ buf) {
        if path == null || buf == null { return ERR_FAULT; }
        char vb[4096];
        return syscall(SYS_STATFS, Sys::vroot(path, (char^)@vb), buf, 0, 0, 0, 0);
    }
    // the second file number dup_to gives to the same file: fresh is the number that is wanted
    static i64 dup_to(i64 old, i64 fresh, i64 flags) {
        if old < 0 || fresh < 0 { return ERR_BADF; }
        return syscall(SYS_DUP3, old, fresh, flags, 0, 0, 0);
    }
    // ---- memory: n bytes of the file fd (from the place offset) or, with fd -1 and the flag 32 (anonymous), of fresh memory. prot: 1 read, 2 write, 4 run;
    // flags: 1 shared with the file, 2 a private copy, 32 anonymous, 0x4000 the memory is not counted before it is used. null when the system says no
    static void^ map(i64 n, i64 prot, i64 flags, i64 fd, i64 offset) {
        if n <= 0 { return null; }
        i64 r = syscall(SYS_MMAP, 0, n, prot, flags, fd, offset);
        if r < 0 && r > -4096 { return null; }
        return (void^)r;
    }
    // the file number never waits: a read or a write that cannot go on at once says -11 (try again) instead
    static i64 nonblock(i64 fd) { return syscall(SYS_FCNTL, fd, 4, OPEN_NONBLOCK, 0, 0, 0); }
    // ---- sockets, the rest: a socket of the system (AF_UNIX), stop sending or receiving, send and receive with an address, and an option read back
    static i64 socket_local() { return syscall(SYS_SOCKET, NET_LOCAL, NET_STREAM, 0, 0, 0, 0); }
    static i64 shutdown(i64 fd, i64 how) { return syscall(SYS_SHUTDOWN, fd, how, 0, 0, 0, 0); }
    static i64 sendto(i64 fd, void^ buf, i64 n, i64 flags, void^ addr, i64 alen) {
        if buf == null && n > 0 { return ERR_FAULT; }
        return syscall(SYS_SENDTO, fd, buf, n, flags, addr, alen);
    }
    static i64 recvfrom(i64 fd, void^ buf, i64 n, i64 flags, void^ addr, void^ alen) {
        if buf == null || n < 0 { return ERR_FAULT; }
        return syscall(SYS_RECVFROM, fd, buf, n, flags, addr, alen);
    }
    static i64 getsockopt(i64 fd, i64 level, i64 name, void^ value, void^ len) {
        if value == null || len == null { return ERR_FAULT; }
        return syscall(SYS_GETSOCKOPT, fd, level, name, value, len, 0);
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

// Option<T> and Result<T,E>: a value that may be missing, or an operation that may fail, as a value.
//   Option<int> a = Option<int>::Some(5);   Option<int> b = Option<int>::None;
//   Result<int, Error> r = parse(text);     int n = parse(text)?;      (? returns the error to the caller)
// switch takes a value apart:  switch r { Result::Ok(v): ...; Result::Err(e): ...; }

enum class ErrorKind { Other, NotFound, Denied, Invalid, Parse, Io };

char error_text_buf[256];          // the text of a thrown error stays alive while the stack is unwound

// the usual error: what went wrong (kind) and a message
struct Error {
    ErrorKind kind;
    String message;
    static Error make(ErrorKind kind, String message) {
        Error e;
        e.kind = kind;
        e.message = message;
        return e;
    }
    // throw a text (the short forms of the library throw instead of returning a Result; catch with try { } catch (e) { })
    static void raise(char^ msg) {
        i64 n = 0;
        while msg[n] != 0 && n < 255 {
            error_text_buf[n] = msg[n];
            n += 1;
        }
        error_text_buf[n] = 0;
        throw (char^)@error_text_buf;
    }
    // the reason of a system error number in words (a negative number from a system call is fine)
    static String reason(i64 e) {
        if e < 0 { e = 0 - e; }
        if e == 1 { return "not allowed"; }
        if e == 2 { return "there is no file or folder with this name"; }
        if e == 4 { return "interrupted"; }
        if e == 9 { return "the file number is not open"; }
        if e == 12 { return "out of memory"; }
        if e == 13 { return "permission denied"; }
        if e == 17 { return "it exists already"; }
        if e == 20 { return "a part of the path is a file, not a folder"; }
        if e == 21 { return "this is a folder, not a file"; }
        if e == 22 { return "invalid argument"; }
        if e == 24 { return "too many files are open"; }
        if e == 28 { return "no space left on the device"; }
        if e == 32 { return "the other side has closed the connection"; }
        if e == 36 { return "the name is too long"; }
        if e == 39 { return "the folder is not empty"; }
        if e == 97 { return "this kind of address is not supported"; }
        if e == 98 { return "the address is already in use"; }
        if e == 99 { return "this address cannot be used here"; }
        if e == 104 { return "the connection was reset"; }
        if e == 110 { return "timed out"; }
        if e == 111 { return "connection refused (nothing listens there)"; }
        if e == 113 { return "no route to the host"; }
        return "the system refused";
    }
    // the kind of a system error number
    static ErrorKind kind_of(i64 e) {
        if e < 0 { e = 0 - e; }
        if e == 2 || e == 20 || e == 110 || e == 111 || e == 113 { return ErrorKind::NotFound; }
        if e == 13 || e == 1 { return ErrorKind::Denied; }
        if e == 22 || e == 21 || e == 36 || e == 97 { return ErrorKind::Invalid; }
        return ErrorKind::Io;
    }
    // the error for a system error number: "what: reason (error N)"
    static Error from_errno(i64 e, String what) {
        if e < 0 { e = 0 - e; }
        String m = what + ": " + Error::reason(e) + " (error " + stg(e) + ")";
        return Error::make(Error::kind_of(e), m);
    }
    void free(self) {
        self.message.free();
    }
};

enum class Option<T> { Some(T value), None;
    bool is_some(self) { return self.__tag == 0; }
    bool is_none(self) { return self.__tag == 1; }
    // the value (throws if there is none)
    T unwrap(self) {
        switch self^ {
            Option::Some(_): {
                T out;                                             // the bytes of the value move out; the Option frees nothing of it later
                Mem::copy(@out, @self.Some_value, sizeof(T));
                Mem::set(@self.Some_value, 0, sizeof(T));
                return out;
            }
            Option::None: __panic("unwrap of a None");
        }
        __panic("unwrap of a None");
    }
    // the value, or fallback
    T or(self, T fallback) {
        switch self^ {
            Option::Some(_): {
                T out;
                Mem::copy(@out, @self.Some_value, sizeof(T));
                Mem::set(@self.Some_value, 0, sizeof(T));
                return out;
            }
            Option::None: return fallback;
        }
        return fallback;
    }
};

enum class Result<T, E> { Ok(T value), Err(E error);
    // the value, or the error is thrown as a text (the short forms of the library: fs.read(path), json.parse(text) ...)
    T take(self) {
        switch self^ {
            Result::Ok(_): {
                T out;                                         // the bytes of the value move out; the Result frees nothing of it later
                Mem::copy(@out, @self.Ok_value, sizeof(T));
                Mem::set(@self.Ok_value, 0, sizeof(T));
                return out;
            }
            Result::Err(e): Error::raise(e.message.c());
        }
        Error::raise("take of an Err");
    }
    bool is_ok(self) { return self.__tag == 0; }
    bool is_err(self) { return self.__tag == 1; }
    // the value (throws if it is an error)
    T unwrap(self) {
        switch self^ {
            Result::Ok(_): {
                T out;
                Mem::copy(@out, @self.Ok_value, sizeof(T));
                Mem::set(@self.Ok_value, 0, sizeof(T));
                return out;
            }
            Result::Err(e): __panic("unwrap of an Err");
        }
        __panic("unwrap of an Err");
    }
    // the value, or fallback
    T or(self, T fallback) {
        switch self^ {
            Result::Ok(_): {
                T out;
                Mem::copy(@out, @self.Ok_value, sizeof(T));
                Mem::set(@self.Ok_value, 0, sizeof(T));
                return out;
            }
            Result::Err(e): return fallback;
        }
        return fallback;
    }
};

// Arena: memory handed out in a row from one block and given back all at once.
//   Arena a;  a.init(4096);  int^ p = (int^)a.take(80);  ...  a.reset();  ...  a.free();
// take gives 8-byte aligned memory (zeroed), or null when the block is full.
struct Arena {
    i64^ base;
    i64 size;
    i64 used;
    void init(self, i64 bytes) {
        self.base = (i64^)Mem::alloc(bytes);
        self.size = bytes;
        self.used = 0;
    }
    void^ take(self, i64 bytes) {
        i64 n = (bytes + 7) / 8 * 8;
        if self.base == null || self.used + n > self.size { return null; }
        char^ b = (char^)self.base;
        void^ p = (void^)@b[self.used];
        Mem::set(p, 0, n);
        self.used += n;
        return p;
    }
    // everything taken so far is given back (the block stays)
    void reset(self) { self.used = 0; }
    i64 left(self) { return self.size - self.used; }
    void free(self) {
        if self.base != null { Mem::free((void^)self.base); }
        self.base = null;
        self.size = 0;
        self.used = 0;
    }
}

