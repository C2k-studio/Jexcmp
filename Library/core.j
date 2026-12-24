// Sys on Linux: the functions behind Sys (std/sys.j) that talk to the system. std/sys_linux.j and std/sys_win.j have the same os_* names.
// the virtual root of Jaric (used by Sys on every build of the library)
struct SysVr {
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
        if SysVr::vr_system(path + 1, nl) { return path; }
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
};
#if OS != "win"
struct SysOs {
    static i64 pipe(void^ fds) { return syscall(SYS_PIPE, fds, 0); }
    static i64 dup2(i64 old, i64 fresh) { return syscall(SYS_DUP3, old, fresh, 0); }
    static void exit(i64 code) { syscall(SYS_EXIT_ALL, code); }
    static i64 getpid() { return syscall(SYS_GETPID); }
    static i64 gettid() { return syscall(SYS_GETTID); }
    static i64 pread(i64 fd, void^ buf, i64 n, i64 offset) { return syscall(SYS_PREAD, fd, buf, n, offset, 0, 0); }
    static i64 call(i64 number, i64 a0, i64 a1, i64 a2, i64 a3, i64 a4, i64 a5) {
        return syscall(number, a0, a1, a2, a3, a4, a5);
    }
    static i64 ioctl(i64 fd, i64 request, void^ arg) {
        return syscall(SYS_IOCTL, fd, request, arg, 0, 0, 0);
    }
    static i64 mmap(i64 n) {
        return syscall(SYS_MMAP, 0, n, MEM_READ | MEM_WRITE, MEM_COPY | MEM_ANON, -1, 0);
    }
    static i64 munmap(i64 p, i64 n) {
        return syscall(SYS_MUNMAP, p, n);
    }
    static i64 open(char^ path, i64 flags, i64 mode) {
        char vb[4096];
        return syscall(SYS_OPEN, FD_HERE, SysVr::vroot(path, (char^)@vb), flags, mode);
    }
    static i64 close(i64 fd) {
        return syscall(SYS_CLOSE, fd);
    }
    static i64 fsync(i64 fd) {
        return syscall(SYS_FSYNC, fd);
    }
    static i64 read(i64 fd, void^ buf, i64 n) {
        return syscall(SYS_READ, fd, buf, n);
    }
    static i64 write(i64 fd, void^ buf, i64 n) {
        return syscall(SYS_WRITE, fd, buf, n);
    }
    static i64 lseek(i64 fd, i64 offset, i64 whence) {
        return syscall(SYS_LSEEK, fd, offset, whence);
    }
    static i64 unlink(char^ path) {
        char vb[4096];
        return syscall(SYS_UNLINK, FD_HERE, SysVr::vroot(path, (char^)@vb), 0);
    }
    static i64 rmdir(char^ path) {
        char vb[4096];
        return syscall(SYS_UNLINK, FD_HERE, SysVr::vroot(path, (char^)@vb), 0x200);
    }
    static i64 rename(char^ from, char^ to) {
        char vb[4096];
        char vc[4096];
        return syscall(SYS_RENAME, FD_HERE, SysVr::vroot(from, (char^)@vb), FD_HERE, SysVr::vroot(to, (char^)@vc));
    }
    static i64 mkdir(char^ path, i64 mode) {
        char vb[4096];
        return syscall(SYS_MKDIR, FD_HERE, SysVr::vroot(path, (char^)@vb), mode);
    }
    static i64 chmod(char^ path, i64 mode) {
        char vb[4096];
        return syscall(SYS_CHMOD, FD_HERE, SysVr::vroot(path, (char^)@vb), mode, 0);
    }
    static i64 stat(char^ path, void^ buf) {
        char vb[4096];
        return syscall(SYS_STAT, FD_HERE, SysVr::vroot(path, (char^)@vb), buf, 0);
    }
    static i64 fstat(i64 fd, void^ buf) {
        return syscall(SYS_FSTAT, fd, buf, 0);
    }
    static i64 readlink(char^ path, char^ buf, i64 n) {
        char vb[4096];
        return syscall(SYS_READLINK, FD_HERE, SysVr::vroot(path, (char^)@vb), buf, n);
    }
    static i64 getdents(i64 fd, void^ buf, i64 n) {
        return syscall(SYS_GETDENTS, fd, buf, n);
    }
    static i64 getcwd(char^ buf, i64 n) {
        i64 r = syscall(SYS_GETCWD, buf, n);
        if r > 0 { return SysVr::vr_back(buf, r); }
        return r;
    }
    static i64 chdir(char^ path) {
        char vb[4096];
        return syscall(SYS_CHDIR, SysVr::vroot(path, (char^)@vb), 0, 0, 0, 0, 0);
    }
    static i64 yield() {
        return syscall(SYS_YIELD);
    }
    static i64 nanosleep(i64^ ts) {
        return syscall(SYS_NANOSLEEP, ts, 0);
    }
    static i64 clock_gettime(i64 which, i64^ ts) {
        return syscall(SYS_CLOCK, which, ts);
    }
};
#end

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
        if e == 11 { return "timed out: nothing came in the time that was given (30 seconds for a network call)"; }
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
                T out;                                         // the value and `out` swap places: `out` holds the value, the Result keeps the empty one that `T out;` made and frees it with itself (a copy over `out` leaked the header of a String: C9)
                Mem::swap_bytes((char^)@out, (char^)@self.Some_value, sizeof(T));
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
                T out;                                         // the value and `out` swap places: `out` holds the value, the Result keeps the empty one that `T out;` made and frees it with itself (a copy over `out` leaked the header of a String: C9)
                Mem::swap_bytes((char^)@out, (char^)@self.Some_value, sizeof(T));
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
                T out;                                         // the value and `out` swap places: `out` holds the value, the Result keeps the empty one that `T out;` made and frees it with itself (a copy over `out` leaked the header of a String: C9)
                Mem::swap_bytes((char^)@out, (char^)@self.Ok_value, sizeof(T));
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
                T out;                                         // the value and `out` swap places: `out` holds the value, the Result keeps the empty one that `T out;` made and frees it with itself (a copy over `out` leaked the header of a String: C9)
                Mem::swap_bytes((char^)@out, (char^)@self.Ok_value, sizeof(T));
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
                T out;                                         // the value and `out` swap places: `out` holds the value, the Result keeps the empty one that `T out;` made and frees it with itself (a copy over `out` leaked the header of a String: C9)
                Mem::swap_bytes((char^)@out, (char^)@self.Ok_value, sizeof(T));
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

