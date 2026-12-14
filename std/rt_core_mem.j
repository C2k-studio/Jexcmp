// the memory words of the CORE layer (used only when the runtime is left out: -nostd, #!nostd, #target bare): the order of the memory accesses.
// The full runtime has the same four calls in `struct Mem` (std/rt_mem.j) together with the heap.
struct Mem {
    // the order of the memory accesses (dmb): barrier = all, barrier_read = loads before, barrier_write = stores before, barrier_full = dsb
    static void barrier() { __mem_barrier(); }
    static void barrier_read() { __mem_barrier_read(); }
    static void barrier_write() { __mem_barrier_write(); }
    static void barrier_full() { __mem_barrier_full(); }
}
