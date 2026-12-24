// The prelude: read in front of every program (unused functions are left out).
// Mem: a small heap. Every block has a 16-byte header: [size, next-free].

// ---- the calls into the operating system that the runtime makes. On Linux: the system calls. On Windows (OS == "win"): kernel32 through
// syscall(65536 + i, ...), with i the position of the function in the list of the compiler (pe_imp_name in jc_x64g.j; the W_ names are the same list).
#define W_BCRYPTGENRANDOM 65581            // bcrypt.dll (number 45 of the list of the compiler)
#define RT_URANDOM 2147418113             // the descriptor that stands for /dev/urandom
#define W_EXITPROCESS 65536
#define W_GETSTDHANDLE 65537
#define W_WRITEFILE 65538
#define W_READFILE 65539
#define W_VIRTUALALLOC 65540
#define W_VIRTUALFREE 65541
#define W_VIRTUALPROTECT 65542
#define W_SWITCHTOTHREAD 65543
#define W_GETCOMMANDLINEW 65544
#define W_CLOSEHANDLE 65545
#define W_GETLASTERROR 65546
#define W_GETCURRENTPROCESSID 65547
#define W_CREATEFILE2 65548
#define W_SETFILEPOINTEREX 65549
#define W_DELETEFILEW 65550
#define W_MULTIBYTETOWIDECHAR 65551
#define W_REMOVEDIRECTORYW 65552
#define W_CREATEDIRECTORYW 65553
#define W_MOVEFILEEXW 65554
#define W_GETFILEATTRIBUTESEXW 65555
#define W_GETFILEINFORMATIONBYHANDLE 65556
#define W_GETFILEINFORMATIONBYHANDLEEX 65557
#define W_GETCURRENTDIRECTORYW 65558
#define W_SETCURRENTDIRECTORYW 65559
#define W_SLEEP 65560
#define W_GETSYSTEMTIMEASFILETIME 65561
#define W_QUERYPERFORMANCECOUNTER 65562
#define W_QUERYPERFORMANCEFREQUENCY 65563
#define W_GETMODULEFILENAMEW 65564
#define W_GETCONSOLEMODE 65565
#define W_SETCONSOLEMODE 65566
#define W_GETCONSOLESCREENBUFFERINFO 65567
#define W_SETCONSOLEOUTPUTCP 65568
#define W_GETNUMBEROFCONSOLEINPUTEVENTS 65569
#define W_GETENVIRONMENTVARIABLEW 65570
#define W10_CREATEPROCESSW 131107
#define W_CREATEPIPE 65572
#define W_SETHANDLEINFORMATION 65573
#define W_WAITFORSINGLEOBJECT 65574
#define W_GETEXITCODEPROCESS 65575
#define W_GETENVIRONMENTSTRINGSW 65576

// a handle of Windows: 0, 1, 2 are the standard streams, any other number is the handle itself
i64 rt_handle(i64 fd) {
    i64 h = fd;
#if OS == "win"
    if fd >= 0 && fd < 3 {                                  // a program with its own window (simucli) puts a pipe handle in the word X64G_GLOBAL + 48 + 8 * fd of the global area
        i64^ g = (i64^)__gl();
        if g[6 + fd] != 0 { return g[6 + fd]; }
    }
    if fd == 0 { h = syscall(W_GETSTDHANDLE, -10); }
    else if fd == 1 { h = syscall(W_GETSTDHANDLE, -11); }
    else if fd == 2 { h = syscall(W_GETSTDHANDLE, -12); }
#end
    return h;
}

i64 rt_write(i64 fd, void^ p, i64 n) {
#if OS == "win"
    i64 w = 0;
    if (syscall(W_WRITEFILE, rt_handle(fd), p, n, @w, 0) & 4294967295) == 0 { return -5; }
    return w & 4294967295;
#else
    return syscall(SYS_WRITE, fd, p, n);
#end
}

i64 rt_read(i64 fd, void^ p, i64 n) {
#if OS == "win"
    i64 r = 0;
    if fd == RT_URANDOM {
        if (syscall(W_BCRYPTGENRANDOM, 0, p, n, 2) & 4294967295) != 0 { return -5; }
        return n;
    }
    if (syscall(W_READFILE, rt_handle(fd), p, n, @r, 0) & 4294967295) == 0 { return 0; }
    return r & 4294967295;
#else
    return syscall(SYS_READ, fd, p, n);
#end
}

// n bytes of zeroed memory (read + write); a negative number when there is none
i64 rt_mmap(i64 n) {
#if OS == "win"
    i64 b = syscall(W_VIRTUALALLOC, 0, n, 12288, 4);
    if b == 0 { return -12; }
    return b;
#else
    return syscall(SYS_MMAP, 0, n, 3, 34, -1, 0);
#end
}

i64 rt_munmap(i64 p, i64 n) {
#if OS == "win"
    syscall(W_VIRTUALFREE, p, 0, 32768);
    return 0;
#else
    return syscall(SYS_MUNMAP, p, n);
#end
}

// prot 0: no access (a guard page), else read + write
i64 rt_mprotect(i64 p, i64 n, i64 prot) {
#if OS == "win"
    i64 old = 0;
    i64 np = 4;
    if prot == 0 { np = 1; }
    syscall(W_VIRTUALPROTECT, p, n, np, @old);
    return 0;
#else
    return syscall(SYS_MPROTECT, p, n, prot);
#end
}

void rt_yield() {
#if OS == "win"
    syscall(W_SWITCHTOTHREAD);
#else
    syscall(SYS_YIELD);
#end
}

void rt_exit(i64 code) {
#if OS == "win"
    syscall(W_EXITPROCESS, code);
#else
    syscall(SYS_EXIT_ALL, code);
#end
}

#if OS == "win"
// text that goes to a console is UTF-8, and ESC sequences (colours, the cursor) work
void rt_console() {
    i64 mode = 0;
    i64 h = rt_handle(1);
    if (syscall(W_GETCONSOLEMODE, h, @mode) & 4294967295) == 0 { return; }      // not a console (a file, a pipe)
    syscall(W_SETCONSOLEMODE, h, (mode & 4294967295) | 5);
    syscall(W_SETCONSOLEOUTPUTCP, 65001);
}
#end

// the terminal. On Windows the three requests that programs use are made from the console: 0x5401 reads the settings and 0x5402 sets them (only the
// local flags at byte 12 count: ICANON clear = keys come one by one, arrows as ESC sequences), 0x5413 gives rows and columns.
i64 rt_ioctl(i64 fd, i64 req, void^ arg) {
#if OS == "win"
    i64 h = rt_handle(fd);
    char^ t = (char^)arg;
    i64 mode = 0;
    if (syscall(W_GETCONSOLEMODE, h, @mode) & 4294967295) == 0 { return -25; }
    mode &= 4294967295;
    if req == 21505 {
        for i = 0 < 36; i++ { t[i] = (char)0; }
        if fd != 0 || (mode & 2) != 0 { t[12] = (char)10; }                      // ICANON | ECHO
        return 0;
    }
    if req == 21506 {
        i64 bits = 7;                                                          // processed, line and echo input
        if (t[12] & 2) == 0 { bits = 512; }                                    // virtual terminal input
        if fd == 0 { syscall(W_SETCONSOLEMODE, h, (mode & (0 - 520)) | bits); }
        return 0;
    }
    if req == 21523 {
        char c[24];
        if (syscall(W_GETCONSOLESCREENBUFFERINFO, rt_handle(1), @c) & 4294967295) == 0 { return -25; }
        i64 left = (c[10] & 255) | ((c[11] & 255) << 8);
        i64 top = (c[12] & 255) | ((c[13] & 255) << 8);
        i64 cols = ((c[14] & 255) | ((c[15] & 255) << 8)) - left + 1;
        i64 rows = ((c[16] & 255) | ((c[17] & 255) << 8)) - top + 1;
        t[0] = (char)(rows & 255); t[1] = (char)(rows >> 8);
        t[2] = (char)(cols & 255); t[3] = (char)(cols >> 8);
        for i = 4 < 8; i++ { t[i] = (char)0; }
        return 0;
    }
    return -25;
#else
    return syscall(SYS_IOCTL, fd, req, arg);
#end
}


#if OS == "win"
// the command line of Windows (UTF-16, one text) as the block that the stack of Linux gives at the start: [argc, argv[0] .. argv[argc - 1], 0, 0]
// (the rules of the C runtime: spaces and tabs split, "..." groups, \" is a quote, 2n backslashes before a quote are n backslashes)
i64 rt_u16(char^ p, i64 k) {
    return (p[2 * k] & 255) | ((p[2 * k + 1] & 255) << 8);
}

// the UTF-8 bytes of the code point c at buf[o]: the new offset
i64 rt_put8(char^ buf, i64 o, i64 c) {
    if c < 128 { buf[o] = c; return o + 1; }
    if c < 2048 { buf[o] = 192 | (c >> 6); buf[o + 1] = 128 | (c & 63); return o + 2; }
    if c < 65536 { buf[o] = 224 | (c >> 12); buf[o + 1] = 128 | ((c >> 6) & 63); buf[o + 2] = 128 | (c & 63); return o + 3; }
    buf[o] = 240 | (c >> 18); buf[o + 1] = 128 | ((c >> 12) & 63); buf[o + 2] = 128 | ((c >> 6) & 63); buf[o + 3] = 128 | (c & 63);
    return o + 4;
}

i64 rt_win_args() {
    rt_console();
    char^ cmd = (char^)syscall(W_GETCOMMANDLINEW);
    i64 n = 0;
    while rt_u16(cmd, n) != 0 { n += 1; }
    char^ buf = (char^)rt_mmap(n * 4 + 16);
    char^ envw = (char^)syscall(W_GETENVIRONMENTSTRINGSW);
    i64 en = 0;                                                     // the length in UTF-16 units: the block ends with an empty entry
    i64 ec = 0;
    while rt_u16(envw, en) != 0 {
        while rt_u16(envw, en) != 0 { en += 1; }
        en += 1;
        ec += 1;
    }
    i64^ blk = (i64^)rt_mmap(8 * (n + ec + 8));
    i64 argc = 0;
    i64 o = 0;
    i64 i = 0;
    while true {
        while i < n && (rt_u16(cmd, i) == 32 || rt_u16(cmd, i) == 9) { i += 1; }
        if i >= n { break; }
        blk[1 + argc] = (i64)buf + o;
        argc += 1;
        i64 q = 0;
        while i < n {
            i64 c = rt_u16(cmd, i);
            if c == 92 {
                i64 k = 0;
                while i < n && rt_u16(cmd, i) == 92 { k += 1; i += 1; }
                if i < n && rt_u16(cmd, i) == 34 {
                    i64 b = 0;
                    while b < k / 2 { buf[o] = 92; o += 1; b += 1; }
                    if k % 2 == 1 { buf[o] = 34; o += 1; } else { q = 1 - q; }
                    i += 1;
                } else {
                    i64 b2 = 0;
                    while b2 < k { buf[o] = 92; o += 1; b2 += 1; }
                }
            } else if c == 34 {
                q = 1 - q;
                i += 1;
            } else if (c == 32 || c == 9) && q == 0 {
                break;
            } else {
                if c >= 55296 && c < 56320 && i + 1 < n {
                    i64 lo = rt_u16(cmd, i + 1);
                    c = 65536 + ((c - 55296) << 10) + (lo - 56320);
                    i += 1;
                }
                o = rt_put8(buf, o, c);
                i += 1;
            }
        }
        buf[o] = 0;
        o += 1;
    }
    blk[0] = argc;
    blk[1 + argc] = 0;
    blk[2 + argc] = 0;
    i64 at = argc + 2;                                              // after argv and its 0
    char^ ebuf = (char^)rt_mmap(en * 4 + 16);
    i64 eo = 0;
    i64 k = 0;
    bool home = false;
    char^ profile = null;
    while rt_u16(envw, k) != 0 {
        i64 start = eo;
        bool hidden = rt_u16(envw, k) == '=';                       // the entries "=C:=..." of Windows are not variables
        while rt_u16(envw, k) != 0 {
            i64 c = rt_u16(envw, k);
            k += 1;
            if c >= 55296 && c < 56320 && rt_u16(envw, k) != 0 { c = 65536 + ((c - 55296) << 10) + (rt_u16(envw, k) - 56320); k += 1; }
            eo = rt_put8(ebuf, eo, c);
        }
        k += 1;
        ebuf[eo] = 0;
        eo += 1;
        if hidden { eo = start; continue; }
        char^ v = ebuf + start;
        if v[0] == 'H' && v[1] == 'O' && v[2] == 'M' && v[3] == 'E' && v[4] == '=' { home = true; }
        if v[0] == 'U' && v[1] == 'S' && v[2] == 'E' && v[3] == 'R' && v[4] == 'P' && v[5] == 'R' && v[6] == 'O' && v[7] == 'F' && v[8] == 'I' && v[9] == 'L' && v[10] == 'E' && v[11] == '=' { profile = v + 12; }
        blk[at] = (i64)v;
        at += 1;
    }
    if !home && profile != null {                                   // programs look for HOME: the profile folder, with /
        char^ h = ebuf + eo;
        h[0] = 'H'; h[1] = 'O'; h[2] = 'M'; h[3] = 'E'; h[4] = '=';
        i64 q = 0;
        while profile[q] != 0 { if profile[q] == '\\' { h[5 + q] = '/'; } else { h[5 + q] = profile[q]; } q += 1; }
        h[5 + q] = 0;
        blk[at] = (i64)h;
        at += 1;
    }
    blk[at] = 0;
    return (i64)blk;
}
#end
i64 std_heap_cur;
i64 std_heap_end;
i64 std_chunk = 1048576;          // the size of the piece that the heap asks the system for (a #target machine makes it smaller than its heap)
i64 std_free_list;
i64 std_direct[64];                // blocks of 256 KB and more that have pages of their own (given back to the system by free)
i64 std_direct_n;
i64 std_mem_lock;                 // 0 free, 1 taken (threads share the heap)
i64 std_mt;                       // 1 once a thread was started: only then the heap is locked
i64 std_alloc_n;                  // blocks given out / given back (the -d build reports the difference at the end)
i64 std_free_n;
i64 std_cls[24];   // the size classes (with the header)
i64 std_cls_of[129];     // by need / 16: the class of a block (-1: bigger than the biggest class)
i64 std_cls_exact[129];  // by size / 16: the class whose size is exactly this, or -1
i64 std_free_cls[24];              // the free blocks of each class
i64 std_debug;                     // 1 in a -d build: the checks of Mem (a block freed twice, written after it was freed, the places of the leaks)
i64^ std_dbg_tab;                  // the live blocks in a -d build: [address, size, the function that made it], 32768 places (open addressing); 768 KB from mmap in debug_on (a big array here would push the arrays of the program far from the base of the globals)
i64 std_dbg_n;                     // how many live blocks the table holds
i64 std_dbg_full;                  // 1: the table was full once (the checks that need it are off)
i64 std_dbg_quar[64];              // the last blocks that were freed (a -d build keeps them filled with 221 for a while)
i64 std_dbg_qi;
i64 std_guard_n;                   // how many blocks of a -d build live in pages of their own (a guard page after each; at most 12000)

// builds the size classes of the heap (replaces the three initialised tables: their 282 values cost 2.2 KB of code in every program)
void __heap_tables() {
    i64 c = 0;
    i64 v = 32;
    while c < 7 { std_cls[c] = v; v += 16; c += 1; }
    i64 step = 32;
    v = 128;
    while step <= 256 {
        i64 k = 0;
        while k < 4 { v += step; std_cls[c] = v; c += 1; k += 1; }
        step = step * 2;
    }
    std_cls[23] = 2048;
    i64 n = 0;
    while n < 129 {
        i64 want = n * 16;
        i64 k = 0;
        while k < 23 && std_cls[k] < want { k += 1; }
        std_cls_of[n] = k;
        i64 e = 0 - 1;
        k = 0;
        while k < 23 { if std_cls[k] == want && e < 0 { e = k; } k += 1; }
        if n < 2 { e = 0 - 1; }
        std_cls_exact[n] = e;
        n += 1;
    }
}

// what `#require cpu "crc32"` runs at the start of main (ARM64 Linux): the bits of AT_HWCAP (the auxiliary vector after the environment); bit 7 is crc32.
// It is a function of the full runtime (it writes a message and ends the program), not of the machine words of the core layer.
void rt_cpu_require() {
    i64 i = argc() + 1;
    while (i64)arg(i) != 0 { i += 1; }
    i += 1;
    i64 cap = 0;
    while (i64)arg(i) != 0 {
        if (i64)arg(i) == 16 { cap = (i64)arg(i + 1); }
        i += 2;
    }
    if ((cap >> 7) & 1) == 0 {
        char^ msg = "this program needs the CPU extension crc32 (#require cpu \"crc32\"), and this CPU does not have it\n";
        i64 n = 0;
        while msg[n] != 0 { n += 1; }
        rt_write(2, msg, n);
        rt_exit(1);
    }
}

// a bug in the program (a null array, a position out of range, ...): say so and stop; try/catch cannot catch it
void __panic(char^ msg) {
    __flush();
    i64 n = 0;
    while msg[n] != 0 { n += 1; }
    rt_write(2, "panic: ", 7);
    rt_write(2, msg, n);
    rt_write(2, "\n", 1);
    // the functions that were running, innermost first (the frames are linked: [fp] = caller's fp, [fp + 8] = return address)
    i64^ fp = (i64^)__fp();
    i64^ tab = (i64^)__fntab();
    i64 depth = 0;
    while (i64)fp > 4096 && depth < 24 {
        i64 ret = fp[1];
        i64 best = 0 - 1;
        i64 k = 0;
        while tab[k * 2] != 0 {
            if tab[k * 2] < ret { best = k; }
            k += 1;
        }
        if best < 0 { break; }
        char^ name = (char^)tab[best * 2 + 1];
        rt_write(2, "  at ", 5);
        i64 i = 0;
        if name[0] == '_' && name[1] == '_' { i = 2; }              // a name of the library: __Arr__nullerr is shown as Arr::nullerr
        while name[i] != 0 {
            if name[i] == '_' && name[i + 1] == '_' {
                rt_write(2, "::", 2);
                i += 2;
            } else {
                rt_write(2, @name[i], 1);
                i += 1;
            }
        }
        rt_write(2, "\n", 1);
        fp = (i64^)fp[0];
        depth += 1;
    }
    rt_exit(134);
}

