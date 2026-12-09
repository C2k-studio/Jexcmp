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

char peep_buf[16777216];      // as large as out_buf. It was 8 MB: the text of the compiler itself is 10 MB before the back end, and the copy wrote past the end of the buffer (the 'assembler could not read this line' bug of 2026-11-26)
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
    if opt_debug == 0 && (ir_opt & 2251799813685248) == 0 && peep_has(l0, "b.") && peep_next_free0() {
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
                if is_add { str_copy(@peep_buf + peep_len, "add x0, x0, #", 20); peep_len += 13; }
                if is_sub { str_copy(@peep_buf + peep_len, "sub x0, x0, #", 20); peep_len += 13; }
                if is_cmp { str_copy(@peep_buf + peep_len, "cmp x0, ", 20); peep_len += 8; }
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
                    str_copy(@peep_buf + peep_len, "mov x1, x0\n", 20);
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

// ---------------------------------------------------------------------------------------------- loop rotation
// A loop that the code generator wrote as   Lh: cmp A, B / b.cc Lx / body / b Lh / Lx:   runs a jump more in every turn than
//   b Lh / Lb: body / Lh: cmp A, B / b.!cc Lb / Lx:     (the same flow: the test is at the bottom, one jump less per turn).
// Only the plain form is changed: the header is exactly two lines (cmp, b.cc to the exit) and the loop ends with  b Lh  right in front
// of the exit label. Other jumps to Lh (a `continue`) land on the test at the bottom, which does the same as the header did.
i64 rot_lpos[262144];        // the start of the line "L<n>:" (-1: none)
i64 rot_lsemi[262144];       // the number of ';' lines before it
i64 rot_hdr[262144];          // candidate + 1 for a header label
i64 rot_cb[32768];           // the start of the line  b Lh
i64 rot_ch[32768];           // Lh
i64 rot_cx[32768];           // Lx
i64 rot_cs[32768];           // the ';' lines before the jump
i64 rot_cn[32768];           // the label number made for the body
i64 rot_c1[32768];           // the start of the cmp line of the header
i64 rot_c2[32768];           // the start of the  b.cc  line of the header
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
    for k in 0..262144 { rot_lpos[k] = 0 - 1; rot_hdr[k] = 0; }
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
    for c in 0..rot_cnt {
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
