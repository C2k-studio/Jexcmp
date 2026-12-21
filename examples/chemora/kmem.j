// kmem.j -- M1: the page allocator of the kernel. It owns the frames (4 KiB) of a region and counts them.
// Pure Jex with no machine access, so the same file is tried on the phone (test_kmem.jex) and inside the kernel on simucli.
// A frame is a number 0..frames-1; the address is base + number * 4096 (the caller adds the base).

int[] kmem_used;          // 1 = in use, 0 = free, one entry per frame
int kmem_n = 0;                // frames of the region
int kmem_busy = 0;             // frames in use now
int kmem_hint = 0;             // where the next search starts

void kmem_init(int frames) {
    kmem_used = arr(frames);
    for i = 0 < frames; i++ { kmem_used.push(0); }
    kmem_n = frames; kmem_busy = 0; kmem_hint = 0;
}

// a free frame, marked used; -1 when none is left
int kmem_alloc() {
    if kmem_busy == kmem_n { return -1; }
    for k = 0 < kmem_n; k++ {
        int f = (kmem_hint + k) % kmem_n;
        if kmem_used[f] == 0 { kmem_used[f] = 1; kmem_busy++; kmem_hint = (f + 1) % kmem_n; return f; }
    }
    return -1;
}

// give a frame back; false when the number is wrong or the frame was free (a double free)
bool kmem_free(int f) {
    if f < 0 || f >= kmem_n { return false; }
    if kmem_used[f] == 0 { return false; }
    kmem_used[f] = 0; kmem_busy--;
    return true;
}

void kmem_report() {
    jout << "pages: " << kmem_busy << " used, " << (kmem_n - kmem_busy) << " free of " << kmem_n << " (4 KiB each)\n";
}
