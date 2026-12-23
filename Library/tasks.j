// tasks (part of the compiler since 1.2.49.13: the words spawn, await, async, chan load it; #import <tasks> still works) -- a function that runs on its own thread and gives a value (Task), and a queue between threads (Channel<T>).   #import <cpu>  #import <tasks>   (needs jexcmp 1.2.1.0; license: MPL-2.0)
//   int square(void^ arg) { int n = (int)arg; return n * n; }
//   Task t = Task::run(square, (void^)12);       // starts at once on a new thread
//   ...other work...
//   int r = t.wait();                            // 144; waits if it is not ready; call it once. t.ready() tells without waiting.
//   Channel<int> c = Channel<int>::make();       // an unbounded queue; many writers and readers are fine
//   c.send(5);   int v = c.receive();            // receive() waits until a value comes, or returns the zero value when the channel is closed and empty
//   bool got; int w = c.try_receive(@got);       // never waits
//   c.close();   c.is_closed();                  // after close(), send() is ignored and receive() drains what is left
// The words spawn and await (the compiler turns  spawn f(a, b)  into  spawn2<R>((void^)f, a, b)  with R = the type that f returns, and  await t  into  t.wait()):
//   Task<int> t = spawn square(12);   int r = await t;      // t.ready() tells without waiting; a function may have 0 to 6 arguments of whole-number, bool, char or pointer types
//   The arguments are copied when spawn runs. A decimal number or a String argument is not supported yet (the compiler says so).
// A task must not throw out of its function (catch inside). A Channel is a handle: copies of it share the queue.
#import <cpu>

void task_main(void^ arg) {
    i64^ b = (i64^)arg;                                  // [0] function, [1] argument, [2] result, [3] done
    i64(void^)^ f = (i64(void^)^)b[0];
    i64 r = f((void^)b[1]);
    b[2] = r;
    Atomic::add(@b[3], 1);
}

struct Task {
    i64^ blk;
    Thread th;
    bool waited;

    static Task run(i64(void^)^ f, void^ arg) {
        Task t;
        t.blk = (i64^)Mem::alloc(32);
        t.blk[0] = (i64)f;
        t.blk[1] = (i64)arg;
        t.blk[2] = 0;
        t.blk[3] = 0;
        t.waited = false;
        t.th = Thread::create(task_main, (void^)@t.blk[0]);
        return t;
    }

    bool ready(self) { return self.blk[3] != 0; }

    // the value of the function; waits for it
    i64 wait(self) {
        if !self.waited {
            self.th.join();
            self.waited = true;
        }
        return self.blk[2];
    }
}

struct Channel<T> {
    i64^ state;                  // [0] mutex, [1] closed
    T[] items;
    i64^ head;                   // [0] index of the next item to read

    static Channel<T> make() {
        Channel<T> c;
        c.state = (i64^)Mem::alloc(16);
        c.state[0] = 0;
        c.state[1] = 0;
        c.items = arr(16);
        c.head = (i64^)Mem::alloc(8);
        c.head[0] = 0;
        return c;
    }

    void send(self, T v) {
        i64^ w = @self.state[0];
        while __cas(w, 0, 1) != 0 { Thread::yield(); }
        if self.state[1] == 0 { self.items.push(v); }
        __xchg(w, 0);
    }

    T try_receive(self, bool^ got) {
        T zero;
        Mem::set(@zero, 0, sizeof(T));
        i64^ w = @self.state[0];
        while __cas(w, 0, 1) != 0 { Thread::yield(); }
        if self.head[0] < self.items.len {
            T v = self.items[self.head[0]];
            self.head[0] += 1;
            __xchg(w, 0);
            got[0] = true;
            return v;
        }
        __xchg(w, 0);
        got[0] = false;
        return zero;
    }

    T receive(self) {
        T zero;
        Mem::set(@zero, 0, sizeof(T));
        while true {
            bool got = false;
            T v = self.try_receive(@got);
            if got { return v; }
            if self.state[1] != 0 {
                bool again = false;
                T v2 = self.try_receive(@again);
                if again { return v2; }
                return zero;
            }
            Thread::sleep(1);
        }
        return zero;
    }

    void close(self) { __xchg(@self.state[1], 1); }
    bool is_closed(self) { return self.state[1] != 0; }
    // gives the queue back; the variable that holds the channel does it at its end, so call it only when no other copy of the handle is used any more
    void release(self) { self.items.free(); Mem::free((void^)self.state); Mem::free((void^)self.head); }
}

// ---------------------------------------------------------------- Task<R>: what `spawn f(args)` gives
struct TaskCell {
    i64 f; i64 n; i64 a0; i64 a1; i64 a2; i64 a3; i64 a4; i64 a5;
    i64 r; i64 done;
    Thread th;
}

void task_body(void^ p) {
    TaskCell^ c = (TaskCell^)p;
    i64 r = 0;
    if c^.n == 0 { i64()^ f = (i64()^)c^.f; r = f(); }
    else if c^.n == 1 { i64(i64)^ f = (i64(i64)^)c^.f; r = f(c^.a0); }
    else if c^.n == 2 { i64(i64, i64)^ f = (i64(i64, i64)^)c^.f; r = f(c^.a0, c^.a1); }
    else if c^.n == 3 { i64(i64, i64, i64)^ f = (i64(i64, i64, i64)^)c^.f; r = f(c^.a0, c^.a1, c^.a2); }
    else if c^.n == 4 { i64(i64, i64, i64, i64)^ f = (i64(i64, i64, i64, i64)^)c^.f; r = f(c^.a0, c^.a1, c^.a2, c^.a3); }
    else if c^.n == 5 { i64(i64, i64, i64, i64, i64)^ f = (i64(i64, i64, i64, i64, i64)^)c^.f; r = f(c^.a0, c^.a1, c^.a2, c^.a3, c^.a4); }
    else { i64(i64, i64, i64, i64, i64, i64)^ f = (i64(i64, i64, i64, i64, i64, i64)^)c^.f; r = f(c^.a0, c^.a1, c^.a2, c^.a3, c^.a4, c^.a5); }
    c^.r = r;
    Atomic::add(@c^.done, 1);
}

struct Task<R> {
    TaskCell^ c;
    bool waited;
    // waits until the function has ended and gives its result (the same value again if called twice)
    R wait(self) {
        if !self.waited { self.c^.th.join(); self.waited = true; }
        R v;
        i64 raw = self.c^.r;
        Mem::copy((void^)@v, (void^)@raw, sizeof(R));
        return v;
    }
    bool ready(self) { return self.c^.done != 0; }
}

TaskCell^ task_cell(void^ f, i64 n, i64 a0, i64 a1, i64 a2, i64 a3, i64 a4, i64 a5) {
    TaskCell^ c = (TaskCell^)Mem::alloc(sizeof(TaskCell));
    c^.f = (i64)f; c^.n = n; c^.a0 = a0; c^.a1 = a1; c^.a2 = a2; c^.a3 = a3; c^.a4 = a4; c^.a5 = a5; c^.r = 0; c^.done = 0;
    c^.th = Thread::create(task_body, (void^)c);
    return c;
}

Task<R> task_wrap<R>(TaskCell^ c) {
    Task<R> t;
    t.c = (TaskCell^)(i64)c;                 // the cell belongs to the task: the cast says that the pointer is kept on purpose
    t.waited = false;
    return t;
}

Task<R> spawn0<R>(void^ f) { return task_wrap<R>(task_cell(f, 0, 0, 0, 0, 0, 0, 0)); }
Task<R> spawn1<R>(void^ f, i64 a) { return task_wrap<R>(task_cell(f, 1, a, 0, 0, 0, 0, 0)); }
Task<R> spawn2<R>(void^ f, i64 a, i64 b) { return task_wrap<R>(task_cell(f, 2, a, b, 0, 0, 0, 0)); }
Task<R> spawn3<R>(void^ f, i64 a, i64 b, i64 c) { return task_wrap<R>(task_cell(f, 3, a, b, c, 0, 0, 0)); }
Task<R> spawn4<R>(void^ f, i64 a, i64 b, i64 c, i64 d) { return task_wrap<R>(task_cell(f, 4, a, b, c, d, 0, 0)); }
Task<R> spawn5<R>(void^ f, i64 a, i64 b, i64 c, i64 d, i64 e) { return task_wrap<R>(task_cell(f, 5, a, b, c, d, e, 0)); }
Task<R> spawn6<R>(void^ f, i64 a, i64 b, i64 c, i64 d, i64 e, i64 g) { return task_wrap<R>(task_cell(f, 6, a, b, c, d, e, g)); }

// the same, but it waits at once and gives the result: what `await spawn f(args)` means
R spawnw0<R>(void^ f) { Task<R> t = spawn0<R>(f); return t.wait(); }
R spawnw1<R>(void^ f, i64 a) { Task<R> t = spawn1<R>(f, a); return t.wait(); }
R spawnw2<R>(void^ f, i64 a, i64 b) { Task<R> t = spawn2<R>(f, a, b); return t.wait(); }
R spawnw3<R>(void^ f, i64 a, i64 b, i64 c) { Task<R> t = spawn3<R>(f, a, b, c); return t.wait(); }
R spawnw4<R>(void^ f, i64 a, i64 b, i64 c, i64 d) { Task<R> t = spawn4<R>(f, a, b, c, d); return t.wait(); }
R spawnw5<R>(void^ f, i64 a, i64 b, i64 c, i64 d, i64 e) { Task<R> t = spawn5<R>(f, a, b, c, d, e); return t.wait(); }
R spawnw6<R>(void^ f, i64 a, i64 b, i64 c, i64 d, i64 e, i64 g) { Task<R> t = spawn6<R>(f, a, b, c, d, e, g); return t.wait(); }

// ---------------------------------------------------------------- Chan<T>: what `chan<T> name(n)` gives (a queue between tasks, spec 130.4)
// `chan<T> c(n);` is `Chan<T> c = Chan<T>::make(n);`. `await c.send(x)` waits while the queue holds n values and gives true (false: the channel is
// closed); `await c.recv()` waits for a value and gives Option<T> (None when the channel is closed and empty). They wait by sleeping 1 ms between
// looks (the same as Channel<T>): a scheduler will make them cheaper. n = 0 is taken as 1 (a real hand-over is not made yet).
struct Sent {
    bool ok;
    bool wait(self) { return self.ok; }
}

struct Recvd<T> {
    Option<T> v;
    Option<T> wait(self) { return self.v; }
}

struct Chan<T> {
    Channel<T> q;
    i64 cap;

    static Chan<T> make(i64 cap) {
        Chan<T> c;
        c.q = Channel<T>::make();
        c.cap = cap;
        if c.cap < 1 { c.cap = 1; }
        return c;
    }

    i64 len(self) { return self.q.items.len - self.q.head[0]; }

    Sent send(self, T v) {
        Sent r;
        r.ok = true;
        while self.len() >= self.cap {
            if self.q.is_closed() { r.ok = false; return r; }
            Thread::sleep(1);
        }
        if self.q.is_closed() { r.ok = false; return r; }
        self.q.send(v);
        return r;
    }

    Recvd<T> recv(self) {
        Recvd<T> r;
        while true {
            bool got = false;
            T v = self.q.try_receive(@got);
            if got { r.v = Option<T>::Some(v); return r; }
            if self.q.is_closed() {
                bool again = false;
                T v2 = self.q.try_receive(@again);
                if again { r.v = Option<T>::Some(v2); return r; }
                r.v = Option<T>::None;
                return r;
            }
            Thread::sleep(1);
        }
        return r;
    }

    void close(self) { self.q.close(); }
    bool is_closed(self) { return self.q.is_closed(); }
    void free(self) { self.q.release(); }
}

// the calls in the style of the other libraries: Tasks::run(f, arg) is Task::run(f, arg) (asked by the library window, 2026-12-23)
struct Tasks {
    static Task run(i64(void^)^ f, void^ arg) { return Task::run(f, arg); }
}

