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
