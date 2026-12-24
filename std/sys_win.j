// Sys on Windows: the functions behind Sys (std/sys.j) that talk to the system. std/sys_linux.j and std/sys_win.j have the same os_* names.
#if OS == "win"
// ---- files on Windows (the Linux side of Sys calls the kernel itself). A path is UTF-8 in the program and UTF-16 for Windows.
// the error of the last call as the negative number that Linux would give
i64 rt_winerr() {
    i64 e = syscall(W_GETLASTERROR) & 4294967295;
    if e == 2 || e == 3 { return -2; }          // no such file or folder
    if e == 5 || e == 32 { return -13; }        // not allowed, or in use
    if e == 80 || e == 183 { return -17; }      // it is there already
    if e == 145 { return -39; }                 // the folder is not empty
    if e == 267 { return -20; }                 // not a folder
    return -5;
}

// the UTF-16 form of a path into w (4096 places of 2 bytes); false: it does not fit
bool rt_wpath(char^ path, char^ w) {
    return (syscall(W_MULTIBYTETOWIDECHAR, 65001, 0, path, -1, w, 4096) & 4294967295) != 0;
}

// flags: the OPEN_* numbers; the result is the handle (used as the fd) or a negative number
i64 rt_open(char^ path, i64 flags) {
    char^ u = "/dev/urandom";
    i64 k = 0;
    while u[k] != 0 && path[k] == u[k] { k += 1; }
    if u[k] == 0 && path[k] == 0 { return RT_URANDOM; }
    char w[8192];
    if !rt_wpath(path, (char^)@w) { return -36; }
    i64 access = 2147483648;                                        // GENERIC_READ
    if (flags & 3) == 1 { access = 1073741824; }                    // GENERIC_WRITE
    if (flags & 3) == 2 { access = 3221225472; }
    if (flags & 1024) != 0 { access = 4; if (flags & 3) == 2 { access = 2147483652; } }   // FILE_APPEND_DATA: writes go to the end
    i64 how = 3;                                                    // OPEN_EXISTING
    if (flags & 512) != 0 { how = 5; }                              // TRUNCATE_EXISTING
    if (flags & 64) != 0 {
        how = 4;                                                    // OPEN_ALWAYS
        if (flags & 512) != 0 { how = 2; }                          // CREATE_ALWAYS
        if (flags & 128) != 0 { how = 1; }                          // CREATE_NEW
    }
    i64 ex[4];                                                      // CREATEFILE2_EXTENDED_PARAMETERS
    ex[0] = 32; ex[1] = 0; ex[2] = 0; ex[3] = 0;
    if (flags & 65536) != 0 { ex[1] = 33554432; }                   // a folder: FILE_FLAG_BACKUP_SEMANTICS
    i64 h = syscall(W_CREATEFILE2, @w, access, 7, how, @ex);
    if h == -1 { return rt_winerr(); }
    return h;
}

i64 rt_close(i64 fd) {
    if fd == RT_URANDOM { return 0; }
    if fd >= 0 && fd <= 2 { return 0; }
    if (syscall(W_CLOSEHANDLE, fd) & 4294967295) == 0 { return -9; }
    return 0;
}

// whence: 0 from the start, 1 from here, 2 from the end
i64 rt_lseek(i64 fd, i64 offset, i64 whence) {
    i64 at = 0;
    if (syscall(W_SETFILEPOINTEREX, rt_handle(fd), offset, @at, whence) & 4294967295) == 0 { return rt_winerr(); }
    return at;
}

i64 rt_unlink(char^ path) {
    char w[8192];
    if !rt_wpath(path, (char^)@w) { return -36; }
    if (syscall(W_DELETEFILEW, @w) & 4294967295) == 0 { return rt_winerr(); }
    return 0;
}

// a BOOL of Windows as 0 or the error
i64 rt_wbool(i64 r) {
    if (r & 4294967295) == 0 { return rt_winerr(); }
    return 0;
}

i64 rt_rmdir(char^ path) {
    char w[8192];
    if !rt_wpath(path, (char^)@w) { return -36; }
    return rt_wbool(syscall(W_REMOVEDIRECTORYW, @w));
}

i64 rt_mkdir(char^ path) {
    char w[8192];
    if !rt_wpath(path, (char^)@w) { return -36; }
    return rt_wbool(syscall(W_CREATEDIRECTORYW, @w, 0));
}

// an existing file at `to` is replaced, as on Linux
i64 rt_rename(char^ from, char^ to) {
    char a[8192];
    char b[8192];
    if !rt_wpath(from, (char^)@a) || !rt_wpath(to, (char^)@b) { return -36; }
    return rt_wbool(syscall(W_MOVEFILEEXW, @a, @b, 1));
}

i64 rt_chdir(char^ path) {
    char w[8192];
    if !rt_wpath(path, (char^)@w) { return -36; }
    return rt_wbool(syscall(W_SETCURRENTDIRECTORYW, @w));
}

// n bytes (little endian) of p at off
i64 rt_get(char^ p, i64 off, i64 n) {
    i64 v = 0;
    i64 k = n - 1;
    while k >= 0 { v = (v << 8) | (i64)p[off + k]; k -= 1; }
    return v;
}

void rt_put(char^ p, i64 off, i64 n, i64 v) {
    i64 k = 0;
    while k < n { p[off + k] = (char)((v >> (k * 8)) & 255); k += 1; }
}

// buf (144 bytes) gets what the stat of Linux x86-64 gives: the mode at 24, the size at 48, the time of the last change (seconds) at 88
void rt_fill_stat(char^ buf, i64 attr, i64 size, i64 filetime) {
    i64 k = 0;
    while k < 144 { buf[k] = (char)0; k += 1; }
    i64 mode = 33188;                                               // a file, rw-r--r--
    if (attr & 16) != 0 { mode = 16877; }                           // a folder, rwxr-xr-x
    rt_put(buf, 24, 4, mode);
    rt_put(buf, 48, 8, size);
    rt_put(buf, 88, 8, (filetime - 116444736000000000) / 10000000);
}

i64 rt_stat(char^ path, char^ buf) {
    char w[8192];
    if !rt_wpath(path, (char^)@w) { return -36; }
    char d[40];
    if (syscall(W_GETFILEATTRIBUTESEXW, @w, 0, @d) & 4294967295) == 0 { return rt_winerr(); }
    rt_fill_stat(buf, rt_get((char^)@d, 0, 4), (rt_get((char^)@d, 28, 4) << 32) | rt_get((char^)@d, 32, 4), rt_get((char^)@d, 20, 8));
    return 0;
}

i64 rt_fstat(i64 fd, char^ buf) {
    char d[56];
    if (syscall(W_GETFILEINFORMATIONBYHANDLE, rt_handle(fd), @d) & 4294967295) == 0 {
        if fd < 0 || fd > 2 { return rt_winerr(); }
        rt_fill_stat(buf, 0, 0, 116444736000000000);
        rt_put(buf, 24, 4, 8592);                                   // a standard stream that is not a file: a character device
        return 0;
    }
    rt_fill_stat(buf, rt_get((char^)@d, 0, 4), (rt_get((char^)@d, 32, 4) << 32) | rt_get((char^)@d, 36, 4), rt_get((char^)@d, 20, 8));
    return 0;
}

// n UTF-16 units at src (little endian) as UTF-8 into dst; the number of bytes
i64 rt_utf8(char^ src, i64 n, char^ dst) {
    i64 o = 0;
    i64 k = 0;
    while k < n {
        i64 c = rt_get(src, k * 2, 2);
        k += 1;
        if c >= 55296 && c < 56320 && k < n {                       // a pair of surrogates
            c = 65536 + ((c - 55296) << 10) + (rt_get(src, k * 2, 2) - 56320);
            k += 1;
        }
        if c < 128 { dst[o] = (char)c; o += 1; }
        else if c < 2048 { dst[o] = (char)(192 | (c >> 6)); dst[o + 1] = (char)(128 | (c & 63)); o += 2; }
        else if c < 65536 {
            dst[o] = (char)(224 | (c >> 12)); dst[o + 1] = (char)(128 | ((c >> 6) & 63)); dst[o + 2] = (char)(128 | (c & 63)); o += 3;
        } else {
            dst[o] = (char)(240 | (c >> 18)); dst[o + 1] = (char)(128 | ((c >> 12) & 63)); dst[o + 2] = (char)(128 | ((c >> 6) & 63));
            dst[o + 3] = (char)(128 | (c & 63)); o += 4;
        }
    }
    return o;
}

// the next entries of a folder as linux_dirent64 records: the bytes written, 0 at the end. A name is at most 1.5 times as long in this form
// as in the form of Windows, so Windows is asked for two thirds of the space.
i64 rt_getdents(i64 fd, char^ buf, i64 n) {
    char in[2048];
    i64 ask = n * 2 / 3;
    if ask > 2048 { ask = 2048; }
    if (syscall(W_GETFILEINFORMATIONBYHANDLEEX, fd, 10, @in, ask) & 4294967295) == 0 {      // FileIdBothDirectoryInfo
        i64 e = syscall(W_GETLASTERROR) & 4294967295;
        if e == 18 { return 0; }                                    // no more files
        if e == 24 { return -22; }                                  // the buffer is too small for one name
        return rt_winerr();
    }
    i64 at = 0;
    i64 o = 0;
    while true {
        char^ r = (char^)@in + at;
        i64 len = rt_utf8(r + 104, rt_get(r, 60, 4) / 2, buf + o + 19);
        i64 rec = (19 + len + 1 + 7) / 8 * 8;
        buf[o + 19 + len] = (char)0;
        rt_put(buf + o, 0, 8, rt_get(r, 96, 8));
        rt_put(buf + o, 8, 8, o + rec);
        rt_put(buf + o, 16, 2, rec);
        i64 kind = 8;                                               // DT_REG
        if (rt_get(r, 56, 4) & 16) != 0 { kind = 4; }               // DT_DIR
        buf[o + 18] = (char)kind;
        o += rec;
        i64 next = rt_get(r, 0, 4);
        if next == 0 { break; }
        at += next;
    }
    return o;
}

// ts = seconds, nanoseconds; the unit of Windows is a millisecond (a part of one counts as a whole one)
i64 rt_nanosleep(i64^ ts) {
    if ts[0] < 0 || ts[1] < 0 || ts[1] > 999999999 { return -22; }
    syscall(W_SLEEP, ts[0] * 1000 + (ts[1] + 999999) / 1000000);
    return 0;
}

// which 0: the time of day since 1970; 1: a clock that only goes forward
i64 rt_clock(i64 which, i64^ ts) {
    if which == 0 {
        i64 ft = 0;
        syscall(W_GETSYSTEMTIMEASFILETIME, @ft);
        ft -= 116444736000000000;                                  // 100 ns units from 1601 -> from 1970
        ts[0] = ft / 10000000;
        ts[1] = ft % 10000000 * 100;
        return 0;
    }
    if which != 1 { return -22; }
    i64 c = 0;
    i64 f = 0;
    syscall(W_QUERYPERFORMANCEFREQUENCY, @f);
    syscall(W_QUERYPERFORMANCECOUNTER, @c);
    ts[0] = c / f;
    ts[1] = c % f * 1000000000 / f;
    return 0;
}

// the path of the running program, UTF-8 with / (no 0 at the end); the length, or an error
i64 rt_self_exe(char^ buf, i64 n) {
    char w[8192];
    i64 len = syscall(W_GETMODULEFILENAMEW, 0, @w, 4096) & 4294967295;
    if len == 0 || len >= 4096 { return -34; }
    char u[12300];
    i64 m = rt_utf8((char^)@w, len, (char^)@u);
    if m > n { return -34; }
    i64 k = 0;
    while k < m { buf[k] = u[k]; if buf[k] == '\\' { buf[k] = '/'; } k += 1; }
    return m;
}

// the current folder with / between the parts; the result is the length with the 0 at the end, as on Linux
i64 rt_getcwd(char^ buf, i64 n) {
    char w[8192];
    i64 len = syscall(W_GETCURRENTDIRECTORYW, 4096, @w) & 4294967295;
    if len == 0 || len >= 4096 { return -34; }
    char u[12300];
    i64 m = rt_utf8((char^)@w, len, (char^)@u);
    if m + 1 > n { return -34; }
    i64 k = 0;
    while k < m { buf[k] = u[k]; if buf[k] == '\\' { buf[k] = '/'; } k += 1; }
    buf[m] = (char)0;
    return m + 1;
}
// the stat of ARM64 Linux (the mode at 16) from the one that rt_stat fills (the mode at 24)
i64 rt_stat64(i64 r, char^ x, char^ out) {
    if r != 0 { return r; }
    for i = 0 < 128; i++ { out[i] = (char)0; }
    rt_put(out, 16, 4, rt_get(x, 24, 4));
    rt_put(out, 48, 8, rt_get(x, 48, 8));
    rt_put(out, 88, 8, rt_get(x, 88, 8));
    return 0;
}

// one argument for the command line, by the rules that rt_win_args reads back: quotes round it when it needs them
void rt_quote(String line, char^ a) {
    i64 n = 0;
    bool plain = a[0] != 0;
    while a[n] != 0 { if a[n] == ' ' || a[n] == 9 || a[n] == '"' { plain = false; } n += 1; }
    if plain { for i = 0 < n; i++ { line.push(a[i]); } return; }
    line.push('"');
    i64 slashes = 0;
    for i = 0 < n; i++ {
        char c = a[i];
        if c == '\\' { slashes += 1; line.push(c); continue; }
        if c == '"' { for j = 0 < slashes + 1; j++ { line.push('\\'); } }
        slashes = 0;
        line.push(c);
    }
    for j = 0 < slashes; j++ { line.push('\\'); }
    line.push('"');
}

// starts the program of the command line (UTF-8); its output goes to out when out >= 0. The handle of the process, or an error.
i64 rt_win_spawn(char^ line, i64 out) {
    i64 chars = 0;
    while line[chars] != 0 { chars += 1; }
    char^ w = (char^)rt_mmap(chars * 2 + 16);
    if (syscall(W_MULTIBYTETOWIDECHAR, 65001, 0, line, -1, w, chars + 8) & 4294967295) == 0 { return -22; }
    i64 si[13];                                                     // STARTUPINFOW (104 bytes)
    for i = 0 < 13; i++ { si[i] = 0; }
    si[0] = 104;
    if out >= 0 {
        si[7] = 256 << 32;                                          // dwFlags (byte 60): STARTF_USESTDHANDLES
        si[10] = rt_handle(0); si[11] = out; si[12] = rt_handle(2);
    }
    i64 pi[3];
    pi[0] = 0; pi[1] = 0; pi[2] = 0;
    i64 a[10];
    a[0] = 0; a[1] = (i64)w; a[2] = 0; a[3] = 0; a[4] = 1; a[5] = 0; a[6] = 0; a[7] = 0; a[8] = (i64)@si; a[9] = (i64)@pi;
    i64 ok = syscall(W10_CREATEPROCESSW, @a) & 4294967295;
    i64 err = 0;
    if ok == 0 { err = rt_winerr(); }
    rt_munmap((i64)w, chars * 2 + 16);
    if ok == 0 { return err; }
    syscall(W_CLOSEHANDLE, pi[1]);
    return pi[0];
}

// waits for the process of the handle: its exit code
i64 rt_win_wait(i64 h) {
    syscall(W_WAITFORSINGLEOBJECT, h, 4294967295);
    i64 code = 0;
    if (syscall(W_GETEXITCODEPROCESS, h, @code) & 4294967295) == 0 { code = 127; }
    syscall(W_CLOSEHANDLE, h);
    return code & 4294967295;
}
// ---- sockets (ws2_32): the same numbers of arguments and the same sockaddr as on Linux
#define W_WSASTARTUP 65583
#define W_WSASOCKETW 65584
#define W_BIND 65585
#define W_LISTEN 65586
#define W_ACCEPT 65587
#define W_CONNECT 65588
#define W_SETSOCKOPT 65589
#define W_GETSOCKNAME 65590
#define W_SHUTDOWN 65591
#define W_CLOSESOCKET 65592
#define W_WSAGETLASTERROR 65593

struct SysOs {
    // the error of the last socket call as the negative number Linux would give
    static i64 net_error() {
        i64 e = syscall(W_WSAGETLASTERROR) & 4294967295;
        if e == 10048 { return -98; }                       // the address is in use
        if e == 10049 { return -99; }                       // the address cannot be had
        if e == 10060 { return -11; }                       // timed out (Linux says: try again)
        if e == 10061 { return -111; }                      // refused
        if e == 10035 { return -11; }
        if e == 10054 { return -104; }                      // reset
        if e == 10013 { return -13; }                       // not allowed
        return -5;
    }
    static i64 net_result(i64 r) {
        if (r & 4294967295) == 0 { return 0; }
        return SysOs::net_error();
    }
    // a socket that ReadFile and WriteFile can use (flags 0: not overlapped)
    static i64 socket_new(i64 type, i64 protocol) {
        char data[512];
        if (syscall(W_WSASTARTUP, 514, @data) & 4294967295) != 0 { return -5; }
        i64 s = syscall(W_WSASOCKETW, 2, type, protocol, 0, 0, 0);
        if s == 0 - 1 { return SysOs::net_error(); }
        return s;
    }
    static i64 accept_one(i64 fd) {
        i64 s = syscall(W_ACCEPT, fd, 0, 0);
        if s == 0 - 1 { return SysOs::net_error(); }
        return s;
    }
    // Windows has no socketpair: two ends of a connection over 127.0.0.1; fds gets two 32-bit numbers, like Linux
    static i64 pair(void^ fds) {
        i64 l = SysOs::socket_new(1, 6);
        if l < 0 { return l; }
        char a[16];
        for i = 0 < 16; i++ { a[i] = 0; }
        a[0] = 2; a[4] = 127; a[7] = 1;
        i32 n = 16;
        i64 r = SysOs::net_result(syscall(W_BIND, l, @a, 16));
        if r == 0 { r = SysOs::net_result(syscall(W_GETSOCKNAME, l, @a, @n)); }
        if r == 0 { r = SysOs::net_result(syscall(W_LISTEN, l, 1)); }
        i64 c = -1;
        i64 s = -1;
        if r == 0 { c = SysOs::socket_new(1, 6); if c < 0 { r = c; } }
        if r == 0 { r = SysOs::net_result(syscall(W_CONNECT, c, @a, 16)); }
        if r == 0 { s = SysOs::accept_one(l); if s < 0 { r = s; } }
        syscall(W_CLOSESOCKET, l);
        if r != 0 { if c >= 0 { syscall(W_CLOSESOCKET, c); } return r; }
        i32^ out = (i32^)fds;
        out[0] = (i32)c;
        out[1] = (i32)s;
        return 0;
    }
    // level 1 is SOL_SOCKET on Linux; the options that mean something else on Windows are left alone
    static i64 sockopt(i64 fd, i64 level, i64 name, void^ value, i64 len) {
        if level == 1 {
            if name == 2 || name == 15 { return 0; }          // reuse: on Windows it would let another program take the port
            if name == 20 || name == 21 {                     // receive / send time out: Windows takes milliseconds
                i64^ tv = (i64^)value;
                i64 ms = tv[0] * 1000 + tv[1] / 1000;
                i64 o = 4102; if name == 21 { o = 4101; }
                return SysOs::net_result(syscall(W_SETSOCKOPT, fd, 65535, o, @ms, 4));
            }
            return 0;
        }
        return SysOs::net_result(syscall(W_SETSOCKOPT, fd, level, name, value, len));
    }
    static i64 pipe(void^ fds) {
        i64 sa[3];                                                  // SECURITY_ATTRIBUTES: the ends can be inherited by a child
        sa[0] = 24; sa[1] = 0; sa[2] = 1;
        i64 r = 0;
        i64 w = 0;
        if (syscall(W_CREATEPIPE, @r, @w, @sa, 0) & 4294967295) == 0 { return rt_winerr(); }
        syscall(W_SETHANDLEINFORMATION, r, 1, 0);                   // the end that is read stays here
        i64^ out = (i64^)fds;
        out[0] = (r & 4294967295) | (w << 32);
        return 0;
    }
    static i64 dup2(i64 old, i64 fresh) { return -38; }
    static void exit(i64 code) { rt_exit(code); }
    static i64 getpid() { return syscall(W_GETCURRENTPROCESSID) & 4294967295; }
    static i64 gettid() { return syscall(W_GETCURRENTPROCESSID) & 4294967295; }
    static i64 pread(i64 fd, void^ buf, i64 n, i64 offset) { return SysOs::call(67, fd, (i64)buf, n, offset, 0, 0); }
    // an environment variable as UTF-8 into buf (with a 0): its length, or -1 when there is none (or it does not fit)
    static i64 getenv(char^ name, char^ buf, i64 n) {
        char wn[8192];
        if !rt_wpath(name, (char^)@wn) { return -1; }
        char w[8192];
        i64 len = syscall(W_GETENVIRONMENTVARIABLEW, @wn, @w, 4096) & 4294967295;
        if len >= 4096 { return -1; }
        if len == 0 && (syscall(W_GETLASTERROR) & 4294967295) == 203 { return -1; }
        char u[12300];
        i64 m = rt_utf8((char^)@w, len, (char^)@u);
        if m + 1 > n { return -1; }
        for k = 0 < m; k++ { buf[k] = u[k]; }
        buf[m] = (char)0;
        return m;
    }
    // Sys::call: the numbers of ARM64 Linux that have a Windows form (files, time, the end); any other one answers -38
    static i64 call(i64 number, i64 a0, i64 a1, i64 a2, i64 a3, i64 a4, i64 a5) {
        char x[144];
        if number == 63 { return rt_read(a0, (void^)a1, a2); }
        if number == 64 { return rt_write(a0, (void^)a1, a2); }
        if number == 57 { return rt_close(a0); }
        if number == 222 { if (a3 & 32) == 0 { return -38; } return rt_mmap(a1); }     // anonymous memory only
        if number == 215 { return rt_munmap(a0, a1); }
        if number == 56 || number == 257 { return rt_open((char^)a1, a2); }
        if number == 62 { return rt_lseek(a0, a1, a2); }
        if number == 67 || number == 68 {                              // read or write at a place of the file
            i64 at = rt_lseek(a0, a3, 0);
            if at < 0 { return at; }
            if number == 67 { return rt_read(a0, (void^)a1, a2); }
            return rt_write(a0, (void^)a1, a2);
        }
        if number == 80 { return rt_stat64(rt_fstat(a0, (char^)@x), (char^)@x, (char^)a1); }
        if number == 79 { return rt_stat64(rt_stat((char^)a1, (char^)@x), (char^)@x, (char^)a2); }
        if number == 17 { return rt_getcwd((char^)a0, a1); }
        if number == 34 { return rt_mkdir((char^)a1); }
        if number == 35 { if a2 != 0 { return rt_rmdir((char^)a1); } return rt_unlink((char^)a1); }
        if number == 38 { return rt_rename((char^)a1, (char^)a3); }
        if number == 61 { return rt_getdents(a0, (char^)a1, a2); }
        if number == 29 { return rt_ioctl(a0, a1, (void^)a2); }
        if number == 101 { return rt_nanosleep((i64^)a0); }
        if number == 113 { return rt_clock(a0, (i64^)a1); }
        if number == 93 || number == 94 { rt_exit(a0); }
        if number == 172 || number == 178 { return syscall(W_GETCURRENTPROCESSID) & 4294967295; }
        return -38;
    }
    static i64 ioctl(i64 fd, i64 request, void^ arg) {
        return rt_ioctl(fd, request, arg);
    }
    static i64 mmap(i64 n) {
        return rt_mmap(n);
    }
    static i64 munmap(i64 p, i64 n) {
        return rt_munmap(p, n);
    }
    static i64 open(char^ path, i64 flags, i64 mode) {
        return rt_open(path, flags);
    }
    // shortcut: FlushFileBuffers is not imported yet, so a Windows fsync reports success without forcing the data to the disk (add the import when a Windows program needs the guarantee)
    static i64 fsync(i64 fd) { return 0; }
    static i64 close(i64 fd) {
        // a socket is closed by closesocket; for any other handle it says "not a socket"
        if fd > 2 { if (syscall(W_CLOSESOCKET, fd) & 4294967295) == 0 { return 0; } }
        return rt_close(fd);
    }
    static i64 read(i64 fd, void^ buf, i64 n) {
        return rt_read(fd, buf, n);
    }
    static i64 write(i64 fd, void^ buf, i64 n) {
        return rt_write(fd, buf, n);
    }
    static i64 lseek(i64 fd, i64 offset, i64 whence) {
        return rt_lseek(fd, offset, whence);
    }
    static i64 unlink(char^ path) {
        return rt_unlink(path);
    }
    static i64 rmdir(char^ path) {
        return rt_rmdir(path);
    }
    static i64 rename(char^ from, char^ to) {
        return rt_rename(from, to);
    }
    static i64 mkdir(char^ path, i64 mode) {
        return rt_mkdir(path);
    }
    static i64 chmod(char^ path, i64 mode) {
        return -38;
    }
    static i64 stat(char^ path, void^ buf) {
        return rt_stat(path, (char^)buf);
    }
    static i64 fstat(i64 fd, void^ buf) {
        return rt_fstat(fd, (char^)buf);
    }
    static i64 readlink(char^ path, char^ buf, i64 n) {
        return -22;
    }
    static i64 getdents(i64 fd, void^ buf, i64 n) {
        return rt_getdents(fd, (char^)buf, n);
    }
    static i64 getcwd(char^ buf, i64 n) {
        return rt_getcwd(buf, n);
    }
    static i64 chdir(char^ path) {
        return rt_chdir(path);
    }
    static i64 yield() {
        rt_yield();
        return 0;
    }
    static i64 nanosleep(i64^ ts) {
        return rt_nanosleep(ts);
    }
    static i64 clock_gettime(i64 which, i64^ ts) {
        return rt_clock(which, ts);
    }
};
#end
