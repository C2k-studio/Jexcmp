// The operating system as the compiler uses it. Linux: the same system calls as before (the numbers are those of ARM64, the x86-64 back end turns them).
// Windows: the services of the library. A compiler on Windows builds on one core and cannot start other programs.
#if OS == "win"
#import <stdlib>

char cos_path_sep() { return ';'; }               // C: has a colon of its own

void cos_exit(i64 code) { rt_exit(code); }
i64 cos_write(i64 fd, void^ p, i64 n) { return rt_write(fd, p, n); }
i64 cos_read(i64 fd, void^ p, i64 n) { return rt_read(fd, p, n); }
i64 cos_close(i64 fd) { return Sys::close(fd); }
i64 cos_open(char^ path, i64 flags, i64 mode) { return Sys::open(path, flags, mode); }
// st as the stat of ARM64 Linux, which the compiler reads: the mode at byte 16, the size at 48, the time of the last change at 88
i64 cos_stat(char^ path, i64^ st) {
    i64 x[18];
    i64 r = Sys::stat(path, @x);
    if r != 0 { return r; }
    for i = 0 < 16; i++ { st[i] = 0; }
    st[2] = x[3] & 4294967295;
    st[6] = x[6];
    st[11] = x[11];
    return 0;
}
i64 cos_unlink(char^ path) { return Sys::unlink(path); }
i64 cos_mkdir(char^ path, i64 mode) { return Sys::mkdir(path, mode); }
i64 cos_getdents(i64 fd, void^ buf, i64 n) { return Sys::getdents(fd, buf, n); }
i64 cos_clock(i64 which, i64^ ts) { return Sys::clock_gettime(which, ts); }
i64 cos_sleep(i64^ ts, i64 rem) { return Sys::nanosleep(ts); }
i64 cos_getcwd(char^ buf, i64 n) { return Sys::getcwd(buf, n); }
i64 cos_self_exe(char^ buf, i64 n) { return rt_self_exe(buf, n); }
i64 cos_ioctl(i64 fd, i64 req, void^ p) { return -25; }
i64 cos_ppoll(void^ fds, i64 n, void^ ts, i64 mask, i64 size) { return 0; }
i64 cos_affinity(i64 n, void^ mask) { return -38; }
char^ cos_shared(i64 n) { return (char^)-12; }
char^ cos_mem(i64 n) { return (char^)rt_mmap(n); }
i64 cos_touch(char^ path) { return 0; }
i64 cos_rename(char^ a, char^ b) { return Sys::rename(a, b); }
i64 cos_unshare(char^ p, i64 n) { return 0; }
i64 cos_fork() { return -38; }
i64 cos_exec(char^ path, void^ av, void^ envp) { return -38; }
i64 cos_wait(i64 pid, i64^ status, i64 options, i64 usage) { return -38; }
#else
char cos_path_sep() { return ':'; }
void cos_exit(i64 code) { syscall(94, code); }
i64 cos_write(i64 fd, void^ p, i64 n) { return syscall(64, fd, p, n); }
i64 cos_read(i64 fd, void^ p, i64 n) { return syscall(63, fd, p, n); }
i64 cos_close(i64 fd) { return syscall(57, fd); }
i64 cos_open(char^ path, i64 flags, i64 mode) { return syscall(56, -100, path, flags, mode); }
i64 cos_stat(char^ path, i64^ st) { return syscall(79, -100, path, st, 0); }
i64 cos_unlink(char^ path) { return syscall(35, -100, path, 0); }
i64 cos_mkdir(char^ path, i64 mode) { return syscall(34, -100, path, mode); }
i64 cos_getdents(i64 fd, void^ buf, i64 n) { return syscall(61, fd, buf, n); }
i64 cos_clock(i64 which, i64^ ts) { return syscall(113, which, ts); }
i64 cos_sleep(i64^ ts, i64 rem) { return syscall(101, ts, rem); }
i64 cos_getcwd(char^ buf, i64 n) { return syscall(17, buf, n); }
i64 cos_self_exe(char^ buf, i64 n) { return syscall(78, -100, "/proc/self/exe", buf, n); }
i64 cos_ioctl(i64 fd, i64 req, void^ p) { return syscall(29, fd, req, p); }
i64 cos_ppoll(void^ fds, i64 n, void^ ts, i64 mask, i64 size) { return syscall(73, fds, n, ts, mask, size); }
i64 cos_affinity(i64 n, void^ mask) { return syscall(123, 0, n, mask, 0, 0); }
char^ cos_shared(i64 n) { return (char^)syscall(222, 0, n, 3, 33, -1, 0); }
char^ cos_mem(i64 n) { return (char^)syscall(222, 0, n, 3, 34, -1, 0); }
i64 cos_touch(char^ path) { return syscall(88, -100, path, 0, 0); }
i64 cos_rename(char^ a, char^ b) { return syscall(38, -100, a, -100, b); }
i64 cos_unshare(char^ p, i64 n) { return syscall(215, p, n); }
i64 cos_fork() { return syscall(220, 17, 0, 0, 0, 0); }
i64 cos_exec(char^ path, void^ av, void^ envp) { return syscall(221, path, av, envp); }
i64 cos_wait(i64 pid, i64^ status, i64 options, i64 usage) { return syscall(260, pid, status, options, usage); }
#end
