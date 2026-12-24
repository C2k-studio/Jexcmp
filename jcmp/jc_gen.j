// jc_gen.j -- generics (docs/syntax-design.md, section 41).
//
//   T max<T>(T a, T b) { ... }          a generic function
//   struct List<T> { ... }              a generic struct
//   max<int>(1, 2)     List<int> xs;    a use: the compiler writes the source text of that
//                                       instance (T replaced by int, the name by max__int) and
//                                       compiles it like any other declaration (monomorphization)
//
// How it fits the compiler: before every top-level item, gen_item() (called by parse_program)
//   1. if the item is a generic declaration: keeps its text and skips it;
//   2. otherwise looks through the text of the item for uses `Name<args>` and makes the
//      instances that do not exist yet (at top level, between two items, so that the state of
//      the parser is clean) -- an instance is pushed as an extra "file" and parsed as items;
//   3. the lexer (next) turns `Name<args>` into the single identifier of the instance.
// A generic must be written before its first use. The tables are rebuilt in every pass.

char^ lam_buf;
i64 lam_used;
i64^ lam_off;
i64^ lam_len;
i64^ lam_line;
char^ lam_file;        // 512 x 128
i64 lam_count;
i64 lam_done;
i64 lam_warned;
// data enums (enum class E { A(int x), B, ... }): rewritten as a struct with a tag, see gen_data_enum
char^ dv_name;          // 64 x 64
i64 dv_count;
i64^ dv_first;            // first variant of each
i64^ dv_nvar;
char^ dvv_name;        // 1024 x 64: variant names
i64^ dvv_nparam;
i64^ dvv_pfirst;
char^ dvp_field;      // 4096 x 64: the field of the struct that holds each parameter
char^ dvp_pname;      // 4096 x 64: the name the parameter was given
i64 dvv_count;
i64 dvp_count;
i64^ dvp_isarr;         // 1: the member is an array (T[])
i64^ dvp_owns;          // 1: that member holds something that frees itself
char^ de_buf;
i64 de_len;

char^ tpl_text;      // the texts of the generic declarations
i64 tpl_used;
char^ tpl_name;         // 64 x 64
char^ tpl_par;         // 64 templates x 8 parameters x 64
char^ tpl_bound;                // the interface that a parameter must implement (`T impl Shape`, spec 138 A1), 64 characters for each parameter; "" = no bound
i64^ tpl_np;
i64^ tpl_off;
i64^ tpl_len;
i64^ tpl_line;
char^ tpl_file;         // 64 x 128
i64 tpl_count;

char^ ins_key;         // 256 x 256: Name<arg,arg>
char^ ins_name;        // 256 x 64: the name of the instance
i64^ ins_state;          // 0 entered, 1 compiled
i64^ ins_ti;
char^ ins_args;        // 256 x 256
i64 ins_count;

char^ gen_buf;        // the text of the instance being made

// the lexer state saved while an instance is parsed (one slot per level)
i64^ gs_kind;
i64^ gs_num;
i64^ gs_float;
i64^ gs_mant;
i64^ gs_exp;
i64^ gs_char;
i64^ gs_strlen;
i64^ gs_line;
i64^ gs_col;
i64^ gs_base;
i64^ gs_ls;
i64^ gs_mt;
char^ gs_text;          // 16 x 256
char^ gs_str;          // 16 x 1024

void gen_reset() {
    lam_used = 0;
    lam_count = 0;
    lam_done = 0;
    lam_seq = 0;
    lam_warned = 0;
    dv_count = 0;
    dv_clear_all();
    dvv_count = 0;
    dvp_count = 0;
    tpl_used = 0;
    tpl_count = 0;
    ins_count = 0;
}

i64 gen_find_tpl(char^ name) {
    i64 i = 0;
    while i < tpl_count {
        if tpl_name[i * 64] == name[0] && str_eq(tpl_name + i * 64, name) { return i; }
        i += 1;
    }
    return 0 - 1;
}

// ------------------------------------------------------------- raw text scanning
// b[0..n) is source text; these never produce tokens

// a string, a character literal or a comment starts at b[i]: the index after it; otherwise i
i64 gen_skip_lit(char^ b, i64 i, i64 n) {
    i64 c = b[i];
    if c == 34 {
        i64 rw = 0;
        if i > 0 && b[i - 1] == 'r' {
            rw = 1;
            if i > 1 && is_alnum(b[i - 2]) { rw = 0; }
        }
        i += 1;
        while i < n && b[i] != 34 {
            if b[i] == 92 && rw == 0 { i += 1; }
            i += 1;
        }
        return i + 1;
    }
    if c == 39 {
        i += 1;
        while i < n && b[i] != 39 {
            if b[i] == 92 { i += 1; }
            i += 1;
        }
        return i + 1;
    }
    if c == '/' && i + 1 < n && b[i + 1] == '/' {
        while i < n && b[i] != 10 { i += 1; }
        return i;
    }
    if c == '/' && i + 1 < n && b[i + 1] == '*' {
        i += 2;
        while i + 1 < n && !(b[i] == '*' && b[i + 1] == '/') { i += 1; }
        return i + 2;
    }
    return i;
}

i64 gen_blanks(char^ b, i64 i, i64 n) {
    while i < n && is_space(b[i]) { i += 1; }
    return i;
}

// the end of the item that starts at b[i]: after its `;`, or after the `}` that closes its
// block (a block after `=` is an initializer: the item goes on to the `;`)
i64 gen_item_end(char^ b, i64 i, i64 n) {
    i64 par = 0;
    i64 brace = 0;
    i64 init = 0;
    i64 last = 0;
    while i < n {
        i64 j = gen_skip_lit(b, i, n);
        if j != i {
            i = j;
        } else {
            i64 c = b[i];
            if c == '(' || c == '[' {
                par += 1;
            } else if c == ')' || c == ']' {
                par -= 1;
            } else if c == '{' {
                if brace == 0 && last == '=' { init = 1; }
                brace += 1;
            } else if c == '}' {
                brace -= 1;
                if brace == 0 && init == 0 { return i + 1; }
            } else if c == ';' {
                if brace == 0 && par == 0 { return i + 1; }
            }
            if !is_space(c) { last = c; }
            i += 1;
        }
    }
    return n;
}

// b[i] is the `<` of `Name<args>`: copies the arguments, without blanks, to dst
// ("int,List<int>") and returns the index after the closing `>`; -1 if it does not close
// the short names str and flt in the types given to a generic are written in full: Box<flt> and Box<float> are one type, and the text that
// replaces T in the template (flt or(...)) is read as a type everywhere
void gen_full_names(char^ s) {
    char out[256];
    i64 o = 0;
    i64 i = 0;
    while s[i] != 0 && o < 245 {
        if is_alnum(s[i]) || s[i] == '_' {
            i64 e = i;
            while is_alnum(s[e]) || s[e] == '_' { e += 1; }
            i64 wn = e - i;
            char^ full = null;
            if wn == 3 && s[i] == 'f' && s[i + 1] == 'l' && s[i + 2] == 't' { full = "float"; }
            if wn == 3 && s[i] == 's' && s[i + 1] == 't' && s[i + 2] == 'r' { full = "String"; }
            if full != null {
                i64 k = 0;
                while full[k] != 0 && o < 245 { out[o] = full[k]; o += 1; k += 1; }
            } else {
                for k = i < e; k++ { if o < 245 { out[o] = s[k]; o += 1; } }
            }
            i = e;
        } else { out[o] = s[i]; o += 1; i += 1; }
    }
    for k = 0 < o; k++ { s[k] = out[k]; }
    s[o] = 0;
}

i64 gen_args(char^ b, i64 i, i64 n, char^ dst) {
    i64 depth = 0;
    i64 o = 0;
    while i < n {
        i64 c = b[i];
        if c == '<' {
            depth += 1;
            if depth > 1 { dst[o] = c; o += 1; }
        } else if c == '>' {
            depth -= 1;
            if depth == 0 {
                dst[o] = 0;
                gen_full_names(dst);
                return i + 1;
            }
            dst[o] = c;
            o += 1;
        } else if c == ';' || c == '{' || c == '(' || c == ')' || c == '=' {
            return 0 - 1;
        } else if !is_space(c) {
            dst[o] = c;
            o += 1;
        }
        if o >= 240 { die("generic arguments too long"); }
        i += 1;
    }
    return 0 - 1;
}

// copy the identifier at b[i] into word (63 at most); returns its end
i64 gen_word(char^ b, i64 i, i64 n, char^ word) {
    i64 k = 0;
    while i < n && is_alnum(b[i]) {
        if k < 63 { word[k] = b[i]; k += 1; }
        i += 1;
    }
    word[k] = 0;
    return i;
}

// ----------------------------------------------------------------- the instances

// arg k of a list "a,b<c,d>,e" (depth-aware); returns false if there is no such argument
bool gen_arg(char^ args, i64 k, char^ dst) {
    i64 i = 0;
    i64 depth = 0;
    i64 cur = 0;
    i64 o = 0;
    while true {
        i64 c = args[i];
        if c == 0 || (c == ',' && depth == 0) {
            if cur == k {
                dst[o] = 0;
                return o > 0;
            }
            if c == 0 { return false; }
            cur += 1;
            o = 0;
        } else {
            if c == '<' { depth += 1; }
            if c == '>' { depth -= 1; }
            if cur == k && o < 250 {
                dst[o] = c;
                o += 1;
            }
        }
        i += 1;
    }
    return false;
}

i64 gen_arg_count(char^ args) {
    i64 n = 1;
    i64 depth = 0;
    i64 i = 0;
    if args[0] == 0 { return 0; }
    while args[i] != 0 {
        if args[i] == '<' { depth += 1; }
        if args[i] == '>' { depth -= 1; }
        if args[i] == ',' && depth == 0 { n += 1; }
        i += 1;
    }
    return n;
}

i64 gen_find_ins(char^ key) {
    i64 i = 0;
    while i < ins_count {
        if str_eq(ins_key + i * 256, key) { return i; }
        i += 1;
    }
    return 0 - 1;
}

// the name of an instance: Name__ + the arguments with ^ [ ] < > , turned into letters
void gen_mangle(char^ dst, char^ name, char^ args) {
    i64 o = 0;
    i64 i = 0;
    while name[i] != 0 && o < 40 { dst[o] = name[i]; o += 1; i += 1; }
    dst[o] = '_';
    dst[o + 1] = '_';
    o += 2;
    i = 0;
    while args[i] != 0 {
        i64 c = args[i];
        if is_alnum(c) {
            dst[o] = c;
            o += 1;
        } else if c == '^' {
            dst[o] = 'P';
            o += 1;
        } else if c == '<' {
            dst[o] = 'L';
            o += 1;
        } else if c == '>' {
            dst[o] = 'G';
            o += 1;
        } else {
            dst[o] = '_';
            o += 1;
        }
        i += 1;
        if o >= 60 { break; }
    }
    dst[o] = 0;
}

i64 gen_len;

void gen_put(i64 c) {
    if gen_len >= 524280 { die("generic instance too large"); }
    gen_buf[gen_len] = c;
    gen_len += 1;
}

void gen_put_str(char^ s) {
    i64 i = 0;
    while s[i] != 0 {
        gen_put(s[i]);
        i += 1;
    }
}

// make the text of instance `ins` of template `ti` in gen_buf
void gen_build(i64 ti, i64 ins, char^ args) {
    char argv[256];
    char word[64];
    char skip[256];
    char^ t = tpl_text + tpl_off[ti];
    i64 n = tpl_len[ti];
    i64 i = 0;
    i64 head = 0;
    gen_len = 0;
    while i < n {
        i64 j = gen_skip_lit(t, i, n);
        if j != i {
            while i < j && i < n {
                gen_put(t[i]);
                i += 1;
            }
        } else if is_letter(t[i]) {
            i64 k = gen_word(t, i, n, @word);
            i64 pi = 0 - 1;
            i64 q = 0;
            while q < tpl_np[ti] {
                if str_eq(tpl_par + (ti * 8 + q) * 64, @word) { pi = q; }
                q += 1;
            }
            i64 nx = gen_blanks(t, k, n);
            if head == 0 && str_eq(@word, tpl_name + ti * 64) && nx < n && t[nx] == '<' {
                head = 1;
                gen_put_str(ins_name + ins * 64);
                i64 e = gen_args(t, nx, n, @skip);
                if e < 0 { die("a generic declaration: > expected"); }
                // keep the blanks and new lines of the skipped part (line numbers stay right)
                i64 z = k;
                while z < e {
                    if t[z] == 10 { gen_put(10); }
                    z += 1;
                }
                i = e;
            } else if pi >= 0 {
                gen_arg(args, pi, @argv);
                gen_put_str(@argv);
                i = k;
            } else {
                gen_put_str(@word);
                i = k;
            }
        } else if is_digit(t[i]) {
            while i < n && is_alnum(t[i]) {
                gen_put(t[i]);
                i += 1;
            }
        } else {
            gen_put(t[i]);
            i += 1;
        }
    }
    gen_put(10);
    gen_buf[gen_len] = 0;
}

void gen_save(i64 d) {
    gs_kind[d] = tok_kind;
    gs_num[d] = tok_num;
    gs_float[d] = tok_float;
    gs_mant[d] = tok_mant;
    gs_exp[d] = tok_exp;
    gs_char[d] = tok_char;
    gs_strlen[d] = tok_str_len;
    gs_line[d] = err_line;
    gs_col[d] = err_col;
    gs_base[d] = err_base;
    gs_ls[d] = err_ls;
    gs_mt[d] = mt_pending;
    str_copy(gs_text + d * 256, tok_text, 256);
    i64 i = 0;
    while i <= tok_str_len && i < 1023 {
        gs_str[d * 1024 + i] = tok_str[i];
        i += 1;
    }
}

void gen_restore(i64 d) {
    tok_kind = gs_kind[d];
    tok_num = gs_num[d];
    tok_float = gs_float[d];
    tok_mant = gs_mant[d];
    tok_exp = gs_exp[d];
    tok_char = gs_char[d];
    tok_str_len = gs_strlen[d];
    err_line = gs_line[d];
    err_col = gs_col[d];
    err_base = gs_base[d];
    err_ls = gs_ls[d];
    mt_pending = gs_mt[d];
    str_copy(tok_text, gs_text + d * 256, 256);
    i64 i = 0;
    while i <= tok_str_len && i < 1023 {
        tok_str[i] = gs_str[d * 1024 + i];
        i += 1;
    }
}

// the instance of template ti with these arguments ("int,List<int>"): its index; a new one is only
// entered in the table (ins_state 0: not compiled yet)
i64 gen_register(i64 ti, char^ args) {
    char key[256];
    char nm[64];
    key[0] = 0;
    append_text(@key, tpl_name + ti * 64);
    append_text(@key, "<");
    append_text(@key, args);
    append_text(@key, ">");
    i64 f = gen_find_ins(@key);
    if f >= 0 { return f; }
    if gen_arg_count(args) != tpl_np[ti] {
        die_name("wrong number of generic arguments for", tpl_name + ti * 64);
    }
    // the bounds (spec 138 A1): every argument must implement the interface that its parameter names
    i64 bk = 0;
    while bk < tpl_np[ti] {
        if tpl_bound[(ti * 8 + bk) * 64] != 0 {
            char barg[256];
            gen_arg(args, bk, @barg);
            i64 ib = find_struct(tpl_bound + (ti * 8 + bk) * 64);
            if ib < 0 || sitf[ib] == 0 { die_name("the bound of a generic parameter names an interface that is not known", tpl_bound + (ti * 8 + bk) * 64); }
            i64 bs = find_struct(@barg);
            if bs < 0 || !type_has_itf(bs, ib) {
                char bm[300];
                str_copy(@bm, "the type '", 300);
                append_text(@bm, @barg);
                append_text(@bm, "' does not implement the interface '");
                append_text(@bm, tpl_bound + (ti * 8 + bk) * 64);
                append_text(@bm, "' that '");
                append_text(@bm, tpl_name + ti * 64);
                append_text(@bm, "' asks for (write struct X impl Name, or impl Name for X { ... })");
                die(@bm);
            }
        }
        bk += 1;
    }
    if ins_count >= 256 * tbl_mult { die("too many generic instances"); }
    i64 ins = ins_count;
    ins_count += 1;
    ins_state[ins] = 0;
    ins_ti[ins] = ti;
    str_copy(ins_args + ins * 256, args, 256);
    str_copy(ins_key + ins * 256, @key, 256);
    gen_mangle(@nm, tpl_name + ti * 64, args);
    // a name that is too long or already taken by another instance: number it
    i64 taken = 0;
    i64 q = 0;
    while q < ins {
        if str_eq(ins_name + q * 64, @nm) { taken = 1; }
        q += 1;
    }
    if taken == 1 || str_len(@nm) >= 56 {
        nm[0] = 0;
        i64 tl = str_len(tpl_name + ti * 64);
        if tl > 40 { tl = 40; }
        i64 w = 0;
        while w < tl { nm[w] = tpl_name[ti * 64 + w]; w += 1; }
        nm[tl] = 0;
        append_text(@nm, "__g");
        append_int(@nm, ins);
    }
    str_copy(ins_name + ins * 64, @nm, 64);
    return ins;
}

// compile instance `ins`: its text is read as items, here (at top level)
void gen_compile(i64 ins) {
    i64 ti = ins_ti[ins];
    ins_state[ins] = 1;
    gen_build(ti, ins, ins_args + ins * 256);
    i64 d = lx_depth;
    gen_save(d);
    push_text(gen_buf, gen_len, tpl_file + ti * 128, tpl_line[ti]);
    next();
    while tok_kind != T_EOF { parse_one_item(); }
    pop_file();
    gen_restore(d);
}

// the instance, made and compiled now if it does not exist yet (the use is Name<args> in the text)
i64 gen_instance(i64 ti, char^ args) {
    i64 ins = gen_register(ti, args);
    if ins_state[ins] == 0 { gen_compile(ins); }
    return ins;
}

// the instances that a call without <...> asked for (see gen_infer_call) are compiled after the item
// not called inside itself: the item of an instance ends with a call of gen_pending too, so every pending instance was compiled one level deeper than the one before
// and a function that called a generic with more than 15 types hit "generic instances nested too deeply" (found 2026-12-22). The outer loop goes on to the end of the
// list (ins_count is read again at each turn, so an instance that is found while the loop runs is compiled too).
void gen_pending() {
    if gen_pending_busy == 1 { return; }
    gen_pending_busy = 1;
    i64 i = 0;
    while i < ins_count {
        if ins_state[i] == 0 { gen_compile(i); }
        i += 1;
    }
    gen_pending_busy = 0;
}

// ------------------------------------------------------------------ the items

// the item starting at b[s] is a generic declaration? registers it and returns its end; else -1
i64 gen_declaration(char^ b, i64 s, i64 n, i64 line) {
    i64 i = s;
    char name[64];
    i64 open = 0 - 1;
    i64 is_struct = 0;
    char word[64];
    i64 w = gen_word(b, i, n, @word);
    if str_eq(@word, "struct") && w < n {
        is_struct = 1;
        i64 a = gen_blanks(b, w, n);
        i64 e = gen_word(b, a, n, @name);
        i64 nx = gen_blanks(b, e, n);
        if e > a && nx < n && b[nx] == '<' { open = nx; }
    } else if str_eq(@word, "enum") && w < n {
        // enum class Name<T> { ... }
        is_struct = 1;
        i64 a1 = gen_blanks(b, w, n);
        i64 e1 = gen_word(b, a1, n, @word);
        if str_eq(@word, "class") {
            i64 a2 = gen_blanks(b, e1, n);
            i64 e2 = gen_word(b, a2, n, @name);
            i64 nx2 = gen_blanks(b, e2, n);
            if e2 > a2 && nx2 < n && b[nx2] == '<' { open = nx2; }
        }
    } else {
        // the first ( = ; { of the head: a function if it is a ( with a > in front of it
        while i < n {
            i64 j = gen_skip_lit(b, i, n);
            if j != i {
                i = j;
            } else {
                i64 c = b[i];
                if c == '=' || c == ';' || c == '{' { return 0 - 1; }
                if c == '(' {
                    i64 k = i - 1;
                    while k > s && is_space(b[k]) { k -= 1; }
                    if b[k] != '>' { return 0 - 1; }
                    i64 depth = 0;
                    while k > s {
                        if b[k] == '>' { depth += 1; }
                        if b[k] == '<' {
                            depth -= 1;
                            if depth == 0 { break; }
                        }
                        k -= 1;
                    }
                    if b[k] != '<' { return 0 - 1; }
                    open = k;
                    k -= 1;
                    while k > s && is_space(b[k]) { k -= 1; }
                    i64 e2 = k + 1;
                    while k >= s && is_alnum(b[k]) { k -= 1; }
                    if e2 - (k + 1) < 1 || e2 - (k + 1) > 62 { return 0 - 1; }
                    i64 z = 0;
                    while z < e2 - (k + 1) { name[z] = b[k + 1 + z]; z += 1; }
                    name[z] = 0;
                    break;
                }
                i += 1;
            }
        }
    }
    if open < 0 { return 0 - 1; }
    if tpl_count >= 64 { die("too many generic declarations"); }
    i64 ti = tpl_count;
    str_copy(tpl_name + ti * 64, @name, 64);
    // the parameter names between < and >
    char plist[256];
    i64 pe = gen_args(b, open, n, @plist);
    if pe < 0 { die("a generic declaration: > expected"); }
    // the raw head <T impl Shape, U>: the names make plist again (without the bounds), the bounds are kept (spec 138 A1)
    char bnd[512];
    i64 bi = 0;
    while bi < 512 { bnd[bi] = 0; bi += 1; }
    {
        i64 hq = open + 1;
        i64 ho = 0;
        i64 hk = 0;
        while hq < pe - 1 {
            hq = gen_blanks(b, hq, n);
            if hq >= pe - 1 { break; }
            char hw[64];
            i64 he = gen_word(b, hq, n, @hw);
            if he == hq { break; }
            i64 hc = 0;
            while hw[hc] != 0 && ho < 240 { plist[ho] = hw[hc]; ho += 1; hc += 1; }
            hq = gen_blanks(b, he, n);
            char hw2[64];
            i64 he2 = gen_word(b, hq, n, @hw2);
            if he2 > hq && str_eq(@hw2, "impl") {
                hq = gen_blanks(b, he2, n);
                char hb[64];
                i64 he3 = gen_word(b, hq, n, @hb);
                if he3 == hq { die_help("a bound needs the name of an interface", "write  T impl Shape"); }
                if hk < 8 { str_copy(@bnd + hk * 64, @hb, 64); }
                hq = gen_blanks(b, he3, n);
            }
            hk += 1;
            if hq < pe - 1 && b[hq] == ',' { plist[ho] = ','; ho += 1; hq += 1; }
        }
        if ho > 0 { plist[ho] = 0; }
    }
    i64 np = gen_arg_count(@plist);
    if np < 1 || np > 8 { die("a generic declaration needs 1 to 8 parameters"); }
    char one[256];
    i64 pk = 0;
    while pk < np {
        gen_arg(@plist, pk, @one);
        i64 ok = 1;
        i64 oi = 0;
        while one[oi] != 0 {
            if !is_alnum(one[oi]) { ok = 0; }
            oi += 1;
        }
        if ok == 0 || !is_letter(one[0]) { die("a generic parameter must be a name"); }
        str_copy(tpl_par + (ti * 8 + pk) * 64, @one, 64);
        str_copy(tpl_bound + (ti * 8 + pk) * 64, @bnd + pk * 64, 64);
        pk += 1;
    }
    i64 end = gen_item_end(b, s, n);
    i64 e3 = gen_blanks(b, end, n);
    if is_struct == 1 && e3 < n && b[e3] == ';' { end = e3 + 1; }
    i64 len = end - s;
    if tpl_used + len + 1 >= 1048576 { die("generic declarations too large"); }
    i64 x = 0;
    while x < len {
        tpl_text[tpl_used + x] = b[s + x];
        x += 1;
    }
    tpl_text[tpl_used + len] = 0;
    tpl_off[ti] = tpl_used;
    tpl_len[ti] = len;
    tpl_used += len + 1;
    tpl_line[ti] = line;
    str_copy(tpl_file + ti * 128, err_file, 128);
    tpl_np[ti] = np;
    tpl_count += 1;
    return end;
}

// called by parse_program before each top-level item (the first token of the item is current)
void gen_item() {
    if tok_kind != T_IDENT { return; }
    if err_base != cur_base { return; }
    if tok_is("import") || tok_is("using") { return; }
    char^ b = src_bufs + cur_base;
    i64 s = err_ls + err_col - 1;
    i64 n = cur_len;
    i64 line = err_line;
    i64 ls = err_ls;
    i64 end = gen_declaration(b, s, n, line);
    if end >= 0 {
        // a generic declaration: keep the text, skip it
        while cur_base + cur_pos < cur_base + end && cur_pos < cur_len { adv(); }
        next();
        gen_item();
        return;
    }
    if tok_is("enum") {
        i64 de = gen_data_enum(b, s, n, line);
        if de >= 0 {
            // a data enum: its struct was compiled; skip the text of the enum
            while cur_pos < de && cur_pos < cur_len { adv(); }
            next();
            gen_item();
            return;
        }
    }
    // the words of the library tasks (spawn await async chan Task Chan): it comes with the compiler (the folder Library) and is read before the item
    if tasks_loaded == 0 && x_nostd == 0 {
        i64 ep = gen_item_end(b, s, n);
        i64 ip = s;
        bool hit = false;
        char tw[64];
        while ip < ep && !hit {
            i64 jp = gen_skip_lit(b, ip, n);
            if jp != ip { ip = jp; }
            else if is_letter(b[ip]) {
                i64 kp = gen_word(b, ip, n, @tw);
                if str_eq(@tw, "spawn") || str_eq(@tw, "await") || str_eq(@tw, "async") || str_eq(@tw, "chan") || str_eq(@tw, "Task") || str_eq(@tw, "Chan") { hit = true; }
                ip = kp;
            } else if is_digit(b[ip]) { while ip < ep && is_alnum(b[ip]) { ip += 1; } }
            else { ip += 1; }
        }
        if hit {
            tasks_loaded = 1;
            cur_pos = s;
            cur_line = line;
            cur_line_start = ls;
            push_lib("tasks");
            next();
            return;
        }
    }
    if tpl_count == 0 { return; }
    // look for uses of a generic in the text of this item
    i64 e = gen_item_end(b, s, n);
    i64 i = s;
    char word[64];
    char args[256];
    i64 made = 0;
    i64 keep_line = err_line;
    i64 keep_col = err_col;
    i64 keep_ls = err_ls;
    while i < e {
        i64 j = gen_skip_lit(b, i, n);
        if j != i {
            i = j;
        } else if is_letter(b[i]) {
            i64 k = gen_word(b, i, n, @word);
            i64 ti = gen_find_tpl(@word);
            if ti < 0 && str_eq(@word, "chan") {
                // the word chan of the language (chan<T> name(n);): a use of Chan<T>, when a name follows the >
                i64 cq = gen_blanks(b, k, n);
                if cq < n && b[cq] == '<' {
                    i64 cqe = gen_args(b, cq, n, @args);
                    if cqe > 0 {
                        i64 cqn = gen_blanks(b, cqe, n);
                        if cqn < n && is_letter(b[cqn]) { ti = gen_find_tpl("Chan"); }
                    }
                }
            }
            if ti < 0 && str_eq(@word, "pool") {
                // the word pool of the language (pool<T> name ...): a use of Pool<T>, when a name follows the >
                i64 q = gen_blanks(b, k, n);
                if q < n && b[q] == '<' {
                    i64 qe = gen_args(b, q, n, @args);
                    if qe > 0 {
                        i64 qn = gen_blanks(b, qe, n);
                        if qn < n && is_letter(b[qn]) { ti = gen_find_tpl("Pool"); }
                    }
                }
            }
            if ti >= 0 {
                i64 nx = gen_blanks(b, k, n);
                if nx < n && b[nx] == '<' {
                    i64 ae = gen_args(b, nx, n, @args);
                    if ae > 0 {
                        // an error inside the instance is reported at the place of the use
                        i64 ln = line;
                        i64 lsx = ls;
                        i64 z = s;
                        while z < i {
                            if b[z] == 10 { ln += 1; lsx = z + 1; }
                            z += 1;
                        }
                        err_line = ln;
                        err_ls = lsx;
                        err_col = i - lsx + 1;
                        gen_instance(ti, @args);
                        made = 1;
                        k = ae;
                    }
                }
            }
            i = k;
        } else if is_digit(b[i]) {
            while i < e && is_alnum(b[i]) { i += 1; }
        } else {
            i += 1;
        }
    }
    err_line = keep_line;
    err_col = keep_col;
    err_ls = keep_ls;
    if made == 1 {
        // the first token was read before its instance existed: read it again
        cur_pos = s;
        cur_line = line;
        cur_line_start = ls;
        next();
    }
}

// the lexer found the identifier tok_text: is it `Name<args>` of an instance that exists?
// then the token becomes the name of the instance and the text up to the > is consumed
void gen_use() {
    if tpl_count == 0 { return; }
    i64 ti = gen_find_tpl(tok_text);
    if ti < 0 { return; }
    char^ b = src_bufs + cur_base;
    i64 nx = gen_blanks(b, cur_pos, cur_len);
    if nx >= cur_len || b[nx] != '<' { return; }
    char args[256];
    char key[256];
    i64 ae = gen_args(b, nx, cur_len, @args);
    if ae < 0 { return; }
    key[0] = 0;
    append_text(@key, tok_text);
    append_text(@key, "<");
    append_text(@key, @args);
    append_text(@key, ">");
    i64 f = gen_find_ins(@key);
    if f < 0 { return; }
    while cur_pos < ae { adv(); }
    str_copy(tok_text, ins_name + f * 64, 256);
}

// ---------------------------------------------------------------- lambdas
//   (int a, int b) -> int { return a + b; }       a function without a name, written where it is used
// It cannot use the variables around it (it is an ordinary function that gets the name __lambda_N).
// The text of the function is kept and compiled as soon as the item that contains it is done; the
// expression itself is the address of the function (a function pointer).


// is the "(" (the current token) the start of a lambda? Looks at the text after it: a type and then a name,
// or ")" and "->"
bool lambda_ahead() {
    char^ b = src_bufs + cur_base;
    i64 n = cur_len;
    i64 i = gen_blanks(b, cur_pos, n);
    if i < n && b[i] == ')' {
        i = gen_blanks(b, i + 1, n);
        return i + 1 < n && b[i] == '-' && b[i + 1] == '>';
    }
    char word[64];
    i64 e = gen_word(b, i, n, @word);
    if e == i { return false; }
    bool is_ty = str_eq(@word, "int") || str_eq(@word, "char") || str_eq(@word, "bool") || str_eq(@word, "i8") || str_eq(@word, "i16") || str_eq(@word, "u16") || str_eq(@word, "i32");
    if str_eq(@word, "u8") || str_eq(@word, "u32") || str_eq(@word, "u64") || str_eq(@word, "float") || str_eq(@word, "flt") || str_eq(@word, "double") { is_ty = true; }
    if str_eq(@word, "f32") || str_eq(@word, "f64") || str_eq(@word, "String") { is_ty = true; }
    if find_struct(@word) >= 0 || find_enum(@word) >= 0 { is_ty = true; }
    if !is_ty { return false; }
    i = gen_blanks(b, e, n);
    while i < n && b[i] == '^' { i = gen_blanks(b, i + 1, n); }
    if i + 1 < n && b[i] == '[' && b[i + 1] == ']' { i = gen_blanks(b, i + 2, n); }
    return i < n && is_letter(b[i]);
}

i64^ lam_ptmp;

// the common end of a lambda: the raw text of the return type [r_start, r_end), of the parameters [p_start, p_end)
// and of the body [b_start, b_end) become a function; the expression is its address
void lam_finish(i64 r_tid, i64 pn, i64 r_start, i64 r_end, i64 p_start, i64 p_end, i64 b_start, i64 b_end, i64 line) {
    char^ b = src_bufs + cur_base;
    char name[64];
    str_copy(@name, "__lambda_", 64);
    append_int(@name, lam_seq);
    lam_seq += 1;
    i64 o = lam_used;
    i64 x = r_start;
    while x < r_end {
        lam_buf[o] = b[x];
        o += 1;
        x += 1;
    }
    lam_buf[o] = ' ';
    o += 1;
    x = 0;
    while name[x] != 0 {
        lam_buf[o] = name[x];
        o += 1;
        x += 1;
    }
    lam_buf[o] = '(';
    o += 1;
    x = p_start;
    while x < p_end {
        lam_buf[o] = b[x];
        o += 1;
        x += 1;
    }
    lam_buf[o] = ')';
    lam_buf[o + 1] = ' ';
    o += 2;
    x = b_start;
    while x < b_end {
        lam_buf[o] = b[x];
        o += 1;
        x += 1;
        if o >= 262000 { die("the lambdas are too large"); }
    }
    lam_buf[o] = 10;
    o += 1;
    lam_off[lam_count] = lam_used;
    lam_len[lam_count] = o - lam_used;
    lam_line[lam_count] = line;
    str_copy(lam_file + lam_count * 128, err_file, 128);
    lam_used = o;
    lam_count += 1;
    // the lexer goes on after the body
    while cur_pos < b_end && cur_pos < cur_len { adv(); }
    next();
    i64 k = 0;
    while k < pn {
        sg_tmp[k] = lam_ptmp[k];
        k += 1;
    }
    i64 sg = sig_intern(r_tid, pn);
    note_call(@name);
    emit_str("adr x0, ");
    emit_line(@name);
    ex_w = 8;
    ex_ty = 0 - sg - 1;
    rv_valid = 0;
    last_call_owning = 0;
}

// the parameters of a lambda: the token after "(" is current; leaves ")" as the current token
i64 lam_params() {
    i64 pn = 0;
    if !tok_is(")") {
        while true {
            parse_type();
            i64 pt = ty_tid;
            if ty_ptr != 0 { pt = 0; }
            if ty_void == 1 && ty_ptr == 0 { die_help("a parameter type cannot be void", "void is only for functions that give no value; use int, double, ... for a parameter"); }
            if tok_kind != T_IDENT { die_help("a parameter name was expected", "write the type and then the name: int count (the words in and out are reserved for register blocks: do not use them as names)"); }
            if pn >= 8 { die("a lambda has at most 8 parameters"); }
            lam_ptmp[pn] = pt;
            pn += 1;
            next();
            if tok_is(",") {
                next();
            } else {
                break;
            }
        }
    }
    if !tok_is(")") { die(") expected"); }
    return pn;
}

// the older form  (int a) -> int { ... }  : still accepted, with a warning
void gen_lambda() {
    if err_base != cur_base { die("a lambda cannot be written inside a #define"); }
    if lam_count >= 500 * tbl_mult { die("too many lambdas in one program"); }
    if lam_warned == 0 {
        lam_warned = 1;
        warn("write a lambda like a function: int(int a, int b) { return a + b; } (the form with -> will be removed)", "deprecated");
    }
    char^ b = src_bufs + cur_base;
    i64 p_start = cur_pos;               // just after the "("
    i64 line = err_line;
    next();
    i64 pn = lam_params();
    i64 p_end = err_ls + err_col - 1;
    next();
    if !tok_is("->") { die("-> expected: (parameters) -> type { body }"); }
    i64 r_start = cur_pos;
    next();
    parse_type();
    i64 r_tid = ty_tid;
    if ty_ptr != 0 { r_tid = 0; }
    if ty_void == 1 && ty_ptr == 0 { r_tid = 98; }
    if !tok_is("{") { die("{ expected: the body of the lambda"); }
    i64 r_end = err_ls + err_col - 1;
    i64 b_end = gen_item_end(b, r_end, cur_len);
    lam_finish(r_tid, pn, r_start, r_end, p_start, p_end, r_end, b_end, line);
}

// the current token is fn / fnv and a name and a ( follow: `fnv name(...)` in a struct (a field called fn is not a function)
bool lambda_fn_ahead_name() {
    char^ fb = src_bufs + cur_base;
    i64 i = gen_blanks(fb, cur_pos, cur_len);
    if i >= cur_len || !is_letter(fb[i]) { return false; }
    while i < cur_len && (is_alnum(fb[i]) || fb[i] == '_') { i += 1; }
    i = gen_blanks(fb, i, cur_len);
    return i < cur_len && fb[i] == '(';
}

// is the current token a type that is followed by "(" : the start of  int(int a, int b) { ... } ?
bool lambda_fn_ahead() {
    if tok_kind == T_IDENT && (tok_is("fn") || tok_is("fnv") || tok_is("fnf") || tok_is("fnd")) {
        // Jex (docs/syntax-design.md 111): fn(int a, int b) { return a + b; } and fnv(...) { ... }; but a variable or a function that is called fn is a call
        if find_local(tok_text) >= 0 || find_global(tok_text) >= 0 || find_func(tok_text) >= 0 { return false; }
        char^ fb = src_bufs + cur_base;
        i64 fi = gen_blanks(fb, cur_pos, cur_len);
        return fi < cur_len && fb[fi] == '(';
    }
    if !at_type() { return false; }
    char^ b = src_bufs + cur_base;
    i64 n = cur_len;
    i64 i = gen_blanks(b, cur_pos, n);
    while i < n && b[i] == '^' { i = gen_blanks(b, i + 1, n); }
    return i < n && b[i] == '(';
}

// a lambda written like a function without a name:  int(int a, int b) { return a + b; }
void gen_lambda_fn() {
    if err_base != cur_base { die("a lambda cannot be written inside a #define"); }
    if lam_count >= 500 * tbl_mult { die("too many lambdas in one program"); }
    char^ b = src_bufs + cur_base;
    i64 r_start = err_ls + err_col - 1;
    i64 line = err_line;
    i64 sv_fn = parse_fn_type_ok;
    parse_fn_type_ok = 0;                // the "(" after the type starts the parameters, not a function pointer type
    if tok_is("fn") { str_copy(tok_text, "i32", 8); } else if tok_is("fnv") { str_copy(tok_text, "void", 8); } else if tok_is("fnf") { str_copy(tok_text, "float", 8); } else if tok_is("fnd") { str_copy(tok_text, "double", 8); }
    parse_type();
    parse_fn_type_ok = sv_fn;
    i64 r_tid = ty_tid;
    if ty_ptr != 0 { r_tid = 0; }
    if ty_void == 1 && ty_ptr == 0 { r_tid = 98; }
    i64 r_end = err_ls + err_col - 1;
    if !tok_is("(") { die("( expected: the parameters of the lambda"); }
    i64 p_start = cur_pos;
    next();
    i64 pn = lam_params();
    i64 p_end = err_ls + err_col - 1;
    next();
    if !tok_is("{") { die("{ expected: the body of the lambda"); }
    i64 b_start = err_ls + err_col - 1;
    i64 b_end = gen_item_end(b, b_start, cur_len);
    lam_finish(r_tid, pn, r_start, r_end, p_start, p_end, b_start, b_end, line);
}

// compile the lambdas that were written since the last call
void gen_lambdas() {
    while lam_done < lam_count {
        i64 i = lam_done;
        lam_done += 1;
        i64 d = lx_depth;
        gen_save(d);
        push_text(lam_buf + lam_off[i], lam_len[i], lam_file + i * 128, lam_line[i]);
        next();
        while tok_kind != T_EOF { parse_one_item(); }
        pop_file();
        gen_restore(d);
    }
}

// ------------------------------------------------- Name(args) : T worked out from the arguments
//   largest(3, 9)     swap(@x, @y)     first(names)
// The text of the arguments is read before they are compiled. An argument can be a number, a char, a text,
// true / false, a variable or @variable; the type of a variable is known from its declaration. T comes from a
// parameter written T, T^ or T[] (or T name[]); a whole number follows the variable beside it (else it is an
// int), a decimal number is a double. A type that does not fit is an error; so is a T that no parameter shows
// (write Name<T>(...)). Struct generics are always written with <>.

i64 ia_n;
i64^ ia_s;
i64^ ia_e;
i64^ ia_class;            // 0 a type (in ia_text), 1 a whole number, 2 a decimal number
char^ ia_text;          // 16 x 128
i64 tp_n;
i64^ tp_mode;             // 0 T  1 T^  2 T[]  3 T name[]  -1 something else
i64^ tp_q;                // which template parameter
char^ bd_text;          // 8 x 128: what each template parameter is bound to
i64^ bd_n;
i64^ bd_w;
i64^ bd_d;

bool gen_is_template(char^ name) {
    return gen_find_tpl(name) >= 0;
}

// the name of a type from a width code and a type id (false if it has none)
bool code_text(i64 code, i64 tid, char^ out) {
    out[0] = 0;
    if tid < 0 { return false; }
    if tid >= 3 && tid <= 66 {
        if tid - 3 >= ecount { return false; }
        str_copy(out, ename + (tid - 3) * 64, 64);
        return true;
    }
    if tid == 1 { str_copy(out, "bool", 8); return true; }
    if tid == 90 { str_copy(out, "float", 8); return true; }
    if tid == 91 { str_copy(out, "double", 8); return true; }
    if tid == 93 { str_copy(out, "u8", 8); return true; }
    if tid == 94 { str_copy(out, "u32", 8); return true; }
    if tid == 95 { str_copy(out, "u64", 8); return true; }
    if code == 1 { str_copy(out, "i8", 8); return true; }
    if code == 5 { str_copy(out, "i16", 8); return true; }
    if code == 14 { str_copy(out, "u16", 8); return true; }
    if code == 2 { str_copy(out, "char", 8); return true; }
    if code == 3 { str_copy(out, "bool", 8); return true; }
    if code == 4 { str_copy(out, "i32", 8); return true; }
    if code == 6 { str_copy(out, "float", 8); return true; }
    if code == 7 { str_copy(out, "double", 8); return true; }
    if code == 8 { str_copy(out, "int", 8); return true; }
    if code == 11 { str_copy(out, "u8", 8); return true; }
    if code == 12 { str_copy(out, "u32", 8); return true; }
    if code == 13 { str_copy(out, "u64", 8); return true; }
    if code >= 16 && code < 400 { str_copy(out, sname + (code - 16) * 64, 64); return true; }
    return false;
}

// what a pointer with this pointee code points at
bool pointee_text(i64 p, char^ out) {
    out[0] = 0;
    if p == 10 { return false; }
    if p >= 400 {
        if !pointee_text(p - 400, out) { return false; }
        append_text(out, "^");
        return true;
    }
    return code_text(p, pointee_tid(p), out);
}

// the type of the variable that lookup_var just found, as the text of a type
bool var_type_text(char^ out) {
    char tmp[128];
    out[0] = 0;
    if v_kind == 3 {
        i64 info = v_dyn;
        if is_str_dyn(info) { str_copy(out, "String", 128); return true; }
        if is_strarr_dyn(info) { str_copy(out, "String[]", 128); return true; }
        if dyn_ptr(info) != 0 {
            if !pointee_text(dyn_ptr(info), @tmp) { return false; }
            append_text(@tmp, "^");
        } else {
            if !code_text(dyn_code(info), dyn_tid(info), @tmp) { return false; }
        }
        str_copy(out, @tmp, 128);
        append_text(out, "[]");
        return true;
    }
    if v_kind == 1 {
        if !code_text(v_elem, v_tid, @tmp) { return false; }
        str_copy(out, @tmp, 128);
        append_text(out, "[]");
        return true;
    }
    if v_kind != 0 { return false; }
    if v_ptr != 0 {
        if !pointee_text(v_ptr, @tmp) { return false; }
        str_copy(out, @tmp, 128);
        append_text(out, "^");
        return true;
    }
    return code_text(v_elem, v_tid, out);
}

// argument number idx is b[s..e): a number, a char, a text, true/false, a variable or @variable?
bool classify_arg(char^ b, i64 s, i64 e, i64 idx) {
    char^ out = ia_text + idx * 128;
    out[0] = 0;
    ia_class[idx] = 0;
    s = gen_blanks(b, s, e);
    while e > s && is_space(b[e - 1]) { e -= 1; }
    if s >= e { return false; }
    i64 c = b[s];
    // an arithmetic expression: the type comes from its operands (the last operator outside brackets)
    i64 depth = 0;
    i64 opat = 0 - 1;
    i64 q = s;
    while q < e {
        i64 lj = gen_skip_lit(b, q, e);
        if lj != q { q = lj; continue; }
        i64 ch = b[q];
        if ch == '(' || ch == '[' { depth += 1; }
        else if ch == ')' || ch == ']' { depth -= 1; }
        else if depth == 0 && q > s && (ch == '+' || ch == '-' || ch == '*' || ch == '/' || ch == '%') {
            i64 pv = q - 1;
            while pv > s && is_space(b[pv]) { pv -= 1; }
            i64 pc = b[pv];
            bool expo = (pc == 'e' || pc == 'E') && pv > s && is_digit(b[pv - 1]) && is_digit(b[s]);
            if !expo && pc != '+' && pc != '-' && pc != '*' && pc != '/' && pc != '%' && pc != '(' { opat = q; }
        }
        q += 1;
    }
    if opat > s {
        if !classify_arg(b, s, opat, idx) { return false; }
        if ia_class[idx] == 0 { return true; }
        i64 lc = ia_class[idx];
        if !classify_arg(b, opat + 1, e, idx) { return false; }
        if ia_class[idx] != 0 { if lc > ia_class[idx] { ia_class[idx] = lc; } }
        return true;
    }
    if is_letter(c) && b[e - 1] == ')' {
        // a call of a generic function: its type is the type of its first argument
        char cw[64];
        i64 cwe = gen_word(b, s, e, @cw);
        i64 cn = gen_blanks(b, cwe, e);
        if cn < e && b[cn] == '(' && gen_find_tpl(@cw) >= 0 {
            i64 ae = cn + 1;
            i64 d2 = 0;
            while ae < e - 1 {
                i64 lj2 = gen_skip_lit(b, ae, e);
                if lj2 != ae { ae = lj2; continue; }
                if b[ae] == '(' || b[ae] == '[' { d2 += 1; }
                else if b[ae] == ')' || b[ae] == ']' { d2 -= 1; }
                else if b[ae] == ',' && d2 == 0 { break; }
                ae += 1;
            }
            return classify_arg(b, cn + 1, ae, idx);
        }
    }
    if c == '(' && b[e - 1] == ')' && gen_skip_lit(b, s, e) == s {
        return classify_arg(b, s + 1, e - 1, idx);
    }
    if is_digit(c) || (c == '-' && s + 1 < e && is_digit(b[s + 1])) {
        i64 k = s;
        if c == '-' { k += 1; }
        i64 dec = 0;
        if b[k] == '0' && k + 1 < e && (b[k + 1] == 'x' || b[k + 1] == 'X' || b[k + 1] == 'b' || b[k + 1] == 'B') {
            k += 2;
            while k < e && is_alnum(b[k]) { k += 1; }
        } else {
            while k < e && is_digit(b[k]) { k += 1; }
            if k < e && b[k] == '.' {
                dec = 1;
                k += 1;
                while k < e && is_digit(b[k]) { k += 1; }
            }
            if k < e && (b[k] == 'e' || b[k] == 'E') {
                dec = 1;
                k += 1;
                if k < e && (b[k] == '-' || b[k] == '+') { k += 1; }
                while k < e && is_digit(b[k]) { k += 1; }
            }
        }
        if k != e { return false; }
        ia_class[idx] = 1 + dec;
        return true;
    }
    if c == '"' {
        if gen_skip_lit(b, s, e) != e { return false; }
        str_copy(out, "char^", 128);
        return true;
    }
    if c == 39 {
        if gen_skip_lit(b, s, e) != e { return false; }
        str_copy(out, "char", 128);
        return true;
    }
    i64 at = 0;
    if c == '@' {
        at = 1;
        s = gen_blanks(b, s + 1, e);
    }
    char word[64];
    i64 we = gen_word(b, s, e, @word);
    if we == s || we != e || !is_letter(b[s]) { return false; }
    if at == 0 && (str_eq(@word, "true") || str_eq(@word, "false")) {
        str_copy(out, "bool", 128);
        return true;
    }
    if !lookup_var(@word) { return false; }
    if !var_type_text(out) { return false; }
    if at == 1 {
        i64 ol = str_len(out);
        if ol > 2 && out[ol - 1] == ']' && out[ol - 2] == '[' {
            out[ol - 2] = 0;                 // @array points at its first element
        }
        append_text(out, "^");
    }
    return true;
}

// the types of the parameters of template ti (how each one uses a template parameter)
void template_params(i64 ti) {
    char^ t = tpl_text + tpl_off[ti];
    i64 n = tpl_len[ti];
    char skip[256];
    char tmp[256];
    char word[64];
    tp_n = 0;
    i64 i = 0;
    i64 pos = 0 - 1;
    while i < n {
        i64 j = gen_skip_lit(t, i, n);
        if j != i {
            i = j;
        } else if is_letter(t[i]) {
            i64 k = gen_word(t, i, n, @word);
            i64 nx = gen_blanks(t, k, n);
            if str_eq(@word, tpl_name + ti * 64) && nx < n && t[nx] == '<' {
                pos = nx;
                break;
            }
            i = k;
        } else {
            i += 1;
        }
    }
    if pos < 0 { return; }
    i64 e = gen_args(t, pos, n, @skip);
    if e < 0 { return; }
    e = gen_blanks(t, e, n);
    if e >= n || t[e] != '(' { return; }
    e += 1;
    i64 ps = e;
    i64 depth = 0;
    while e < n {
        i64 c = t[e];
        i64 j = gen_skip_lit(t, e, n);
        if j != e {
            e = j;
        } else {
            bool last = false;
            if c == '(' || c == '[' { depth += 1; }
            if (c == ')' || c == ']') && depth > 0 { depth -= 1; } else if c == ')' { last = true; }
            if c == ',' && depth == 0 { last = true; }
            if last {
                // the parameter is t[ps..e)
                i64 pe = e;
                while pe > ps && is_space(t[pe - 1]) { pe -= 1; }
                i64 ws = ps;
                while ws < pe && is_space(t[ws]) { ws += 1; }
                if ws >= pe {
                    if c == ')' { return; }       // no parameters
                    ps = e + 1;
                    e += 1;
                    continue;
                }
                i64 arr = 0;
                if pe > ps && t[pe - 1] == ']' {
                    arr = 1;
                    while pe > ps && t[pe - 1] != '[' { pe -= 1; }
                    pe -= 1;
                    while pe > ps && is_space(t[pe - 1]) { pe -= 1; }
                }
                i64 nb = pe;
                while nb > ps && is_alnum(t[nb - 1]) { nb -= 1; }
                // the type is t[ps..nb) without blanks
                i64 tn = 0;
                i64 x = ps;
                while x < nb && tn < 250 {
                    if !is_space(t[x]) { tmp[tn] = t[x]; tn += 1; }
                    x += 1;
                }
                tmp[tn] = 0;
                if tp_n < 16 {
                    tp_mode[tp_n] = 0 - 1;
                    tp_q[tp_n] = 0;
                    i64 q = 0;
                    while q < tpl_np[ti] {
                        char^ pn = tpl_par + (ti * 8 + q) * 64;
                        i64 pl = str_len(pn);
                        i64 m = 0 - 1;
                        if str_eq(@tmp, pn) {
                            m = 0;
                            if arr == 1 { m = 3; }
                        } else if tn == pl + 1 && tmp[pl] == '^' && str_eq_n(@tmp, pn, pl) {
                            m = 1;
                        } else if tn == pl + 2 && tmp[pl] == '[' && tmp[pl + 1] == ']' && str_eq_n(@tmp, pn, pl) {
                            m = 2;
                        }
                        if m >= 0 {
                            tp_mode[tp_n] = m;
                            tp_q[tp_n] = q;
                        }
                        q += 1;
                    }
                    tp_n += 1;
                }
                if c == ')' { return; }
                ps = e + 1;
            }
            e += 1;
        }
    }
}

bool str_eq_n(char^ a, char^ b, i64 n) {
    i64 i = 0;
    while i < n {
        if a[i] != b[i] { return false; }
        i += 1;
    }
    return true;
}

bool is_integer_type(char^ t) {
    return str_eq(t, "int") || str_eq(t, "i8") || str_eq(t, "i16") || str_eq(t, "u16") || str_eq(t, "i32") || str_eq(t, "u8") || str_eq(t, "u32") || str_eq(t, "u64");
}

void bind_param(i64 ti, i64 q, char^ text) {
    char^ cur = bd_text + q * 128;
    if bd_n[q] == 0 {
        str_copy(cur, text, 128);
        bd_n[q] = 1;
        return;
    }
    if str_eq(cur, text) { return; }
    char m[300];
    str_copy(@m, "cannot work out ", 300);
    append_text(@m, tpl_par + (ti * 8 + q) * 64);
    append_text(@m, ": it is both ");
    append_text(@m, cur);
    append_text(@m, " and ");
    append_text(@m, text);
    append_text(@m, " (cast one of them, or write the type: ");
    append_text(@m, tpl_name + ti * 64);
    append_text(@m, "<...>(...))");
    die(@m);
}

// Name(args): the instance is entered and queued; id_name becomes its name. The current token is "(".
// spawn f(a, b): the function f runs on its own thread; the value is a Task<R> (R = what f returns) that `await` waits for.
// Made by the text: `spawn2<R>((void^)f, a, b)` of the library tasks, written in front of the arguments that stand in the source.
void gen_spawn() {
    next();                                  // the name of the function
    if tok_kind != T_IDENT { die_help("spawn: the name of a function was expected", "write  spawn name(arguments)"); }
    char sp_name[64];
    str_copy(@sp_name, tok_text, 64);
    i64 fi = find_func(@sp_name);
    if fi < 0 { die_help("spawn: this is not a function that is known here", "write  spawn name(arguments)  with a function that is declared before"); }
    if find_struct("TaskCell") < 0 { die("spawn: the library tasks (Library/tasks.j) is not here: the folder Library must be next to the compiler"); }
    i64 np = fnpar[fi];
    if np > 6 { die("spawn: a function with more than 6 parameters cannot be spawned yet (6 at most)"); }
    i64 k = 0;
    while k < np {
        i64 pt = fptid[fi * 8 + k];
        if pt == 90 || pt == 99 || pt == 80 || pt >= 100 { die("spawn: a parameter of this function is a float, a String, an array or a struct: only whole numbers, bool, char, pointers and double can be passed to a task for now (a double is passed by its bits)"); }
        k += 1;
    }
    if fretstr[fi] != 0 || fretdyn[fi] != 0 || fret[fi] >= 100 && fvoid[fi] == 0 { die("spawn: a function that returns a String, an array or a struct cannot be spawned yet"); }
    char m[1000];
    char rt[128];
    if fvoid[fi] == 1 { str_copy(@rt, "i32", 128); }
    else if frettxt[fi * 64] != 0 { str_copy(@rt, frettxt + fi * 64, 128); }
    else { str_copy(@rt, "i64", 128); }
    char gn[16];
    str_copy(@gn, "spawn", 16);
    if spawn_wait == 1 { str_copy(@gn, "spawnw", 16); spawn_wait = 0; }    // await spawn f(x): the library function that waits and gives the result
    char dg[4];
    dg[0] = '0' + np;
    dg[1] = 0;
    append_text(@gn, @dg);
    i64 sti = gen_find_tpl(@gn);
    if sti < 0 { die_help("spawn: this Library/tasks.j is too old", "the folder Library must be the one of this compiler"); }
    gen_full_names(@rt);                              // the same spelling of the type as in a declaration (i64 and int are one type here)
    i64 sins = gen_register(sti, @rt);               // the instance spawnN<R>, compiled after this item like a call without <...>
    str_copy(@m, ins_name + sins * 64, 1000);
    append_text(@m, "((void^)");
    append_text(@m, @sp_name);
    if np > 0 { append_text(@m, ","); }
    next();                                  // the ( of the arguments
    if !tok_is("(") { die_help("spawn: ( expected after the name of the function", "write  spawn name(arguments)"); }
    // the text of the arguments is read from the source up to the matching ) (a generic call is worked out from the text of one piece)
    char^ sb = src_bufs + cur_base;
    i64 q = cur_pos;
    i64 dp = 0;
    while q < cur_len {
        i64 jq = gen_skip_lit(sb, q, cur_len);
        if jq != q {
            q = jq;
        } else {
            i64 ch = sb[q];
            if ch == '(' || ch == '[' || ch == '{' { dp += 1; }
            if ch == ')' || ch == ']' || ch == '}' {
                if dp == 0 { break; }
                dp -= 1;
            }
            q += 1;
        }
    }
    if q >= cur_len { die("spawn: ) expected at the end of the arguments"); }
    // the arguments one by one (cut at the commas of the top level); the argument of a double parameter is passed by its bits: Math::to_bits(arg)
    i64 an = str_len(@m);
    i64 argno = 0;
    i64 as0 = cur_pos;
    i64 dp2 = 0;
    i64 w = cur_pos;
    i64 be = cur_pos;
    while be < q && (sb[be] == ' ' || sb[be] == 9 || sb[be] == 10 || sb[be] == 13) { be += 1; }
    if be == q { w = q + 1; }                  // spawn f(): no arguments, not one empty argument
    while w <= q {
        bool cut = false;
        if w == q { cut = true; }
        else {
            i64 jw = gen_skip_lit(sb, w, q);
            if jw != w { w = jw; continue; }
            i64 c2 = sb[w];
            if c2 == '(' || c2 == '[' || c2 == '{' { dp2 += 1; }
            if c2 == ')' || c2 == ']' || c2 == '}' { dp2 -= 1; }
            if c2 == ',' && dp2 == 0 { cut = true; }
        }
        if cut {
            bool dbl = argno < np && fptid[fi * 8 + argno] == 91;
            if an + (w - as0) + 40 >= 990 { die("spawn: the arguments are too long (about 900 characters at most): put them in variables first"); }
            if argno > 0 { m[an] = ','; an += 1; }
            if dbl { m[an] = 'M'; m[an + 1] = 'a'; m[an + 2] = 't'; m[an + 3] = 'h'; m[an + 4] = ':'; m[an + 5] = ':'; m[an + 6] = 't'; m[an + 7] = 'o'; m[an + 8] = '_'; m[an + 9] = 'b'; m[an + 10] = 'i'; m[an + 11] = 't'; m[an + 12] = 's'; m[an + 13] = '('; an += 14; }
            i64 z = as0;
            while z < w {
                char cc = sb[z];
                if cc == 10 { cc = 32; }
                m[an] = cc;
                an += 1;
                z += 1;
            }
            if dbl { m[an] = ')'; an += 1; }
            argno += 1;
            as0 = w + 1;
        }
        w += 1;
    }
    if argno != np { die("spawn: the number of arguments is not the number of parameters of the function"); }
    m[an] = ')';
    m[an + 1] = 0;
    cur_pos = q + 1;
    push_macro(@m);
    next();
    parse_unary_core();
}

// chan<T> name(n);  ->  Chan<T> name = Chan<T>::make(n);  (spec 130.4; the library tasks has Chan<T>). Written as text in front of the rest of the source.
void gen_chan_decl() {
    char^ b = src_bufs + cur_base;
    i64 n = cur_len;
    i64 q = gen_blanks(b, cur_pos, n);
    char args[256];
    i64 ae = gen_args(b, q, n, @args);
    if ae < 0 { die_help("chan: the type of the values was expected", "write  chan<int> name(capacity);"); }
    i64 tti = gen_find_tpl("Chan");
    if tti < 0 { die("chan: the library tasks (Library/tasks.j) is not here: the folder Library must be next to the compiler"); }
    i64 a = gen_blanks(b, ae, n);
    char name[64];
    i64 ne = gen_word(b, a, n, @name);
    if ne == a { die_help("chan: the name of the channel was expected", "write  chan<int> name(capacity);"); }
    i64 p = gen_blanks(b, ne, n);
    if p >= n || b[p] != '(' { die_help("chan: ( and the capacity were expected after the name", "write  chan<int> name(capacity);"); }
    i64 st = p + 1;
    i64 dp = 0;
    p += 1;
    while p < n {
        i64 jq = gen_skip_lit(b, p, n);
        if jq != p { p = jq; }
        else {
            i64 ch = b[p];
            if ch == '(' || ch == '[' || ch == '{' { dp += 1; }
            if ch == ')' || ch == ']' || ch == '}' { if dp == 0 { break; } dp -= 1; }
            p += 1;
        }
    }
    if p >= n { die("chan: ) expected after the capacity"); }
    i64 en = p;
    i64 sc = gen_blanks(b, p + 1, n);
    if sc >= n || b[sc] != ';' { die("chan: ; expected after the declaration"); }
    gen_full_names(@args);
    i64 ins = gen_register(tti, @args);               // made before the item by gen_item (it knows the word chan); here only its name
    char m[300];
    str_copy(@m, ins_name + ins * 64, 300);
    append_text(@m, " ");
    append_text(@m, @name);
    append_text(@m, " = ");
    append_text(@m, ins_name + ins * 64);
    append_text(@m, "::make(");
    i64 ml = str_len(@m);
    if ml + (en - st) + 4 >= 290 { die("chan: the capacity is too long (about 200 characters at most)"); }
    i64 z = 0;
    while st + z < en {
        char cc = b[st + z];
        if cc == 10 { cc = 32; }
        m[ml + z] = cc;
        z += 1;
    }
    m[ml + z] = ')';
    m[ml + z + 1] = ';';
    m[ml + z + 2] = 0;
    cur_pos = sc + 1;
    push_macro(@m);
    next();
}

void gen_infer_call() {
    i64 ti = gen_find_tpl(id_name);
    if err_base != cur_base { die("a call of a generic without <...> cannot be inside a #define"); }
    char^ b = src_bufs + cur_base;
    i64 n = cur_len;
    // the arguments: b[i..) up to the matching )
    ia_n = 0;
    i64 i = gen_blanks(b, cur_pos, n);
    if i < n && b[i] != ')' {
        i64 depth = 0;
        i64 s = i;
        while i < n {
            i64 j = gen_skip_lit(b, i, n);
            if j != i {
                i = j;
            } else {
                i64 c = b[i];
                if c == '(' || c == '[' || c == '{' { depth += 1; }
                bool end = false;
                if (c == ')' || c == ']' || c == '}') {
                    if depth == 0 { end = true; } else { depth -= 1; }
                }
                if c == ',' && depth == 0 { end = true; }
                if end {
                    if ia_n >= 16 { die("too many arguments"); }
                    ia_s[ia_n] = s;
                    ia_e[ia_n] = i;
                    ia_n += 1;
                    if c == ')' { break; }
                    s = i + 1;
                }
                i += 1;
            }
        }
    }
    template_params(ti);
    char^ name = tpl_name + ti * 64;
    if ia_n != tp_n { die_name("wrong number of arguments for the generic", name); }
    i64 q = 0;
    while q < 8 {
        bd_n[q] = 0;
        bd_w[q] = 0;
        bd_d[q] = 0;
        q += 1;
    }
    i64 a = 0;
    while a < ia_n {
        if tp_mode[a] >= 0 && !classify_arg(b, ia_s[a], ia_e[a], a) {
            char m[300];
            str_copy(@m, "cannot work out the types of the arguments of ", 300);
            append_text(@m, name);
            append_text(@m, ": write them, ");
            append_text(@m, name);
            append_text(@m, "<type>(...)");
            die(@m);
        }
        i64 mode = tp_mode[a];
        i64 pq = tp_q[a];
        if mode >= 0 {
            char^ at = ia_text + a * 128;
            if ia_class[a] == 1 && mode == 0 {
                bd_w[pq] = 1;
            } else if ia_class[a] == 2 && mode == 0 {
                bd_d[pq] = 1;
            } else if ia_class[a] != 0 {
                die_name("this argument needs a pointer or an array: write the type", name);
            } else if mode == 0 {
                bind_param(ti, pq, at);
            } else {
                char tt[128];
                str_copy(@tt, at, 128);
                i64 tl = str_len(@tt);
                if mode == 1 {
                    if tl < 2 || tt[tl - 1] != '^' { die_name("this argument must be a pointer", name); }
                    tt[tl - 1] = 0;
                } else {
                    if tl < 3 || tt[tl - 1] != ']' || tt[tl - 2] != '[' { die_name("this argument must be an array", name); }
                    tt[tl - 2] = 0;
                }
                bind_param(ti, pq, @tt);
            }
        }
        a += 1;
    }
    char args[256];
    args[0] = 0;
    q = 0;
    while q < tpl_np[ti] {
        char^ pn = tpl_par + (ti * 8 + q) * 64;
        if bd_n[q] == 1 {
            char^ bt = bd_text + q * 128;
            if bd_d[q] == 1 && !(str_eq(bt, "float") || str_eq(bt, "double")) { die_name("a decimal number does not fit this type (write 2.0 only for float / double)", name); }
            if bd_w[q] == 1 && !is_integer_type(bt) { die_name("a whole number does not fit this type (write 2.0 for float / double)", name); }
        } else if bd_w[q] == 1 && bd_d[q] == 1 {
            die_name("cannot work out the type: a whole number and a decimal number (write the type)", name);
        } else if bd_d[q] == 1 {
            str_copy(bd_text + q * 128, "double", 128);
            bd_n[q] = 1;
        } else if bd_w[q] == 1 {
            str_copy(bd_text + q * 128, "int", 128);
            bd_n[q] = 1;
        } else {
            char m[300];
            str_copy(@m, "cannot work out ", 300);
            append_text(@m, pn);
            append_text(@m, " from the arguments: write ");
            append_text(@m, name);
            append_text(@m, "<type>(...)");
            die(@m);
        }
        if q > 0 { append_text(@args, ","); }
        append_text(@args, bd_text + q * 128);
        q += 1;
    }
    i64 ins = gen_register(ti, @args);
    str_copy(id_name, ins_name + ins * 64, 256);
}

// ------------------------------------------------------------- data enums
//   enum class Shape { Circle(double r), Rect(double w, double h), Empty;  methods... };
// is rewritten as the text of
//   struct Shape { int __tag; double Circle_r; double Rect_w; double Rect_h;
//                  static Shape Circle(double r) { Shape s; s.__tag = 0; s.Circle_r = r; return s; } ...  methods }
// so a value is a struct (copy, pass, return, fields of other structs, arrays all work); `switch` knows the tags.

void de_put(i64 c) {
    if de_len >= 262000 { die("the enum is too large"); }
    de_buf[de_len] = c;
    de_len += 1;
}

void de_str(char^ t) {
    i64 i = 0;
    while t[i] != 0 {
        de_put(t[i]);
        i += 1;
    }
}

void de_range(char^ b, i64 s, i64 e) {
    while s < e {
        de_put(b[s]);
        s += 1;
    }
}

i64 dv_find(char^ name) {
    i64 i = 0;
    while i < dv_count {
        if str_eq(dv_name + i * 64, name) { return i; }
        i += 1;
    }
    return 0 - 1;
}

// the variant `name` of data enum d: its global index, or -1
i64 dv_variant(i64 d, char^ name) {
    i64 v = 0;
    while v < dv_nvar[d] {
        if str_eq(dvv_name + (dv_first[d] + v) * 64, name) { return dv_first[d] + v; }
        v += 1;
    }
    return 0 - 1;
}

// b[s..e) split at the commas that are not inside ( ) [ ] < >: the start and end of piece k, or false
bool de_piece(char^ b, i64 s, i64 e, i64 k, i64^ ps, i64^ pe) {
    i64 depth = 0;
    i64 cur = 0;
    i64 start = s;
    i64 i = s;
    while i <= e {
        i64 c = 0;
        if i < e { c = b[i]; }
        if i < e {
            i64 j = gen_skip_lit(b, i, e);
            if j != i {
                i = j;
                continue;
            }
        }
        if c == '(' || c == '[' || c == '<' { depth += 1; }
        if c == ')' || c == ']' || c == '>' { depth -= 1; }
        if i == e || (c == ',' && depth == 0) {
            if cur == k {
                ps[0] = start;
                pe[0] = i;
                return true;
            }
            cur += 1;
            start = i + 1;
        }
        i += 1;
    }
    return false;
}

// the item at b[s] is `enum class Name { ... }`: with a member that has parameters it is a data enum: the struct text is
// compiled here and the end of the item is returned; else -1
i64 gen_data_enum(char^ b, i64 s, i64 n, i64 line) {
    char word[64];
    char en_name[64];
    i64 i = gen_word(b, s, n, @word);
    i = gen_blanks(b, i, n);
    i64 w = gen_word(b, i, n, @word);
    if !str_eq(@word, "class") { return 0 - 1; }
    i = gen_blanks(b, w, n);
    w = gen_word(b, i, n, @en_name);
    if w == i { return 0 - 1; }
    i = gen_blanks(b, w, n);
    if i >= n || b[i] != '{' { return 0 - 1; }
    i64 body = i + 1;
    i64 end = gen_item_end(b, s, n);
    i64 close = end - 1;
    // the members: name, and the text between ( ) if there is one
    i64 m_n = 0;
    i64 m_ps[2048];
    i64 m_pe[2048];
    char m_name[131072];
    i64 any = 0;
    i64 has_eq = 0;
    i64 methods = close;
    i64 q = body;
    while q < close {
        q = gen_blanks(b, q, close);
        i64 sk = gen_skip_lit(b, q, close);
        if sk != q {
            q = sk;
            continue;
        }
        if q >= close { break; }
        if b[q] == ';' {
            methods = q + 1;
            break;
        }
        if !is_letter(b[q]) { die_help("an enum member name was expected", "write the names of the members: enum class Color { Red, Green }"); }
        if m_n >= 2048 { die("too many members in a data enum (2048 at most)"); }
        i64 we = gen_word(b, q, close, @m_name + m_n * 64);
        m_ps[m_n] = 0 - 1;
        m_pe[m_n] = 0 - 1;
        q = gen_blanks(b, we, close);
        if q < close && b[q] == '(' {
            i64 depth = 1;
            i64 r = q + 1;
            while r < close && depth > 0 {
                i64 sk2 = gen_skip_lit(b, r, close);
                if sk2 != r {
                    r = sk2;
                } else {
                    if b[r] == '(' { depth += 1; }
                    if b[r] == ')' { depth -= 1; }
                    r += 1;
                }
            }
            m_ps[m_n] = q + 1;
            m_pe[m_n] = r - 1;
            any = 1;
            q = gen_blanks(b, r, close);
        } else if q < close && b[q] == '=' {
            has_eq = 1;
            while q < close && b[q] != ',' && b[q] != ';' { q += 1; }
        }
        m_n += 1;
        if q < close && b[q] == ',' { q += 1; }
    }
    if any == 0 { return 0 - 1; }
    if has_eq == 1 { die("a member of a data enum cannot be given a number"); }
    // register
    if dv_count >= 64 { die("too many data enums"); }
    i64 d = dv_count;
    dv_count += 1;
    str_copy(dv_name + d * 64, @en_name, 64);
    dv_first[d] = dvv_count;
    dv_nvar[d] = m_n;
    i64 dvp_first_of_enum = dvp_count;
    // the struct
    de_len = 0;
    de_str("struct ");
    de_str(@en_name);
    de_str(" {\n    int __tag;\n");
    i64 v = 0;
    while v < m_n {
        i64 gv = dvv_count;
        if gv >= 1024 * tbl_mult { die("too many data enum members"); }
        dvv_count += 1;
        str_copy(dvv_name + gv * 64, @m_name + v * 64, 64);
        dvv_pfirst[gv] = dvp_count;
        dvv_nparam[gv] = 0;
        if m_ps[v] >= 0 {
            i64 k = 0;
            i64 ps = 0;
            i64 pe = 0;
            while de_piece(b, m_ps[v], m_pe[v], k, @ps, @pe) {
                // the piece is "TYPE NAME"
                ps = gen_blanks(b, ps, pe);
                while pe > ps && is_space(b[pe - 1]) { pe -= 1; }
                if pe <= ps {
                    k += 1;
                    continue;
                }
                i64 nb = pe;
                while nb > ps && is_alnum(b[nb - 1]) { nb -= 1; }
                if nb == pe || nb == ps { die("a parameter of an enum member is written: type name"); }
                if dvp_count >= 4096 * tbl_mult { die("too many enum parameters"); }
                i64 px = dvp_count;
                dvp_count += 1;
                dvv_nparam[gv] += 1;
                // the name the parameter was given, and the field that holds it
                i64 z = 0;
                while nb + z < pe && z < 62 {
                    dvp_pname[px * 64 + z] = b[nb + z];
                    z += 1;
                }
                dvp_pname[px * 64 + z] = 0;
                str_copy(dvp_field + px * 64, @m_name + v * 64, 64);
                append_text(dvp_field + px * 64, "_");
                append_text(dvp_field + px * 64, dvp_pname + px * 64);
                de_str("    ");
                de_range(b, ps, nb);
                de_str(dvp_field + px * 64);
                de_str(";\n");
                dvp_owns[px] = de_type_owns(b, ps, nb);
                dvp_isarr[px] = 0;
                i64 te = nb;
                while te > ps && is_space(b[te - 1]) { te -= 1; }
                if te - ps >= 2 && b[te - 1] == ']' && b[te - 2] == '[' { dvp_isarr[px] = 1; }
                k += 1;
            }
        }
        v += 1;
    }
    // one constructor per member
    v = 0;
    while v < m_n {
        i64 gv2 = dv_first[d] + v;
        de_str("    static ");
        de_str(@en_name);
        de_put(' ');
        de_str(@m_name + v * 64);
        de_put('(');
        if m_ps[v] >= 0 { de_range(b, m_ps[v], m_pe[v]); }
        de_str(") { ");
        de_str(@en_name);
        de_str(" __r; __r.__tag = ");
        append_int_to_de(v);
        de_put(';');
        i64 pk = 0;
        while pk < dvv_nparam[gv2] {
            i64 px2 = dvv_pfirst[gv2] + pk;
            de_str(" __r.");
            de_str(dvp_field + px2 * 64);
            de_str(" = ");
            de_str(dvp_pname + px2 * 64);
            if dvp_isarr[px2] == 1 { de_str(".clone()"); }       // the enum owns its own copy of an array
            de_put(';');
            pk += 1;
        }
        de_str(" return __r; }\n");
        v += 1;
    }
    // a member that holds something that frees itself (a String, an array, a struct with free(self)): the enum frees it
    i64 owns_any = 0;
    i64 pxx = dvp_first_of_enum;
    while pxx < dvp_count {
        if dvp_owns[pxx] == 1 { owns_any = 1; }
        pxx += 1;
    }
    if owns_any == 1 && !de_has_free(b, methods, close) {
        de_str("    void free(self) {\n");
        v = 0;
        while v < m_n {
            i64 gv3 = dv_first[d] + v;
            i64 pk3 = 0;
            while pk3 < dvv_nparam[gv3] {
                i64 px3 = dvv_pfirst[gv3] + pk3;
                if dvp_owns[px3] == 1 {
                    de_str("        if self.__tag == ");
                    append_int_to_de(v);
                    de_str(" { self.");
                    de_str(dvp_field + px3 * 64);
                    de_str(".free(); }\n");
                }
                pk3 += 1;
            }
            v += 1;
        }
        de_str("    }\n");
    }
    // the methods (written after a ;)
    if methods < close { de_range(b, methods, close); }
    de_str("\n}\n");
    de_put(0);
    de_len -= 1;
    i64 dd = lx_depth;
    gen_save(dd);
    push_text(de_buf, de_len, err_file, line);
    next();
    while tok_kind != T_EOF { parse_one_item(); }
    pop_file();
    gen_restore(dd);
    i64 tail = gen_blanks(b, end, n);
    if tail < n && b[tail] == ';' { end = tail + 1; }
    return end;
}

void append_int_to_de(i64 v) {
    char t[24];
    t[0] = 0;
    append_int(@t, v);
    de_str(@t);
}

// Shape::Empty without ( ): is it a member of data enum `enum_name` with no parameters? (sc_full is Enum__Member)
bool gen_bare_variant(char^ enum_name, char^ sc_full) {
    i64 d = dv_find(enum_name);
    if d < 0 { return false; }
    i64 hit = 0 - 1;
    i64 v = 0;
    while v < dv_nvar[d] {
        char full[160];
        str_copy(@full, enum_name, 64);
        append_text(@full, "__");
        append_text(@full, dvv_name + (dv_first[d] + v) * 64);
        if str_eq(@full, sc_full) { hit = dv_first[d] + v; }
        v += 1;
    }
    if hit < 0 { return false; }
    return dvv_nparam[hit] == 0;
}

// accessors for jc_stmt (it is read before this file, so it cannot name these tables)
i64 dv_count_of() { return dv_count; }
i64 dv_nvar_of(i64 d) { return dv_nvar[d]; }
char^ dv_name_of(i64 d) { return dv_name + d * 64; }
i64 dv_first_of(i64 d) { return dv_first[d]; }
char^ dv_vname(i64 g) { return dvv_name + g * 64; }
i64 dv_nparam_of(i64 g) { return dvv_nparam[g]; }
char^ dv_pfield(i64 g, i64 k) { return dvp_field + (dvv_pfirst[g] + k) * 64; }

// a case label of a switch on data enum d is written with the name of the enum, or (a generic enum) the name without its types
bool dv_label_ok(i64 d, char^ text) {
    char^ nm = dv_name + d * 64;
    if str_eq(nm, text) { return true; }
    i64 i = 0;
    while text[i] != 0 && nm[i] == text[i] { i += 1; }
    return text[i] == 0 && nm[i] == '_' && nm[i + 1] == '_';
}

// does the type written in b[s..e) own memory (String, an array, a struct that has free(self))?
i64 de_type_owns(char^ b, i64 s, i64 e) {
    s = gen_blanks(b, s, e);
    while e > s && is_space(b[e - 1]) { e -= 1; }
    if e - s >= 2 && b[e - 1] == ']' && b[e - 2] == '[' { return 1; }
    char word[64];
    i64 w = gen_word(b, s, e, @word);
    if w != e { return 0; }                 // a pointer, a generic type, ...
    if str_eq(@word, "String") { return 1; }
    i64 sd = find_struct(@word);
    if sd >= 0 && struct_has_free(sd) { return 1; }
    return 0;
}

// does the text b[s..e) (the methods of an enum) define a method free?
bool de_has_free(char^ b, i64 s, i64 e) {
    i64 i = s;
    char word[64];
    while i < e {
        i64 j = gen_skip_lit(b, i, e);
        if j != i {
            i = j;
        } else if is_letter(b[i]) {
            i64 k = gen_word(b, i, e, @word);
            i64 nx = gen_blanks(b, k, e);
            if str_eq(@word, "free") && nx < e && b[nx] == '(' { return true; }
            i = k;
        } else {
            i += 1;
        }
    }
    return false;
}

// ------------------------------------------------------------- expr?
// The value is a Result<T,E> or an Option<T> (a data enum made from the generic enum of that name, see
// std/result.j) that comes from a call: if it is the Ok / Some member the value of the expression is its content;
// else the function returns at once with the Err / None (the error moves into the result of this function, which
// must return a Result with the same E / an Option). Everything the function owns is freed on the way.
void gen_try_op() {
    if ex_ty < 100 { die_help("? needs a Result or an Option in front of it", "J2K has no  a ? b : c  : write an if statement (or min / max / abs for a number); ? after a call passes on an error of a Result or an Option"); }
    i64 ssrc = ex_ty - 100;
    i64 dsrc = dv_find(sname + ssrc * 64);
    i64 family = 0;
    if dsrc >= 0 {
        if str_eq_n(dv_name + dsrc * 64, "Result__", 8) { family = 1; }
        if str_eq_n(dv_name + dsrc * 64, "Option__", 8) { family = 2; }
    }
    if family == 0 { die_help("? needs a Result or an Option in front of it", "J2K has no  a ? b : c  : write an if statement; ? after a call passes on an error of a Result or an Option"); }
    if last_call_struct == 0 { die("? is used on the result of a call (a variable that holds a Result is looked at with switch)"); }
    if cur_ret_tid < 100 { die("? can only be used in a function that returns a Result or an Option"); }
    i64 sdst = cur_ret_tid - 100;
    i64 ddst = dv_find(sname + sdst * 64);
    bool same = false;
    if ddst >= 0 {
        if family == 1 && str_eq_n(dv_name + ddst * 64, "Result__", 8) { same = true; }
        if family == 2 && str_eq_n(dv_name + ddst * 64, "Option__", 8) { same = true; }
    }
    if !same { die("? can only be used in a function that returns the same kind (a Result with ?, an Option with ?)"); }
    fn_returns = 1;
    i64 gok = dv_first[dsrc];             // member 0: Ok / Some
    i64 gbad = dv_first[dsrc] + 1;        // member 1: Err / None
    // the value is in a temporary; keep its address
    ty_tid = 0;
    add_local("..try", 0, 8, 8, 0);
    i64 slot = loff[lcount - 1];
    ins_mem("str", "x0", "x29", slot);
    i64 lok = new_label();
    emit_line("ldr x1, [x0, #0]");
    emit_line("cmp x1, 0");
    jump_if("eq", lok);
    // the error: it becomes the result of this function
    emit_line("add sp, x29, #0");
    ins_mem("ldr", "x3", "x29", cur_ret_off);
    emit_line("mov x1, 1");
    emit_line("str x1, [x3, #0]");
    if family == 1 {
        i64 fsrc = dv_find_field(ssrc, dv_pfield(gbad, 0));
        i64 fdst = dv_find_field(sdst, dv_pfield(dv_first[ddst] + 1, 0));
        if fsrc < 0 || fdst < 0 { die("internal: the error of a Result has no field"); }
        i64 fsize = size_of(fldcode[fsrc]);
        if fldcode[fsrc] >= 16 && fldptr[fsrc] == 0 { fsize = ssize[fldcode[fsrc] - 16]; }
        if fldkind[fsrc] == 3 || fldptr[fsrc] != 0 { fsize = 8; }
        i64 fsize2 = size_of(fldcode[fdst]);
        if fldcode[fdst] >= 16 && fldptr[fdst] == 0 { fsize2 = ssize[fldcode[fdst] - 16]; }
        if fldkind[fdst] == 3 || fldptr[fdst] != 0 { fsize2 = 8; }
        if (fsize != fsize2 || fldcode[fsrc] != fldcode[fdst]) && pass_no >= 2 {
            die("the error types of the Result in front of ? and of this function differ");
        }
        ins_mem("ldr", "x0", "x29", slot);
        if fldoff[fsrc] != 0 { ins_n("add x0, x0, #", fldoff[fsrc]); }
        if fldoff[fdst] != 0 { ins_n("add x3, x3, #", fldoff[fdst]); }
        ins_n("mov x2, ", (fsize + 7) / 8 * 8);
        emit_line("bl j2k_copy");
        // the error moved out of the value: it is empty there (the value is freed with everything else)
        ins_mem("ldr", "x0", "x29", slot);
        emit_line("mov x1, 0");
        i64 zq = 0;
        while zq < (fsize + 7) / 8 * 8 {
            ins_mem("str", "x1", "x0", fldoff[fsrc] + zq);
            zq += 8;
        }
    }
    leave_tries(try_depth);
    ow_site = 7;                                       // the tree knows this place: the early return of `expr?`
    own_free_from(0, 0);
    jump(ret_label);
    place_label(lok);
    // the content
    i64 fok = dv_find_field(ssrc, dv_pfield(gok, 0));
    if fok < 0 { die("internal: the content of a Result has no field"); }
    ins_mem("ldr", "x0", "x29", slot);
    if fldoff[fok] != 0 { ins_n("add x0, x0, #", fldoff[fok]); }
    rv_valid = 0;
    last_call_struct = 0;
    last_call_owning = 0;
    if flddyn[fok] != 0 {
        emit_line("ldr x0, [x0, #0]");
        emit_line("mov x1, 0");                  // the content moves out: the value does not own it any more
        ins_mem("ldr", "x2", "x29", slot);
        ins_mem("str", "x1", "x2", fldoff[fok]);
        ex_w = 8;
        if is_str_dyn(flddyn[fok]) {
            ex_ty = 80;
            str_temp();                       // a String that moves out of the Result
        } else {
            ex_ty = 99;
            ex_dyn = flddyn[fok];
            last_call_owning = 1;
        }
    } else if fldcode[fok] >= 16 && fldptr[fok] == 0 {
        ex_w = 8;
        ex_ty = 100 + fldcode[fok] - 16;
        if struct_has_free(fldcode[fok] - 16) {
            // an owning content moves into a temporary of its own
            i64 csz = ssize[fldcode[fok] - 16];
            ty_tid = 0;
            add_local("..moved", 0, fldcode[fok], csz, 0);
            i64 tmp_at = loff[lcount - 1];
            ins_n("add x3, x29, #", tmp_at);
            ins_n("mov x2, ", csz);
            emit_line("bl j2k_copy");
            ins_mem("ldr", "x0", "x29", slot);
            emit_line("mov x1, 0");
            i64 zc = 0;
            while zc < csz {
                ins_mem("str", "x1", "x0", fldoff[fok] + zc);
                zc += 8;
            }
            ins_n("add x0, x29, #", tmp_at);
            if cond_depth > 0 { die("a value that frees itself cannot be made on the right of && or ||"); }
            own_add(tmp_at, 6, fldcode[fok] - 16);
            last_call_struct_off = tmp_at;
        } else {
            last_call_struct_off = 0;
        }
        last_call_struct = 1;
    } else {
        load_through(fldcode[fok]);
        ex_w = fldcode[fok];
        ex_ty = fldtid[fok];
        if fldptr[fok] != 0 { ex_ty = 0; ex_w = 8; }
        if fldptr[fok] == 2 { ex_w = 9; }
    }
    next();                                   // the ?
}

// the field of struct s with this name, or -1
i64 dv_find_field(i64 s, char^ name) {
    i64 fk = sfirst[s];
    while fk < sfirst[s] + snf[s] {
        if str_eq(fldname + fk * 64, name) { return fk; }
        fk += 1;
    }
    return 0 - 1;
}

char^ dv_un;            // 32 names of 64 written in  using enum Name;
i64^ dv_unl;              // 1: written inside a function
i64 dv_un_count;
void dv_set_using(i64 d, i64 loc) {
    if dv_un_count >= 32 { die("too many using enum lines for data enums"); }
    str_copy(dv_un + dv_un_count * 64, dv_name + d * 64, 64);
    // a generic enum is named without its types
    i64 k = 0;
    while dv_un[dv_un_count * 64 + k] != 0 {
        if dv_un[dv_un_count * 64 + k] == '_' && dv_un[dv_un_count * 64 + k + 1] == '_' {
            dv_un[dv_un_count * 64 + k] = 0;
            break;
        }
        k += 1;
    }
    dv_unl[dv_un_count] = loc;
    dv_un_count += 1;
}
bool dv_using(i64 d) {
    i64 i = 0;
    while i < dv_un_count {
        if dv_label_ok(d, dv_un + i * 64) { return true; }
        i += 1;
    }
    return false;
}
void dv_clear_local() {
    i64 w = 0;
    i64 i = 0;
    while i < dv_un_count {
        if dv_unl[i] == 0 {
            str_copy(dv_un + w * 64, dv_un + i * 64, 64);
            dv_unl[w] = 0;
            w += 1;
        }
        i += 1;
    }
    dv_un_count = w;
}
void dv_clear_all() {
    dv_un_count = 0;
}
// the data enum named like this (the name as written, or a generic enum's name without its types), or -1
i64 dv_find_enum(char^ name) {
    i64 i = 0;
    while i < dv_count {
        if dv_label_ok(i, name) { return i; }
        i += 1;
    }
    return 0 - 1;
}

// the tables of this file (made by tools/tables_to_reserve.py; a program that imports only this file calls it itself)
void tables_init_jc_gen() {
    tpl_bound = (char^)tbl_get((64 * 8 * 64) * 1);
    lam_buf = (char^)tbl_get((262144) * 1);
    lam_off = (i64^)tbl_get((512) * 8);
    lam_len = (i64^)tbl_get((512) * 8);
    lam_line = (i64^)tbl_get((512) * 8);
    lam_file = (char^)tbl_get((65536) * 1);
    dv_name = (char^)tbl_get((4096) * 1);
    dv_first = (i64^)tbl_get((64) * 8);
    dv_nvar = (i64^)tbl_get((64) * 8);
    dvv_name = (char^)tbl_get((65536) * 1);
    dvv_nparam = (i64^)tbl_get((1024) * 8);
    dvv_pfirst = (i64^)tbl_get((1024) * 8);
    dvp_field = (char^)tbl_get((262144) * 1);
    dvp_pname = (char^)tbl_get((262144) * 1);
    dvp_isarr = (i64^)tbl_get((4096) * 8);
    dvp_owns = (i64^)tbl_get((4096) * 8);
    de_buf = (char^)tbl_get((262144) * 1);
    tpl_text = (char^)tbl_get((1048576) * 1);
    tpl_name = (char^)tbl_get((4096) * 1);
    tpl_par = (char^)tbl_get((32768) * 1);
    tpl_np = (i64^)tbl_get((64) * 8);
    tpl_off = (i64^)tbl_get((64) * 8);
    tpl_len = (i64^)tbl_get((64) * 8);
    tpl_line = (i64^)tbl_get((64) * 8);
    tpl_file = (char^)tbl_get((8192) * 1);
    ins_key = (char^)tbl_get((65536) * 1);
    ins_name = (char^)tbl_get((16384) * 1);
    ins_state = (i64^)tbl_get((256) * 8);
    ins_ti = (i64^)tbl_get((256) * 8);
    ins_args = (char^)tbl_get((65536) * 1);
    gen_buf = (char^)tbl_get((524288) * 1);
    gs_kind = (i64^)tbl_get((16) * 8);
    gs_num = (i64^)tbl_get((16) * 8);
    gs_float = (i64^)tbl_get((16) * 8);
    gs_mant = (i64^)tbl_get((16) * 8);
    gs_exp = (i64^)tbl_get((16) * 8);
    gs_char = (i64^)tbl_get((16) * 8);
    gs_strlen = (i64^)tbl_get((16) * 8);
    gs_line = (i64^)tbl_get((16) * 8);
    gs_col = (i64^)tbl_get((16) * 8);
    gs_base = (i64^)tbl_get((16) * 8);
    gs_ls = (i64^)tbl_get((16) * 8);
    gs_mt = (i64^)tbl_get((16) * 8);
    gs_text = (char^)tbl_get((4096) * 1);
    gs_str = (char^)tbl_get((16384) * 1);
    lam_ptmp = (i64^)tbl_get((16) * 8);
    ia_s = (i64^)tbl_get((16) * 8);
    ia_e = (i64^)tbl_get((16) * 8);
    ia_class = (i64^)tbl_get((16) * 8);
    ia_text = (char^)tbl_get((2048) * 1);
    tp_mode = (i64^)tbl_get((16) * 8);
    tp_q = (i64^)tbl_get((16) * 8);
    bd_text = (char^)tbl_get((1024) * 1);
    bd_n = (i64^)tbl_get((8) * 8);
    bd_w = (i64^)tbl_get((8) * 8);
    bd_d = (i64^)tbl_get((8) * 8);
    dv_un = (char^)tbl_get((2048) * 1);
    dv_unl = (i64^)tbl_get((32) * 8);
}
