// cpu: threads and locks.   import cpu    using cpu::thread    using cpu::mutex
//
//   void work(void^ arg) { ... }
//   Thread t = create(work, @data);   t.join();      or  t.detach();
//   Mutex m;   m.lock();  ...  m.unlock();
//
// A Thread value is a handle: copies of it refer to the same thread. The thread runs on its own
// 1 MB stack (taken from the system); join() gives the stack back. A detached thread cannot free its
// own stack, so that memory stays until the program ends.

struct Mutex {
    i64 state;                         // 0 free, 1 taken, 2 taken and somebody waits

    void init(self) {
        self.state = 0;
    }
    void lock(self) {
        i64^ w = @self.state;
        i64 c = __cas(w, 0, 1);
        if c == 0 { return; }
        if c != 2 { c = __xchg(w, 2); }
        while c != 0 {
            Sys::futex(w, 128, 2);           // futex wait: sleep while the word is 2
            c = __xchg(w, 2);
        }
    }
    void unlock(self) {
        i64^ w = @self.state;
        i64 old = __xchg(w, 0);
        if old == 2 { Sys::futex(w, 129, 1); }     // futex wake: one waiter
    }
    // true if the lock was free and is now yours
    bool try_lock(self) {
        i64^ w = @self.state;
        return __cas(w, 0, 1) == 0;
    }
}

struct Thread {
    i64^ cb;                           // [0] thread id (the kernel makes it 0 when the thread ends), [1] stack, [2] size, [3] detached

    // start function(arg) in a new thread
    static Thread create(void(void^)^ f, void^ arg) {
        i64 size = 1048576;
        void^ stack = Sys::mmap(size);                         // the stack (zeroed)
        if stack == null { throw "cannot create the thread: no memory for its stack"; }
        i64 base = (i64)stack;
        i64^ cb = (i64^)Mem::alloc(32);
        if (i64)cb == 0 { throw "cannot create the thread: out of memory"; }
        cb[0] = 0;                                             // the kernel writes the thread id into the low 4 bytes and clears them at the end: the rest must be 0
        cb[1] = base;
        cb[2] = size;
        cb[3] = 0;
        i64 block = base + size - 1024;                        // the thread's own block (try/catch state) at the top
        std_mt = 1;                                            // from now on the heap is locked
        __out_unbuffer();
        i64 tid = __thread_start(f, arg, block, (i64)cb, block);
        if tid < 0 {
            Sys::munmap((void^)base, size);
            Mem::free(cb);
            throw "cannot create the thread";
        }
        Thread t;
        t.cb = cb;
        return t;
    }
    // wait until the thread has ended
    void join(self) {
        i64^ cb = self.cb;
        if (i64)cb == 0 { throw "join: this is not a running or finished thread"; }
        if cb[3] != 0 { throw "cannot join a detached thread"; }
        while true {
            i64 t = cb[0];                           // read once: if the thread ends between the test and the call, futex(.., t) finds a changed word and returns
            if t == 0 { break; }
            Sys::futex(cb, 0, t);                    // futex wait (not the private kind: the kernel wakes the shared one at thread exit)
        }
        Sys::munmap((void^)cb[1], cb[2]);                            // give the stack back
        Mem::free(cb);
        self.cb = null;
    }
    // let the thread run on its own; it cannot be joined any more
    void detach(self) {
        i64^ cb = self.cb;
        if (i64)cb == 0 { throw "detach: this is not a thread"; }
        if cb[3] != 0 { throw "the thread is already detached"; }
        cb[3] = 1;
    }
    bool is_running(self) {
        i64^ cb = self.cb;
        if (i64)cb == 0 { return false; }
        return cb[0] != 0;
    }
    // pause the calling thread for ms milliseconds
    static void sleep(i64 ms) {
        i64 ts[2];
        ts[0] = ms / 1000;
        ts[1] = ms % 1000 * 1000000;
        Sys::nanosleep(@ts);
    }
    static void yield() {
        Sys::yield();
    }
    static i64 id() {
        return Sys::gettid();
    }
}

