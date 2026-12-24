// Map<K,V> and Set<T>: hash tables (open addressing, linear probing). K and T can be int, char, double,
// pointers or String. Both have a free(self) method, so a local one is freed at the end of its block.

struct Map<K, V> {
    K[] keys;
    V[] vals;
    i64[] st;                  // 0 empty, 1 used, 2 deleted
    i64 len;                   // how many keys
    i64 used;                  // used + deleted places

    // the place of key k, or -1
    i64 find(self, K k) {
        if self.st == null { return -1; }
        i64 mask = self.st.len - 1;
        i64 i = __hash(k) & mask;
        while true {
            i64 s = self.st[i];
            if s == 0 { return -1; }
            if s == 1 && self.keys[i] == k { return i; }
            i = (i + 1) & mask;
        }
        return -1;
    }
    bool has(self, K k) {
        return self.find(k) >= 0;
    }
    // the value of key k (throws "key not found")
    V get(self, K k) {
        i64 i = self.find(k);
        if i < 0 { throw "key not found"; }
        return self.vals[i];
    }
    // the value of key k as an Option: Some(value) or None
    Option<V> try_get(self, K k) {
        i64 i = self.find(k);
        if i < 0 { return Option<V>::None; }
        return Option<V>::Some(self.vals[i]);
    }
    void put(self, K k, V v) {
        if self.st == null { self.rehash(8); }
        if (self.used + 1) * 4 > self.st.len * 3 { self.rehash(self.st.len * 2); }
        i64 mask = self.st.len - 1;
        i64 i = __hash(k) & mask;
        i64 tomb = -1;
        while true {
            i64 s = self.st[i];
            if s == 0 { break; }
            if s == 2 && tomb < 0 { tomb = i; }
            if s == 1 && self.keys[i] == k {
                self.vals[i] = v;
                return;
            }
            i = (i + 1) & mask;
        }
        if tomb >= 0 {
            i = tomb;
        } else {
            self.used += 1;
        }
        self.keys[i] = k;
        self.vals[i] = v;
        self.st[i] = 1;
        self.len += 1;
    }
    // true if key k was there
    bool remove(self, K k) {
        i64 i = self.find(k);
        if i < 0 { return false; }
        self.st[i] = 2;
        self.len -= 1;
        return true;
    }
    void rehash(self, i64 cap) {
        K[] ok = self.keys;
        V[] ov = self.vals;
        i64[] os = self.st;
        self.keys = arr(cap);
        self.keys.resize(cap);
        self.vals = arr(cap);
        self.vals.resize(cap);
        self.st = arr(cap);
        self.st.resize(cap);
        self.len = 0;
        self.used = 0;
        if os != null {
            for i = 0 < os.len; i++ {
                if os[i] == 1 { self.put(ok[i], ov[i]); }
            }
            ok.free();
            ov.free();
            os.free();
        }
    }
    // a new array with the keys (in table order)
    K[] keys_list(self) {
        K[] r = arr(self.len + 1);
        if self.st != null {
            for i = 0 < self.st.len; i++ {
                if self.st[i] == 1 { r.push(self.keys[i]); }
            }
        }
        return r;
    }
    V[] values_list(self) {
        V[] r = arr(self.len + 1);
        if self.st != null {
            for i = 0 < self.st.len; i++ {
                if self.st[i] == 1 { r.push(self.vals[i]); }
            }
        }
        return r;
    }
    void free(self) {
        self.keys.free();
        self.vals.free();
        self.st.free();
        self.len = 0;
        self.used = 0;
    }
}

struct Set<T> {
    T[] items;
    i64[] st;
    i64 len;
    i64 used;

    i64 find(self, T x) {
        if self.st == null { return -1; }
        i64 mask = self.st.len - 1;
        i64 i = __hash(x) & mask;
        while true {
            i64 s = self.st[i];
            if s == 0 { return -1; }
            if s == 1 && self.items[i] == x { return i; }
            i = (i + 1) & mask;
        }
        return -1;
    }
    bool has(self, T x) {
        return self.find(x) >= 0;
    }
    // true if x was new
    bool add(self, T x) {
        if self.find(x) >= 0 { return false; }
        if self.st == null { self.rehash(8); }
        if (self.used + 1) * 4 > self.st.len * 3 { self.rehash(self.st.len * 2); }
        i64 mask = self.st.len - 1;
        i64 i = __hash(x) & mask;
        while self.st[i] == 1 { i = (i + 1) & mask; }
        if self.st[i] == 0 { self.used += 1; }
        self.items[i] = x;
        self.st[i] = 1;
        self.len += 1;
        return true;
    }
    bool remove(self, T x) {
        i64 i = self.find(x);
        if i < 0 { return false; }
        self.st[i] = 2;
        self.len -= 1;
        return true;
    }
    void rehash(self, i64 cap) {
        T[] oi = self.items;
        i64[] os = self.st;
        self.items = arr(cap);
        self.items.resize(cap);
        self.st = arr(cap);
        self.st.resize(cap);
        self.len = 0;
        self.used = 0;
        if os != null {
            for i = 0 < os.len; i++ {
                if os[i] == 1 { self.add(oi[i]); }
            }
            oi.free();
            os.free();
        }
    }
    T[] items_list(self) {
        T[] r = arr(self.len + 1);
        if self.st != null {
            for i = 0 < self.st.len; i++ {
                if self.st[i] == 1 { r.push(self.items[i]); }
            }
        }
        return r;
    }
    void free(self) {
        self.items.free();
        self.st.free();
        self.len = 0;
        self.used = 0;
    }
}

// ---------------------------------------------------------------------------------------------- sorting and searching
// Written with the type: sort_by<int>(a, less). `less(x, y)` is true when x must come before y; the sort is stable (merge sort, one
// buffer of the same length) and takes n log n steps.

void sort_by<T>(T[] a, bool(T, T)^ less) {
    i64 n = a.len;
    if n < 2 { return; }
    T[] tmp = arr(n);
    tmp.resize(n);
    i64 width = 1;
    while width < n {
        i64 lo = 0;
        while lo < n {
            i64 mid = lo + width;
            if mid > n { mid = n; }
            i64 hi = lo + width * 2;
            if hi > n { hi = n; }
            i64 i = lo;
            i64 j = mid;
            i64 k = lo;
            while i < mid && j < hi {
                if less(a[j], a[i]) {
                    tmp[k] = a[j];
                    j += 1;
                } else {
                    tmp[k] = a[i];
                    i += 1;
                }
                k += 1;
            }
            while i < mid { tmp[k] = a[i]; i += 1; k += 1; }
            while j < hi { tmp[k] = a[j]; j += 1; k += 1; }
            lo += width * 2;
        }
        for q = 0 < n; q++ { a[q] = tmp[q]; }
        width *= 2;
    }
    tmp.free();
}

// the first place i of the sorted array a where a[i] >= x (a.len when there is none)
i64 lower_bound<T>(T[] a, T x) {
    i64 lo = 0;
    i64 hi = a.len;
    while lo < hi {
        i64 mid = lo + (hi - lo) / 2;
        if a[mid] < x { lo = mid + 1; } else { hi = mid; }
    }
    return lo;
}

// the first place i where a[i] > x
i64 upper_bound<T>(T[] a, T x) {
    i64 lo = 0;
    i64 hi = a.len;
    while lo < hi {
        i64 mid = lo + (hi - lo) / 2;
        if a[mid] <= x { lo = mid + 1; } else { hi = mid; }
    }
    return lo;
}

// the place of x in the sorted array a, or -1
i64 binary_search<T>(T[] a, T x) {
    i64 i = lower_bound<T>(a, x);
    if i < a.len && a[i] == x { return i; }
    return -1;
}

// ---------------------------------------------------------------------------------------------- Queue, Deque, Heap
// Queue<T>: first in, first out (a ring buffer). Deque<T>: also at the front. Heap<T>: the smallest element (by `<`) comes out first.
// Each has len and free(self); pop / front / back on an empty one throw "empty".

struct Queue<T> {
    T[] items;
    i64 head;
    i64 len;

    void push(self, T x) {
        if self.items == null { self.items = arr(8); self.items.resize(8); }
        i64 cap = self.items.len;
        if self.len == cap {
            T[] bigger = arr(cap * 2);
            bigger.resize(cap * 2);
            for i = 0 < self.len; i++ { bigger[i] = self.items[(self.head + i) % cap]; }
            self.items.free();
            self.items = bigger;
            self.head = 0;
            cap = cap * 2;
        }
        self.items[(self.head + self.len) % cap] = x;
        self.len += 1;
    }
    T front(self) {
        if self.len == 0 { throw "empty"; }
        return self.items[self.head];
    }
    T pop(self) {
        if self.len == 0 { throw "empty"; }
        T x = self.items[self.head];
        self.head = (self.head + 1) % self.items.len;
        self.len -= 1;
        return x;
    }
    void free(self) {
        self.items.free();
        self.head = 0;
        self.len = 0;
    }
}

struct Deque<T> {
    T[] items;
    i64 head;
    i64 len;

    void grow(self) {
        if self.items == null { self.items = arr(8); self.items.resize(8); }
        i64 cap = self.items.len;
        if self.len == cap {
            T[] bigger = arr(cap * 2);
            bigger.resize(cap * 2);
            for i = 0 < self.len; i++ { bigger[i] = self.items[(self.head + i) % cap]; }
            self.items.free();
            self.items = bigger;
            self.head = 0;
        }
    }
    void push_back(self, T x) {
        self.grow();
        i64 cap = self.items.len;
        self.items[(self.head + self.len) % cap] = x;
        self.len += 1;
    }
    void push_front(self, T x) {
        self.grow();
        i64 cap = self.items.len;
        self.head = (self.head + cap - 1) % cap;
        self.items[self.head] = x;
        self.len += 1;
    }
    T front(self) {
        if self.len == 0 { throw "empty"; }
        return self.items[self.head];
    }
    T back(self) {
        if self.len == 0 { throw "empty"; }
        return self.items[(self.head + self.len - 1) % self.items.len];
    }
    T pop_front(self) {
        if self.len == 0 { throw "empty"; }
        T x = self.items[self.head];
        self.head = (self.head + 1) % self.items.len;
        self.len -= 1;
        return x;
    }
    T pop_back(self) {
        if self.len == 0 { throw "empty"; }
        self.len -= 1;
        return self.items[(self.head + self.len) % self.items.len];
    }
    // the element number i from the front
    T get(self, i64 i) {
        if i < 0 || i >= self.len { throw "index out of range"; }
        return self.items[(self.head + i) % self.items.len];
    }
    void free(self) {
        self.items.free();
        self.head = 0;
        self.len = 0;
    }
}

struct Heap<T> {
    T[] items;
    i64 len;

    void push(self, T x) {
        if self.items == null { self.items = arr(8); }
        self.items.push(x);
        i64 i = self.len;
        self.len += 1;
        while i > 0 {
            i64 p = (i - 1) / 2;
            if self.items[i] < self.items[p] {
                T t = self.items[i];
                self.items[i] = self.items[p];
                self.items[p] = t;
                i = p;
            } else {
                i = 0;
            }
        }
    }
    T top(self) {
        if self.len == 0 { throw "empty"; }
        return self.items[0];
    }
    T pop(self) {
        if self.len == 0 { throw "empty"; }
        T r = self.items[0];
        self.len -= 1;
        self.items[0] = self.items[self.len];
        self.items.pop();
        i64 i = 0;
        bool go = true;
        while go {
            i64 l = i * 2 + 1;
            i64 m = i;
            if l < self.len && self.items[l] < self.items[m] { m = l; }
            if l + 1 < self.len && self.items[l + 1] < self.items[m] { m = l + 1; }
            if m == i {
                go = false;
            } else {
                T t = self.items[i];
                self.items[i] = self.items[m];
                self.items[m] = t;
                i = m;
            }
        }
        return r;
    }
    void free(self) {
        self.items.free();
        self.len = 0;
    }
}

// ---------------------------------------------------------------------------------------------- Span<T>
// A view of a part of an array: no copy, no ownership (nothing to free; do not `push` to the array while a span of it is alive).
//   Span<int> s = span<int>(a, 1, 5);      // the elements 1, 2, 3, 4 of a
//   s.get(0)  s.set(0, 9)  s.len  s.sub(1, 3)  s.to_array()
// A write through the span changes the array. The index is checked (throws "span index out of range").

struct Span<T> {
    T[] base;
    i64 off;
    i64 len;

    T get(self, i64 i) {
        if i < 0 || i >= self.len { throw "span index out of range"; }
        return self.base[self.off + i];
    }
    void set(self, i64 i, T x) {
        if i < 0 || i >= self.len { throw "span index out of range"; }
        self.base[self.off + i] = x;
    }
    // the part lo .. hi of this span (a view of the same array)
    Span<T> sub(self, i64 lo, i64 hi) {
        if lo < 0 || hi > self.len || lo > hi { throw "span range out of range"; }
        Span<T> r = {self.base, self.off + lo, hi - lo};
        return r;
    }
    // a new array with a copy of the elements (the caller frees it)
    T[] to_array(self) {
        T[] r = arr(self.len + 1);
        for i = 0 < self.len; i++ { r.push(self.base[self.off + i]); }
        return r;
    }
}

Span<T> span<T>(T[] a, i64 lo, i64 hi) {
    if lo < 0 || hi > a.len || lo > hi { throw "span range out of range"; }
    Span<T> r = {a, lo, hi - lo};
    return r;
}

// Pool<T>: a fixed stock of equal things (bullets, particles, connections). The places are made once; take() gives one in a few
// instructions (null when all are in use, unless the pool may grow), give(p) puts it back. A place never moves and never fragments, so a
// program that runs for days uses the same memory. The free places form a list inside themselves (no extra memory for the list); one bit
// for each place says if it is taken, so a give of a place twice or of a place of another pool is found at once (it throws).
//   pool<Bullet> bullets(1000);         // the word `pool` of the language: the same as  Pool<Bullet> bullets = Pool<Bullet>::make(1000, 0);
//   pool<Bullet> g;  ...  g.size(1000, 0);   // a global has no size at its declaration: it is given in main, once
//   Bullet^ b = bullets.take();         // a place filled with zeros, or null
//   bullets.give(b);
//   jout << bullets.used << " of " << bullets.cap << "\n";
// pool<T> name(n, grow) adds a block of n places when it is full. Do not call a method of a struct `init`: that name is the constructor.
void pool_poke(i64 a, i64 v) { i64^ w = (i64^)a; w[0] = v; }
i64 pool_peek(i64 a) { i64^ w = (i64^)a; return w[0]; }

struct Pool<T> {
    i64 want;          // the places of a block
    i64 more;          // 1: a new block when full
    i64 stride;        // the bytes of a place (a multiple of 8, at least 8)
    i64 head;          // the address of the first free place, 0 = none
    i64 used;          // the places that are taken
    i64 cap;           // all the places
    i64[] blocks;      // the address of each block
    i64[] bits;        // one bit for each place: 1 = taken

    static Pool<T> make(i64 n, i64 grow) {
        Pool<T> p;
        p.want = n;
        p.more = grow;
        p.setup();
        return p;
    }

    // a pool that was declared with no size (a global: `pool<T> name;`) gets its places here, once, before the first take
    void size(self, i64 n, i64 grow) {
        if self.cap != 0 { throw "pool: the pool has its places already"; }
        self.want = n;
        self.more = grow;
        self.setup();
    }

    void setup(self) {
        if self.want <= 0 { return; }
        self.stride = (sizeof(T) + 7) / 8 * 8;
        if self.stride < 8 { self.stride = 8; }
        self.blocks = arr(2);
        self.bits = arr(4);
        self.add_block();
    }

    bool add_block(self) {
        i64 per = self.want;
        i64 base = (i64)Mem::alloc(per * self.stride);
        if base == 0 { return false; }
        for i = 0 < per; i++ {
            i64 a = base + i * self.stride;
            i64 nx = 0;
            if i + 1 < per { nx = a + self.stride; }
            pool_poke(a, nx);
        }
        if self.head != 0 { pool_poke(base + (per - 1) * self.stride, self.head); }       // the new block goes in front of the free list
        self.head = base;
        self.blocks.push(base);
        i64 words = (self.blocks.len * per + 63) / 64;
        while self.bits.len < words { self.bits.push(0); }
        self.cap += per;
        return true;
    }

    // the number of a place (block * places + place), or -1 when the address is not a place of this pool
    i64 id_of(self, i64 a) {
        i64 per = self.want;
        for b = 0 < self.blocks.len; b++ {
            i64 base = self.blocks[b];
            if a >= base && a < base + per * self.stride && (a - base) % self.stride == 0 { return b * per + (a - base) / self.stride; }
        }
        return 0 - 1;
    }

    T^ take(self) {
        if self.head == 0 {
            if self.more == 0 || self.want <= 0 || !self.add_block() { return null; }
        }
        i64 a = self.head;
        self.head = pool_peek(a);
        for i = 0 < (self.stride / 8); i++ { pool_poke(a + i * 8, 0); }
        i64 id = self.id_of(a);
        self.bits[id / 64] = self.bits[id / 64] | (1 << (id % 64));
        self.used += 1;
        return (T^)a;
    }

    void give(self, T^ p) {
        i64 a = (i64)p;
        i64 id = self.id_of(a);
        if id < 0 { throw "pool: give of a place that is not of this pool"; }
        if ((self.bits[id / 64] >> (id % 64)) & 1) == 0 { throw "pool: give of a place that is not taken (given twice?)"; }
        self.bits[id / 64] = self.bits[id / 64] xor (1 << (id % 64));
        pool_poke(a, self.head);
        self.head = a;
        self.used -= 1;
    }

    void free(self) {
        if self.cap == 0 { return; }
        for b = 0 < self.blocks.len; b++ { Mem::free((char^)self.blocks[b]); }
        self.blocks.free();
        self.bits.free();
        self.head = 0;
        self.used = 0;
        self.cap = 0;
    }
}
