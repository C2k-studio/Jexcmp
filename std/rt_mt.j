// #multithread for i in a..b { ... }: the iterations are shared among several threads.
struct __Mt {
    // how many threads the machine can run at once (1 .. 16)
    static i64 cores() {
        char mask[128];
        i64 n = syscall(SYS_CPU_SET, 0, 128, @mask);               // sched_getaffinity
        if n <= 0 { return 4; }
        i64 c = 0;
        for i in 0..n {
            i64 b = mask[i];
            while b != 0 {
                c += b & 1;
                b = b >> 1;
            }
        }
        if c < 1 { c = 1; }
        if c > 16 { c = 16; }
        return c;
    }
    // worker = the address of the compiled loop body (it gets a block [frame of the caller, from, to]);
    // runs it on several threads, each with its own part of lo..hi, and waits for all of them
    static void run(i64 worker, i64 fp, i64 lo, i64 hi) {
        i64 n = hi - lo;
        if n <= 0 { return; }
        i64 parts = __Mt::cores();
        if parts > n { parts = n; }
        i64 size = 1048576;
        i64^ blk = (i64^)Mem::alloc(parts * 64);          // per part: [0] frame [1] from [2] to [3] thread id [4] stack
        if (i64)blk == 0 { __panic("out of memory"); }
        for p in 0..parts {
            blk[p * 8] = fp;
            blk[p * 8 + 1] = lo + n * p / parts;
            blk[p * 8 + 2] = lo + n * (p + 1) / parts;
            blk[p * 8 + 3] = 0;
            i64 base = syscall(SYS_MMAP, 0, size, 3, 34, -1, 0);
            if base < 0 { throw "cannot start the threads of the #multithread loop"; }
            blk[p * 8 + 4] = base;
            i64 top = base + size - 1024;
            std_mt = 1;
            __out_unbuffer();
            i64 tid = __thread_start(worker, (i64)blk + p * 64, top, (i64)blk + p * 64 + 24, top);
            if tid < 0 { throw "cannot start the threads of the #multithread loop"; }
        }
        for p in 0..parts {
            while blk[p * 8 + 3] != 0 {
                syscall(SYS_FUTEX, (i64)blk + p * 64 + 24, 0, blk[p * 8 + 3], 0, 0, 0);
            }
            syscall(SYS_MUNMAP, blk[p * 8 + 4], size);
        }
    }
}
