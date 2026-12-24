// #multithread for i = a < b; i++ { ... }: the iterations are shared among several threads.
struct __Mt {
    // how many threads the machine can run at once (1 .. 16)
    static i64 cores() {
#if OS == "win"
        // Windows puts the number in NUMBER_OF_PROCESSORS (the name and the answer are UTF-16: 2 bytes a letter)
        char name[64];
        char value[64];
        char^ plain = "NUMBER_OF_PROCESSORS";
        i64 k = 0;
        while plain[k] != 0 { name[2 * k] = plain[k]; name[2 * k + 1] = (char)0; k += 1; }
        name[2 * k] = (char)0;
        name[2 * k + 1] = (char)0;
        i64 len = syscall(W_GETENVIRONMENTVARIABLEW, @name, @value, 32) & 4294967295;
        i64 c = 0;
        if len >= 1 && len < 32 {
            for i = 0 < len; i++ {
                i64 d = value[2 * i];
                if d >= 48 && d <= 57 { c = c * 10 + (d - 48); }
            }
        }
        if c < 1 { c = 4; }
        if c > 16 { c = 16; }
        return c;
#else
        char mask[128];
        i64 n = syscall(SYS_CPU_SET, 0, 128, @mask);               // sched_getaffinity
        if n <= 0 { return 4; }
        i64 c = 0;
        for i = 0 < n; i++ {
            i64 b = mask[i];
            while b != 0 {
                c += b & 1;
                b = b >> 1;
            }
        }
        if c < 1 { c = 1; }
        if c > 16 { c = 16; }
        return c;
#end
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
        for p = 0 < parts; p++ {
            blk[p * 8] = fp;
            blk[p * 8 + 1] = lo + n * p / parts;
            blk[p * 8 + 2] = lo + n * (p + 1) / parts;
            blk[p * 8 + 3] = 0;
            i64 base = rt_mmap(size);
            if base < 0 { throw "cannot start the threads of the #multithread loop"; }
            blk[p * 8 + 4] = base;
            i64 top = base + size - 1024;
            std_mt = 1;
            __out_unbuffer();
            i64 tid = __thread_start(worker, (i64)blk + p * 64, top, (i64)blk + p * 64 + 24, top);
            if tid < 0 { throw "cannot start the threads of the #multithread loop"; }
        }
        for p = 0 < parts; p++ {
            while blk[p * 8 + 3] != 0 {
#if OS == "win"
                syscall(W_SWITCHTOTHREAD);
#else
                syscall(SYS_FUTEX, (i64)blk + p * 64 + 24, 0, blk[p * 8 + 3], 0, 0, 0);
#end
            }
            rt_munmap(blk[p * 8 + 4], size);
        }
    }
}
