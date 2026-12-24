// jc_peep.j -- the peephole pass: the assembler text of the whole program is read line by line and a few wasteful groups of
// lines are written shorter. It runs once, after the code is made and before it is assembled. Every rule looks only at lines
// that follow each other (a label line is a wall), and every rule keeps what the program does.
//
//   str xR, [xB, #N] / ldr xR, [xB, #N]                    the value is still in xR: the second line goes
//   sub sp, sp, #16 / str x0, [sp, #0] / ldr x0, [sp, #0] / add sp, sp, #16     a push that is popped at once: all four go
//   sub sp, sp, #16 / str x0, [sp, #0] / add sp, sp, #16                         (the same without the load): all three go
//   mov x1, N / add x0, x0, x1  (or sub, cmp)              add x0, x0, #N
//   cmp x0, A / mov x0, 1 / b.C L / mov x0, 0 / L: / cmp x0, 0 / b.eq|b.ne T     cmp x0, A / b.C' T   (a comparison used as a condition)
//   b L / L:                                                the jump to the next line goes

char^ peep_buf;      // as large as out_buf. It was 8 MB: the text of the compiler itself is 10 MB before the back end, and the copy wrote past the end of the buffer (the 'assembler could not read this line' bug of 2026-11-26)
i64 peep_len;
i64 peep_next;               // the index in out_buf of the line after the one that was just copied (for the rules that look ahead)

// is x16 not mentioned in the next three lines of out_buf? (a label or a branch ends the look: x16 is a scratch inside a statement)
bool peep_x16_quiet() {
    i64 p = peep_next;
    i64 k = 0;
    while k < 3 && p < out_len {
        i64 q = p;
        while q < out_len && out_buf[q] != 10 { q += 1; }
        if out_buf[q - 1] == ':' { return true; }
        i64 r = p;
        while r + 2 < q {
            if out_buf[r] == 'x' && out_buf[r + 1] == '1' && out_buf[r + 2] == '6' { return false; }
            r += 1;
        }
        p = q + 1;
        k += 1;
    }
    return true;
}

// the start of the line that is `back` lines before the last one in peep_buf (0 = the last), or -1
i64 peep_start(i64 back) {
    i64 e = peep_len;
    if e == 0 || peep_buf[e - 1] != 10 { return 0 - 1; }
    i64 st = e - 1;
    i64 k = 0;
    while true {
        while st > 0 && peep_buf[st - 1] != 10 { st -= 1; }
        if k == back { return st; }
        if st == 0 { return 0 - 1; }
        st -= 1;                         // on the newline before
        k += 1;
    }
    return 0 - 1;
}

// is the line that starts at st exactly the text s (up to the newline)?
bool peep_is(i64 st, char^ s) {
    if st < 0 { return false; }
    i64 i = 0;
    while s[i] != 0 {
        if peep_buf[st + i] != s[i] { return false; }
        i += 1;
    }
    return peep_buf[st + i] == 10;
}

// does the line start with the text s?
bool peep_has(i64 st, char^ s) {
    if st < 0 { return false; }
    i64 i = 0;
    while s[i] != 0 {
        if peep_buf[st + i] != s[i] { return false; }
        i += 1;
    }
    return true;
}

// the end of the line (the index of its newline)
i64 peep_end(i64 st) {
    i64 e = st;
    while peep_buf[e] != 10 { e += 1; }
    return e;
}

// is the line a label ("L12:")?
bool peep_is_label(i64 st) {
    if st < 0 { return false; }
    i64 e = peep_end(st);
    return e > st && peep_buf[e - 1] == ':';
}

// the number at p (digits only up to the end of the line), or -1
i64 peep_number(i64 p, i64 e) {
    if p >= e { return 0 - 1; }
    i64 n = 0;
    while p < e {
        i64 c = peep_buf[p];
        if c < '0' || c > '9' { return 0 - 1; }
        n = n * 10 + (c - '0');
        p += 1;
    }
    return n;
}

// the opposite condition of a branch (eq <-> ne ...), written into out; false if there is none
bool peep_inverse(char^ c, char^ out) {
    if str_eq(c, "eq") { str_copy(out, "ne", 4); return true; }
    if str_eq(c, "ne") { str_copy(out, "eq", 4); return true; }
    if str_eq(c, "lt") { str_copy(out, "ge", 4); return true; }
    if str_eq(c, "ge") { str_copy(out, "lt", 4); return true; }
    if str_eq(c, "gt") { str_copy(out, "le", 4); return true; }
    if str_eq(c, "le") { str_copy(out, "gt", 4); return true; }
    if str_eq(c, "lo") { str_copy(out, "hs", 4); return true; }
    if str_eq(c, "hs") { str_copy(out, "lo", 4); return true; }
    if str_eq(c, "hi") { str_copy(out, "ls", 4); return true; }
    if str_eq(c, "ls") { str_copy(out, "hi", 4); return true; }
    return false;
}

// writes the number n (digits) at peep_buf[at...] and returns the index after it
i64 peep_put_number(i64 n, i64 at) {
    char d[12];
    i64 dn = 0;
    i64 v = n;
    if v == 0 {
        d[0] = '0';
        dn = 1;
    }
    while v > 0 {
        d[dn] = '0' + v % 10;
        dn += 1;
        v = v / 10;
    }
    while dn > 0 {
        dn -= 1;
        peep_buf[at] = d[dn];
        at += 1;
    }
    return at;
}

// may the line after the one just copied read x0? (a label, a jump or a line without x0 does not)
bool peep_next_free0() {
    i64 p = peep_next;
    if p >= out_len { return true; }
    i64 q = p;
    while q < out_len && out_buf[q] != 10 { q += 1; }
    if q > p && out_buf[q - 1] == ':' { return true; }
    if out_buf[p] == 'b' && out_buf[p + 1] == ' ' { return true; }
    i64 r = p;
    while r + 1 < q {
        if out_buf[r] == 'x' && out_buf[r + 1] == '0' { return false; }
        r += 1;
    }
    return true;
}

// ---- is x0 dead from the line at p of out_buf on? Followed down the lines AND to the targets of the jumps (a rule that drops a write of x0 must
// know that no path reads it: the register allocator may have taken the reload of a variable away because x0 holds it already after a compare,
// so a line two places after a branch, or at its target, can read x0: `i += 1; if i < n && p[i] == c` with `add x0, x24, #1 / mov x24, x0 / cmp x0, x1 /
// b.ge Lelse / ldr x1, [..] / ldrb x0, [x0, x1]`). 0: x0 is not mentioned in the line; 1: the line only writes x0; 2: the line reads x0 (or may).
i64 peep_line_x0(i64 p, i64 q) {
    i64 k = p;
    while k < q && out_buf[k] != ' ' { k += 1; }
    if k >= q { return 2 * peep_ret_or_call(p, q); }
    i64 mn = k - p;
    bool writer = false;
    if mn == 3 && ((out_buf[p] == 'm' && out_buf[p + 1] == 'o' && out_buf[p + 2] == 'v') || (out_buf[p] == 'l' && out_buf[p + 1] == 'd' && out_buf[p + 2] == 'r') || (out_buf[p] == 'a' && out_buf[p + 1] == 'd' && out_buf[p + 2] == 'd') || (out_buf[p] == 's' && out_buf[p + 1] == 'u' && out_buf[p + 2] == 'b') || (out_buf[p] == 'm' && out_buf[p + 1] == 'u' && out_buf[p + 2] == 'l') || (out_buf[p] == 'a' && out_buf[p + 1] == 'n' && out_buf[p + 2] == 'd') || (out_buf[p] == 'o' && out_buf[p + 1] == 'r' && out_buf[p + 2] == 'r') || (out_buf[p] == 'e' && out_buf[p + 1] == 'o' && out_buf[p + 2] == 'r') || (out_buf[p] == 'l' && out_buf[p + 1] == 's' && out_buf[p + 2] == 'l') || (out_buf[p] == 'l' && out_buf[p + 1] == 's' && out_buf[p + 2] == 'r') || (out_buf[p] == 'a' && out_buf[p + 1] == 's' && out_buf[p + 2] == 'r') || (out_buf[p] == 'a' && out_buf[p + 1] == 'd' && out_buf[p + 2] == 'r')) { writer = true; }
    if mn == 4 && out_buf[p] == 'l' && out_buf[p + 1] == 'd' && out_buf[p + 2] == 'r' && out_buf[p + 3] == 'b' { writer = true; }
    if mn == 4 && out_buf[p] == 'l' && out_buf[p + 1] == 'd' && out_buf[p + 2] == 'r' && out_buf[p + 3] == 'h' { writer = true; }
    if mn == 5 && out_buf[p] == 'l' && out_buf[p + 1] == 'd' && out_buf[p + 2] == 'r' && out_buf[p + 3] == 's' && out_buf[p + 4] == 'w' { writer = true; }
    bool first0 = out_buf[k + 1] == 'x' && out_buf[k + 2] == '0' && out_buf[k + 3] == ',';
    i64 from = k + 1;
    if writer && first0 { from = k + 4; }
    bool seen = false;
    i64 r = from;
    while r + 1 < q {
        if out_buf[r] == 'x' && out_buf[r + 1] == '0' && !(out_buf[r + 2] >= '0' && out_buf[r + 2] <= '9') && !(r > p && out_buf[r - 1] >= '0' && out_buf[r - 1] <= '9') { seen = true; }
        r += 1;
    }
    if seen { return 2; }
    if writer && first0 { return 1; }
    if !writer && !first0 {
        // a call, a return and a system call read x0 (an argument, the result): the register is not free
        if peep_ret_or_call(p, q) == 1 { return 2; }
    }
    if first0 { return 2; }                   // a line with x0 as first operand that is not a plain writer (cmp, str ...)
    return 0;
}

// 1 for  bl / blr / ret / svc / br  (they read x0), 0 for the others
i64 peep_ret_or_call(i64 p, i64 q) {
    if q - p >= 2 && out_buf[p] == 'b' && out_buf[p + 1] == 'l' { return 1; }
    if q - p >= 3 && out_buf[p] == 'r' && out_buf[p + 1] == 'e' && out_buf[p + 2] == 't' { return 1; }
    if q - p >= 3 && out_buf[p] == 's' && out_buf[p + 1] == 'v' && out_buf[p + 2] == 'c' { return 1; }
    if q - p >= 2 && out_buf[p] == 'b' && out_buf[p + 1] == 'r' { return 1; }
    return 0;
}

// the start of the line "L<n>:" for the label named at out_buf[nm ..) (a name like L123), searched 300000 bytes after and before `near`; -1 when it is not there
i64 peep_label_line(i64 nm, i64 near) {
    i64 n = 0;
    while out_buf[nm + n] != 10 && out_buf[nm + n] != ' ' && out_buf[nm + n] != ',' && n < 20 { n += 1; }
    i64 lo = near - 300000;
    if lo < 0 { lo = 0; }
    i64 hi = near + 300000;
    if hi > out_len { hi = out_len; }
    i64 at = lo;
    while at < hi {
        // `at` is the start of a line
        if out_buf[at] == 'L' {
            i64 j = 0;
            while j < n && out_buf[at + j] == out_buf[nm + j] { j += 1; }
            if j == n && out_buf[at + n] == ':' { return at; }
        }
        while at < hi && out_buf[at] != 10 { at += 1; }
        at += 1;
    }
    return 0 - 1;
}

// x0 is dead from the line at p on, on every path (fall through and the jumps): within `steps` lines, depth levels of conditional jumps
bool peep_dead0(i64 p, i64 steps, i64 depth) {
    while steps > 0 {
        if p >= out_len { return true; }
        i64 q = p;
        while q < out_len && out_buf[q] != 10 { q += 1; }
        steps -= 1;
        if q == p || out_buf[p] == '.' || out_buf[q - 1] == ':' { p = q + 1; continue; }
        // a jump: b L (follow it) or b.cc L / cbz xN, L / cbnz / tbz / tbnz (both ways)
        if out_buf[p] == 'b' && out_buf[p + 1] == ' ' {
            i64 t = peep_label_line(p + 2, p);
            if t < 0 { return false; }
            p = t;
            continue;
        }
        bool cond = (out_buf[p] == 'b' && out_buf[p + 1] == '.') || (out_buf[p] == 'c' && out_buf[p + 1] == 'b') || (out_buf[p] == 't' && out_buf[p + 1] == 'b');
        if cond {
            if depth <= 0 { return false; }
            i64 lq = q;
            while lq > p && out_buf[lq - 1] != ' ' { lq -= 1; }
            // cbz x0, L reads x0
            if out_buf[p] != 'b' && peep_line_x0(p, lq - 1) == 2 { return false; }
            i64 t2 = peep_label_line(lq, p);
            if t2 < 0 { return false; }
            if !peep_dead0(t2, steps, depth - 1) { return false; }
            p = q + 1;
            continue;
        }
        i64 m = peep_line_x0(p, q);
        if m == 2 { return false; }
        if m == 1 { return true; }
        p = q + 1;
    }
    return false;
}

// is x0 dead after the b.cc line that was just copied (at l0 of peep_buf): on the next lines and at the target of the jump
bool peep_x0_dead_after_branch(i64 l0) {
    if peep_next >= out_len { return true; }
    // the label of the jump: "b.lt L123"
    i64 e = l0;
    while peep_buf[e] != 10 && peep_buf[e] != ' ' { e += 1; }
    if peep_buf[e] != ' ' { return false; }
    i64 ls = e + 1;
    i64 n = 0;
    char lab[24];
    while peep_buf[ls + n] != 10 && n < 20 { lab[n] = peep_buf[ls + n]; n += 1; }
    lab[n] = 10;
    if !peep_dead0(peep_next, 60, 3) { return false; }
    // the target: search it in out_buf next to the next line (the label may be before or after)
    i64 t = 0 - 1;
    i64 lo = peep_next - 300000;
    if lo < 0 { lo = 0; }
    i64 hi = peep_next + 300000;
    if hi > out_len { hi = out_len; }
    i64 at = lo;
    while at < hi {
        if out_buf[at] == 'L' {
            i64 j = 0;
            while j < n && out_buf[at + j] == lab[j] { j += 1; }
            if j == n && out_buf[at + n] == ':' { t = at; at = hi; }
        }
        while at < hi && out_buf[at] != 10 { at += 1; }
        at += 1;
    }
    if t < 0 { return false; }
    return peep_dead0(t, 60, 3);
}

// is there a register name x19 .. x25 at p?
bool peep_isreg(i64 p) {
    i64 a = peep_buf[p];
    i64 b = peep_buf[p + 1];
    if peep_buf[p + 2] >= '0' && peep_buf[p + 2] <= '9' { return false; }
    return (a == '1' && b == '9') || (a == '2' && b >= '0' && b <= '5');
}

// tries every rule on the end of peep_buf; true if something was changed
bool peep_try() {
    i64 l0 = peep_start(0);
    if l0 < 0 { return false; }
    if peep_is_label(l0) {
        // b L / L: : the jump to the next line
        i64 l1 = peep_start(1);
        if l1 >= 0 && peep_has(l1, "b L") {
            i64 e1 = peep_end(l1);
            i64 e0 = peep_end(l0);
            // the label of the last line equals the target of the b line?
            if e0 - l0 - 1 == e1 - l1 - 2 {
                bool same = true;
                i64 i = 0;
                while i < e0 - l0 - 1 {
                    if peep_buf[l0 + i] != peep_buf[l1 + 2 + i] { same = false; }
                    i += 1;
                }
                if same {
                    // delete the b line (move the label line over it)
                    i64 n = e0 - l0 + 1;
                    i64 t = 0;
                    while t < n {
                        peep_buf[l1 + t] = peep_buf[l0 + t];
                        t += 1;
                    }
                    peep_len = l1 + n;
                    return true;
                }
            }
        }
        return false;
    }
    // OP x16, ... / mov xK, x16  (K = 19..25; x16 is a scratch that nothing reads after the move)  ->  OP xK, ...   (-irdbg 18014398509481984: off; the rule after it: 2251799813685248)
    if (ir_opt & 18014398509481984) == 0 && peep_has(l0, "mov x") && peep_isreg(l0 + 5) && peep_has(l0 + 7, ", x16\n") && peep_x16_quiet() {
        i64 l1 = peep_start(1);
        if l1 >= 0 && (peep_has(l1, "add x16, ") || peep_has(l1, "sub x16, ") || peep_has(l1, "mov x16, ")) {
            i64 e1 = peep_end(l1);
            bool uses = false;
            i64 q = l1 + 9;
            while q + 2 < e1 {
                if peep_buf[q] == 'x' && peep_buf[q + 1] == '1' && peep_buf[q + 2] == '6' { uses = true; }
                q += 1;
            }
            if !uses {
                peep_buf[l1 + 5] = peep_buf[l0 + 5];
                peep_buf[l1 + 6] = peep_buf[l0 + 6];
                peep_len = l0;
                return true;
            }
        }
    }
    // add x0, xK, #c / mov xK, x0 / (add/ldr/mov lines that do not touch x0 or xK) / cmp x0, A / b.cc L
    //   ->  add xK, xK, #c / (those lines) / cmp xK, A / b.cc L      (x0 is a temporary of the statement; nobody reads it after the compare)
    // (not with -d: a bounds check splits the statement, and the branch target still reads x0)
    if opt_debug == 0 && (ir_opt & 2251799813685248) == 0 && peep_has(l0, "b.") && peep_next_free0() && peep_x0_dead_after_branch(l0) {
        i64 l1 = peep_start(1);
        if l1 >= 0 && peep_has(l1, "cmp x0, ") {
            i64 e1 = peep_end(l1);
            bool uses0 = false;
            i64 q = l1 + 8;
            while q + 1 < e1 {
                if peep_buf[q] == 'x' && peep_buf[q + 1] == '0' { uses0 = true; }
                q += 1;
            }
            i64 back = 2;
            i64 mv = -1;
            bool ok = !uses0;
            while ok && mv < 0 && back < 6 {
                i64 lb = peep_start(back);
                if lb < 0 { ok = false; }
                else if peep_has(lb, "mov x") && peep_isreg(lb + 5) && peep_has(lb + 7, ", x0\n") { mv = lb; }
                else if peep_has(lb, "add x") || peep_has(lb, "ldr x") || peep_has(lb, "mov x") || peep_has(lb, "sub x") {
                    i64 eb = peep_end(lb);
                    i64 kk = lb;
                    while kk + 1 < eb {
                        if peep_buf[kk] == 'x' && peep_buf[kk + 1] == '0' { ok = false; }
                        kk += 1;
                    }
                    back += 1;
                } else { ok = false; }
            }
            if ok && mv >= 0 {
                i64 la = peep_start(back + 1);
                i64 d1 = peep_buf[mv + 5];
                i64 d2 = peep_buf[mv + 6];
                if la >= 0 && peep_has(la, "add x0, x") && peep_buf[la + 9] == d1 && peep_buf[la + 10] == d2 && peep_buf[la + 11] == ',' && peep_buf[la + 13] == '#' {
                    // the lines between must not mention xK
                    bool free = true;
                    i64 lb = peep_start(back - 1);
                    i64 bb = back - 1;
                    while bb >= 2 {
                        lb = peep_start(bb);
                        i64 eb = peep_end(lb);
                        i64 kk = lb;
                        while kk + 2 < eb {
                            if peep_buf[kk] == 'x' && peep_buf[kk + 1] == d1 && peep_buf[kk + 2] == d2 { free = false; }
                            kk += 1;
                        }
                        bb -= 1;
                    }
                    if free && peep_end(mv) + 1 + 0 > 0 {
                        // build the new tail in t[]
                        char t[640];
                        i64 tn = 0;
                        i64 ea = peep_end(la);
                        // add xK, xK, #c
                        str_copy(@t + tn, "add x", 8); tn += 5;
                        t[tn] = d1; t[tn + 1] = d2; tn += 2;
                        str_copy(@t + tn, ", x", 8); tn += 3;
                        t[tn] = d1; t[tn + 1] = d2; tn += 2;
                        i64 r = la + 11;
                        while r <= ea { t[tn] = peep_buf[r]; tn += 1; r += 1; }
                        // the lines between the mov and the cmp
                        i64 emv = peep_end(mv);
                        r = emv + 1;
                        while r < l1 { t[tn] = peep_buf[r]; tn += 1; r += 1; }
                        // cmp xK, A
                        str_copy(@t + tn, "cmp x", 8); tn += 5;
                        t[tn] = d1; t[tn + 1] = d2; tn += 2;
                        r = l1 + 6;
                        while r < peep_len { t[tn] = peep_buf[r]; tn += 1; r += 1; }
                        if tn < 600 {
                            i64 w = 0;
                            while w < tn { peep_buf[la + w] = t[w]; w += 1; }
                            peep_len = la + tn;
                            return true;
                        }
                    }
                }
            }
        }
    }
    // str xR, [xB, #N] / ldr xR, [xB, #N]  : the load goes (the base is the frame, the globals or the stack, never xR itself)
    if peep_has(l0, "ldr x") {
        i64 l1 = peep_start(1);
        if l1 >= 0 && peep_has(l1, "str x") {
            i64 e0 = peep_end(l0);
            i64 e1 = peep_end(l1);
            if e0 - l0 == e1 - l1 {
                bool same = true;
                i64 i = 3;
                while i < e0 - l0 {
                    if peep_buf[l0 + i] != peep_buf[l1 + i] { same = false; }
                    i += 1;
                }
                if same {
                    // the text has the form  ldr xR, [xB, #N]  : look for the base
                    i64 p = l0 + 4;
                    while p < e0 && peep_buf[p] != '[' { p += 1; }
                    bool ok = peep_has(p, "[x29, ") || peep_has(p, "[x28, ") || peep_has(p, "[sp, ");
                    if ok {
                        peep_len = l0;
                        return true;
                    }
                }
            }
        }
    }
    if peep_is(l0, "add sp, sp, #16") {
        i64 l1 = peep_start(1);
        i64 l2 = peep_start(2);
        i64 l3 = peep_start(3);
        if peep_is(l1, "ldr x0, [sp, #0]") && peep_is(l2, "str x0, [sp, #0]") && peep_is(l3, "sub sp, sp, #16") {
            peep_len = l3;
            return true;
        }
        // (the load may have been taken away by the first rule) sub sp, sp, #16 / str x0, [sp, #0] / add sp, sp, #16
        if peep_is(l1, "str x0, [sp, #0]") && peep_is(l2, "sub sp, sp, #16") {
            peep_len = l2;
            return true;
        }
        return false;
    }
    // mov x1, N / add x0, x0, x1 (sub, cmp)
    bool is_add = peep_is(l0, "add x0, x0, x1");
    bool is_sub = peep_is(l0, "sub x0, x0, x1");
    bool is_cmp = peep_is(l0, "cmp x0, x1");
    if is_add || is_sub || is_cmp {
        i64 l1 = peep_start(1);
        if l1 >= 0 && peep_has(l1, "mov x1, ") {
            i64 e1 = peep_end(l1);
            i64 n = peep_number(l1 + 8, e1);
            if n >= 0 && n < 4096 {
                // rewrite: the mov line becomes the instruction with the number
                peep_len = l1;
                if is_add { str_copy(peep_buf + peep_len, "add x0, x0, #", 20); peep_len += 13; }
                if is_sub { str_copy(peep_buf + peep_len, "sub x0, x0, #", 20); peep_len += 13; }
                if is_cmp { str_copy(peep_buf + peep_len, "cmp x0, ", 20); peep_len += 8; }
                // the digits are still in place after the old line start: they were overwritten, so write the number again
                char d[12];
                i64 dn = 0;
                i64 v = n;
                if v == 0 {
                    d[0] = '0';
                    dn = 1;
                }
                while v > 0 {
                    d[dn] = '0' + v % 10;
                    dn += 1;
                    v = v / 10;
                }
                while dn > 0 {
                    dn -= 1;
                    peep_buf[peep_len] = d[dn];
                    peep_len += 1;
                }
                peep_buf[peep_len] = 10;
                peep_len += 1;
                return true;
            }
        }
        return false;
    }
    // x op= value:  add x3, xB, #N / mov x1, x0 / ldr x0, [x3, #0] / OP x0, x0, x1 / mov x1, x0 / str x1, [x3, #0]
    //   ->  mov x1, x0 / ldr x0, [xB, #N] / OP x0, x0, x1 / str x0, [xB, #N]
    if peep_is(l0, "str x1, [x3, #0]") {
        i64 l1 = peep_start(1);
        i64 l2 = peep_start(2);
        i64 l3 = peep_start(3);
        i64 l4 = peep_start(4);
        i64 l5 = peep_start(5);
        if l5 >= 0 && peep_is(l1, "mov x1, x0") && peep_is(l3, "ldr x0, [x3, #0]") && peep_is(l4, "mov x1, x0") && peep_has(l5, "add x3, x2") {
            i64 bch = peep_buf[l5 + 10];
            bool opok = peep_has(l2, "add x0, x0, x1") || peep_has(l2, "sub x0, x0, x1") || peep_has(l2, "mul x0, x0, x1") || peep_has(l2, "and x0, x0, x1") || peep_has(l2, "orr x0, x0, x1") || peep_has(l2, "eor x0, x0, x1") || peep_has(l2, "lsl x0, x0, x1") || peep_has(l2, "lsr x0, x0, x1") || peep_has(l2, "asr x0, x0, x1");
            if opok && (bch == '8' || bch == '9') && peep_buf[l5 + 11] == ',' && peep_buf[l5 + 13] == '#' {
                i64 e5 = peep_end(l5);
                i64 n = peep_number(l5 + 14, e5);
                if n >= 0 && n < 4096 && n % 8 == 0 && peep_end(l2) - l2 == 14 {
                    // the arithmetic line is copied, the others are written again
                    char oper[16];
                    i64 k = 0;
                    while k < 14 {
                        oper[k] = peep_buf[l2 + k];
                        k += 1;
                    }
                    oper[14] = 0;
                    peep_len = l5;
                    str_copy(peep_buf + peep_len, "mov x1, x0\n", 20);
                    peep_len += 11;
                    peep_buf[peep_len] = 'l';
                    peep_buf[peep_len + 1] = 'd';
                    peep_buf[peep_len + 2] = 'r';
                    peep_buf[peep_len + 3] = ' ';
                    peep_buf[peep_len + 4] = 'x';
                    peep_buf[peep_len + 5] = '0';
                    peep_buf[peep_len + 6] = ',';
                    peep_buf[peep_len + 7] = ' ';
                    peep_buf[peep_len + 8] = '[';
                    peep_buf[peep_len + 9] = 'x';
                    peep_buf[peep_len + 10] = '2';
                    peep_buf[peep_len + 11] = bch;
                    peep_buf[peep_len + 12] = ',';
                    peep_buf[peep_len + 13] = ' ';
                    peep_buf[peep_len + 14] = '#';
                    peep_len += 15;
                    peep_len = peep_put_number(n, peep_len);
                    peep_buf[peep_len] = ']';
                    peep_buf[peep_len + 1] = 10;
                    peep_len += 2;
                    k = 0;
                    while k < 14 {
                        peep_buf[peep_len] = oper[k];
                        peep_len += 1;
                        k += 1;
                    }
                    peep_buf[peep_len] = 10;
                    peep_len += 1;
                    peep_buf[peep_len] = 's';
                    peep_buf[peep_len + 1] = 't';
                    peep_buf[peep_len + 2] = 'r';
                    peep_buf[peep_len + 3] = ' ';
                    peep_buf[peep_len + 4] = 'x';
                    peep_buf[peep_len + 5] = '0';
                    peep_buf[peep_len + 6] = ',';
                    peep_buf[peep_len + 7] = ' ';
                    peep_buf[peep_len + 8] = '[';
                    peep_buf[peep_len + 9] = 'x';
                    peep_buf[peep_len + 10] = '2';
                    peep_buf[peep_len + 11] = bch;
                    peep_buf[peep_len + 12] = ',';
                    peep_buf[peep_len + 13] = ' ';
                    peep_buf[peep_len + 14] = '#';
                    peep_len += 15;
                    peep_len = peep_put_number(n, peep_len);
                    peep_buf[peep_len] = ']';
                    peep_buf[peep_len + 1] = 10;
                    peep_len += 2;
                    return true;
                }
            }
        }
    }
    // add x3, xB, #N / mov x1, x0 / str x1, [x3, #0]   ->   str x0, [xB, #N]   (also strb, strw)
    if peep_has(l0, "str x1, [x3, #0]") || peep_has(l0, "strb x1, [x3, #0]") || peep_has(l0, "strw x1, [x3, #0]") {
        i64 l1 = peep_start(1);
        i64 l2 = peep_start(2);
        if l2 >= 0 && peep_is(l1, "mov x1, x0") && peep_has(l2, "add x3, x2") {
            i64 bch = peep_buf[l2 + 10];
            if (bch == '8' || bch == '9') && peep_buf[l2 + 11] == ',' && peep_buf[l2 + 12] == ' ' && peep_buf[l2 + 13] == '#' {
                i64 e2 = peep_end(l2);
                i64 n = peep_number(l2 + 14, e2);
                i64 scale = 8;
                if peep_has(l0, "strb") { scale = 1; }
                if peep_has(l0, "strw") { scale = 4; }
                if n >= 0 && n < 4096 && n % scale == 0 {
                    char op[8];
                    op[0] = 's';
                    op[1] = 't';
                    op[2] = 'r';
                    op[3] = 0;
                    if scale == 1 { str_copy(@op, "strb", 8); }
                    if scale == 4 { str_copy(@op, "strw", 8); }
                    peep_len = l2;
                    i64 z = 0;
                    while op[z] != 0 {
                        peep_buf[peep_len] = op[z];
                        peep_len += 1;
                        z += 1;
                    }
                    peep_buf[peep_len] = ' ';
                    peep_buf[peep_len + 1] = 'x';
                    peep_buf[peep_len + 2] = '0';
                    peep_buf[peep_len + 3] = ',';
                    peep_buf[peep_len + 4] = ' ';
                    peep_buf[peep_len + 5] = '[';
                    peep_buf[peep_len + 6] = 'x';
                    peep_buf[peep_len + 7] = '2';
                    peep_buf[peep_len + 8] = bch;
                    peep_buf[peep_len + 9] = ',';
                    peep_buf[peep_len + 10] = ' ';
                    peep_buf[peep_len + 11] = '#';
                    peep_len += 12;
                    peep_len = peep_put_number(n, peep_len);
                    peep_buf[peep_len] = ']';
                    peep_buf[peep_len + 1] = 10;
                    peep_len += 2;
                    return true;
                }
            }
        }
    }
    // mov x1, x0 / mov x0, x1N / OP x0, x0, x1   ->   OP x0, x1N, x0   (the left operand waited in x1N)
    if peep_has(l0, "add x0, x0, x1") || peep_has(l0, "sub x0, x0, x1") || peep_has(l0, "mul x0, x0, x1") || peep_has(l0, "and x0, x0, x1") || peep_has(l0, "orr x0, x0, x1") || peep_has(l0, "eor x0, x0, x1") || peep_has(l0, "cmp x0, x1") {
        i64 e0 = peep_end(l0);
        if (peep_has(l0, "cmp x0, x1") && e0 - l0 == 10) || e0 - l0 == 14 {
            i64 l1 = peep_start(1);
            i64 l2 = peep_start(2);
            if l2 >= 0 && peep_is(l2, "mov x1, x0") && peep_has(l1, "mov x0, x1") {
                i64 e1 = peep_end(l1);
                i64 rn = peep_number(l1 + 9, e1);
                if rn >= 10 && rn <= 14 {
                    bool is_cmp = peep_has(l0, "cmp x0, x1");
                    char op[4];
                    op[0] = peep_buf[l0];
                    op[1] = peep_buf[l0 + 1];
                    op[2] = peep_buf[l0 + 2];
                    op[3] = 0;
                    peep_len = l2;
                    peep_buf[peep_len] = op[0];
                    peep_buf[peep_len + 1] = op[1];
                    peep_buf[peep_len + 2] = op[2];
                    peep_buf[peep_len + 3] = ' ';
                    peep_len += 4;
                    if !is_cmp {
                        peep_buf[peep_len] = 'x';
                        peep_buf[peep_len + 1] = '0';
                        peep_buf[peep_len + 2] = ',';
                        peep_buf[peep_len + 3] = ' ';
                        peep_len += 4;
                    }
                    peep_buf[peep_len] = 'x';
                    peep_len += 1;
                    peep_len = peep_put_number(rn, peep_len);
                    peep_buf[peep_len] = ',';
                    peep_buf[peep_len + 1] = ' ';
                    peep_buf[peep_len + 2] = 'x';
                    peep_buf[peep_len + 3] = '0';
                    peep_buf[peep_len + 4] = 10;
                    peep_len += 5;
                    return true;
                }
            }
        }
    }
    // a comparison used as a condition
    if peep_has(l0, "b.eq ") || peep_has(l0, "b.ne ") {
        i64 l1 = peep_start(1);
        i64 l2 = peep_start(2);
        i64 l3 = peep_start(3);
        i64 l4 = peep_start(4);
        i64 l5 = peep_start(5);
        i64 l6 = peep_start(6);
        if l6 >= 0 && peep_is(l1, "cmp x0, 0") && peep_is_label(l2) && peep_is(l3, "mov x0, 0") && peep_has(l4, "b.") && peep_is(l5, "mov x0, 1") && peep_has(l6, "cmp x0, ") {
            // the label of l2 must be the target of l4
            i64 e2 = peep_end(l2);
            i64 e4 = peep_end(l4);
            i64 p4 = l4 + 2;
            while peep_buf[p4] != ' ' { p4 += 1; }
            // l4 = "b.COND LABEL"
            if e4 - (p4 + 1) == e2 - l2 - 1 {
                bool same = true;
                i64 i = 0;
                while i < e2 - l2 - 1 {
                    if peep_buf[l2 + i] != peep_buf[p4 + 1 + i] { same = false; }
                    i += 1;
                }
                if same && (peep_has(l6, "cmp x0, x") || peep_buf[l6 + 8] >= '0' && peep_buf[l6 + 8] <= '9') {
                    // the condition code
                    char cc[4];
                    cc[0] = peep_buf[l4 + 2];
                    cc[1] = peep_buf[l4 + 3];
                    cc[2] = 0;
                    char inv[4];
                    char use[4];
                    if peep_has(l0, "b.eq ") {
                        // the target is taken when the condition was false: the opposite condition
                        if !peep_inverse(@cc, @inv) { return false; }
                        str_copy(@use, @inv, 4);
                    } else {
                        str_copy(@use, @cc, 4);
                    }
                    // the target of the old branch: the text after "b.xx "
                    i64 tp = l0 + 5;
                    i64 te = peep_end(l0);
                    char tgt[64];
                    i64 tl = 0;
                    while tp < te && tl < 62 {
                        tgt[tl] = peep_buf[tp];
                        tl += 1;
                        tp += 1;
                    }
                    tgt[tl] = 0;
                    // cut the lines l5 .. l0 (everything after the cmp line l6) and write the new branch
                    i64 e6 = peep_end(l6);
                    peep_len = e6 + 1;
                    peep_buf[peep_len] = 'b';
                    peep_buf[peep_len + 1] = '.';
                    peep_buf[peep_len + 2] = use[0];
                    peep_buf[peep_len + 3] = use[1];
                    peep_buf[peep_len + 4] = ' ';
                    peep_len += 5;
                    i64 z = 0;
                    while tgt[z] != 0 {
                        peep_buf[peep_len] = tgt[z];
                        peep_len += 1;
                        z += 1;
                    }
                    peep_buf[peep_len] = 10;
                    peep_len += 1;
                    return true;
                }
            }
        }
    }
    return false;
}

// the whole text of out_buf goes through the rules
void peep_run() {
    peep_len = 0;
    if out_len + 4096 >= 16777216 { die("the assembler text of the program is longer than 16 MB: the peephole pass cannot read it (raise out_buf and peep_buf)"); }
    i64 i = 0;
    while i < out_len {
        // copy one line
        i64 j = i;
        while j < out_len && out_buf[j] != 10 { j += 1; }
        if j >= out_len { j = out_len - 1; }
        i64 k = i;
        while k <= j {
            peep_buf[peep_len] = out_buf[k];
            peep_len += 1;
            k += 1;
        }
        i = j + 1;
        peep_next = i;
        i64 guard = 0;
        while peep_try() && guard < 16 { guard += 1; }
    }
    i64 t = 0;
    while t < peep_len {
        out_buf[t] = peep_buf[t];
        t += 1;
    }
    out_len = peep_len;
}


// ---------------------------------------------------------------------------------------------- stores to the frame that nothing reads (after the text stage)
// The passes over the IR cannot see these: the loads of a slot are forwarded to registers by the peephole and the register pass, which leaves `str d4, [x29, #144]` behind (vec3: 8 of
// 62 instructions of a loop turn, docs/speed-analysis-vec3-2026-12-24.md). In a function whose frame is only touched by `str` / `ldr` of the form `[x29, #K]` (no other use of x29 or of
// sp but the prologue and the epilogue: so no address of the frame is taken, no call takes arguments from the stack, no pair instruction), a `str x / d` of a whole aligned word
// of the frame that no `ldr` reads (any width that touches the word) does nothing: the line is dropped.
// A piece of the text runs from the label of a function with a frame ("name:" + "sub sp, sp, #") to the next one: a piece longer than one function only keeps more
// stores, a shorter one would lose stores that are read after its end, so a piece never ends at another label. Only a piece with the standard frame (str x29 / str x30 /
// add x29, sp, #0) drops stores; and when any code outside such a function names [x29 (its x29 would be the frame of its caller), nothing is dropped anywhere.
i64 dst_removed;

bool dst_word(char^ b, i64 p, i64 e, char^ s) {         // does the line at p (up to e) start with the text s?
    i64 i = 0;
    while s[i] != 0 { if p + i >= e || b[p + i] != s[i] { return false; } i += 1; }
    return true;
}
bool dst_has(char^ b, i64 p, i64 e, char^ s) {          // does the text s occur in the line?
    i64 n = 0;
    while s[n] != 0 { n += 1; }
    i64 q = p;
    while q + n <= e {
        i64 i = 0;
        while i < n && b[q + i] == s[i] { i += 1; }
        if i == n { return true; }
        q += 1;
    }
    return false;
}
// the offset K of "[x29, #K]" in the line, -1 when the line has not exactly this form (then also -2 when it has "x29" in another way)
i64 dst_off(char^ b, i64 p, i64 e) {
    i64 q = p;
    while q + 7 < e && !(b[q] == '[' && b[q + 1] == 'x' && b[q + 2] == '2' && b[q + 3] == '9' && b[q + 4] == ',' && b[q + 5] == ' ' && b[q + 6] == '#') { q += 1; }
    if q + 7 >= e { return 0 - 1; }
    q += 7;
    i64 k = 0;
    i64 nd = 0;
    while q < e && b[q] >= '0' && b[q] <= '9' { k = k * 10 + (b[q] - '0'); q += 1; nd += 1; }
    if nd == 0 || q >= e || b[q] != ']' || q + 1 != e { return 0 - 2; }       // `]!`, `], #n` or text after it: not a plain access
    return k;
}
// the width in bytes of the register of a str / ldr line ("str d4, ..."): x d 8, w s 4, h 2, b 1, q 16; 0 when it is not known
i64 dst_width(char^ b, i64 p) {
    i64 c = b[p + 4];
    if c == 'x' || c == 'd' { return 8; }
    if c == 'w' || c == 's' { return 4; }
    if c == 'q' { return 16; }
    if c == 'h' { return 2; }
    if c == 'b' { return 1; }
    return 0;
}

// the line at p (up to e) is the label of a function with a frame: "name:" (not L<digits>, not ; or .) and the next line "sub sp, sp, #"
bool dst_fn_start(i64 p, i64 e) {
    if e <= p || out_buf[e - 1] != ':' { return false; }
    if out_buf[p] == ';' || out_buf[p] == '.' || out_buf[p] == '/' { return false; }
    if out_buf[p] == 'L' && p + 1 < e && out_buf[p + 1] >= '0' && out_buf[p + 1] <= '9' { return false; }
    i64 n = e + 1;
    if n >= out_len { return false; }
    i64 ne = n;
    while ne < out_len && out_buf[ne] != 10 { ne += 1; }
    return dst_word(out_buf, n, ne, "sub sp, sp, #");
}
// the function that starts at the label line p has the standard frame: sub sp / str x29, [sp, #0] / str x30, [sp, #8] / add x29, sp, #0 (so x29 is its own frame)
bool dst_proper(i64 p) {
    i64 q = p;
    i64 k = 0;
    while k < 5 {
        if q >= out_len { return false; }
        i64 e = q;
        while e < out_len && out_buf[e] != 10 { e += 1; }
        if k == 2 && !(e - q == 17 && dst_word(out_buf, q, e, "str x29, [sp, #0]")) { return false; }
        if k == 3 && !(e - q == 17 && dst_word(out_buf, q, e, "str x30, [sp, #8]")) { return false; }
        if k == 4 && !(e - q == 15 && dst_word(out_buf, q, e, "add x29, sp, #0")) { return false; }
        q = e + 1;
        k += 1;
    }
    return true;
}

// a frame cell that code outside a function with the standard frame reads through x29 (a naked function, an asm block between functions, a function that does
// not set x29: their x29 is the caller's) cannot be judged from one function: true when out_buf has such code (then nothing is dropped in the whole program)
bool dst_foreign() {
    i64 i = 0;
    bool inproper = false;
    while i < out_len {
        i64 le = i;
        while le < out_len && out_buf[le] != 10 { le += 1; }
        bool label = le > i && out_buf[le - 1] == ':';
        bool local = label && out_buf[i] == 'L' && out_buf[i + 1] >= '0' && out_buf[i + 1] <= '9';
        bool semi = le > i && (out_buf[i] == ';' || out_buf[i] == '/' || out_buf[i] == '.');
        if label && !local && !semi { inproper = dst_fn_start(i, le) && dst_proper(i); }
        else if !label && !semi && !inproper && dst_has(out_buf, i, le, "[x29") { return true; }
        i = le + 1;
    }
    return false;
}

void dst_run() {
    dst_removed = 0;
    if dst_foreign() { return; }
    i64 i = 0;
    peep_len = 0;
    while i < out_len {
        // a piece: from the label of a function with a frame to the next one (whatever lies between, leaf functions too, belongs to the piece: a piece that is
        // too long only keeps more stores; one that is too short would lose a store that is read after its end)
        i64 fs = i;
        i64 fe = i;
        bool first = true;
        while fe < out_len {
            i64 le = fe;
            while le < out_len && out_buf[le] != 10 { le += 1; }
            if dst_fn_start(fe, le) {
                if !first { break; }
            }
            first = false;
            fe = le + 1;
        }
        if fe > out_len { fe = out_len; }
        // analysis
        i64 fl = fs;
        while fl < fe && out_buf[fl] != 10 { fl += 1; }
        bool ok = dst_fn_start(fs, fl) && dst_proper(fs);         // only a function with its own frame in x29
        i64 q = fs;
        i64 hi = 0;
        i64 nstr = 0;
        while q < fe && ok {
            i64 le = q;
            while le < fe && out_buf[le] != 10 { le += 1; }
            bool label = le > q && out_buf[le - 1] == ':';
            bool semi = out_buf[q] == ';' || out_buf[q] == '/' || out_buf[q] == '.';
            if !label && !semi && le > q {
                bool isstr = dst_word(out_buf, q, le, "str ");
                bool isldr = dst_word(out_buf, q, le, "ldr ");
                bool x29 = dst_has(out_buf, q, le, "x29");
                bool spu = dst_has(out_buf, q, le, "[sp") || dst_has(out_buf, q, le, ", sp") || dst_has(out_buf, q, le, " sp,");
                if x29 || spu {
                    if dst_word(out_buf, q, le, "add x29, sp, #0") && le - q == 15 { }
                    else if le - q == 17 && dst_word(out_buf, q, le, "str x29, [sp, #0]") { }
                    else if le - q == 17 && dst_word(out_buf, q, le, "ldr x29, [sp, #0]") { }
                    else if le - q == 17 && (dst_word(out_buf, q, le, "str x30, [sp, #8]") || dst_word(out_buf, q, le, "ldr x30, [sp, #8]")) { }
                    else if (dst_word(out_buf, q, le, "sub sp, sp, #") || dst_word(out_buf, q, le, "add sp, sp, #")) && !x29 { }
                    else if (isstr || isldr) && x29 && !spu {
                        i64 k = dst_off(out_buf, q, le);
                        i64 w = dst_width(out_buf, q);
                        if k < 0 || w == 0 || k + w > 131072 { ok = false; }
                        else {
                            i64 wi = k / 8;
                            while wi <= (k + w - 1) / 8 {
                                if wi >= hi { while hi <= wi { dst_rd[hi] = 0; hi += 1; } }      // the marks are cleared only as far as this piece reaches
                                if isldr { dst_rd[wi] = 1; }
                                wi += 1;
                            }
                            if isstr { nstr += 1; }
                        }
                    } else { ok = false; }
                }
            }
            q = le + 1;
        }
        // the copy, without the stores that no load reads
        q = fs;
        while q < fe {
            i64 le = q;
            while le < fe && out_buf[le] != 10 { le += 1; }
            bool drop = false;
            if ok && nstr > 0 && dst_word(out_buf, q, le, "str ") && dst_has(out_buf, q, le, "[x29, #") {
                i64 w2 = dst_width(out_buf, q);
                i64 k2 = dst_off(out_buf, q, le);
                if w2 == 8 && k2 >= 0 && (k2 % 8) == 0 && k2 / 8 < hi && dst_rd[k2 / 8] == 0 && !dst_word(out_buf, q, le, "str x29") && !dst_word(out_buf, q, le, "str x30") { drop = true; }
            }
            if drop { dst_removed += 1; }
            else {
                i64 c = q;
                while c <= le && c < out_len { peep_buf[peep_len] = out_buf[c]; peep_len += 1; c += 1; }
            }
            q = le + 1;
        }
        i = fe;
    }
    i64 t = 0;
    while t < peep_len { out_buf[t] = peep_buf[t]; t += 1; }
    out_len = peep_len;
}

// ---------------------------------------------------------------------------------------------- loop rotation
// A loop that the code generator wrote as   Lh: cmp A, B / b.cc Lx / body / b Lh / Lx:   runs a jump more in every turn than
//   b Lh / Lb: body / Lh: cmp A, B / b.!cc Lb / Lx:     (the same flow: the test is at the bottom, one jump less per turn).
// Only the plain form is changed: the header is exactly two lines (cmp, b.cc to the exit) and the loop ends with  b Lh  right in front
// of the exit label. Other jumps to Lh (a `continue`) land on the test at the bottom, which does the same as the header did.
i64^ rot_lpos;        // the start of the line "L<n>:" (-1: none)
i64^ rot_lsemi;       // the number of ';' lines before it
i64^ rot_hdr;          // candidate + 1 for a header label
i64^ rot_cb;           // the start of the line  b Lh
i64^ rot_ch;           // Lh
i64^ rot_cx;           // Lx
i64^ rot_cs;           // the ';' lines before the jump
i64^ rot_cn;           // the label number made for the body
i64^ rot_c1;           // the start of the cmp line of the header
i64^ rot_c2;           // the start of the  b.cc  line of the header
i64 rot_cnt;

// the number in "L<digits>" at p (up to the end e, or a ':' ), -1 if the text is not that
i64 rot_label_num(i64 p, i64 e) {
    if out_buf[p] != 'L' { return 0 - 1; }
    i64 n = 0;
    i64 k = p + 1;
    if k >= e { return 0 - 1; }
    while k < e {
        i64 c = out_buf[k];
        if c < '0' || c > '9' { return 0 - 1; }
        n = n * 10 + (c - '0');
        k += 1;
    }
    return n;
}

void rot_run() {
    if (x_target == 32 || x_target == 64) { return; }
    i64 total = 0;
    i64 i = 0;
    i64 maxl = 0;
    rot_cnt = 0;
    for k = 0 < 262144; k++ { rot_lpos[k] = 0 - 1; rot_hdr[k] = 0; }
    i64 semis = 0;
    // pass 1: the labels and the candidates ("b Lh" followed by a label line)
    while i < out_len {
        i64 en = rg_end(i);
        if out_buf[i] == ';' { semis += 1; }
        if out_buf[i] == 'L' && en > i + 1 && out_buf[en - 1] == ':' {
            i64 n = rot_label_num(i, en - 1);
            if n >= 0 && n < 262144 { rot_lpos[n] = i; rot_lsemi[n] = semis; }
            if n > maxl { maxl = n; }
        } else if out_buf[i] == 'b' && out_buf[i + 1] == ' ' && out_buf[i + 2] == 'L' && rot_cnt < 32768 {
            i64 h = rot_label_num(i + 2, en);
            i64 nx = en + 1;
            if h >= 0 && nx < out_len && out_buf[nx] == 'L' {
                i64 nen = rg_end(nx);
                if out_buf[nen - 1] == ':' {
                    i64 x = rot_label_num(nx, nen - 1);
                    if x >= 0 {
                        rot_cb[rot_cnt] = i;
                        rot_ch[rot_cnt] = h;
                        rot_cx[rot_cnt] = x;
                        rot_cs[rot_cnt] = semis;
                        rot_cnt += 1;
                    }
                }
            }
        }
        i = en + 1;
    }
    // pass 2: which candidates have the plain header
    char cond[8];
    char inv[8];
    for c = 0 < rot_cnt; c++ {
        i64 h = rot_ch[c];
        if h >= 262144 || rot_lpos[h] < 0 || rot_lpos[h] >= rot_cb[c] || rot_lsemi[h] != rot_cs[c] || rot_hdr[h] != 0 { rot_c1[c] = 0 - 1; continue; }
        i64 p = rot_lpos[h];
        i64 l1 = rg_end(p) + 1;
        if !rg_has(l1, "cmp ") { rot_c1[c] = 0 - 1; continue; }
        i64 l2 = rg_end(l1) + 1;
        if !rg_has(l2, "b.") { rot_c1[c] = 0 - 1; continue; }
        i64 e2 = rg_end(l2);
        i64 k = l2 + 2;
        i64 cn = 0;
        while k < e2 && out_buf[k] != ' ' && cn < 6 { cond[cn] = out_buf[k]; cn += 1; k += 1; }
        cond[cn] = 0;
        if k >= e2 || out_buf[k] != ' ' || out_buf[k + 1] != 'L' { rot_c1[c] = 0 - 1; continue; }
        i64 target = rot_label_num(k + 1, e2);
        if target != rot_cx[c] || !peep_inverse(@cond, @inv) { rot_c1[c] = 0 - 1; continue; }
        rot_c1[c] = l1;
        rot_c2[c] = l2;
        rot_cn[c] = maxl + 1 + total;
        total += 1;
        rot_hdr[h] = c + 1;
    }
    if total == 0 { return; }
    // pass 3: write the text again
    regs_len = 0;
    i = 0;
    while i < out_len {
        i64 en = rg_end(i);
        bool done = false;
        if out_buf[i] == 'L' && en > i + 1 && out_buf[en - 1] == ':' {
            i64 n = rot_label_num(i, en - 1);
            if n >= 0 && n < 262144 && rot_hdr[n] != 0 && rot_lpos[n] == i {
                i64 c = rot_hdr[n] - 1;
                rg_text("b L"); rg_int(n); rg_put(10);
                rg_text("L"); rg_int(rot_cn[c]); rg_text(":"); rg_put(10);
                i = rg_end(rot_c2[c]) + 1;                           // the label, the cmp and the branch of the header are not copied here
                done = true;
            }
        } else if out_buf[i] == 'b' && out_buf[i + 1] == ' ' && out_buf[i + 2] == 'L' {
            i64 h = rot_label_num(i + 2, en);
            if h >= 0 && h < 262144 && rot_hdr[h] != 0 && rot_cb[rot_hdr[h] - 1] == i {
                i64 c = rot_hdr[h] - 1;
                rg_text("L"); rg_int(h); rg_text(":"); rg_put(10);
                rg_copy(rot_c1[c], rg_end(rot_c1[c]));               // the test again: cmp A, B
                i64 e2 = rg_end(rot_c2[c]);
                i64 k = rot_c2[c] + 2;
                i64 cn = 0;
                while k < e2 && out_buf[k] != ' ' && cn < 6 { cond[cn] = out_buf[k]; cn += 1; k += 1; }
                cond[cn] = 0;
                peep_inverse(@cond, @inv);
                rg_text("b."); rg_text(@inv); rg_text(" L"); rg_int(rot_cn[c]); rg_put(10);
                i = en + 1;
                done = true;
            }
        }
        if !done {
            rg_copy(i, en);
            i = en + 1;
        }
    }
    i64 t = 0;
    while t < regs_len {
        out_buf[t] = regs_buf[t];
        t += 1;
    }
    out_len = regs_len;
}

// the tables of this file (made by tools/tables_to_reserve.py; a program that imports only this file calls it itself)
void tables_init_jc_peep() {
    peep_buf = (char^)tbl_get((16777216) * 1);
    rot_lpos = (i64^)tbl_get((262144) * 8);
    rot_lsemi = (i64^)tbl_get((262144) * 8);
    rot_hdr = (i64^)tbl_get((262144) * 8);
    rot_cb = (i64^)tbl_get((32768) * 8);
    rot_ch = (i64^)tbl_get((32768) * 8);
    rot_cx = (i64^)tbl_get((32768) * 8);
    rot_cs = (i64^)tbl_get((32768) * 8);
    rot_cn = (i64^)tbl_get((32768) * 8);
    rot_c1 = (i64^)tbl_get((32768) * 8);
    rot_c2 = (i64^)tbl_get((32768) * 8);
}
