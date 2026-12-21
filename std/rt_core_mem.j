// the memory words of the CORE layer (used only when the runtime is left out: -nostd, #!nostd, #target bare): the order of the memory accesses.
// The full runtime has the same four calls in `struct Mem` (std/rt_mem.j) together with the heap.
struct Mem {
    // the order of the memory accesses (dmb): barrier = all, barrier_read = loads before, barrier_write = stores before, barrier_full = dsb
    static void barrier() { __mem_barrier(); }
    static void barrier_read() { __mem_barrier_read(); }
    static void barrier_write() { __mem_barrier_write(); }
    static void barrier_full() { __mem_barrier_full(); }
    // one access of the given width at an address (a device register, a table the hardware reads): never removed, merged or widened (decision 134.1)
    static i64 read8(i64 a) { u8^ p = (u8^)a; return (i64)p[0]; }
    static i64 read16(i64 a) { u16^ p = (u16^)a; return (i64)p[0]; }
    static i64 read32(i64 a) { u32^ p = (u32^)a; return (i64)p[0]; }
    static i64 read64(i64 a) { u64^ p = (u64^)a; return (i64)p[0]; }
    static void write8(i64 a, i64 v) { u8^ p = (u8^)a; p[0] = (u8)v; }
    static void write16(i64 a, i64 v) { u16^ p = (u16^)a; p[0] = (u16)v; }
    static void write32(i64 a, i64 v) { u32^ p = (u32^)a; p[0] = (u32)v; }
    static void write64(i64 a, i64 v) { u64^ p = (u64^)a; p[0] = (u64)v; }
}
