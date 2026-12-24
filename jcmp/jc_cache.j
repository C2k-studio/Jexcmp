// The cache of the back end (docs/design/16-separate-compilation.md, stage A).
// A function of the code pass has a key: a hash of its text with the numbers of the local labels (L123) renumbered in order of
// appearance, mixed with the same hash of every function it can call (the inliner reads their bodies).
// -xcachestat DIR only counts how many keys are already in DIR/keys.txt and adds the new ones; nothing else changes.
// -cache DIR uses the cache: a function whose key has a file DIR/<key>.fn takes its final text from there and the back end skips it;
// the other functions run the back end as usual and are stored. The text of a function is cut out with the marker lines ;F n and ;E n.

i64^ cc_h;               // hash of the text of the function
i64^ cc_nh;              // hash of its name
i64^ cc_key;             // the key (text + everything it calls + the options)
i64^ cc_from;            // first line of the function in out_buf
i64^ cc_to;              // end (after the last line)
i64^ cc_e0;              // its calls: index of the first one in cc_edge
i64^ cc_e1;
i64^ cc_edge;          // index of a function whose name appears in the text
i64^ cc_okf;             // 1: the function can be cached (its labels are all its own)
i64^ cc_hit;             // 1: its final text is in the cache
i64^ cc_emark;
i64^ cc_tab;            // hash of a function name -> index + 1
i64 cc_n;
i64 cc_ne;
i64^ cc_seen;
i64 cc_stamp;
i64^ cc_stack;
i64^ cc_lnum;
i64^ cc_ldef;
i64 cc_ln;
i64 cc_flags;
i64 cc_fresh;
i64 cc_wlen;
i64 cc_hits;
i64 cc_stored;
char^ cc_fbuf;

i64 cc_mix(i64 h, i64 v) {
    i64 x = (h xor v) * 1099511628211;
    return x xor (x >> 29);
}

bool cc_alnum(i64 c) {
    return (c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_';
}

// a label token: L and digits only; returns the end of the token or -1
i64 cc_label_end(char^ b, i64 i, i64 lim) {
    if b[i] != 'L' || i + 1 >= lim || b[i + 1] < '0' || b[i + 1] > '9' { return -1; }
    i64 j = i + 1;
    while j < lim && b[j] >= '0' && b[j] <= '9' { j += 1; }
    if j < lim && cc_alnum(b[j]) { return -1; }
    return j;
}

i64 cc_ordinal(i64 num) {
    i64 k = 0;
    while k < cc_ln {
        if cc_lnum[k] == num { return k; }
        k += 1;
    }
    if cc_ln >= 8192 { return -1; }
    cc_lnum[cc_ln] = num;
    cc_ldef[cc_ln] = 0;
    cc_ln += 1;
    return cc_ln - 1;
}

i64 cc_lookup(i64 th) {
    i64 s = (th >> 3) & 32767;
    while cc_tab[s] != 0 {
        if cc_nh[cc_tab[s] - 1] == th { return cc_tab[s] - 1; }
        s = (s + 1) & 32767;
    }
    return -1;
}

// the text of the function f: hash with the labels renumbered, the calls (every name of a function in the text), the check that the labels are its own
void cc_hash_function(i64 f) {
    i64 a = cc_from[f];
    i64 b = cc_to[f];
    i64 h = 1469598103934665603;
    cc_ln = 0;
    cc_okf[f] = 1;
    i64 i = a;
    while i < b {
        i64 c = out_buf[i];
        bool start = cc_alnum(c) && (i == a || !cc_alnum(out_buf[i - 1]));
        if start {
            i64 le = cc_label_end(out_buf, i, b);
            if le > 0 {
                i64 num = 0;
                i64 j = i + 1;
                while j < le { num = num * 10 + (out_buf[j] - '0'); j += 1; }
                i64 ord = cc_ordinal(num);
                if ord < 0 { cc_okf[f] = 0; ord = 0; }
                if le < b && out_buf[le] == ':' && (i == a || out_buf[i - 1] == 10) { cc_ldef[ord] = 1; }
                h = cc_mix(h, 7654321 + ord);
                i = le;
            } else {
                i64 j = i;
                i64 th = 1469598103934665603;
                while j < b && cc_alnum(out_buf[j]) {
                    th = cc_mix(th, out_buf[j]);
                    j += 1;
                }
                h = cc_mix(h, th);
                i64 g = cc_lookup(th);
                if g >= 0 && g != f && cc_emark[g] != f + 1 && cc_ne < 262144 {
                    cc_emark[g] = f + 1;
                    cc_edge[cc_ne] = g;
                    cc_ne += 1;
                }
                i = j;
            }
        } else {
            h = cc_mix(h, c);
            i += 1;
        }
    }
    i64 k = 0;
    while k < cc_ln {
        if cc_ldef[k] == 0 { cc_okf[f] = 0; }
        k += 1;
    }
    cc_h[f] = h;
}

// the functions of out_buf, the same limits as ir_run uses
void cc_scan() {
    cc_n = 0;
    cc_ne = 0;
    i64 t = 0;
    while t < 32768 { cc_tab[t] = 0; t += 1; }
    i64 i = 0;
    while i < out_len {
        i64 en = rg_end(i);
        if rg_is_func(i) && cc_n < 8000 {
            i64 p = i;
            bool done = false;
            bool seen_epi = false;
            bool seen_exit = false;
            bool is_main = rg_has(i, "main:\n");
            while p < out_len && !done {
                i64 pe = rg_end(p);
                if p != i && rg_is_func(p) { break; }
                if rg_has(p, "ldr x29, [sp, #0]") { seen_epi = true; }
                if seen_epi && rg_has(p, "ret\n") { done = true; }
                if is_main && rg_has(p, "mov x8, 94\n") { seen_exit = true; }
                if is_main && seen_exit && rg_has(p, "svc 0\n") { done = true; }
                p = pe + 1;
            }
            i64 nh = 1469598103934665603;
            i64 q = i;
            while q < en - 1 {
                nh = cc_mix(nh, out_buf[q]);
                q += 1;
            }
            cc_nh[cc_n] = nh;
            cc_from[cc_n] = i;
            cc_to[cc_n] = p;
            cc_emark[cc_n] = 0;
            i64 s = (nh >> 3) & 32767;
            while cc_tab[s] != 0 { s = (s + 1) & 32767; }
            cc_tab[s] = cc_n + 1;
            cc_n += 1;
            i = p;
        } else {
            i = en + 1;
        }
    }
    i64 f = 0;
    while f < cc_n {
        cc_e0[f] = cc_ne;
        cc_hash_function(f);
        cc_e1[f] = cc_ne;
        f += 1;
    }
}

// the key: the text of the function and of everything it can reach by calls (the sum does not depend on the order), and the options
void cc_keys() {
    cc_flags = cc_mix(al_to, fr_on);
    cc_flags = cc_mix(cc_flags, inl_off);
    cc_flags = cc_mix(cc_flags, ir_max);
    cc_flags = cc_mix(cc_flags, ir_min);
    cc_flags = cc_mix(cc_flags, ir_mode);
    cc_flags = cc_mix(cc_flags, ir_opt);
    cc_flags = cc_mix(cc_flags, ir_pre);
    cc_flags = cc_mix(cc_flags, opt_debug);
    cc_flags = cc_mix(cc_flags, opt_fma);
    cc_flags = cc_mix(cc_flags, opt_peep);
    cc_flags = cc_mix(cc_flags, opt_rot);
    cc_flags = cc_mix(cc_flags, opt_dst);
    cc_flags = cc_mix(cc_flags, opt_regs);
    cc_flags = cc_mix(cc_flags, reserve_mask);       // #reserve x19: the registers the program keeps for itself
    cc_flags = cc_mix(cc_flags, bare_mode);
    i64 v = 0;
    char^ vs = JCMP_VERSION;
    while vs[v] != 0 { cc_flags = cc_mix(cc_flags, vs[v]); v += 1; }
    cc_flags = cc_mix(cc_flags, cc_self_hash());           // the compiler itself: a build of another compiler (even of the same version) never uses these entries
    i64 f = 0;
    while f < cc_n {
        cc_stamp += 1;
        i64 sp = 1;
        cc_stack[0] = f;
        cc_seen[f] = cc_stamp;
        i64 sum = 0;
        i64 cnt = 0;
        while sp > 0 {
            sp -= 1;
            i64 g = cc_stack[sp];
            if g != f {
                sum = sum + cc_mix(cc_h[g], 99);
                cnt += 1;
            }
            i64 e = cc_e0[g];
            while e < cc_e1[g] {
                i64 t = cc_edge[e];
                if cc_seen[t] != cc_stamp && sp < 8191 {
                    cc_seen[t] = cc_stamp;
                    cc_stack[sp] = t;
                    sp += 1;
                }
                e += 1;
            }
        }
        cc_key[f] = cc_mix(cc_mix(cc_mix(cc_h[f], sum), cnt), cc_flags);
        f += 1;
    }
}

// a hash of the bytes of this compiler (its own file)
i64 cc_self_hash() {
    i64 h = 1469598103934665603;
    i64 fd = cos_open("/proc/self/exe", 0, 0);
    if fd < 0 { return h; }
    i64^ w = (i64^)cc_fbuf;
    while true {
        i64 n = cos_read(fd, cc_fbuf, 4194304);
        if n <= 0 { break; }
        i64 words = n / 8;
        i64 i = 0;
        while i < words {
            h = cc_mix(h, w[i]);
            i += 1;
        }
        i64 rest = n - words * 8;
        i = 0;
        while i < rest {
            h = cc_mix(h, cc_fbuf[words * 8 + i]);
            i += 1;
        }
        h = cc_mix(h, n);
    }
    cos_close(fd);
    return h;
}

// make the folder and the folders above it; false when it cannot be done
bool cc_mkdir_p(char^ dir) {
    char part[300];
    i64 n = str_len(dir);
    if n == 0 || n > 280 { return false; }
    i64 i = 1;
    while i <= n {
        if i == n || dir[i] == '/' {
            i64 k = 0;
            while k < i { part[k] = dir[k]; k += 1; }
            part[i] = 0;
            cos_mkdir(@part, 493);
        }
        i += 1;
    }
    i64 fd = cos_open(dir, 16384, 0);
    if fd < 0 { return false; }
    cos_close(fd);
    return true;
}

void cc_hex(i64 v, char^ dst) {
    i64 k = 0;
    while k < 16 {
        i64 nib = (v >> (60 - k * 4)) & 15;
        if nib < 10 { dst[k] = '0' + nib; } else { dst[k] = 'a' + nib - 10; }
        k += 1;
    }
}

void cc_path(i64 f, char^ path, char^ ext) {
    str_copy(path, cc_dir, 250);
    append_text(path, "/");
    char hx[20];
    cc_hex(cc_key[f], @hx);
    hx[16] = 0;
    append_text(path, @hx);
    append_text(path, ext);
}

// ---- writing into as_src (the scratch buffer until the assembler runs)
void cc_putc(i64 c) {
    as_src[cc_wlen] = c;
    cc_wlen += 1;
}

void cc_put_range(char^ b, i64 a, i64 e) {
    i64 k = a;
    while k < e { cc_putc(b[k]); k += 1; }
}

void cc_put_text(char^ t) {
    i64 k = 0;
    while t[k] != 0 { cc_putc(t[k]); k += 1; }
}

void cc_put_num(i64 n) {
    char d[24];
    i64 k = 0;
    if n == 0 { d[0] = '0'; k = 1; }
    while n > 0 {
        d[k] = '0' + n % 10;
        n = n / 10;
        k += 1;
    }
    while k > 0 { k -= 1; cc_putc(d[k]); }
}

void cc_marker(char^ kind, i64 f) {
    cc_put_text(kind);
    cc_put_num(f);
    cc_putc(10);
}

void cc_die(char^ why) {
    write_err("jexcmp: cache: ");
    write_err(why);
    write_err(" (run without -cache, or delete the folder of the cache)\n");
    cos_exit(1);
}

void cc_back() {
    i64 k = 0;
    while k < cc_wlen { out_buf[k] = as_src[k]; k += 1; }
    out_len = cc_wlen;
}

// the line starts with the marker (";F " or ";E ") and the number; returns the number or -1
i64 cc_marker_num(i64 st, char^ kind) {
    if !rg_has(st, kind) { return -1; }
    i64 j = st + 3;
    i64 n = 0;
    while out_buf[j] >= '0' && out_buf[j] <= '9' { n = n * 10 + (out_buf[j] - '0'); j += 1; }
    return n;
}

// the text of a function, normalised: the labels are L0, L1 ... in order of appearance; false when a label is not defined in the text
bool cc_put_normalised(i64 a, i64 e) {
    cc_ln = 0;
    i64 i = a;
    while i < e {
        i64 c = out_buf[i];
        bool start = cc_alnum(c) && (i == a || !cc_alnum(out_buf[i - 1]));
        i64 le = -1;
        if start { le = cc_label_end(out_buf, i, e); }
        if le > 0 {
            i64 num = 0;
            i64 j = i + 1;
            while j < le { num = num * 10 + (out_buf[j] - '0'); j += 1; }
            i64 ord = cc_ordinal(num);
            if ord < 0 { return false; }
            if le < e && out_buf[le] == ':' && (i == a || out_buf[i - 1] == 10) { cc_ldef[ord] = 1; }
            cc_putc('L');
            cc_put_num(ord);
            i = le;
        } else {
            cc_putc(c);
            i += 1;
        }
    }
    i64 k = 0;
    while k < cc_ln {
        if cc_ldef[k] == 0 { return false; }
        k += 1;
    }
    return true;
}

// the text of the cache file, with the labels given new numbers (cc_fresh + the ordinal)
void cc_put_fresh(i64 n) {
    i64 top = 0;
    i64 i = 0;
    while i < n {
        i64 c = cc_fbuf[i];
        bool start = cc_alnum(c) && (i == 0 || !cc_alnum(cc_fbuf[i - 1]));
        i64 le = -1;
        if start { le = cc_label_end(cc_fbuf, i, n); }
        if le > 0 {
            i64 num = 0;
            i64 j = i + 1;
            while j < le { num = num * 10 + (cc_fbuf[j] - '0'); j += 1; }
            if num + 1 > top { top = num + 1; }
            cc_putc('L');
            cc_put_num(cc_fresh + num);
            i = le;
        } else {
            cc_putc(c);
            i += 1;
        }
    }
    cc_fresh += top;
}

// -cache DIR, after the code pass: the keys, which functions are in the cache, and the markers around the others
void cc_prepare() {
    if !cc_mkdir_p(cc_dir) { cc_dir = null; return; }          // a folder that cannot be made: no cache, the build goes on
    cc_scan();
    cc_keys();
    char path[300];
    cc_wlen = 0;
    i64 prev = 0;
    i64 f = 0;
    while f < cc_n {
        cc_hit[f] = 0;
        if cc_okf[f] == 1 {
            cc_path(f, @path, ".fn");
            i64 len = read_file(@path, cc_fbuf, 4194000);
            if len > 0 && cc_fbuf[len - 1] == 10 {
                cc_hit[f] = 1;
                cc_hits += 1;
                cos_touch(@path);               // used now: the file is young
            }
        }
        cc_put_range(out_buf, prev, cc_from[f]);
        if cc_okf[f] == 1 { cc_marker(";F ", f); }
        cc_put_range(out_buf, cc_from[f], cc_to[f]);
        if cc_okf[f] == 1 { cc_marker(";E ", f); }
        prev = cc_to[f];
        f += 1;
    }
    cc_put_range(out_buf, prev, out_len);
    if x_time == 1 {
        write_err("    cache: ");
        write_err_int(cc_n);
        write_err(" functions, ");
        write_err_int(cc_hits);
        write_err(" in the cache\n");
        if x_cachelist == 1 {
            i64 g = 0;
            while g < cc_n {
                if cc_hit[g] == 1 { write_err("    hit   "); } else if cc_okf[g] == 1 { write_err("    miss  "); } else { write_err("    none  "); }
                i64 q = cc_from[g];
                char one[4];
                one[1] = 0;
                while out_buf[q] != 10 && q < out_len { one[0] = out_buf[q]; write_err(@one); q += 1; }
                write_err("\n");
                g += 1;
            }
        }
    }
    cc_back();
}

// after the lifting for inlining has seen every function: the bodies of the functions that come from the cache are not needed any more
void cc_cut() {
    cc_wlen = 0;
    i64 i = 0;
    while i < out_len {
        i64 en = rg_end(i);
        i64 n = cc_marker_num(i, ";F ");
        if n >= 0 && n < cc_n && cc_hit[n] == 1 && n < x_cutmax && n >= x_cutmin {
            cc_marker(";F ", n);
            i64 j = en + 1;
            while j < out_len && cc_marker_num(j, ";E ") != n { j = rg_end(j) + 1; }
            if j >= out_len { cc_die("the back end lost a marker of the cache"); }
            cc_marker(";E ", n);
            i = rg_end(j) + 1;
        } else {
            cc_put_range(out_buf, i, en + 1);
            i = en + 1;
        }
    }
    cc_back();
}

// the end of the back end: the text of the functions from the cache is put in, the others are stored; the markers go away
void cc_finish() {
    cc_wlen = 0;
    cc_fresh = 900000000;
    char path[300];
    char tmp[300];
    i64 i = 0;
    while i < out_len {
        i64 en = rg_end(i);
        i64 n = cc_marker_num(i, ";F ");
        if n >= 0 && n < cc_n {
            i64 j = en + 1;
            while j < out_len && cc_marker_num(j, ";E ") != n { j = rg_end(j) + 1; }
            if j >= out_len { cc_die("the back end lost a marker of the cache"); }
            i64 after = rg_end(j) + 1;
            cc_path(n, @path, ".fn");
            bool done = false;
            if cc_hit[n] == 1 {
                i64 len = read_file(@path, cc_fbuf, 4194000);
                if len <= 0 { cc_die("a file of the cache disappeared while the program was made"); }
                cc_put_fresh(len);
                done = true;
            }
            if !done {
                // the function came out of the back end: it is stored (when its labels are its own) and used as it is
                i64 seg0 = en + 1;
                i64 seg1 = j;
                if seg1 - seg0 < 4000000 {
                    // the normalised text is written at the end of the new text, stored, and taken away again
                    i64 st = cc_wlen;
                    bool ok = cc_put_normalised(seg0, seg1);
                    if ok {
                        cc_str_tmp(@tmp, n);
                        if write_file(@tmp, as_src + st, cc_wlen - st) == 0 {
                            cos_rename(@tmp, @path);
                            cc_stored += 1;
                        }
                    }
                    cc_wlen = st;
                }
                cc_put_range(out_buf, seg0, seg1);
            }
            i = after;
        } else {
            cc_put_range(out_buf, i, en + 1);
            i = en + 1;
        }
    }
    cc_back();
}

void cc_str_tmp(char^ tmp, i64 f) {
    cc_path(f, tmp, ".tmp");
}

// -xcachestat DIR: how many of the functions of this program are already known in DIR/keys.txt; the new keys are added
char^ cc_stat_dir;                   // the folder is COPIED: `dir` is only lent to cc_stat (the ownership check of 2026-12-21 found the pointer kept in a global)
void cc_stat(char^ dir) {
    str_copy(cc_stat_dir, dir, 299);
    cc_dir = cc_stat_dir;
    cc_scan();
    cc_keys();
    char path[300];
    str_copy(@path, dir, 250);
    append_text(@path, "/keys.txt");
    i64 n = read_file(@path, cc_fbuf, 1900000);
    if n < 0 { n = 0; }
    i64 hits = 0;
    i64 f = 0;
    while f < cc_n {
        char hx[20];
        cc_hex(cc_key[f], @hx);
        hx[16] = 0;
        bool found = false;
        i64 p = 0;
        while p + 16 <= n {
            i64 k = 0;
            while k < 16 && cc_fbuf[p + k] == hx[k] { k += 1; }
            if k == 16 { found = true; break; }
            p += 17;
        }
        if found {
            hits += 1;
        } else if n + 17 < 1900000 {
            i64 k = 0;
            while k < 16 { cc_fbuf[n + k] = hx[k]; k += 1; }
            cc_fbuf[n + 16] = 10;
            n += 17;
        }
        f += 1;
    }
    cos_mkdir(dir, 493);
    if write_file(@path, cc_fbuf, n) != 0 { write_err("jexcmp: cannot write the cache list\n"); }
    write_err("cache: ");
    write_err_int(cc_n);
    write_err(" functions, ");
    write_err_int(hits);
    write_err(" already in the cache\n");
}

// jcmp -clean DIR: delete the files of the cache in DIR (*.fn, *.tmp, keys.txt); says how many
void cc_clean(char^ dir) {
    i64 fd = cos_open(dir, 16384, 0);
    if fd < 0 {
        write_err("jexcmp: -clean: there is no cache folder ");
        write_err(dir);
        write_err("\n");
        cos_exit(1);
    }
    char buf[4096];
    i64 files = 0;
    i64 bytes = 0;
    while true {
        i64 n = cos_getdents(fd, @buf, 4096);
        if n <= 0 { break; }
        i64 pos = 0;
        while pos < n {
            i64 reclen = (buf[pos + 16] & 255) | ((buf[pos + 17] & 255) << 8);
            char^ name = @buf + pos + 19;
            i64 len = str_len(name);
            bool mine = (len > 3 && name[len - 3] == '.' && name[len - 2] == 'f' && name[len - 1] == 'n') || (len > 4 && name[len - 4] == '.' && name[len - 3] == 't' && name[len - 2] == 'm' && name[len - 1] == 'p') || str_eq(name, "keys.txt");
            if mine {
                char path[300];
                str_copy(@path, dir, 250);
                append_text(@path, "/");
                append_text(@path, name);
                i64 st[18];
                if cos_stat(@path, @st) == 0 { bytes += st[6]; }
                if cos_unlink(@path) == 0 { files += 1; }
            }
            pos += reclen;
        }
    }
    cos_close(fd);
    write_err("jexcmp: cache ");
    write_err(dir);
    write_err(": ");
    write_err_int(files);
    write_err(" files deleted, ");
    write_err_int(bytes / 1024);
    write_err(" KB\n");
}

// the cache folder must not grow for ever: when the files are more than the limit (J2K_CACHE_MAX_MB, default 512), the files that were not used for the longest time go
void cc_trim() {
    i64 cap = 512;
    char^ ce = env_get("J2K_CACHE_MAX_MB");
    if ce != null && ce[0] >= '0' && ce[0] <= '9' {
        cap = 0;
        i64 q = 0;
        while ce[q] >= '0' && ce[q] <= '9' { cap = cap * 10 + (ce[q] - '0'); q += 1; }
    }
    cap = cap * 1048576;
    i64 fd = cos_open(cc_dir, 16384, 0);
    if fd < 0 { return; }
    i64^ sz = (i64^)cc_edge;               // the arrays of the scan are free now: sizes and ages of the files
    i64^ tm = (i64^)cc_edge + 131072 * 8;
    i64 cnt = 0;
    i64 total = 0;
    char buf[4096];
    while true {
        i64 n = cos_getdents(fd, @buf, 4096);
        if n <= 0 { break; }
        i64 pos = 0;
        while pos < n {
            i64 reclen = (buf[pos + 16] & 255) | ((buf[pos + 17] & 255) << 8);
            char^ name = @buf + pos + 19;
            i64 len = str_len(name);
            if len > 3 && name[len - 3] == '.' && name[len - 2] == 'f' && name[len - 1] == 'n' && cnt < 131000 {
                char path[300];
                str_copy(@path, cc_dir, 250);
                append_text(@path, "/");
                append_text(@path, name);
                i64 st[18];
                if cos_stat(@path, @st) == 0 {
                    sz[cnt] = st[6];
                    tm[cnt] = st[11];
                    total += st[6];
                    cnt += 1;
                }
            }
            pos += reclen;
        }
    }
    cos_close(fd);
    if total <= cap { return; }
    // delete the oldest first: the age limits get smaller until the folder is under 80% of the limit
    i64 now = unix_now_cc();
    i64 ages[8];
    ages[0] = 30 * 86400; ages[1] = 14 * 86400; ages[2] = 7 * 86400; ages[3] = 3 * 86400; ages[4] = 86400; ages[5] = 3600; ages[6] = 60; ages[7] = -1;
    i64 target = cap / 5 * 4;
    i64 a = 0;
    while total > target && a < 8 {
        i64 limit = now - ages[a];
        total = cc_delete_older(limit, total, target);
        a += 1;
    }
}

i64 unix_now_cc() {
    i64 ts[2];
    cos_clock(0, @ts);
    return ts[0];
}

// delete the .fn files with a time before `limit`; gives the size that is left
i64 cc_delete_older(i64 limit, i64 total, i64 target) {
    i64 fd = cos_open(cc_dir, 16384, 0);
    if fd < 0 { return total; }
    char buf[4096];
    while total > target {
        i64 n = cos_getdents(fd, @buf, 4096);
        if n <= 0 { break; }
        i64 pos = 0;
        while pos < n {
            i64 reclen = (buf[pos + 16] & 255) | ((buf[pos + 17] & 255) << 8);
            char^ name = @buf + pos + 19;
            i64 len = str_len(name);
            if len > 3 && name[len - 3] == '.' && name[len - 2] == 'f' && name[len - 1] == 'n' {
                char path[300];
                str_copy(@path, cc_dir, 250);
                append_text(@path, "/");
                append_text(@path, name);
                i64 st[18];
                if cos_stat(@path, @st) == 0 && st[11] < limit {
                    if cos_unlink(@path) == 0 { total -= st[6]; }
                }
            }
            pos += reclen;
        }
    }
    cos_close(fd);
    return total;
}

// the tables of this file (made by tools/tables_to_reserve.py; a program that imports only this file calls it itself)
void tables_init_jc_cache() {
    cc_h = (i64^)tbl_get((8192) * 8);
    cc_nh = (i64^)tbl_get((8192) * 8);
    cc_key = (i64^)tbl_get((8192) * 8);
    cc_from = (i64^)tbl_get((8192) * 8);
    cc_to = (i64^)tbl_get((8192) * 8);
    cc_e0 = (i64^)tbl_get((8192) * 8);
    cc_e1 = (i64^)tbl_get((8192) * 8);
    cc_edge = (i64^)tbl_get((262144) * 8);
    cc_okf = (i64^)tbl_get((8192) * 8);
    cc_hit = (i64^)tbl_get((8192) * 8);
    cc_emark = (i64^)tbl_get((8192) * 8);
    cc_tab = (i64^)tbl_get((32768) * 8);
    cc_seen = (i64^)tbl_get((8192) * 8);
    cc_stack = (i64^)tbl_get((8192) * 8);
    cc_lnum = (i64^)tbl_get((8192) * 8);
    cc_ldef = (i64^)tbl_get((8192) * 8);
    cc_fbuf = (char^)tbl_get((4194304) * 1);
    cc_stat_dir = (char^)tbl_get((300) * 1);
}
