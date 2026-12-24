// jc_expr.j -- part 3 of the J2K compiler written in J2K: symbols,
// variables and expressions.
//
// Code model (see jc_base.j): a value is a 64-bit integer, an expression
// leaves its result in x0, operands waiting for the other side are pushed on
// the stack, locals live at [x29 + offset], globals at [x28 + offset].
// Scalars take 8 bytes (a char is wrapped to 0..255 when it is stored).
// Arrays hold bytes (char, bool) or 8-byte ints. A pointer variable is a
// scalar that remembers how big the thing it points to is (1 or 8 bytes),
// so p[i] and p^ know what to load.
//
// Rule for this file (the first compiler has no block scope): a local
// variable name is used only once per function.

// the type last read by parse_type (jc_stmt.j); width codes: 1 i8, 2 char,
// 3 bool, 4 i32, 8 int
char^ ty_txt;                  // the first word of the type that parse_type read last (`int`, `Point` ...): spawn writes the result type of a function again from it
char^ frettxt;                 // that word for the result of each function (64 characters), "" when it is not known; a pointer result has a ^ at its end
i64 spawn_wait;                // 1: the spawn that is read next is the operand of an await (gen_spawn adds .wait())
i64 ty_elem;                 // code for one array element of this type
i64 ty_width;                // code for a scalar of this type
i64 ty_ptr;                  // 0, or the code of the pointee for T^
i64 ty_void;                 // 1 for "void"
i64 ty_dyn;                  // 0, or the packed element type of a dynamic array T[] (see dyn_pack)
i64 arr_esize;               // element size for the arr(n) being parsed (0 = not known)
// ---- ownership of memory (alloc / arr): a local variable declared from them frees it at the end of its block
i64^ own_off;            // frame offset of each owner (innermost last)
i64^ own_kind;           // 0 = Mem::alloc block, 1 = dynamic array / String, 2 = temporary String, 4 = a struct with a free(self) method
i64^ own_aux;            // kind 4: the struct
i64^ own_rec;            // the frame offset of its cleanup record (see own_add)
i64 stmt_t0;                 // own_count where the statement being parsed began
i64^ own_blk;            // the block it belongs to
i64^ bpar_off;            // frame offsets of the pointer parameters that only borrow (no own): they cannot be freed here (135)
i64 bpar_n;
i64 at_local_plain;           // 1 after  @x  where x is a plain local (no pointer, no dynamic array, no [ ] . ^): its address dies with the function (135 m4)
i64 unsafe_depth;                    // > 0 inside an unsafe { } block
i64^ own_moved;          // 1 after the ownership went elsewhere (for the "used after move" warning)
i64 own_count;
i64 cur_blk;                 // id of the block being parsed
i64 blk_serial;
i64 own_ok = 1;              // 0 where a declaration may not run (a case body without braces)
i64 ex_dyn;                  // the packed element type of the dynamic array the last expression was (0 = none)
i64 ex_arr_cnt = -1;         // set when the last expression was a whole fixed array: its element count ...
i64 ex_arr_code;             // ... and its element width code
i64 alias_src;               // 1: the last value read was a name in a case that points into a data enum (see return)
i64^ lalias;            // 1: a variable that is a pointer to a struct but is used like the struct itself (a name in a case)
i64^ lused;             // 1 once the name was looked up after its declaration
i64^ lwarn;             // 1: warn if it is never used (a scalar or array made by a declaration statement)
i64^ lw_line;           // where it was declared
i64^ lw_col;
i64^ lw_base;
i64^ lw_ls;
i64 track_unused;            // 1 while a declaration statement is parsed
i64 decl_line;               // the position of the name being declared
i64 decl_col;
i64 decl_base;
i64 decl_ls;
i64 rv_valid;                // the last operand read was exactly a plain local variable ...
i64 rv_off;                  // ... at this frame offset
i64 last_call_struct;        // the last call made a struct value (a fresh temporary)
i64 own_src_off;             // struct_source: the frame offset of the local variable (or temporary) a value moves out of
i64 cond_depth;              // > 0 while the right side of && or || is compiled (it may not run)
i64 last_call_struct_off;    // the frame offset of the temporary that the last call's struct result is in
i64 arr_fresh;               // 1: the value just made is the array that a call gave and nobody owns (set at the end of gen_call)
i64 last_call_owning;        // the last call made returns memory its receiver owns
i64 next_pin;                // the register (18 .. 25) the next local variable is pinned to (int n @ x19), else 0
i64^ lpin;              // for each local: its pinned register, or 0
i64 pin_used;                // 1 once a variable was pinned to a register
i64 ty_tid;                  // type of values: 0 number, 1 bool, 3+n enum number n
i64 ex_ty;                   // type of the last operand/result: 0 number, 1 bool, 2 the literal 0 or 1, 3+n enum n
i64 ex_isptr;                // 1: the value just read is a pointer or an address (cout writes it 0x...); set by the reading of a pointer variable and by @
i64 ex_w;                    // width code of the last operand/result: 0 = a plain number, else 1 i8, 2 char, 3 bool, 4 i32, 8 int

char^ sname;           // 384 x 64
i64^ ssize;               // bytes, a multiple of 8
i64^ sfirst;              // its first field in the field tables
i64^ snf;                 // how many fields
i64^ svbody;                // 1 for a virtual method that has a body (32 per struct; spec 138 A2: in an itf it is a default that a struct may leave out)
i64^ sitf;                  // 1: this struct was declared with itf (an interface: virtual methods without bodies)
i64 abs_semi;                   // set by parse_function when the virtual method it reads has no body (`;`)
i64 abs_body_ok;                // 1 while a virtual method is parsed: a ';' may stand where the body would be
i64^ sparent;               // the struct this one inherits from (struct Dog : Animal) plus 1; 0 for none
i64^ svoff;                 // the place of the pointer to the table of the methods in a struct, plus 1 (0: no virtual methods)
i64^ svcnt;                 // the number of virtual methods
char^ svname;            // their names by slot: (struct * 32 + slot) * 64
i64 vcall_slot;                 // set before gen_call: the slot of a virtual method that is called (-1: a plain call)
i64 vcall_off;                  // ... and where the pointer to the table is in the object
i64 scount;
char^ fldname;         // 1024 x 64
i64^ fldcode;           // width code of the field (8 int, 16+n a struct ...)
i64^ fldoff;
i64^ fldkind;           // 0 scalar, 1 array
i64^ fldptr;
i64^ fldtid;
i64^ fldnd;
i64^ fldst1;
i64^ fldst2;
i64^ fldcnt;
i64^ flddyn;
i64 fldcount;

i64 find_struct(char^ name) {
    i64 i = 0;
    while i < scount {
        if sname[i * 64] == name[0] && str_eq(sname + i * 64, name) { return i; }
        i += 1;
    }
    return -1;
}

i64 find_field(i64 s, char^ name) {
    i64 i = sfirst[s];
    i64 last = sfirst[s] + snf[s];
    while i < last {
        if fldname[i * 64] == name[0] && str_eq(fldname + i * 64, name) { return i; }
        i += 1;
    }
    return -1;
}

// the function of a method: Struct__name, or the same name of a base struct (struct Dog : Animal: a Dog has the methods of an Animal); -1 if none
// "full" gets the name of the function that was found (it has room for 128 characters)
i64 find_method_in(i64 st, char^ name, char^ full) {
    i64 s = st;
    i64 guard = 0;
    while s >= 0 && guard < 32 {
        str_copy(full, sname + s * 64, 64);
        i64 k = str_len(full);
        full[k] = '_';
        full[k + 1] = '_';
        i64 j = 0;
        while name[j] != 0 && k + 2 + j < 120 {
            full[k + 2 + j] = name[j];
            j += 1;
        }
        full[k + 2 + j] = 0;
        i64 f = find_func(full);
        if f >= 0 { return f; }
        s = sparent[s] - 1;
        guard += 1;
    }
    return 0 - 1;
}

// the slot of a virtual method of a struct (its own or one of the bases: the list is inherited), -1 if it is not virtual
i64 virt_slot(i64 s, char^ name) {
    if s < 0 || s >= scount { return 0 - 1; }
    i64 i = 0;
    while i < svcnt[s] {
        if str_eq(svname + (s * 32 + i) * 64, name) { return i; }
        i += 1;
    }
    return 0 - 1;
}

// ------------------------------------------------------------------ enums
char^ ename;            // 64 x 64
i64 ecount;
char^ emname;          // 512 members x 64
i64^ emval;
i64^ emenum;
i64 emcount;
i64^ us_g;                // "using Struct" at file level
i64^ us_l;                // ... inside the current function
// "using stdlib::alloc;" : one function of the standard library opens alone (the others of its struct stay closed)
i64 us1_n;
i64^ us1_loc;              // 1 = inside a function (closes with it)
char^ us1_name;          // 64 x 64

// the full name (Struct__name) of a function that `using stdlib::name;` opened, or false
bool us1_resolve(char^ name, char^ out) {
    i64 i = 0;
    while i < us1_n {
        if str_eq(us1_name + i * 64, name) {
            char^ sts[6];
            sts[0] = "Mem"; sts[1] = "Sys"; sts[2] = "Str"; sts[3] = "Math"; sts[4] = "File"; sts[5] = "Cpu";
            i64 k = 0;
            while k < 6 {
                str_copy(out, sts[k], 64);
                str_copy(out + str_len(out), "__", 4);
                str_copy(out + str_len(out), name, 100);
                if find_func(out) >= 0 { return true; }
                k += 1;
            }
        }
        i += 1;
    }
    return false;
}
// ---------------------------------------------------------------- modules of the library: Namespace::module.function
// The names of the library have three layers (docs/syntax-design.md 77): `Fs::fs.read(p)`. `using Fs;` takes the namespace away
// (`fs.read(p)`), `using Fs::fs.read;` makes only that function available. A row: the namespace, the module, the struct that holds it.
i64 mod_count() { return 27; }
char^ mod_row(i64 i, i64 col) {
    char^ ns = "";
    char^ md = "";
    char^ st = "";
    char^ pre = "";                          // the functions of the merged structs are named <module>_<name>
    if i == 0 { ns = "Fs"; md = "fs"; st = "__Files"; pre = "fs_"; }
    else if i == 1 { ns = "Fs"; md = "dir"; st = "__Files"; pre = "dir_"; }
    else if i == 2 { ns = "Path"; md = "path"; st = "__Files"; pre = "path_"; }
    else if i == 3 { ns = "Json"; md = "json"; st = "__Data"; pre = "json_"; }
    else if i == 4 { ns = "Net"; md = "tcp"; st = "Tcp"; }
    else if i == 5 { ns = "Env"; md = "env"; st = "__System"; pre = "env_"; }
    else if i == 6 { ns = "Proc"; md = "proc"; st = "__System"; pre = "proc_"; }
    else if i == 7 { ns = "Term"; md = "term"; st = "__System"; pre = "term_"; }
    else if i == 8 { ns = "Time"; md = "time"; st = "__TimeM"; pre = "time_"; }
    else if i == 9 { ns = "Time"; md = "random"; st = "__TimeM"; pre = "random_"; }
    else if i == 10 { ns = "Csv"; md = "csv"; st = "__Data"; pre = "csv_"; }
    else if i == 11 { ns = "Toml"; md = "toml"; st = "__Data"; pre = "toml_"; }
    else if i == 12 { ns = "Regex"; md = "regex"; st = "__Text"; pre = "regex_"; }
    else if i == 13 { ns = "Fmt"; md = "fmt"; st = "Fmt"; }
    else if i == 14 { ns = "Math"; md = "math"; st = "Math"; }
    else if i == 15 { ns = "Str"; md = "str"; st = "Str"; }
    else if i == 16 { ns = "Log"; md = "log"; st = "Log"; }
    else if i == 17 { ns = "Date"; md = "date"; st = "Date"; }
    else if i == 18 { ns = "Num"; md = "num"; st = "__Num"; }
    else if i == 19 { ns = "Arena"; md = "arena"; st = "Arena"; }
    else if i == 20 { ns = "Hash"; md = "hash"; st = "Hash"; }
    else if i == 21 { ns = "Hex"; md = "hex"; st = "__Text"; pre = "hex_"; }
    else if i == 22 { ns = "Base64"; md = "base64"; st = "__Text"; pre = "base64_"; }
    else if i == 23 { ns = "Net"; md = "dns"; st = "Net"; pre = "dns_"; }
    else if i == 24 { ns = "Net"; md = "http"; st = "Net"; pre = "http_"; }
    else if i == 25 { ns = "Input"; md = "read"; st = "__System"; pre = "read_"; }
    else if i == 26 { ns = "Fs"; md = "read"; st = "__Files"; pre = "read_"; }
    if col == 0 { return ns; }
    if col == 1 { return md; }
    if col == 3 { return pre; }
    return st;
}
// the row of the module `md` in the namespace `ns` (ns "" : any namespace), or -1; the struct must exist in this program
i64 mod_find(char^ ns, char^ md) {
    i64 i = 0;
    while i < mod_count() {
        if str_eq(mod_row(i, 1), md) && (ns[0] == 0 || str_eq(mod_row(i, 0), ns)) && find_struct(mod_row(i, 2)) >= 0 { return i; }
        i += 1;
    }
    return 0 - 1;
}
bool mod_is_namespace(char^ ns) {
    i64 i = 0;
    while i < mod_count() {
        if str_eq(mod_row(i, 0), ns) { return true; }
        i += 1;
    }
    return false;
}
char^ mod_prefix;         // set when a module name was read: the next function name (the token) gets this in front of it
// the token (a function name) gets the prefix of the module that was read, once
void mod_apply_prefix() {
    if mod_prefix[0] == 0 { return; }
    char t[128];
    str_copy(@t, mod_prefix, 64);
    str_copy(@t + str_len(@t), tok_text, 64);
    str_copy(tok_text, @t, 120);
    mod_prefix[0] = 0;
}
i64^ um_g;               // the module (by row of the table) is open: "using Fs;" at file level (1: all its functions)
i64^ um_l;               // ... inside the current function
i64 uf_n;                    // "using Fs::fs.read;" : a function of a module that is open alone
i64^ uf_st;               // the row of the module
i64^ uf_loc;
char^ uf_name;          // 64 x 64
// is the function `fn` of the module in the row `row` open (by `using`)?
bool mod_open(i64 row, char^ fun) {
    if um_g[row] == 1 || um_l[row] == 1 { return true; }
    i64 i = 0;
    while i < uf_n {
        if uf_st[i] == row && str_eq(uf_name + i * 64, fun) { return true; }
        i += 1;
    }
    return false;
}
i64^ ue_g;                // "using enum" at file level
i64^ ue_l;                // ... inside the current function

i64 find_enum(char^ name) {
    i64 i = 0;
    while i < ecount {
        if ename[i * 64] == name[0] && str_eq(ename + i * 64, name) { return i; }
        i += 1;
    }
    return -1;
}

// the member `name` of enum `en`, or -1 (the value is left in found_val)
i64 found_val;
bool find_member(i64 en, char^ name) {
    i64 i = 0;
    while i < emcount {
        if emenum[i] == en && str_eq(emname + i * 64, name) {
            found_val = emval[i];
            return true;
        }
        i += 1;
    }
    return false;
}

// a bare member name made visible by "using enum": sets found_val, ex_ty
bool find_using_member(char^ name) {
    i64 en = 0;
    while en < ecount {
        if ue_g[en] == 1 || ue_l[en] == 1 {
            if find_member(en, name) {
                ex_ty = 3 + en;
                return true;
            }
        }
        en += 1;
    }
    return false;
}

// ---------------------------------------------------- function pointer types
// A function pointer variable is an 8-byte scalar whose type id is negative:
// -(n+1) = signature n  (the result type and the parameter types).
i64^ sig_ret;            // result type id (98 = void)
i64^ sig_n;
i64^ sig_p;             // 16 parameter type ids per signature
i64 sig_count;
i64^ sg_tmp;              // parameters of the signature being built

i64 sig_intern(i64 ret, i64 n) {
    i64 i = 0;
    while i < sig_count {
        if sig_ret[i] == ret && sig_n[i] == n {
            i64 same = 1;
            i64 k = 0;
            while k < n {
                if sig_p[i * 16 + k] != sg_tmp[k] { same = 0; }
                k += 1;
            }
            if same == 1 { return i; }
        }
        i += 1;
    }
    if sig_count >= 256 * tbl_mult { die("too many different function pointer types"); }
    sig_ret[sig_count] = ret;
    sig_n[sig_count] = n;
    i64 j = 0;
    while j < n {
        sig_p[sig_count * 16 + j] = sg_tmp[j];
        j += 1;
    }
    sig_count += 1;
    return sig_count - 1;
}

// ------------------------------------------------------------ type checks
// (only in pass 2, when every function and enum is known)

// the text for a type id in messages
// the context of an argument that is being checked: which call and which argument (arg_ctx_fi < 0: none)
i64 arg_ctx_fi = -1;
i64 arg_ctx_no;

void type_name_err(i64 t) {
    if t == 80 {
        write_err("a String");
    } else if t == 97 {
        write_err("null");
    } else if t == 98 {
        write_err("nothing (void)");
    } else if t == 99 {
        write_err("a dynamic array");
    } else if t < 0 {
        write_err("a function pointer");
    } else if t == 1 {
        write_err("bool");
    } else if t == 93 {
        write_err("u8");
    } else if t == 94 {
        write_err("u32");
    } else if t == 95 {
        write_err("u64");
    } else if t == 96 {
        write_err("a number");
    } else if t == 90 {
        write_err("float");
    } else if t == 91 {
        write_err("double");
    } else if t == 92 {
        write_err("a decimal number");
    } else if t >= 100 {
        write_err(sname + (t - 100) * 64);
    } else if t >= 3 {
        write_err(ename + (t - 3) * 64);
    } else {
        write_err("a number");
    }
}

// ---------------------------------------------------------------- floats
// A float lives in x0 as its IEEE bits: f64 = 64 bits, f32 = the low 32 bits.
// Types: 90 f32, 91 f64, 92 a decimal literal (it becomes f32 or f64 as needed).

bool is_float(i64 t) {
    return t >= 90 && t <= 92;
}

// "fmov dR, xR ; fcvt sR, dR ; fmov wR, sR": f64 bits in xR become f32 bits
void lit_to_f32(i64 r) {
    emit_str("fmov d");
    emit_int(r);
    emit_str(", x");
    emit_int(r);
    emit_nl();
    emit_str("fcvt s");
    emit_int(r);
    emit_str(", d");
    emit_int(r);
    emit_nl();
    emit_str("fmov w");
    emit_int(r);
    emit_str(", s");
    emit_int(r);
    emit_nl();
}

// f32 bits in xR become f64 bits
void f32_to_f64(i64 r) {
    emit_str("fmov s");
    emit_int(r);
    emit_str(", w");
    emit_int(r);
    emit_nl();
    emit_str("fcvt d");
    emit_int(r);
    emit_str(", s");
    emit_int(r);
    emit_nl();
    emit_str("fmov x");
    emit_int(r);
    emit_str(", d");
    emit_int(r);
    emit_nl();
}

i64 fp_in_d;                 // 1: the two operands of the next float operation are in d0 and d1 already (set by take_operands_s)

// x0 = left, x1 = right, types lt / rt: both must be floats (a literal adapts);
// returns 90 when the operation is done in f32, else 91; the operands are ready
i64 fp_prepare(i64 lt, i64 rt) {
    if (!is_float(lt) || !is_float(rt)) && pass_no >= 2 { die("cannot mix a float and a non-float (use a cast, e.g. (double)n)"); }
    if (lt == 90 && rt == 91) || (lt == 91 && rt == 90) { die_help("cannot mix float and double", "use a cast"); }
    if lt == 90 || rt == 90 {
        if lt == 92 { lit_to_f32(0); }
        if rt == 92 { lit_to_f32(1); }
        return 90;
    }
    return 91;
}

// x0 = x0 op x1 for + - * /  ; returns the result type
i64 fp_binop(char^ op, i64 lt, i64 rt) {
    i64 kind = fp_prepare(lt, rt);
    char ins[8];
    if str_eq(op, "+") { str_copy(@ins, "fadd", 8); }
    else if str_eq(op, "-") { str_copy(@ins, "fsub", 8); }
    else if str_eq(op, "*") { str_copy(@ins, "fmul", 8); }
    else if str_eq(op, "/") { str_copy(@ins, "fdiv", 8); }
    else { die_name("this operator does not work on floats", op); }
    if kind == 90 {
        emit_line("fmov s0, w0");
        emit_line("fmov s1, w1");
        emit_str(@ins);
        emit_line(" s0, s0, s1");
        emit_line("fmov w0, s0");
        return 90;
    }
    if fp_in_d == 0 {
        emit_line("fmov d0, x0");
        emit_line("fmov d1, x1");
    }
    fp_in_d = 0;
    emit_str(@ins);
    emit_line(" d0, d0, d1");
    emit_line("fmov x0, d0");
    if lt == 92 && rt == 92 { return 92; }
    return 91;
}

// x0 = (left cond right) for floats: cond is the integer-style name (lt le gt ge eq ne)
void fp_compare(char^ cond, i64 lt, i64 rt) {
    i64 kind = fp_prepare(lt, rt);
    if kind == 90 {
        emit_line("fmov s0, w0");
        emit_line("fmov s1, w1");
        emit_line("fcmp s0, s1");
    } else {
        if fp_in_d == 0 {
            emit_line("fmov d0, x0");
            emit_line("fmov d1, x1");
        }
        fp_in_d = 0;
        emit_line("fcmp d0, d1");
    }
    // after fcmp, "lt" and "le" would be true for NaN; mi / ls are not
    char fc[4];
    str_copy(@fc, cond, 4);
    if str_eq(cond, "lt") { str_copy(@fc, "mi", 4); }
    if str_eq(cond, "le") { str_copy(@fc, "ls", 4); }
    i64 ld = new_label();
    emit_line("mov x0, 1");
    jump_if(@fc, ld);
    emit_line("mov x0, 0");
    place_label(ld);
}

// the bits of the double 10^k for k = 19 .. 22 (exact)
i64 pow10_bits(i64 k) {
    if k == 19 { return 4891288408196988160; }
    if k == 20 { return 4906019910204099648; }
    if k == 21 { return 4921056587992461136; }
    return 4936209963552724370;
}

// ---- the decimal literal mant * 10^exp10 -> the bits of the nearest double (round to nearest, ties to even), worked out exactly with whole numbers of
// 16-bit limbs (80 of them: 1280 bits): the old way (one product or division with a power of ten built by multiplications) was one or two last bits wrong
// above 10^22 (1.0e300, 1.7976931348623157e308 became infinity). C10, 2026-12-23.
i64 bn_bits(i64^ a) {
    i64 n = 80;
    while n > 0 && a[n - 1] == 0 { n -= 1; }
    if n == 0 { return 0; }
    i64 t = a[n - 1];
    i64 b = 0;
    while t > 0 { b += 1; t = t >> 1; }
    return (n - 1) * 16 + b;
}
void bn_set(i64^ a, i64 v) {
    i64 i = 0;
    while i < 80 { a[i] = 0; i += 1; }
    i = 0;
    while v > 0 && i < 80 { a[i] = v & 65535; v = v >> 16; i += 1; }
}
void bn_mul_small(i64^ a, i64 m) {
    i64 c = 0;
    i64 i = 0;
    while i < 80 { i64 t = a[i] * m + c; a[i] = t & 65535; c = t >> 16; i += 1; }
}
i64 bn_cmp(i64^ a, i64^ b) {
    i64 i = 79;
    while i >= 0 {
        if a[i] != b[i] { if a[i] > b[i] { return 1; } return 0 - 1; }
        i -= 1;
    }
    return 0;
}
void bn_sub(i64^ a, i64^ b) {
    i64 br = 0;
    i64 i = 0;
    while i < 80 {
        i64 t = a[i] - b[i] - br;
        if t < 0 { t += 65536; br = 1; } else { br = 0; }
        a[i] = t;
        i += 1;
    }
}
void bn_shl1_add(i64^ a, i64 bit) {
    i64 c = bit;
    i64 i = 0;
    while i < 80 { i64 t = a[i] * 2 + c; a[i] = t & 65535; c = t >> 16; i += 1; }
}
i64 bn_bit(i64^ a, i64 k) { return (a[k >> 4] >> (k & 15)) & 1; }
i64 bits_of(i64 v) {
    i64 b = 0;
    while v > 0 { b += 1; v = v >> 1; }
    return b;
}

i64 float_literal_bits(i64 mant, i64 exp10) {
    if mant == 0 { return 0; }
    i64 a[80];
    i64 d[80];
    i64 r[80];
    i64^ pa = @a[0];
    i64^ pd = @d[0];
    i64^ pr = @r[0];
    i64 q = 0;                  // the value is (q + a little: sticky) * 2^e2
    i64 sticky = 0;
    i64 e2 = 0;
    if exp10 >= 0 {
        bn_set(pa, mant);
        i64 k = 0;
        while k < exp10 { bn_mul_small(pa, 10); k += 1; }
        i64 big = bn_bits(pa);
        if big <= 62 {
            q = mant;
            k = 0;
            while k < exp10 { q = q * 10; k += 1; }
        } else {
            i64 sh = big - 62;
            i64 j = 0;
            while j < 62 { q = q * 2 + bn_bit(pa, big - 1 - j); j += 1; }
            j = 0;
            while j < sh { if bn_bit(pa, j) != 0 { sticky = 1; } j += 1; }
            e2 = sh;
        }
    } else {
        i64 k = 0 - exp10;
        bn_set(pd, 1);
        i64 j = 0;
        while j < k { bn_mul_small(pd, 10); j += 1; }
        i64 bm = bits_of(mant);
        i64 bd = bn_bits(pd);
        i64 s = 62 + bd - bm;                       // the quotient mant * 2^s / 10^k has 62 or 63 bits
        if s < 0 { s = 0; }
        bn_set(pr, 0);
        i64 total = bm + s;
        j = 0;
        while j < total {
            i64 bit = 0;
            if j < bm { bit = (mant >> (bm - 1 - j)) & 1; }
            bn_shl1_add(pr, bit);
            q = q * 2;
            if bn_cmp(pr, pd) >= 0 { bn_sub(pr, pd); q += 1; }
            j += 1;
        }
        if bn_bits(pr) > 0 { sticky = 1; }
        e2 = 0 - s;
    }
    i64 bq = bits_of(q);
    if bq == 0 { return 0; }
    i64 shift = bq - 53;
    if e2 + shift < 0 - 1074 { shift = 0 - 1074 - e2; }            // a number below 2^-1022: fewer bits (subnormal)
    i64 m = 0;
    if shift > 62 { m = 0; }
    else if shift > 0 {
        i64 rem = q & ((1 << shift) - 1);
        i64 half = 1 << (shift - 1);
        m = q >> shift;
        if rem > half || (rem == half && (sticky != 0 || (m & 1) == 1)) { m += 1; }
    } else { m = q << (0 - shift); }
    i64 e = e2 + shift;
    if m >= 9007199254740992 { m = m >> 1; e += 1; }                  // 2^53: the rounding carried over
    if m == 0 { return 0; }
    if m < 4503599627370496 { return m; }                              // below 2^52: a subnormal number (the exponent field is 0)
    i64 biased = e + 52 + 1023;
    if biased >= 2047 { die_help("float literal too big for a double", "the largest double is about 1.7976931348623157e308"); }
    return (biased << 52) | (m & 4503599627370495);
}

// the literal being read (tok_mant * 10^tok_exp) -> x0 as f64 bits
void gen_float_literal() {
    ins_n("mov x0, ", float_literal_bits(tok_mant, tok_exp));
    ex_w = 7;
    ex_ty = 92;
    next();
}

bool is_unsigned(i64 t) {
    return t >= 93 && t <= 95;
}

// a number of any kind (96 = a whole-number literal, 2 = the literal 0 or 1)
bool is_numeric(i64 t) {
    return t == 0 || t == 2 || t == 96 || is_unsigned(t);
}

bool is_litnum(i64 t) {
    return t == 2 || t == 96;
}

// signed and unsigned do not mix without a cast (two unsigned sizes do: the wider one wins)
bool num_compat(i64 a, i64 b) {
    if is_unsigned(a) && b == 0 { return false; }
    if is_unsigned(b) && a == 0 { return false; }
    return true;
}

// the type of  a OP b  (+ - * / % & | xor): dies on a bool, an enum, a float, or a bad mix
i64 bin_type(i64 a, i64 b) {
    if pass_no < 2 { return 0; }
    if !is_numeric(a) || !is_numeric(b) {
        begin_msg("error");
        write_err("this operation needs numbers, but the ");
        i64 bad = a;
        if is_numeric(a) { bad = b; write_err("right"); } else { write_err("left"); }
        write_err(" side is ");
        type_name_err(bad);
        end_msg();
        write_err("  help: bool and enum values are not numbers; compare them or cast with (int)\n");
        die_end();
    }
    if !num_compat(a, b) { die_help("cannot mix signed and unsigned numbers", "use a cast, e.g. (u32)x"); }
    if is_unsigned(a) && is_unsigned(b) {
        if a > b { return a; }           // u8 < u32 < u64: the wider one
        return b;
    }
    if is_unsigned(a) { return a; }
    if is_unsigned(b) { return b; }
    if is_litnum(a) && is_litnum(b) { return 96; }
    return 0;
}

// a << n  /  a >> n : the type of the left side
i64 shift_type(i64 a, i64 b) {
    if pass_no < 2 { return 0; }
    if !is_numeric(a) || !is_numeric(b) { die_help("arithmetic needs numbers (bool and enum values cannot be used)", "compare them, or cast with (int) when you really want the number"); }
    if is_unsigned(a) { return a; }
    if is_litnum(a) { return 96; }                // a number written in the program that is shifted stays such a number: it takes the type of the other side (1 << b)
    return 0;
}

// the value in x0 (type ex_ty) is stored where a `want` is expected
void check_assign(i64 want) {
    if pass_no < 2 { return; }
    i64 ok = 0;
    if want == 90 && (ex_ty == 90 || ex_ty == 92) { ok = 1; }
    if want == 91 && (ex_ty == 91 || ex_ty == 92) { ok = 1; }
    if ok == 1 && want == 90 && ex_ty == 92 { lit_to_f32(0); }
    if want == 0 && (ex_ty == 0 || ex_ty == 2 || ex_ty == 96 || ex_ty == 97) { ok = 1; }
    if want == 99 && (ex_ty == 99 || ex_ty == 97 || ex_ty == 80) { ok = 1; }          // a dynamic array (or null)
    if want < 0 && (ex_ty == want || ex_ty == 97) { ok = 1; }          // a function pointer: the same signature, or null
    if is_unsigned(want) && (ex_ty == 2 || ex_ty == 96) { ok = 1; }
    if is_unsigned(want) && is_unsigned(ex_ty) && ex_ty <= want { ok = 1; }      // widening needs no cast
    if want == 1 && (ex_ty == 1 || ex_ty == 2) { ok = 1; }
    if want >= 3 && ex_ty == want { ok = 1; }          // an enum, a struct, a float, an unsigned type of the same kind
    if ok == 0 && ex_ty == 98 { die("this function returns nothing (it is void), so there is no value to store"); }
    if ok == 0 && want == 0 && (ex_ty == 92 || ex_ty == 91 || ex_ty == 90) && arg_ctx_fi < 0 {
        begin_msg("error");
        write_err("a decimal number cannot be stored in a whole number (int)");
        end_msg();
        write_err("  help: write (int)value to drop the decimals, or declare the variable as double\n");
        die_end();
    }
    if ok == 0 {
        begin_msg("error");
        write_arg_ctx();
        write_err("type mismatch: expected ");
        type_name_err(want);
        write_err(", got ");
        if ex_ty == 2 { write_err("a number"); } else { type_name_err(ex_ty); }
        if want == 1 { write_err(" (use a comparison for a bool, or a cast)"); } else { write_err(" (use a cast to convert)"); }
        end_msg();
        die_end();
    }
}

// a text (char^) stored in an int is nearly always a mistake: say so (pointers and (int) casts are fine)
void no_text_for_int(i64 want) {
    if pass_no < 2 || want != 0 || ex_w != 9 { return; }
    if arg_ctx_fi >= 0 {
        begin_msg("error");
        write_arg_ctx();
        write_err("a text was given, but the parameter is a number");
        end_msg();
        write_err("  help: declare the parameter as char^ or String, or give a number\n");
        die_end();
    }
    die_help("a text cannot be stored in an int", "declare the variable as char^ or String");
}

// a number written in the program (not 0 and not 1) stored in a pointer is a mistake: 0 / null is fine, an address is written with a cast
void no_num_for_ptr() {
    if pass_no < 2 || ex_ty != 96 || ex_w == 9 { return; }
    die("a number cannot be stored in a pointer (0 or null is fine; write (char^)n if the number is an address)");
}

// the operand in x0 must be a bool (or the literal 0/1)
void need_bool() {
    if pass_no < 2 { return; }
    if ex_ty != 1 && ex_ty != 2 { die_help("a bool is required here", "write a comparison, e.g. x != 0"); }
}

// the operand must be an ordinary number (not bool, not enum)
void need_num(i64 t) {
    if pass_no < 2 { return; }
    if !is_numeric(t) { die_help("arithmetic needs numbers (bool and enum values cannot be used)", "compare them, or cast with (int) when you really want the number"); }
}

// ------------------------------------------------------------ symbol tables

// locals of the function being compiled (parameters first)
char^ lname;           // 1024 x 64
i64^ lkind;             // 0 scalar, 1 array
i64^ lelem;             // array: element size; scalar: width (1 = char, 8 = int)
i64^ loff;              // frame offset from x29
i64^ lptr;              // pointer variable: size of the pointee (0 = not a pointer)
i64^ lnd;               // array dimensions: 1, 2 or 3
i64^ lst1;              // elements to skip for a step in the first index
i64^ lst2;              // ... in the second index (3 dimensions)
i64^ lblk;              // the block each local variable was declared in
i64^ blk_parent;        // parent block of each block id (0 = the function body's outside)
i64^ ldyn;              // kind 3 (dynamic array): the packed element type
i64^ ltid;              // type of a scalar / of an array's elements
i64^ lcnt;              // array: number of elements
i64 scope_base;              // locals below this index belong to enclosing blocks
i64 lcount;
i64 frame_bytes;             // frame used so far (starts at 16: saved x29, x30)

// globals
char^ gname;           // 2048 x 64
i64^ glocal;              // 1: the global variable is `local`
i64^ gfile;               // the file where it is declared (see cur_file_id)
i64 fn_local;                   // 1 while the item being parsed is marked `local` (only its own file may use it)
i64^ gkind;
i64^ gelem;
i64^ goff;
i64^ gptr;
i64^ gnd;
i64^ gst1;
i64^ gst2;
i64^ gdyn;
i64^ gro;               // 1: #pragma read (the variable cannot be written)
i64^ gro_a;             // the start of the region of a read-only variable and its size (a page before and after it)
i64^ gro_s;
i64^ gtid;
i64^ gcnt;
i64^ gabs;                // 1: the variable is at a fixed address of the machine (int reg @ 0x40020014;): goff holds the address
i64 gcount;
i64 gl_bytes;                // bytes of the global area handed out (slot 0 = initial sp)

// global initial values, stored at startup by the start stub
i64^ ginit_off;
i64^ ginit_val;
i64 ginit_count;

// functions seen so far (to tell a call from an unknown name)
char^ fname;          // 2048 x 64
i64^ fnpar;             // declared parameters (an array parameter counts once)
i64^ fdefn;            // the first parameter that has a default value (0 = none, else the index + 1); the values are in fdefv[function * 16 + parameter]
i64^ fdefv;
i64^ fvoid;            // 1 if the function returns void
i64^ fbuiltin;         // 1 if the function is written in a built-in library (prelude, std)
i64^ fpstr;             // 1 for a parameter of type String (8 per function)
i64^ fretdyn;             // the packed element type if the function returns a dynamic array
i64^ fretstr;             // 1 if the function returns a String
i64^ fpown;               // 1: the parameter is `own` (the function takes the ownership: the call must write own(p) or move(p)); 16 for each function
i64^ fowned;           // 1 if the function returns memory it owned (return p; moves it out)
i64^ fcharret;            // 1 if the function returns a char: cout prints the result as a character
i64^ fret;              // type of the result
i64^ fretw;             // width code of a small whole-number result (1 i8, 2 char, 5 i16, 11 u8, 14 u16), else 0: the result is cut to it at `return`
i64^ fptid;            // type of each parameter (8 per function)
i64^ fptid2;           // type of the parameters 8 .. 15 (8 per function): an argument that goes on the stack is checked and converted like the others
i64^ fop;               // 1 if the method was declared with the word `operator` (a + b calls a.add(b))
i64 op_pending;              // the word `operator` was read in front of the method being declared
i64^ fself;             // 1 if the function is a method with self (not static)
i64^ fpd2;           // 1: the declared parameter 8 + k is a double (120 for each function; the tables above hold 8 parameters)
i64^ farr;              // bit k: the declared parameter k is an array (T name[])
i64 fcount;

// every name that is known here (locals, globals, functions) is a candidate for "did you mean"
void sug_names(char^ name) {
    i64 i = 0;
    while i < lcount {
        sug_try(name, lname + i * 64);
        i += 1;
    }
    i = 0;
    while i < gcount {
        sug_try(name, gname + i * 64);
        i += 1;
    }
    i = 0;
    while i < fcount {
        sug_try(name, fname + i * 64);
        i += 1;
    }
}

// the names of the functions and of the globals are looked up in a hash table (the compiler asks for a name very often; a scan of all names took a third of the time)
i64^ ft_tab;                // function index + 1, open addressing by the hash of the name
i64^ gt_tab;

i64 name_hash(char^ s) {
    i64 h = 5381;
    i64 k = 0;
    while s[k] != 0 && k < 63 {
        h = (h * 33 + s[k]) & 1073741823;
        k += 1;
    }
    return h & 65535;
}

i64 find_func(char^ name) {
    i64 h = name_hash(name);
    while ft_tab[h] != 0 {
        i64 i = ft_tab[h] - 1;
        if str_eq(fname + i * 64, name) { return i; }
        h = (h + 1) & 65535;
    }
    return -1;
}

// the function i was just added: the first function with a name keeps the name (as the scan did)
void ft_add(i64 i) {
    i64 h = name_hash(fname + i * 64);
    while ft_tab[h] != 0 {
        if str_eq(fname + (ft_tab[h] - 1) * 64, fname + i * 64) { return; }
        h = (h + 1) & 65535;
    }
    ft_tab[h] = i + 1;
}

void gt_add(i64 i) {
    i64 h = name_hash(gname + i * 64);
    while gt_tab[h] != 0 {
        if str_eq(gname + (gt_tab[h] - 1) * 64, gname + i * 64) { return; }
        h = (h + 1) & 65535;
    }
    gt_tab[h] = i + 1;
}


// the variable last found by lookup_var
i64 v_local;                 // 1 local, 2 local of the enclosing function (inside a #multitask body: base x26), 0 global
i64 mt_outer;                // while a #multitask body is compiled: how many locals belong to the enclosing function
i64 v_kind;
i64 v_elem;
i64 v_off;
i64 v_ptr;
i64 v_nd;
i64 v_cnt;
i64 v_dyn;
i64 v_tid;
i64^ lfl32;             // 1: a scalar float local: its slot is read and written as a whole 8-byte value (the register pass may keep it in a register)
i64 v_fl32;                  // 1: the variable is a scalar float local kept as a whole 8-byte slot (lfl32)
i64 v_st1;
i64 v_st2;
i64 v_abs;                     // 1: the variable is at a fixed address (v_off is the address)
i64 lv_abs;                  // 1: the lvalue is a variable at a fixed address: its accesses are the acquire / release instructions (see load_abs)

i64 label_no;                // label counter
i64 in_cout;                 // 1 while parsing a cout operand: << and >> end it

char^ id_name;           // a copy of the identifier being parsed
i64 in_free_call;            // 1 while the argument of Mem::free is read (a second free says so)

// ---------------------------------------------------------------- lookups

i64 find_local(char^ name) {
    i64 i = lcount - 1;
    while i >= 0 {
        if lname[i * 64] == name[0] && str_eq(lname + i * 64, name) { return i; }
        i -= 1;
    }
    return -1;
}

i64 find_global(char^ name) {
    i64 h = name_hash(name);
    while gt_tab[h] != 0 {
        i64 i = gt_tab[h] - 1;
        if str_eq(gname + i * 64, name) { return i; }
        h = (h + 1) & 65535;
    }
    return -1;
}

// finds a local, else a global; sets the v_* variables
bool lookup_var(char^ name) {
    i64 li = find_local(name);
    if li >= 0 {
        lused[li] = 1;
        v_local = 1;
        v_abs = 0;
        if mt_outer > 0 && li < mt_outer { v_local = 2; }
        v_kind = lkind[li];
        v_elem = lelem[li];
        v_off = loff[li];
        v_ptr = lptr[li];
        v_nd = lnd[li];
        v_cnt = lcnt[li];
        v_tid = ltid[li];
        v_fl32 = lfl32[li];
        v_dyn = ldyn[li];
        v_st1 = lst1[li];
        v_st2 = lst2[li];
        return true;
    }
    i64 gi = find_global(name);
    if gi >= 0 && glocal[gi] == 1 && pass_no >= 2 && gfile[gi] != cur_file_id() { die_help("this variable is local to another file", "it is marked `local` where it is declared: only that file may use it; remove `local` there if it should be public"); }
    if gi >= 0 {
        v_local = 0;
        v_kind = gkind[gi];
        v_elem = gelem[gi];
        v_off = goff[gi];
        v_ptr = gptr[gi];
        v_nd = gnd[gi];
        v_cnt = gcnt[gi];
        v_tid = gtid[gi];
        v_fl32 = 0;
        v_dyn = gdyn[gi];
        v_st1 = gst1[gi];
        v_st2 = gst2[gi];
        v_abs = gabs[gi];
        return true;
    }
    return false;
}

// a new local may not hide a global or repeat a name of its block (called while the token is still
// the name, so the message points at it)
// the reserved words (docs/RESERVED.md is made from these: tools/make_reserved.py reads them with `jexcmp -words`)
char^ words_kw() { return "pool if else while for in return break continue switch case default struct enum class itf using module import defer try catch throw new delete true false null sizeof export operator loop local fn fnv fnf fnd move view xor shl shr self test naked frame interrupt align abi device register clobber raw asm reg goto fnos packed"; }
char^ words_ty() { return "int i64 i32 i16 i8 u8 u16 u32 u64 double float flt f32 f64 bool char void str String f32x4 f64x2 i32x4 i64x2 i8x16 vec2 vec3 vec4 mat3 mat4"; }

i64 opt_wres;                 // 1: -Wreserved-name (off until the tests, libraries and the compiler are clean: 388 + 82 places counted on 2026-12-23)

// is name one of the words of the language (a keyword or a type)? Used by -Wreserved-name (section 141 of the specification)
bool is_reserved_name(char^ name) {
    i64 pass = 0;
    while pass < 2 {
        char^ s = words_kw();
        if pass == 1 { s = words_ty(); }
        i64 i = 0;
        i64 start = 0;
        while true {
            if s[i] == ' ' || s[i] == 0 {
                if i > start {
                    i64 k = 0;
                    bool same = true;
                    while k < i - start {
                        if name[k] != s[start + k] { same = false; break; }
                        k += 1;
                    }
                    if same && name[i - start] == 0 { return true; }
                }
                start = i + 1;
                if s[i] == 0 { break; }
            }
            i += 1;
        }
        pass += 1;
    }
    return false;
}

void check_local_name(char^ name) {
    if name[0] == '.' { return; }
    if opt_wres == 1 && is_reserved_name(name) && !str_eq(name, "self") {
        char rm[200];
        str_copy(@rm, "'", 200);
        append_text(@rm, name);
        append_text(@rm, "' is a reserved word of the language: use another name (a later version refuses it)");
        warn(@rm, "reserved-name");
    }
    if find_global(name) >= 0 { die_name("a local variable hides a global of the same name", name); }
    i64 dup = find_local(name);
    if dup >= scope_base && dup >= 0 {
        begin_msg("error");
        write_err("'");
        write_err(name);
        write_err("' is already declared in this block");
        if dup < 8192 && lw_line[dup] > 0 {
            write_err(" (the first one is on line ");
            write_err_int(lw_line[dup]);
            write_err(")");
        }
        end_msg();
        write_err("  help: use another name, or assign to the variable that exists\n");
        die_end();
    }
}

i64^ lloan;             // a pointer made from an element of a dynamic array (@a[i]): the index of that array local, or -1 (135 m6)
i64^ lloanbad;          // 1 after the array may have moved (push): the next read of the pointer is warned
i64 at_arr_li;               // the array local of the last  @a[i]  that was read (-1: none)
i64^ luninit;           // 1: a scalar declared without a value that nothing has written yet
i64^ lunloop;           // the loop depth where it was declared

// declare a local: bytes = 8 for a scalar, the (rounded) size for an array
void add_local(char^ name, i64 kind, i64 elem, i64 bytes, i64 ptr) {
    if lcount >= 8192 * tbl_mult { die_help("too many local variables", "split the function in two, or keep some values in an array or a struct"); }
    check_local_name(name);
    str_copy(lname + lcount * 64, name, 64);
    lkind[lcount] = kind;
    lelem[lcount] = elem;
    lptr[lcount] = ptr;
    lcnt[lcount] = bytes / size_of(elem);
    ltid[lcount] = ty_tid;
    ldyn[lcount] = ty_dyn;
    lblk[lcount] = cur_blk;
    luninit[lcount] = 0;
    lloan[lcount] = 0 - 1;
    lloanbad[lcount] = 0;
    lused[lcount] = 0;
    lalias[lcount] = 0;
    lwarn[lcount] = 0;
    if track_unused == 1 && (kind == 0 || kind == 1) && elem < 16 && name[0] != '.' {
        lwarn[lcount] = 1;
        lw_line[lcount] = decl_line;
        lw_col[lcount] = decl_col;
        lw_base[lcount] = decl_base;
        lw_ls[lcount] = decl_ls;
    }
    lnd[lcount] = 1;
    lst1[lcount] = 0;
    lst2[lcount] = 0;
    loff[lcount] = frame_bytes;
    i64 hint_flag = 0;
    if kind == 0 && bytes == 8 && ty_tid < 99 { hint_flag = 1; }
    lfl32[lcount] = 0;
    if kind == 0 && elem == 6 && ty_tid == 90 && ptr == 0 && hint_flag == 1 { lfl32[lcount] = 1; }
    lpin[lcount] = 0;
    if hint_flag == 1 && elem == 4 && ptr == 0 && next_pin == 0 { hint_flag = 2; }       // 2: a 32-bit whole number in an 8-byte slot (always read with ldrsw, jc_regs.j rg_slot_use)
    if next_pin > 0 {
        // a pinned variable: the flag of the hint line is 100 + the register (the register pass puts it there)
        if hint_flag == 1 {
            hint_flag = 100 + next_pin;
            lpin[lcount] = next_pin;
        }
        next_pin = 0;
    }
    hint_add(frame_bytes, bytes, hint_flag);
    frame_bytes += (bytes + 7) / 8 * 8;
    lcount += 1;
}

// the hints for the register pass: "offset:size:flag " for every local (flag 1: a plain 8-byte value); the line ";H ..." is written
// at the end of the function (see jc_regs.j)
char^ hint_buf;
i64 hint_len;
void hint_add(i64 off, i64 size, i64 flag) {
    if hint_len > 16300 { hint_len = 16383; return; }
    if hint_len == 16383 { return; }
    char tmp[96];                                                 // the entry is made apart and put at the end (hint_len is the length of hint_buf: no scan)
    tmp[0] = 0;
    append_int(@tmp, off);
    str_copy(@tmp + str_len(@tmp), ":", 2);
    append_int(@tmp, size);
    str_copy(@tmp + str_len(@tmp), ":", 2);
    append_int(@tmp, flag);
    str_copy(@tmp + str_len(@tmp), " ", 2);
    i64 n = str_len(@tmp);
    str_copy(hint_buf + hint_len, @tmp, n + 1);
    hint_len += n;
}

void add_global(char^ name, i64 kind, i64 elem, i64 bytes, i64 ptr) {
    if gcount >= 16384 * tbl_mult { die_help("too many global variables", "keep related values in a struct or an array"); }
    glocal[gcount] = fn_local;
    gfile[gcount] = cur_file_id();
    str_copy(gname + gcount * 64, name, 64);
    gkind[gcount] = kind;
    gelem[gcount] = elem;
    gptr[gcount] = ptr;
    gcnt[gcount] = bytes / size_of(elem);
    gtid[gcount] = ty_tid;
    gdyn[gcount] = ty_dyn;
    gnd[gcount] = 1;
    gst1[gcount] = 0;
    gst2[gcount] = 0;
    bool ro = ro_next == 1 || ro_block == 1 || (ro_file & (1 << lx_depth)) != 0;
    ro_next = 0;
    if name[0] == '.' || name[0] == '_' { ro = false; }
    gro[gcount] = 0;
    if ro {
        // read-only: the variable has pages of its own (a page in front and behind it), the start code protects them (mprotect)
        gro[gcount] = 1;
        gl_bytes += 16;                         // Windows: VirtualProtect writes the old protection just below (gro_a - 8)
        gro_a[gcount] = gl_bytes;
        gl_bytes += 4096;
        goff[gcount] = gl_bytes;
        gl_bytes += (bytes + 7) / 8 * 8;
        gl_bytes += 4096;
        gro_s[gcount] = gl_bytes - gro_a[gcount];
    } else {
        goff[gcount] = gl_bytes;
        gl_bytes += (bytes + 7) / 8 * 8;
    }
    gabs[gcount] = 0;
    gt_add(gcount);
    gcount += 1;
}

void add_ginit(i64 off, i64 val) {
    if ginit_count >= 262144 * tbl_mult { die("too many global initializers"); }
    ginit_off[ginit_count] = off;
    ginit_val[ginit_count] = val;
    ginit_count += 1;
}

// ------------------------------------------------------------ code helpers

i64 new_label() {
    label_no += 1;
    return label_no;
}

void place_label(i64 n) {
    emit_lab(n);
    emit_str(":\n");
}

void jump(i64 n) {
    emit_str("b ");
    emit_lab(n);
    emit_nl();
}

// "b.eq L12" and friends
void jump_if(char^ cond, i64 n) {
    emit_str("b.");
    emit_str(cond);
    emit_ch(' ');
    emit_lab(n);
    emit_nl();
}

// "text <number>"
void ins_n(char^ text, i64 n) {
    emit_str(text);
    emit_int(n);
    emit_nl();
}

// "ldr x0, [x29, #16]"  (op, register, base, offset)
void ins_mem(char^ op, char^ rg, char^ base, i64 off) {
    emit_str(op);
    emit_ch(' ');
    emit_str(rg);
    emit_str(", [");
    emit_str(base);
    emit_str(", #");
    emit_int(off);
    emit_str("]\n");
}

void push_x0() {
    emit_line("sub sp, sp, #16");
    emit_line("str x0, [sp, #0]");
}

// x1 = top of the stack, x0 unchanged ... then drop it
void pop_x1() {
    emit_line("ldr x1, [sp, #0]");
    emit_line("add sp, sp, #16");
}

// the register that a variable's offset is relative to: 1 = x29 (this function), 2 = x26 (the function
// around a #multitask loop), 0 = x28 (globals)
char^ base_of(i64 loc) {
    if loc == 1 { return "x29"; }
    if loc == 2 { return "x26"; }
    return "x28";
}

char^ var_base() {
    return base_of(v_local);
}

// the address of the variable (array start / scalar slot) into x0
void addr_of_var() {
    if v_abs == 1 { ins_n("mov x0, ", v_off); return; }
    emit_str("add x0, ");
    emit_str(var_base());
    emit_str(", #");
    emit_int(v_off);
    emit_nl();
}

// a variable at a fixed address of the machine (a register of the hardware): every read and every write in the text is one access made with the
// acquire / release instructions, which no pass of the compiler joins, moves, repeats or drops
void load_abs() {
    ins_n("mov x16, ", v_off);
    i64 sz = size_of(v_elem);
    if sz == 1 { emit_line("ldarb x0, [x16]"); if v_elem == 1 { emit_line("sxtb x0, x0"); } }
    else if sz == 2 { emit_line("ldarh x0, [x16]"); if v_elem == 5 { emit_line("sxth x0, x0"); } }
    else if sz == 4 { emit_line("ldarw x0, [x16]"); if v_elem == 4 { emit_line("sxtw x0, x0"); } }
    else { emit_line("ldar x0, [x16]"); }
}

void store_abs() {
    ins_n("mov x16, ", v_off);
    i64 sz = size_of(v_elem);
    if sz == 1 { emit_line("stlrb x0, [x16]"); }
    else if sz == 2 { emit_line("stlrh x0, [x16]"); }
    else if sz == 4 { emit_line("stlrw x0, [x16]"); }
    else { emit_line("stlr x0, [x16]"); }
}

// load the value of a scalar variable into x0
void load_scalar() {
    if v_abs == 1 { load_abs(); return; }
    char lop[8];
    str_copy(@lop, "ldr", 8);
    if v_elem == 1 { str_copy(@lop, "ldrsb", 8); }
    if v_elem == 2 { str_copy(@lop, "ldrb", 8); }
    if v_elem == 4 { str_copy(@lop, "ldrsw", 8); }
    if v_elem == 11 { str_copy(@lop, "ldrb", 8); }
    if v_elem == 12 { str_copy(@lop, "ldrw", 8); }
    if v_elem == 5 { str_copy(@lop, "ldrsh", 8); }
    if v_elem == 14 { str_copy(@lop, "ldrh", 8); }
    ins_mem(@lop, "x0", var_base(), v_off);
}

// bytes taken by one value of a width code: 1 i8, 2 char, 3 bool, 4 i32, 8 int
i64 size_of(i64 code) {
    if code >= 400 { return 8; }         // 400 + c : a pointer to a pointer to c
    if code >= 16 { return ssize[code - 16]; }
    if code == 8 || code == 9 || code == 7 || code == 13 { return 8; }
    if code == 6 || code == 4 || code == 12 { return 4; }
    if code == 5 || code == 14 { return 2; }
    return 1;
}

// store x0 into a scalar variable (wrapped to its width first)
void store_scalar() {
    if v_abs == 1 { store_abs(); return; }
    if v_elem == 1 { emit_line("sxtb x0, x0"); }
    if v_elem == 2 { emit_line("uxtb x0, x0"); }
    if v_elem == 4 { emit_line("sxtw x0, x0"); }
    if v_elem == 11 { emit_line("uxtb x0, x0"); }
    if v_elem == 12 { emit_line("uxtw x0, x0"); }
    if v_elem == 5 { emit_line("sxth x0, x0"); }
    if v_elem == 14 { emit_line("uxth x0, x0"); }
    ins_mem("str", "x0", var_base(), v_off);
}

// x0 = the value of the given width code at the address held in x0
i64 tail_start;              // where the last line of out_buf starts (set by tail_add_base)
i64 tail_base;               // 28 or 29 : the base register of that line

// is the last line written "add x0, x29, #N" (or x28)? then N, else -1 (the line has to be the very last thing written: no label between)
i64 tail_add_base() {
    i64 e = out_len;
    if e < 16 || out_buf[e - 1] != 10 { return 0 - 1; }
    i64 st = e - 1;
    while st > 0 && out_buf[st - 1] != 10 { st -= 1; }
    char^ want = "add x0, x2";
    i64 i = 0;
    while want[i] != 0 {
        if out_buf[st + i] != want[i] { return 0 - 1; }
        i += 1;
    }
    i64 bch = out_buf[st + i];
    if bch != '8' && bch != '9' { return 0 - 1; }
    char^ rest = ", #";
    i64 k = st + i + 1;
    i64 j = 0;
    while rest[j] != 0 {
        if out_buf[k + j] != rest[j] { return 0 - 1; }
        j += 1;
    }
    k = k + j;
    if k >= e - 1 { return 0 - 1; }
    i64 n = 0;
    while k < e - 1 {
        i64 c = out_buf[k];
        if c < '0' || c > '9' { return 0 - 1; }
        n = n * 10 + (c - '0');
        k += 1;
    }
    tail_start = st;
    tail_base = 20 + (bch - '0');
    return n;
}

// is the last line written "ldr x0, [x29, #N]" (or x28, 8-byte)? then N (and tail_start, tail_base are set), else -1
i64 tail_ldr_base() {
    i64 e = out_len;
    if e < 16 || out_buf[e - 1] != 10 { return 0 - 1; }
    i64 st = e - 1;
    while st > 0 && out_buf[st - 1] != 10 { st -= 1; }
    char^ want = "ldr x0, [x2";
    i64 i = 0;
    while want[i] != 0 {
        if out_buf[st + i] != want[i] { return 0 - 1; }
        i += 1;
    }
    i64 bch = out_buf[st + i];
    if bch != '8' && bch != '9' { return 0 - 1; }
    char^ rest = ", #";
    i64 k = st + i + 1;
    i64 j = 0;
    while rest[j] != 0 {
        if out_buf[k + j] != rest[j] { return 0 - 1; }
        j += 1;
    }
    k = k + j;
    i64 n = 0;
    while k < e - 2 {
        i64 c = out_buf[k];
        if c < '0' || c > '9' { return 0 - 1; }
        n = n * 10 + (c - '0');
        k += 1;
    }
    if out_buf[e - 2] != ']' { return 0 - 1; }
    if n >= 4096 || n % 8 != 0 { return 0 - 1; }
    tail_start = st;
    tail_base = 20 + (bch - '0');
    return n;
}

// "add x0, x29, #N" just before, then the load becomes one instruction: ldr x0, [x29, #N]
bool load_direct(char^ op, i64 scale) {
    i64 n = tail_add_base();
    if n < 0 || n >= 4096 || n % scale != 0 { return false; }
    out_len = tail_start;
    emit_str(op);
    emit_str(" x0, [x");
    emit_int(tail_base);
    emit_str(", #");
    emit_int(n);
    emit_str("]\n");
    return true;
}

void load_through(i64 code) {
    if lv_abs == 1 {
        lv_abs = 0;
        if code == 6 { code = 4; }
        if code == 7 || code == 13 { code = 8; }
        if code == 11 { code = 2; }
        emit_line("mov x16, x0");
        if code == 1 { emit_line("ldarb x0, [x16]"); emit_line("sxtb x0, x0"); }
        else if code == 5 { emit_line("ldarh x0, [x16]"); emit_line("sxth x0, x0"); }
        else if code == 14 { emit_line("ldarh x0, [x16]"); }
        else if code == 12 { emit_line("ldarw x0, [x16]"); }
        else if code == 4 { emit_line("ldarw x0, [x16]"); emit_line("sxtw x0, x0"); }
        else if code == 8 { emit_line("ldar x0, [x16]"); }
        else { emit_line("ldarb x0, [x16]"); }
        return;
    }
    if code == 6 { code = 4; }
    if code == 7 || code == 13 { code = 8; }
    if code == 11 { code = 2; }
    if code == 1 {
        if !load_direct("ldrsb", 1) { emit_line("ldrsb x0, [x0, #0]"); }
    } else if code == 5 {
        if !load_direct("ldrsh", 2) { emit_line("ldrsh x0, [x0, #0]"); }
    } else if code == 14 {
        if !load_direct("ldrh", 2) { emit_line("ldrh x0, [x0, #0]"); }
    } else if code == 12 {
        if !load_direct("ldrw", 4) { emit_line("ldrw x0, [x0, #0]"); }
    } else if code == 4 {
        if !load_direct("ldrsw", 4) { emit_line("ldrsw x0, [x0, #0]"); }
    } else if code == 8 {
        if !load_direct("ldr", 8) { emit_line("ldr x0, [x0, #0]"); }
    } else {
        if !load_direct("ldrb", 1) { emit_line("ldrb x0, [x0, #0]"); }
    }
}

i64 lv_fl32;                 // 1: the lvalue is a scalar float local (see lfl32): the whole 8-byte slot is read and written
// the width code to read or write the lvalue with: a float local is a whole 8-byte slot
i64 fl32_code(i64 code) {
    if lv_fl32 == 1 && code == 6 { return 8; }
    return code;
}

// x0 = the value of the given width code at the address in x3
void load_from_x3(i64 code) {
    if lv_abs == 1 {
        emit_line("mov x0, x3");
        load_through(code);
        return;
    }
    if code == 6 { code = 4; }
    if code == 7 || code == 13 { code = 8; }
    if code == 11 { code = 2; }
    if code == 1 {
        emit_line("ldrsb x0, [x3, #0]");
    } else if code == 5 {
        emit_line("ldrsh x0, [x3, #0]");
    } else if code == 14 {
        emit_line("ldrh x0, [x3, #0]");
    } else if code == 12 {
        emit_line("ldrw x0, [x3, #0]");
    } else if code == 4 {
        emit_line("ldrsw x0, [x3, #0]");
    } else if code == 8 {
        emit_line("ldr x0, [x3, #0]");
    } else {
        emit_line("ldrb x0, [x3, #0]");
    }
}

// store x1 at the address in x3 (width code)
void store_through(i64 code) {
    if lv_abs == 1 {
        lv_abs = 0;
        if code == 7 || code == 13 { code = 8; }
        if code == 6 || code == 12 { code = 4; }
        emit_line("mov x16, x3");
        if code == 8 { emit_line("stlr x1, [x16]"); }
        else if code == 5 || code == 14 { emit_line("stlrh x1, [x16]"); }
        else if code == 4 { emit_line("stlrw x1, [x16]"); }
        else { emit_line("stlrb x1, [x16]"); }
        return;
    }
    if code == 7 || code == 13 { code = 8; }
    if code == 6 || code == 12 { code = 4; }
    if code == 8 {
        emit_line("str x1, [x3, #0]");
    } else if code == 5 || code == 14 {
        emit_line("strh x1, [x3, #0]");
    } else if code == 4 {
        emit_line("strw x1, [x3, #0]");
    } else {
        emit_line("strb x1, [x3, #0]");
    }
}

// the width an operation on two operands is done in: a plain number takes the
// other side's width, otherwise the wider one
i64 res_w(i64 a, i64 b) {
    i64 r = a;
    if a == 0 { r = b; }
    else if b != 0 && size_of(b) > size_of(a) { r = b; }
    if r == 2 || r == 3 || r == 9 { r = 8; }      // char / bool / text arithmetic is int arithmetic
    return r;
}

// wrap x0 to a signed small width (i8, i32) and remember it as the result width
// the width of an operand for the result of an arithmetic: a number written in the program (type 96) adapts to the other operand, so it counts as 0
i64 lit_w(i64 ty, i64 w) {
    if ty == 96 { return 0; }
    return w;
}
i64 uns_op;                  // 1: the next arith() works on unsigned numbers
void wrap_result(i64 w) {
    // arithmetic of 32-bit (or narrower) signed whole numbers is int arithmetic: the result is cut at 32 bits here, where it is made (as C does);
    // the optimiser drops a cut that a value cannot need. 64-bit values are not touched. -irdbg 140737488355328 turns the cut off.
    if (w == 4 || w == 1 || w == 5) && uns_op == 0 && wrap32_off == 0 { emit_line("sxtw x0, x0"); ex_w = 4; return; }
    ex_w = 8;
}

// the token is "[" : parses [i], [i][j] or [i][j][k] and leaves the element
// number (counted from the start of the array) in x0
i64 chk_cnt;                 // for the next index chain: elements of the array (0 = unknown)
i64 chk_len_off;             // ... or: the frame/global offset of the hidden length (-1 = none)
i64 chk_len_local;

// -d : x0 = the index; stop with a message if it is not below `size`
// (size is a constant, or in x2 already when size < 0)
void emit_bounds(i64 size) {
    if opt_debug == 0 { return; }
    if size == 0 { return; }
    i64 lok = new_label();
    if size > 0 { ins_n("mov x2, ", size); }
    emit_line("cmp x0, x2");
    jump_if("lo", lok);
    emit_line("mov x1, x2");
    emit_line("bl j2k_oob");
    place_label(lok);
    used_oob = 1;
}

// the check of one index: dimension number k of nd, with the size from the plan above
void check_index(i64 k, i64 nd, i64 cnt, i64 st1, i64 st2, i64 len_off, i64 len_local) {
    if opt_debug == 0 { return; }
    if len_off >= 0 {
        ins_mem("ldr", "x2", base_of(len_local), len_off);
        emit_bounds(0 - 1);
        return;
    }
    if cnt <= 0 { return; }
    i64 size = cnt;
    if nd == 2 && k == 0 { size = cnt / st1; }
    if nd == 2 && k == 1 { size = st1; }
    if nd == 3 && k == 0 { size = cnt / st1; }
    if nd == 3 && k == 1 { size = st1 / st2; }
    if nd == 3 && k == 2 { size = st2; }
    emit_bounds(size);
}

// a literal index of a fixed array that is not below the size: an error at compile time
void check_const_index(i64 lit, i64 lv, i64 k, i64 nd, i64 cnt, i64 st1, i64 st2, i64 len_off) {
    if lit == 0 || len_off >= 0 || cnt <= 0 || pass_no < 2 { return; }
    i64 size = cnt;
    if nd == 2 && k == 0 { size = cnt / st1; }
    if nd == 2 && k == 1 { size = st1; }
    if nd == 3 && k == 0 { size = cnt / st1; }
    if nd == 3 && k == 1 { size = st1 / st2; }
    if nd == 3 && k == 2 { size = st2; }
    if size <= 0 || lv < size { return; }
    char m[200];
    str_copy(@m, "index ", 200);
    append_int(@m, lv);
    append_text(@m, " is out of range: the array has ");
    append_int(@m, size);
    if size == 1 { append_text(@m, " element (the only index is 0)"); }
    else {
        append_text(@m, " elements (the indexes are 0..");
        append_int(@m, size - 1);
        append_text(@m, ")");
    }
    die(@m);
}

void parse_index_chain() {
    i64 nd = v_nd;
    i64 st1 = v_st1;
    i64 st2 = v_st2;
    i64 cnt = chk_cnt;
    i64 len_off = chk_len_off;
    i64 len_local = chk_len_local;
    chk_cnt = 0;
    chk_len_off = 0 - 1;
    next();
    i64 lit = 0;
    i64 lv = 0;
    i64 sq = tok_seq;
    if tok_kind == T_NUM && tok_float == 0 { lit = 1; lv = tok_num; }
    parse_expr();
    if tok_seq != sq + 1 { lit = 0; }
    expect("]");
    check_const_index(lit, lv, 0, nd, cnt, st1, st2, len_off);
    check_index(0, nd, cnt, st1, st2, len_off, len_local);
    if nd > 1 {
        ins_n("mov x1, ", st1);
        emit_line("mul x0, x0, x1");
        push_x0();
        if !tok_is("[") { die_help("this array needs more indexes", "write one index for each dimension: a[i][j]"); }
        next();
        lit = 0;
        sq = tok_seq;
        if tok_kind == T_NUM && tok_float == 0 { lit = 1; lv = tok_num; }
        parse_expr();
        if tok_seq != sq + 1 { lit = 0; }
        expect("]");
        check_const_index(lit, lv, 1, nd, cnt, st1, st2, len_off);
        check_index(1, nd, cnt, st1, st2, len_off, len_local);
        if nd == 3 {
            ins_n("mov x1, ", st2);
            emit_line("mul x0, x0, x1");
        }
        pop_x1();
        emit_line("add x0, x0, x1");
        if nd == 3 {
            push_x0();
            if !tok_is("[") { die_help("this array needs more indexes", "write one index for each dimension: a[i][j]"); }
            next();
            lit = 0;
            sq = tok_seq;
            if tok_kind == T_NUM && tok_float == 0 { lit = 1; lv = tok_num; }
            parse_expr();
            if tok_seq != sq + 1 { lit = 0; }
            expect("]");
            check_const_index(lit, lv, 2, nd, cnt, st1, st2, len_off);
            check_index(2, nd, cnt, st1, st2, len_off, len_local);
            pop_x1();
            emit_line("add x0, x0, x1");
        }
    }
    v_nd = nd;
    v_st1 = st1;
    v_st2 = st2;
}

// ------------------------------------------------------------ string literals

// the text of a string literal goes into the global area (stored at
// startup); the expression is its address
// the text (len characters) goes into the global block; x0 = its address
// the literals that the text path placed in the function being compiled (offset, length, bytes): the lowering from the tree finds its
// literals here instead of placing them again. ll_on is set by the probe of the tree.
i64 ll_on;
i64 ll_n;
i64^ ll_off;
i64^ ll_len;
i64^ ll_at;
i64^ ll_used;
i64^ ll_fn;                // the function (its number in fname) that placed it
i64 ll_cur;                      // the function being compiled
i64 ll_tn;
char^ ll_txt;
i64 ll_over;
char^ at_spool;          // the literals of the trees (the node holds the offset and the length)
i64 at_spn;

void place_text(char^ text, i64 len) {
    i64 off = (gl_bytes + 7) / 8 * 8;
    if ll_on == 1 {
        if ll_n >= 16384 || ll_tn + len + 1 > 1048576 {
            ll_over = 1;
        } else {
            ll_off[ll_n] = off;
            ll_len[ll_n] = len;
            ll_fn[ll_n] = ll_cur;
            ll_at[ll_n] = ll_tn;
            i64 q = 0;
            while q < len {
                ll_txt[ll_tn + q] = text[q];
                q += 1;
            }
            ll_tn += len;
            ll_n += 1;
        }
    }
    i64 size = (len + 8) / 8 * 8;
    gl_bytes = off + size;
    i64 k = 0;
    while k < size {
        i64 chunk = 0;
        i64 b = 7;
        while b >= 0 {
            chunk = chunk * 256;
            if k + b < len { chunk = chunk + text[k + b]; }
            b -= 1;
        }
        if chunk != 0 { add_ginit(off + k, chunk); }
        k += 8;
    }
    emit_line("mov x0, x28");
    ins_n("add x0, x0, #", off);
}

void gen_string() {
    place_text(tok_str, tok_str_len);
    next();
}

// ------------------------------------------------------------------- calls

// arguments are evaluated in order and pushed; then popped into x0..x{n-1}
i64 call_fi = -1;             // function of the call being parsed (-1 = unknown)
i64 call_sig = -1;             // signature of the indirect call being parsed (-1 = none)
i64 call_skip;               // leading parameters not written in the call (self)
i64 arr_call_mask = 0;          // bit k: the argument k of the call being parsed is an array

// an argument for an array parameter: a string or an array name; pushes its
// address and its length
void parse_array_arg() {
    if tok_kind == T_STR {
        i64 sl = tok_str_len + 1;
        gen_string();
        push_x0();
        ins_n("mov x0, ", sl);
        push_x0();
        return;
    }
    if tok_kind != T_IDENT { die("an array was expected for this parameter"); }
    char aa_name[256];
    str_copy(@aa_name, tok_text, 256);
    next();
    if !lookup_var(@aa_name) { die_name("unknown name", @aa_name); }
    if v_kind != 1 { die_name("this argument must be an array, but this is not one:", @aa_name); }
    addr_of_var();
    push_x0();
    ins_n("mov x0, ", v_cnt);
    push_x0();
}

// a call with more or fewer arguments than the function declares: an error (the message says both numbers)
// "argument N of 'f': " (or nothing) before a message about the type of a value
void write_arg_ctx() {
    if arg_ctx_fi >= 0 {
        write_err("argument ");
        write_err_int(arg_ctx_no);
        write_err(" of '");
        write_err(fname + arg_ctx_fi * 64);
        write_err("': ");
    }
}

// the names of the struct st: fields (kind 0) or methods (kind 1), at most 8, in a help line
void write_member_names(i64 st, i64 kind) {
    i64 shown = 0;
    if kind == 0 {
        i64 f = sfirst[st];
        i64 last = sfirst[st] + snf[st];
        while f < last && shown < 8 {
            if shown > 0 { write_err(", "); }
            write_err(fldname + f * 64);
            shown += 1;
            f += 1;
        }
    } else {
        i64 k = 0;
        i64 pl = str_len(sname + st * 64);
        while k < fcount && shown < 8 {
            char^ nm = fname + k * 64;
            bool same = true;
            i64 c = 0;
            while c < pl {
                if nm[c] != sname[st * 64 + c] { same = false; }
                c += 1;
            }
            if same && nm[pl] == '_' && nm[pl + 1] == '_' && nm[pl + 2] != '_' && fbuiltin[k] == 0 {
                if shown > 0 { write_err(", "); }
                write_err(@nm[pl + 2]);
                shown += 1;
            }
            k += 1;
        }
    }
    if shown == 0 { write_err("(none)"); }
}

// the struct st has no field / method `name`
void die_no_member(i64 st, i64 kind, char^ name) {
    begin_msg("error");
    write_err("the struct '");
    write_err(sname + st * 64);
    if kind == 0 { write_err("' has no field '"); } else { write_err("' has no method '"); }
    write_err(name);
    write_err("'");
    end_msg();
    sug_best = 99;
    sug_buf[0] = 0;
    write_err("  help: the ");
    if kind == 0 { write_err("fields"); } else { write_err("methods"); }
    write_err(" of '");
    write_err(sname + st * 64);
    write_err("' are: ");
    write_member_names(st, kind);
    write_err("\n");
    die_end();
}

void check_arg_count(i64 fi, i64 skip, i64 given) {
    if fi < 0 || pass_no < 2 { return; }
    i64 want = fnpar[fi] - skip;
    if want < 0 || given == want { return; }
    char m[300];
    str_copy(@m, "'", 4);
    i64 at = str_len(@m);
    append_text(@m, fname + fi * 64);
    // a method is stored as Struct__name: write it as Struct::name
    while m[at] != 0 {
        if m[at] == '_' && m[at + 1] == '_' && at > 1 {
            m[at] = ':';
            m[at + 1] = ':';
            at += 1;
        }
        at += 1;
    }
    append_text(@m, "' takes ");
    append_int(@m, want);
    if want == 1 { append_text(@m, " argument, but "); } else { append_text(@m, " arguments, but "); }
    append_int(@m, given);
    if given == 1 { append_text(@m, " was given"); } else { append_text(@m, " were given"); }
    die(@m);
}

// the parameters that the call left out and that have a default value get it now (pushed like arguments); returns how many
i64 fill_defaults(i64 pfi, i64 pskip, i64 argno) {
    i64 added = 0;
    if pfi < 0 || pass_no < 2 || fdefn[pfi] == 0 { return 0; }
    i64 pk = argno + pskip;
    while pk >= fdefn[pfi] - 1 && pk < fnpar[pfi] {
        ins_n("mov x0, ", fdefv[pfi * 128 + pk]);
        push_x0();
        added += 1;
        pk += 1;
    }
    return added;
}

i64 parse_args() {
    i64 n = 0;
    i64 amask = arr_call_mask;
    arr_call_mask = 0;
    i64 pfi = call_fi;
    i64 pskip = call_skip;
    i64 psig = call_sig;
    call_sig = 0 - 1;
    call_fi = 0 - 1;
    call_skip = 0;
    i64 argno = 0;
    if tok_is(")") {
        i64 d0 = fill_defaults(pfi, pskip, 0);
        check_arg_count(pfi, pskip, d0);
        next();
        return d0;
    }
    while true {
        if (amask >> argno) % 2 == 1 {
            parse_array_arg();
            n += 2;
        } else {
            arr_fresh = 0;
            bool a_move = tok_is("move") && lc_after_space_lex() == '(' && find_func("move") < 0;      // own(p) is read as move(p) (jc_lex.j)
            parse_expr();
            if pfi >= 0 && argno + pskip < 128 && fpown[pfi * 128 + argno + pskip] == 1 && !a_move {
                die_help("this parameter takes the ownership (it is an own parameter)", "give it away at the call: write own(p)  (or move(p)); a plain name only lends");
            }
            if arr_fresh == 1 && ex_ty == 99 && ex_dyn != 0 && pfi >= 0 && cond_depth == 0 && (tok_is(",") || tok_is(")")) {
                // an array that a call gave goes to a function that only looks at it: a hidden slot frees it at the end of the statement (as for f().len)
                i64 atk = 7;
                if is_strarr_dyn(ex_dyn) { atk = 9; }
                ty_tid = 0;
                add_local(".t", 0, 8, 8, 0);
                i64 atoff = loff[lcount - 1];
                ins_mem("str", "x0", "x29", atoff);
                own_add(atoff, atk, 0);
            }
            arr_fresh = 0;
            if pfi >= 0 && argno + pskip < 8 && fpstr[pfi * 8 + argno + pskip] == 1 && ex_ty != 80 && ex_w == 9 {
                rt_call("__Str__from");      // a text for a String parameter: a temporary String is made
                str_temp();
            }
            if pfi >= 0 && argno + pskip < fnpar[pfi] && argno + pskip < 8 {
                i64 pidx = pfi * 8 + argno + pskip;
                arg_ctx_fi = pfi;
                arg_ctx_no = argno + 1;
                if fpstr[pidx] == 2 { no_num_for_ptr(); }
                if fpstr[pidx] == 0 && fptid[pidx] == 0 && farr[pfi] == 0 { no_text_for_int(0); }
                check_assign(fptid[pidx]);
                arg_ctx_fi = 0 - 1;
            }
            if pfi >= 0 && argno + pskip >= 8 && argno + pskip < 128 && argno + pskip < fnpar[pfi] {
                arg_ctx_fi = pfi;
                arg_ctx_no = argno + 1;
                check_assign(fptid2[pfi * 120 + argno + pskip - 8]);          // a decimal number for a float parameter (the 9th, ...) is made a float, as for the first eight
                arg_ctx_fi = 0 - 1;
            }
            if psig >= 0 && argno < sig_n[psig] { check_assign(sig_p[psig * 16 + argno]); }
            if pfi >= 0 && argno + pskip < 8 && fptid[pfi * 8 + argno + pskip] >= 100 && ex_ty >= 100 && struct_has_free(ex_ty - 100) {
                // a value that frees itself is moved into the call: a fresh value goes as it is, a local variable is
                // copied to a temporary and emptied now (so that a throw in the call cannot free it twice)
                i64 how = struct_source(ex_ty - 100);
                if how == 2 {
                    i64 src_off = own_src_off;
                    i64 ssz = ssize[ex_ty - 100];
                    ty_tid = 0;
                    add_local("..moved", 0, 16 + ex_ty - 100, ssz, 0);
                    i64 tmp_at = loff[lcount - 1];
                    ins_n("add x3, x29, #", tmp_at);
                    ins_n("mov x2, ", ssz);
                    emit_copy_call(ex_ty - 100);
                    emit_zero_local(src_off, ssz);
                    i64 oi2 = own_find(src_off);
                    if oi2 >= 0 && own_blk[oi2] == cur_blk { own_moved[oi2] = 1; }
                    ins_n("add x0, x29, #", tmp_at);
                }
            }
            push_x0();
            n += 1;
        }
        argno += 1;
        if n > 128 { die_help("too many arguments (128 at most)", "pass a struct or a pointer to a struct instead of many values"); }
        if tok_is(",") {
            next();
        } else {
            break;
        }
    }
    i64 dn = fill_defaults(pfi, pskip, argno);
    check_arg_count(pfi, pskip, argno + dn);
    expect(")");
    return n + dn;
}

// loads the pushed arguments into x0..x7. With 8 or fewer the stack slots are given back here;
// with more, the slots stay (the callee reads arguments 9.. from them, on the stack of its own
// thread) and the caller drops them after the call (see drop_args).
void pop_args(i64 n) {
    i64 i = n - 1;
    i64 slot = 0;
    while i >= 0 {
        if i < 8 {
            emit_str("ldr x");
            emit_int(i);
            emit_str(", [sp, #");
            emit_int(slot * 16);
            emit_str("]\n");
        }
        slot += 1;
        i -= 1;
    }
    if n > 0 && n <= 8 {
        emit_str("add sp, sp, #");
        emit_int(n * 16);
        emit_nl();
    }
}

// after the call: give the argument slots back when there were more than 8
void drop_args(i64 n) {
    if n > 8 { ins_n("add sp, sp, #", n * 16); }
}

// a plain call name that is not a function of its own may be a static method of
// a struct made visible by "using": id_name becomes Struct__name
void resolve_callee() {
    if find_func(id_name) >= 0 { return; }
    if gen_is_template(id_name) {
        gen_infer_call();                // a generic called without <...>: T comes from the arguments
        return;
    }
    if str_eq(id_name, "syscall") || str_eq(id_name, "argc") || str_eq(id_name, "arg") { return; }
    i64 k = 0;
    i64 found = 0 - 1;
    while k < scount {
        if us_g[k] == 1 || us_l[k] == 1 {
            char rc_full[256];
            str_copy(@rc_full, sname + k * 64, 64);
            str_copy(@rc_full + str_len(@rc_full), "__", 4);
            str_copy(@rc_full + str_len(@rc_full), id_name, 100);
            if find_func(@rc_full) >= 0 {
                if found >= 0 && pass_no >= 2 {
                    char amb[200];
                    str_copy(@amb, "the name is in several modules that are in use (", 200);
                    append_text(@amb, sname + found * 64);
                    append_text(@amb, " and ");
                    append_text(@amb, sname + k * 64);
                    append_text(@amb, "): write Module::name");
                    die_name(@amb, id_name);
                }
                if found < 0 { found = k; }
            }
        }
        k += 1;
    }
    if found < 0 {
        char rc_u1[256];
        if us1_resolve(id_name, @rc_u1) { str_copy(id_name, @rc_u1, 256); return; }
    }
    if found >= 0 {
        char rc_one[256];
        str_copy(@rc_one, sname + found * 64, 64);
        str_copy(@rc_one + str_len(@rc_one), "__", 4);
        str_copy(@rc_one + str_len(@rc_one), id_name, 100);
        str_copy(id_name, @rc_one, 256);
    }
}

// ---------------------------------------------- owners
// is block `a` a strict ancestor of block `b` (an enclosing block)?
bool blk_encloses(i64 a, i64 b) {
    i64 x = blk_parent[b];
    while true {
        if x == a { return true; }
        if x == 0 { return false; }
        x = blk_parent[x];
    }
    return false;
}

// the local variable at frame offset off: the block it was declared in (-1 = unknown)
i64 local_blk(i64 off) {
    i64 i = lcount - 1;
    while i >= 0 {
        if loff[i] == off { return lblk[i]; }
        i -= 1;
    }
    return 0 - 1;
}

i64 own_find(i64 off) {
    i64 i = own_count - 1;
    while i >= 0 {
        if own_off[i] == off { return i; }
        i -= 1;
    }
    return -1;
}

// An owner is also entered in the cleanup chain of the thread (the head is at [x27 + 784]): a record of
// 4 words in the frame [next, address of the slot, routine, mode]. When a throw leaves the function the
// chain is walked and everything that was not freed yet is freed (mode 0: the routine gets the value in the
// slot, mode 1: it gets the address of the slot, a struct with free(self)). Leaving a block takes the
// records out again (own_unlink).
// an array of structs that free themselves is freed by a small routine made for the struct: S__free_arr (x0 = the array)
i64^ thunk_need;
void free_thunk_name(char^ fun, i64 sidx) {
    str_copy(fun, sname + sidx * 64, 64);
    append_text(fun, "__free_arr");
    thunk_need[sidx] = 1;
    char sf[128];
    str_copy(@sf, sname + sidx * 64, 64);
    append_text(@sf, "__free");
    note_call(@sf);
    note_call("__Arr__free_each");
}

// The ownership events of the function being compiled (pass 3, while ll_on is 1), kept for the lowering from the tree: the text parser
// decides what is owned and where it is freed; the tree path makes the same frees from this list and refuses the function when the
// list does not match what it sees. Types: 1 an owner was added (a off, b kind, c aux, d the cleanup record), 2 a place where the
// owners are freed (a: 1 end of a block, 2 return, 3 break, 4 continue, 5 end of the function; b the number of the block / statement;
// c the cleanup record to go back to; d how many owners), 3 one owner freed there (a off, b kind, c aux), 4 a variable became null (a off).
i64 ow_n;
i64^ ow_fn;
i64^ ow_ty;
i64^ ow_a;
i64^ ow_b;
i64^ ow_c;
i64^ ow_d;
i64 ow_trace;                    // -ast2: say every event
i64 ow_nk;                       // set before emit_owner_null: why (1 returned, 2 freed by a call, 3 stored somewhere, 4 move(p)); 0 = other
i64 ow_site;                     // set by the caller of own_free_from: the kind of place, 0 = not one the tree knows
i64 ow_id;
i64 ow_retn;                     // the return statements / the break and continue statements seen so far in this function
i64 ow_brkn;

void ow_add(i64 ty, i64 a, i64 b, i64 c, i64 d) {
    if ll_on != 1 { return; }
    if ow_n >= 16384 {
        ll_over = 1;
        return;
    }
    if ow_trace == 1 {
        write_err("own ");
        write_err(fname + ll_cur * 64);
        write_err(": ");
        write_err_int(ty);
        write_err(" ");
        write_err_int(a);
        write_err(" ");
        write_err_int(b);
        write_err(" ");
        write_err_int(c);
        write_err(" ");
        write_err_int(d);
        write_err("\n");
    }
    ow_fn[ow_n] = ll_cur;
    ow_ty[ow_n] = ty;
    ow_a[ow_n] = a;
    ow_b[ow_n] = b;
    ow_c[ow_n] = c;
    ow_d[ow_n] = d;
    ow_n += 1;
}

void own_add(i64 off, i64 kind, i64 aux) {
    if own_count >= 256 * tbl_mult { die("too many owning variables in one function"); }
    if kind != 2 && kind != 6 && kind != 7 && kind != 9 { str_flush(stmt_t0, 1); }       // Strings made by this statement go first: the records must be in order
    own_off[own_count] = off;
    own_kind[own_count] = kind;
    own_aux[own_count] = aux;
    own_blk[own_count] = cur_blk;
    own_moved[own_count] = 0;
    own_rec[own_count] = frame_bytes;
    ow_add(1, off, kind, aux, frame_bytes);
    frame_bytes += 32;
    char fun[128];
    i64 mode = 0;
    if kind == 5 {
        mode = 2;                            // a deferred statement: aux is the label of its code, off is not used
    } else if kind == 0 {
        str_copy(@fun, "Mem__free", 128);
    } else if kind == 3 || kind == 9 {
        str_copy(@fun, "__Str__free_all", 128);
    } else if kind == 4 || kind == 6 {
        str_copy(@fun, sname + aux * 64, 64);
        append_text(@fun, "__free");
        mode = 1;
    } else if kind == 11 {
        str_copy(@fun, "__Arr__free_rows", 128);
    } else if kind == 12 {
        str_copy(@fun, "__Str__free_rows", 128);
    } else if kind == 10 {
        // an array of structs that free themselves: every element is freed, then the array (see free_thunk)
        free_thunk_name(@fun, aux);
    } else {
        str_copy(@fun, "__Arr__free", 128);
    }
    if kind != 5 { note_call(@fun); }
    ins_n("add x1, x29, #", own_rec[own_count]);
    emit_line("ldr x2, [x27, #784]");
    emit_line("str x2, [x1, #0]");
    if kind == 5 {
        emit_line("str x29, [x1, #8]");      // the frame the code works on
        emit_str("adr x2, ");
        emit_lab(aux);
        emit_nl();
    } else {
        ins_n("add x2, x29, #", off);
        emit_line("str x2, [x1, #8]");
        emit_str("adr x2, ");
        emit_line(@fun);
    }
    emit_line("str x2, [x1, #16]");
    ins_n("mov x2, ", mode);
    emit_line("str x2, [x1, #24]");
    emit_line("str x1, [x27, #784]");
    own_count += 1;
}

// the cleanup chain goes back to what it was before owner `from` (and the ones after it) were entered
void own_unlink(i64 from) {
    ins_mem("ldr", "x1", "x29", own_rec[from]);
    emit_line("str x1, [x27, #784]");
}

void emit_owner_free(i64 i) {
    if own_kind[i] == 5 {
        emit_str("bl ");                     // a deferred statement runs now
        emit_lab(own_aux[i]);
        emit_nl();
        return;
    }
    if own_kind[i] == 4 || own_kind[i] == 6 {
        // a struct variable with a free(self) method: the compiler calls it
        char sf[128];
        str_copy(@sf, sname + own_aux[i] * 64, 64);
        append_text(@sf, "__free");
        ins_n("add x0, x29, #", own_off[i]);
        rt_call(@sf);
        return;
    }
    ins_mem("ldr", "x0", "x29", own_off[i]);
    if own_kind[i] == 10 {
        char tn[128];
        free_thunk_name(@tn, own_aux[i]);
        rt_call(@tn);
    } else if own_kind[i] == 3 || own_kind[i] == 9 {
        rt_call("__Str__free_all");
    } else if own_kind[i] == 11 {
        rt_call("__Arr__free_rows");
    } else if own_kind[i] == 12 {
        rt_call("__Str__free_rows");
    } else if own_kind[i] >= 1 {
        rt_call("__Arr__free");
    } else {
        rt_call("Mem__free");
    }
}

// the variable no longer owns anything (it is null)
void emit_owner_null(i64 i) {
    ow_add(4, own_off[i], ow_nk, 0, 0);
    ow_nk = 0;
    emit_line("mov x1, 0");
    ins_mem("str", "x1", "x29", own_off[i]);
}

// free the owners with index >= from (innermost first); with pop the list shrinks
void own_free_from(i64 from, i64 pop) {
    i64 i = own_count - 1;
    if from < own_count {
        ow_add(2, ow_site, ow_id, own_rec[from], own_count - from);
        while i >= from {
            ow_add(3, own_off[i], own_kind[i], own_aux[i], 0);
            emit_owner_free(i);
            i -= 1;
        }
        own_unlink(from);
    }
    ow_site = 0;
    ow_id = 0;
    if pop == 1 { own_count = from; }
}

// ---------------------------------------------- which functions are used
// Pass 2 records every call (from function cur_fidx, -1 = outside any function);
// pass 3 leaves out the functions that main cannot reach (most of std).
i64 cur_fidx = -1;
i64^ edge_from;
char^ edge_to;       // 65536 x 64
i64 edge_count;
i64^ freach;
i64^ fexport;             // 1: the function is marked `export` (a library entry point with the C calling rules)
i64 fn_export;                  // 1 while the function being parsed is marked `export`
i64^ flocal;              // 1: the function is `local`
i64^ ffile;               // a hash of the name of the file where a `local` function is declared
// a number that stands for the file being read (its name)
i64 cur_file_id() {
    i64 h = 7;
    i64 k = 0;
    while lvl_name[lx_depth * 128 + k] != 0 && k < 127 {
        h = (h * 31 + lvl_name[lx_depth * 128 + k]) & 1152921504606846975;
        k += 1;
    }
    return h;
}


void note_call(char^ name) {
    if pass_no != 2 { return; }
    if edge_count > 0 && edge_from[edge_count - 1] == cur_fidx && str_eq(edge_to + (edge_count - 1) * 64, name) { return; }
    if edge_count >= 262144 * tbl_mult { die("too many calls in this program"); }
    edge_from[edge_count] = cur_fidx;
    str_copy(edge_to + edge_count * 64, name, 64);
    edge_count += 1;
}

// freach[f] = 1 for main and everything it (and the global initializers) can call
void compute_reach() {
    i64 k = 0;
    while k < fcount {
        freach[k] = 0;
        k += 1;
    }
    i64 m = find_func("main");
    if tg_on == 1 && !str_eq(@tg_start, "main") { m = find_func("j2k_kernel"); }          // a #target program starts where #start says
    if m >= 0 { freach[m] = 1; }
    if tg_on == 1 {
        // the lower layer of a #target machine: the functions that the program writes to take over a call of the small kernel (see emit_target_stub)
        i64 hk = 0;
        while hk < 5 {
            char^ hn = "os_write";
            if hk == 1 { hn = "os_read"; } else if hk == 2 { hn = "os_map"; } else if hk == 3 { hn = "os_exit"; } else if hk == 4 { hn = "os_unmap"; }
            i64 hf = find_func(hn);
            if hf >= 0 { freach[hf] = 1; }
            hk += 1;
        }
    }
    // the methods that a table of virtual methods points to are reached without a call that can be seen
    i64 vs = 0;
    while vs < scount {
        i64 vi = 0;
        while vi < svcnt[vs] {
            char vfull[128];
            i64 vf = find_method_in(vs, svname + (vs * 32 + vi) * 64, @vfull);
            if vf >= 0 { freach[vf] = 1; }
            vi += 1;
        }
        vs += 1;
    }
    // the routines that cout uses for a bool and for a pointer (the syntax tree calls them, the parser does not see it)
    i64 pbl = find_func("__print_bool");
    if pbl >= 0 && m >= 0 && !(tg_on == 1 && used_print == 0) { freach[pbl] = 1; }
    i64 pht = find_func("__heap_tables");            // the start of the program (or of a library) calls it: the size classes of the heap
    if pht >= 0 && (m >= 0 || x_lib == 1) && (tg_on == 0 || tg_heap > 0) && x_nostd == 0 { freach[pht] = 1; }
    i64 ppt = find_func("__print_ptr");
    if ppt >= 0 && m >= 0 && !(tg_on == 1 && used_print == 0) { freach[ppt] = 1; }
    if x_lib == 1 {
        // a library: the entry points are the roots (there may be no main)
        k = 0;
        while k < fcount {
            if fexport[k] == 1 { freach[k] = 1; }
            k += 1;
        }
        // the routines of the runtime that the helpers of the text call by name (what every program has)
        k = 0;
        while k < fcount {
            char^ lnm = fname + k * 64;
            if fbuiltin[k] == 1 && (str_eq(lnm, "__panic") || str_eq(lnm, "__flush") || str_eq(lnm, "__wr") || str_eq(lnm, "__print_bool") || str_eq(lnm, "__print_ptr") || str_eq(lnm, "__out_fd")) { freach[k] = 1; }
            k += 1;
        }
    }
    if bare_mode == 1 {
        // a raw file is the program: every function of it is written (there may be no main)
        k = 0;
        while k < fcount {
            if fbuiltin[k] == 0 { freach[k] = 1; }
            k += 1;
        }
    }
    bool changed = true;
    while changed {
        changed = false;
        i64 j = 0;
        while j < edge_count {
            i64 to = find_func(edge_to + j * 64);
            // a #target program that never prints: the call of __flush at the end of main is not made, so it does not pull the printing routines in
            if to >= 0 && tg_on == 1 && used_print == 0 && str_eq(fname + to * 64, "__flush") && edge_from[j] >= 0 && fbuiltin[edge_from[j]] == 0 { j += 1; continue; }
            if to >= 0 && freach[to] == 0 && (edge_from[j] < 0 || freach[edge_from[j]] == 1) {
                freach[to] = 1;
                changed = true;
            }
            j += 1;
        }
    }
    if x_target == 32 || x_target == 64 {
        // the ARM32 and x86-64 targets: the routines of std/rt_a32.j are called by the back end, not by the program
        k = 0;
        while k < fcount {
            char^ fnm = fname + k * 64;
            if fnm[0] == '_' && fnm[1] == '_' { freach[k] = 1; }          // the runtime (__Arr__, __Str__, __a32_ ...): the back end calls it by name
            if fnm[0] == 'M' && fnm[1] == 'e' && fnm[2] == 'm' && fnm[3] == '_' && fnm[4] == '_' { freach[k] = 1; }
            if fnm[0] == 'S' && fnm[1] == 'y' && fnm[2] == 's' && fnm[3] == '_' && fnm[4] == '_' { freach[k] = 1; }
            if as1_prefix(fnm, "Atomic__") || (as1_prefix(fnm, "Cpu__") && (x_target == 64 || !as1_prefix(fnm, "Cpu__crc"))) || str_eq(fnm, "Cache__prefetch") || str_eq(fnm, "Cache__clean_code") || str_eq(fnm, "Cache__invalidate_code") { freach[k] = 1; }          // the program calls them (the parser has no edge for the inline text of ARM64)
            k += 1;
        }
        changed = true;
        while changed {
            changed = false;
            i64 j2 = 0;
            while j2 < edge_count {
                i64 to2 = find_func(edge_to + j2 * 64);
                if to2 >= 0 && freach[to2] == 0 && (edge_from[j2] < 0 || freach[edge_from[j2]] == 1) {
                    freach[to2] = 1;
                    changed = true;
                }
                j2 += 1;
            }
        }
    }
    if x_allreach == 1 {
        // -xall: every function is wanted (to look at the whole library, not only what main reaches)
        k = 0;
        while k < fcount {
            freach[k] = 1;
            k += 1;
        }
    }
}

i64 cur_abi;                 // the abi of the call being compiled (Name::call)
i64 call_bare;               // 1: the next gen_call is a call without ( ) (a data enum member)
i64 bare_call;
i64 call_pre;                // arguments already pushed (self of a method call)
i64 call_method;             // 1 for a method call: arguments are counted after self

// a call: the (mangled) name is in id_name and the token is the "(" after it
// Cpu::read_sysreg(NAME) / Cpu::write_sysreg(NAME, value): the system register is a word, the compiler writes mrs / msr (the names are the ones of the assembler)
void gen_sysreg_access(bool write) {
    expect("(");
    if tok_kind != T_IDENT { die_help("the name of a system register was expected", "write Cpu::read_sysreg(vbar_el1)  or  Cpu::write_sysreg(vbar_el1, value)"); }
    char rn[64];
    str_copy(@rn, tok_text, 64);
    if as_sysreg_code(@rn) < 0 { die_name("this system register is not known (use the name of the assembler, or the form s3_0_c12_c0_0)", @rn); }
    next();
    if write {
        expect(",");
        parse_expr();
        emit_str("msr ");
        emit_str(@rn);
        emit_line(", x0");
        expect(")");
        ex_ty = 98;
        ex_w = 8;
        return;
    }
    expect(")");
    emit_str("mrs x0, ");
    emit_line(@rn);
    ex_ty = 0;
    ex_w = 8;
}

void gen_call() {
    char callee[256];
    str_copy(@callee, id_name, 256);
    // Bit::clz(x) and the others of the group Bit are one instruction of the CPU: no call is made
    if callee[0] == 'B' && callee[1] == 'i' && callee[2] == 't' && callee[3] == '_' && callee[4] == '_' {
        if str_eq(@callee + 5, "clz") || str_eq(@callee + 5, "ctz") || str_eq(@callee + 5, "popcount") || str_eq(@callee + 5, "rotl") || str_eq(@callee + 5, "rotr") || str_eq(@callee + 5, "bswap") {
            char bit_name[32];
            str_copy(@bit_name, "__", 8);
            append_text(@bit_name, @callee + 5);
            str_copy(@callee, @bit_name, 256);
        }
    }
    // Cpu::, Mem::barrier*, Cache::, Atomic:: : one instruction (or a short loop) of the CPU where the call is
    if callee[0] == 'C' && callee[1] == 'p' && callee[2] == 'u' && callee[3] == '_' && callee[4] == '_' {
        char gn[64];
        str_copy(@gn, "__cpu_", 8);
        append_text(@gn, @callee + 5);
        str_copy(@callee, @gn, 256);
    } else if callee[0] == 'C' && callee[1] == 'a' && callee[2] == 'c' && callee[3] == 'h' && callee[4] == 'e' && callee[5] == '_' && callee[6] == '_' {
        char gn2[64];
        str_copy(@gn2, "__cache_", 10);
        append_text(@gn2, @callee + 7);
        str_copy(@callee, @gn2, 256);
    } else if callee[0] == 'M' && callee[1] == 'e' && callee[2] == 'm' && callee[3] == '_' && callee[4] == '_' && callee[5] == 'b' && callee[6] == 'a' && callee[7] == 'r' && callee[8] == 'r' {
        char gn3[64];
        str_copy(@gn3, "__mem_", 8);
        append_text(@gn3, @callee + 5);
        str_copy(@callee, @gn3, 256);
    } else if callee[0] == 'A' && callee[1] == 't' && callee[2] == 'o' && callee[3] == 'm' && callee[4] == 'i' && callee[5] == 'c' && callee[6] == '_' && callee[7] == '_' {
        char gn4[64];
        str_copy(@gn4, "__atomic_", 12);
        append_text(@gn4, @callee + 8);
        str_copy(@callee, @gn4, 256);
        if str_eq(@callee, "__atomic_add") { str_copy(@callee, "__fetch_add", 256); }
        else if str_eq(@callee, "__atomic_sub") { str_copy(@callee, "__fetch_sub", 256); }
        else if str_eq(@callee, "__atomic_swap") { str_copy(@callee, "__xchg", 256); }
        else if str_eq(@callee, "__atomic_cas") { str_copy(@callee, "__cas", 256); }
        else if str_eq(@callee, "__atomic_bit_and") { str_copy(@callee, "__fetch_and", 256); }
        else if str_eq(@callee, "__atomic_bit_or") { str_copy(@callee, "__fetch_or", 256); }
        else if str_eq(@callee, "__atomic_bit_xor") { str_copy(@callee, "__fetch_xor", 256); }
    }
    if str_eq(@callee, "__cpu_read_sysreg") || str_eq(@callee, "__cpu_write_sysreg") { gen_sysreg_access(str_eq(@callee, "__cpu_write_sysreg")); return; }
    note_call(@callee);
    i64 vsl = vcall_slot;
    i64 vsl_off = vcall_off;
    vcall_slot = 0 - 1;
    i64 pre = call_pre;
    call_pre = 0;
    i64 is_method = call_method;
    call_method = 0;
    if call_bare == 1 {
        call_bare = 0;                   // a member of a data enum written without ( )
        bare_call = 1;
    } else {
        expect("(");
    }
    i64 fi = find_func(@callee);
    if fi >= 0 && fi < 16384 && flocal[fi] == 1 && pass_no >= 2 && ffile[fi] != cur_file_id() { die_help("this function is local to another file", "it is marked `local` where it is declared: only that file may call it; remove `local` there if it should be public"); }
    if fi < 0 && pass_no >= 2 && !(callee[0] == '_' && callee[1] == '_') && !str_eq(@callee, "syscall") && !str_eq(@callee, "argc") && !str_eq(@callee, "arg") {
        if lookup_var(@callee) { die_help("a variable cannot be called like a function", "it holds a value, not a function; call a function by its own name"); }
        die_name("unknown function", @callee);
    }
    i64 res_ty = 0;
    i64 tmp_off = 0;
    if fi >= 0 { res_ty = fret[fi]; }
    if str_eq(@callee, "__fsqrt") || str_eq(@callee, "__ffloor") || str_eq(@callee, "__fceil") || str_eq(@callee, "__ftrunc") { res_ty = 91; }
    i64 is_atomic = 0;
    if str_eq(@callee, "__cas") || str_eq(@callee, "__xchg") || str_eq(@callee, "__fetch_add") || str_eq(@callee, "__fetch_sub") || str_eq(@callee, "__fetch_and") || str_eq(@callee, "__fetch_or") || str_eq(@callee, "__fetch_xor") { is_atomic = 1; }
    if fi >= 0 && farr[fi] != 0 { arr_call_mask = farr[fi] >> is_method; }
    last_call_struct = 0;
    alias_src = 0;
    if res_ty >= 100 {
        // a struct result: a temporary in this frame, its address goes first
        ty_tid = 0;
        add_local("..result", 0, 16 + res_ty - 100, ssize[res_ty - 100], 0);
        tmp_off = loff[lcount - 1];
        ins_n("add x0, x29, #", tmp_off);
        push_x0();
        if pre == 2 {
            // an operator: the callee wants (result address, self, other): rotate the three stack slots
            emit_line("ldr x1, [sp, #0]");
            emit_line("ldr x2, [sp, #16]");
            emit_line("ldr x3, [sp, #32]");
            emit_line("str x2, [sp, #0]");
            emit_line("str x3, [sp, #16]");
            emit_line("str x1, [sp, #32]");
        } else if pre > 0 {
            // a method: the callee wants (result address, self): swap the two stack slots
            emit_line("ldr x1, [sp, #16]");
            emit_line("ldr x2, [sp, #0]");
            emit_line("str x2, [sp, #16]");
            emit_line("str x1, [sp, #0]");
        }
        pre += 1;
    }
    call_fi = fi;
    call_skip = is_method;
    i64 n = pre;
    if bare_call == 1 {
        bare_call = 0;
    } else {
        if str_eq(@callee, "Mem__free") { in_free_call = 1; }
        n = parse_args() + pre;
        in_free_call = 0;
    }
    i64 free_owner = 0 - 1;
    if str_eq(@callee, "Mem__free") && n == 1 && rv_valid == 1 { free_owner = own_find(rv_off); }
    if str_eq(@callee, "Mem__free") && n == 1 && rv_valid == 1 && free_owner < 0 && unsafe_depth == 0 {
        i64 bpi = 0;
        while bpi < bpar_n { if bpar_off[bpi] == rv_off { warn("this pointer is only lent to the function, it cannot be freed here; take it with  own  (void f(own int^ p)) and call f(own(p))", "own"); } bpi += 1; }
    }
    pop_args(n);
    if str_eq(@callee, "syscall") {
        if n < 1 || n > 7 { die("syscall takes 1 to 7 arguments"); }
        if allow_syscall == 0 { warn("syscall(number, ...) calls the system by a number that belongs to one machine; use Sys::open, Sys::read ... (Sys::call(number, ...) when Sys has no function for it), or write #allow syscall at the top of the program", "syscall"); }
        // exit / exit_group (93, 94): the buffered output goes out first (the number and the exit code wait on the stack)
        if x_nostd == 0 {                                   // (-nostd: there is no buffered output to send)
            i64 lsf = new_label();
            i64 lsg = new_label();
            emit_line("cmp x0, 93");
            emit_str("b.eq L"); emit_int(lsf); emit_nl();
            emit_line("cmp x0, 94");
            emit_str("b.ne L"); emit_int(lsg); emit_nl();
            place_label(lsf);
            emit_line("sub sp, sp, #16");
            emit_line("str x0, [sp, #0]");
            emit_line("str x1, [sp, #8]");
            rt_call("__flush");
            emit_line("ldr x0, [sp, #0]");
            emit_line("ldr x1, [sp, #8]");
            emit_line("add sp, sp, #16");
            place_label(lsg);
        }
        emit_line("mov x8, x0");
        i64 i = 1;
        while i < n {
            emit_str("mov x");
            emit_int(i - 1);
            emit_str(", x");
            emit_int(i);
            emit_nl();
            i += 1;
        }
        emit_line("svc 0");
    } else if str_eq(@callee, "__fsqrt") || str_eq(@callee, "__ffloor") || str_eq(@callee, "__fceil") || str_eq(@callee, "__ftrunc") {
        // one f64 in x0 -> one f64 in x0 (the CPU's own instruction)
        if n != 1 { die("this function takes one argument"); }
        emit_line("fmov d0, x0");
        if str_eq(@callee, "__fsqrt") { emit_line("fsqrt d0, d0"); }
        if str_eq(@callee, "__ffloor") { emit_line("frintm d0, d0"); }
        if str_eq(@callee, "__fceil") { emit_line("frintp d0, d0"); }
        if str_eq(@callee, "__ftrunc") { emit_line("frintz d0, d0"); }
        emit_line("fmov x0, d0");
    } else if str_eq(@callee, "__clz") || str_eq(@callee, "__ctz") || str_eq(@callee, "__popcount") || str_eq(@callee, "__bswap") {
        // one whole number in x0 -> one whole number in x0 (one instruction of the CPU, or two)
        if n != 1 { die("this function takes one argument"); }
        if str_eq(@callee, "__clz") { emit_line("clz x0, x0"); }
        if str_eq(@callee, "__ctz") {
            emit_line("rbit x0, x0");
            emit_line("clz x0, x0");
        }
        if str_eq(@callee, "__popcount") { emit_line("popcnt x0, x0"); }
        if str_eq(@callee, "__bswap") { emit_line("rev x0, x0"); }
    } else if str_eq(@callee, "__abi_call") {
        emit_abi_call(cur_abi, n);
    } else if str_eq(@callee, "__atomic_load") {
        if n != 1 { die("Atomic::load takes one argument (the address)"); }
        emit_line("ldar x0, [x0]");
    } else if str_eq(@callee, "__atomic_store") {
        if n != 2 { die("Atomic::store takes two arguments (the address and the value)"); }
        emit_line("stlr x1, [x0]");
    } else if str_eq(@callee, "__cpu_crc32") || str_eq(@callee, "__cpu_crc32c") || str_eq(@callee, "__cpu_crc32_u8") || str_eq(@callee, "__cpu_crc32c_u8") {
        // x0 = the crc so far, x1 = 8 bytes (or 1 byte); the crc is the 32 low bits of the result
        if n != 2 { die("a crc function takes two arguments (the crc so far and the data)"); }
        if str_eq(@callee, "__cpu_crc32") { emit_line("crc32x w0, w0, x1"); }
        else if str_eq(@callee, "__cpu_crc32c") { emit_line("crc32cx w0, w0, x1"); }
        else if str_eq(@callee, "__cpu_crc32_u8") { emit_line("crc32b w0, w0, w1"); }
        else { emit_line("crc32cb w0, w0, w1"); }
    } else if callee[0] == '_' && callee[1] == '_' && callee[2] == 'c' && callee[3] == 'p' && callee[4] == 'u' && callee[5] == '_' {
        if str_eq(@callee, "__cpu_wait") { emit_line("wfi"); }
        else if str_eq(@callee, "__cpu_pause") { emit_line("yield"); }
        else if str_eq(@callee, "__cpu_event") { emit_line("wfe"); }
        else if str_eq(@callee, "__cpu_send_event") { emit_line("sev"); }
        else if str_eq(@callee, "__cpu_nop") { emit_line("nop"); }
        else if str_eq(@callee, "__cpu_irq_off") { emit_line("msr daifset, #3"); }
        else if str_eq(@callee, "__cpu_irq_on") { emit_line("msr daifclr, #3"); }
        else if str_eq(@callee, "__cpu_irq_state") { emit_line("mrs x0, daif"); }
        else if str_eq(@callee, "__cpu_irq_restore") { if n != 1 { die("Cpu::irq_restore takes the state that Cpu::irq_state gave"); } emit_line("msr daif, x0"); n = 0; }
        else if str_eq(@callee, "__cpu_isb") { emit_line("isb"); }
        else if str_eq(@callee, "__cpu_speculation_barrier") { emit_line("dsb nsh"); emit_line("isb"); }
        else if str_eq(@callee, "__cpu_counter") { emit_line("mrs x0, cntvct_el0"); }
        else if str_eq(@callee, "__cpu_frequency") { emit_line("mrs x0, cntfrq_el0"); }
        else if str_eq(@callee, "__cpu_id") {
            emit_line("mrs x0, mpidr_el1");
            emit_line("mov x1, 255");
            emit_line("and x0, x0, x1");
        }
        else { die_name("this is not a Cpu:: function (wait pause event send_event nop isb speculation_barrier counter frequency id)", @callee + 6); }
        if n != 0 { die("this Cpu:: function takes no argument"); }
    } else if callee[0] == '_' && callee[1] == '_' && callee[2] == 'm' && callee[3] == 'e' && callee[4] == 'm' && callee[5] == '_' {
        if str_eq(@callee, "__mem_barrier") { emit_line("dmb ish"); }
        else if str_eq(@callee, "__mem_barrier_read") { emit_line("dmb ishld"); }
        else if str_eq(@callee, "__mem_barrier_write") { emit_line("dmb ishst"); }
        else if str_eq(@callee, "__mem_barrier_full") { emit_line("dsb sy"); }
        else { die_name("this is not a Mem::barrier function (barrier barrier_read barrier_write barrier_full)", @callee + 6); }
        if n != 0 { die("a barrier takes no argument"); }
    } else if callee[0] == '_' && callee[1] == '_' && callee[2] == 'c' && callee[3] == 'a' && callee[4] == 'c' && callee[5] == 'h' && callee[6] == 'e' && callee[7] == '_' {
        if n != 1 { die("a Cache:: function takes one argument (an address)"); }
        if str_eq(@callee, "__cache_clean") { emit_line("dc cvac, x0"); }
        else if str_eq(@callee, "__cache_invalidate") { emit_line("dc ivac, x0"); }
        else if str_eq(@callee, "__cache_clean_invalidate") { emit_line("dc civac, x0"); }
        else if str_eq(@callee, "__cache_zero") { emit_line("dc zva, x0"); }
        else if str_eq(@callee, "__cache_prefetch") { emit_line("prfm pldl1keep, [x0]"); }
        else if str_eq(@callee, "__cache_clean_code") { emit_line("dc cvau, x0"); }
        else if str_eq(@callee, "__cache_invalidate_code") { emit_line("ic ivau, x0"); }
        else { die_name("this is not a Cache:: function (clean invalidate clean_invalidate zero prefetch clean_code invalidate_code)", @callee + 8); }
    } else if str_eq(@callee, "__rotl") || str_eq(@callee, "__rotr") {
        // x0 = the number, x1 = how many places (taken modulo 64)
        if n != 2 { die("this function takes two arguments (the number and the places)"); }
        if str_eq(@callee, "__rotl") { emit_line("neg x1, x1"); }
        emit_line("ror x0, x0, x1");
    } else if is_atomic == 1 {
        // atomic operations on an 8-byte word at the address in x0 (x1, x2 = the other arguments);
        // the result is the value the word had before. Built from load-exclusive / store-exclusive.
        i64 la = new_label();
        i64 lb = new_label();
        place_label(la);
        emit_line("ldaxr x3, [x0]");
        if str_eq(@callee, "__cas") {
            if n != 3 { die("__cas(address, old, new) takes three arguments"); }
            emit_line("cmp x3, x1");
            jump_if("ne", lb);
            emit_line("stlxr w4, x2, [x0]");
        } else if str_eq(@callee, "__xchg") {
            if n != 2 { die("__xchg(address, value) takes two arguments"); }
            emit_line("stlxr w4, x1, [x0]");
        } else {
            if n != 2 { die("this atomic operation takes two arguments (the address and the value)"); }
            if str_eq(@callee, "__fetch_sub") { emit_line("sub x5, x3, x1"); }
            else if str_eq(@callee, "__fetch_and") { emit_line("and x5, x3, x1"); }
            else if str_eq(@callee, "__fetch_or") { emit_line("orr x5, x3, x1"); }
            else if str_eq(@callee, "__fetch_xor") { emit_line("eor x5, x3, x1"); }
            else { emit_line("add x5, x3, x1"); }
            emit_line("stlxr w4, x5, [x0]");
        }
        emit_line("cmp x4, 0");
        jump_if("ne", la);
        place_label(lb);
        emit_line("dmb ish");
        emit_line("mov x0, x3");
    } else if str_eq(@callee, "__thread_start") {
        // (function, argument, top of the new stack, address of the thread's id word, its thread block)
        if n != 5 { die("__thread_start takes five arguments"); }
        used_thread = 1;
        emit_line("bl j2k_thread_start");
    } else if str_eq(@callee, "__gl") {
        emit_line("mov x0, x28");                 // the global area (the runtime of a library finds its words with it)
    } else if str_eq(@callee, "__fp") {
        emit_line("mov x0, x29");                 // this function's frame: [x0] = the caller's frame, [x0 + 8] = the return address
    } else if str_eq(@callee, "__fntab") {
        used_fntab = 1;
        emit_line("adr x0, j2k_fntab");           // pairs (function address, name) ended by a 0
    } else if str_eq(@callee, "argc") {
        emit_line("ldr x9, [x28, #0]");
        emit_line("ldr x0, [x9, #0]");
    } else if str_eq(@callee, "arg") {
        emit_line("mov x1, 8");
        emit_line("mul x0, x0, x1");
        emit_line("ldr x9, [x28, #0]");
        emit_line("add x9, x9, x0");
        emit_line("ldr x0, [x9, #8]");
    } else if simd_mem_kind(@callee) != 0 {
        // f64x2::load(a, i) / v.store(a, i) (and the other three simd types): one 16-byte load or store at the element i of the array.
        // x0 = the result (load) or the value (store), x1 = the array, x2 = the index.
        if n != 3 { die("this simd function takes the array and the index"); }
        i64 smk = simd_mem_kind(@callee);
        if smk == 1 || smk == 2 || smk == 5 || smk == 6 { emit_line("lsl x2, x2, #3"); } else if smk != 9 && smk != 10 { emit_line("lsl x2, x2, #2"); }
        emit_line("add x1, x1, x2");
        if smk <= 4 || smk == 9 {
            emit_line("ldr q0, [x1]");
            emit_line("str q0, [x0]");
        } else {
            emit_line("ldr q0, [x0]");
            emit_line("str q0, [x1]");
        }
        drop_args(n);
        if tmp_off != 0 { ins_n("add x0, x29, #", tmp_off); }
    } else if str_eq(@callee, "i8x16__dot") {
        // a.dot(b) of two i8x16: the sum of the products of four bytes at a time into the four 32-bit lanes of an i32x4 (SDOT of the Cortex-A76).
        // x0 = the result, x1 = a, x2 = b
        if n != 3 { die("i8x16 dot takes one i8x16"); }
        if x_target == 32 { die("i8x16 dot works on aarch64 only (ARM32 has no SDOT)"); }
        emit_line("ldr q0, [x1]");
        emit_line("ldr q1, [x2]");
        emit_line("sdotz v2.4s, v0.16b, v1.16b");
        emit_line("str q2, [x0]");
        drop_args(n);
        if tmp_off != 0 { ins_n("add x0, x29, #", tmp_off); }
    } else if vsl >= 0 {
        // a virtual method: the table of the object, the address of the method in it, then the call (x0 = the object, the other arguments are in place)
        ins_mem("ldr", "x16", "x0", vsl_off);
        ins_mem("ldr", "x16", "x16", vsl * 8);
        emit_line("blr x16");
        drop_args(n);
        if tmp_off != 0 { ins_n("add x0, x29, #", tmp_off); }
    } else {
        emit_str("bl ");
        emit_line(@callee);
        drop_args(n);
        if tmp_off != 0 { ins_n("add x0, x29, #", tmp_off); }
    }
    if free_owner >= 0 {
        ow_nk = 2;
        emit_owner_null(free_owner);                          // Mem::free(p) on an owner: p is null afterwards
        if own_blk[free_owner] == cur_blk && own_moved[free_owner] == 0 { own_moved[free_owner] = 2; }     // 2: freed (a use after it is reported)
    }
    ex_w = 8;
    if fi >= 0 && fcharret[fi] == 1 { ex_w = 2; }
    if fi >= 0 && fcharret[fi] == 2 { ex_w = 9; }
    ex_ty = res_ty;
    if fi >= 0 && fvoid[fi] == 1 && fretdyn[fi] == 0 { ex_ty = 98; }          // a void call: there is no value (check_assign says so)
    last_call_owning = 0;
    if str_eq(@callee, "Mem__alloc") { last_call_owning = 1; }
    if fi >= 0 && fowned[fi] == 1 { last_call_owning = 1; }
    rv_valid = 0;
    if fi >= 0 && fretdyn[fi] != 0 { ex_dyn = fretdyn[fi]; }
    if fi >= 0 && fretdyn[fi] != 0 && fowned[fi] == 1 && res_ty == 99 { arr_fresh = 1; }
    if res_ty >= 100 {
        last_call_struct = 1;
        last_call_struct_off = tmp_off;
        if struct_has_free(res_ty - 100) && cur_fidx >= 0 {
            // the result frees itself: the temporary is an owner until the end of the statement unless it is moved on
            if cond_depth > 0 { die_help("a value that frees itself cannot be made on the right of && or ||", "put it in a variable first"); }
            own_add(tmp_off, 6, res_ty - 100);
        }
    }
    if fi >= 0 && fretstr[fi] == 1 {
        last_call_owning = 0;            // a String that is returned is a temporary that the compiler frees
        str_temp();
    }
}

// the type of what a pointer to `code` points at
i64 pointee_tid(i64 code) {
    if code >= 400 { return 0; }
    if code == 11 { return 93; }
    if code == 12 || code == 14 { return 94; }
    if code == 13 { return 95; }
    if code == 3 { return 1; }
    if code == 6 { return 90; }
    if code == 7 { return 91; }
    if code >= 16 { return 100 + code - 16; }
    return 0;
}

// the object found by parse_lvalue (its address is in x0)
i64 lv_code;                 // width code of the object (16+n for a struct n)
i64 lv_kind;                 // 1 if it is a whole array
i64 lv_ptr;                  // pointee code if the object is a pointer variable
i64 lv_tid;
i64 lv_nd;
i64 lv_st1;
i64 lv_st2;
i64 lv_cnt;
i64 lv_dyn;
i64 lv_row;                  // 1: the value is a row of an array of arrays (it may be changed, not replaced)
i64 lv_base_off;             // frame offset / local-ness of the variable the chain began with
i64 lv_base_local;
i64 lv_self;                 // the variable is `self`
i64 lv_swz;                  // 1: the value is a temporary made by a swizzle with several components (read only)
char^ lv_base;           // the variable the chain started from
i64 lv_fresh;                // 1 while no [ ] ^ . has been followed yet
i64 lv_serial;               // counts the l-value chains parsed (sizeof uses it)
i64 lv_done;                 // 1: a method call ended the chain, its result is in x0

// is the "." that is the current token followed by the word len, on an array?
// (looks one token ahead by reading the source text)
bool lv_len_next() {
    if lc(0) != 'l' || lc(1) != 'e' || lc(2) != 'n' { return false; }
    if is_alnum(lc(3)) { return false; }
    if lv_kind == 1 { return true; }
    if lv_fresh == 1 && lv_kind == 0 && lv_ptr != 0 && lv_ptr < 16 && lv_code < 16 { return true; }
    if lv_fresh == 1 && lv_kind == 0 && lv_ptr >= 16 && lv_ptr < 400 && lv_code < 16 {
        // a parameter  Body b[]  (an array of structs): there is a hidden length; a pointer to a struct has none (then .len is a field)
        char hn[300];
        str_copy(@hn, lv_base, 256);
        str_copy(@hn + str_len(@hn), "__len", 8);
        i64 sv_off = v_off;
        i64 sv_loc = v_local;
        bool has = lookup_var(@hn);
        v_off = sv_off;
        v_local = sv_loc;
        return has;
    }
    return false;
}

// the struct named base + n  (vec2, vec3, vec4), or -1
i64 find_struct_n(char^ base, i64 n) {
    char nm[16];
    str_copy(@nm, base, 12);
    nm[str_len(@nm) + 1] = 0;
    nm[str_len(@nm)] = '0' + n;
    return find_struct(@nm);
}

// is `name` a swizzle of the vector struct st: 1 to 4 letters of xyzw, or of rgba (not mixed), each one a component st has?
bool swizzle_ok(i64 st, char^ name) {
    if str_len(sname + st * 64) != 4 || sname[st * 64] != 'v' || sname[st * 64 + 1] != 'e' || sname[st * 64 + 2] != 'c' { return false; }
    i64 comps = sname[st * 64 + 3] - '0';
    i64 n = str_len(name);
    if n < 1 || n > 4 { return false; }
    i64 set = 0;
    i64 i = 0;
    while i < n {
        i64 c = name[i];
        i64 idx = 0 - 1;
        i64 cs = 0;
        if c == 'x' { idx = 0; cs = 1; }
        else if c == 'y' { idx = 1; cs = 1; }
        else if c == 'z' { idx = 2; cs = 1; }
        else if c == 'w' { idx = 3; cs = 1; }
        else if c == 'r' { idx = 0; cs = 2; }
        else if c == 'g' { idx = 1; cs = 2; }
        else if c == 'b' { idx = 2; cs = 2; }
        else if c == 'a' { idx = 3; cs = 2; }
        if idx < 0 { return false; }
        if set != 0 && set != cs { return false; }
        set = cs;
        if idx >= comps {
            if pass_no >= 2 { die_name("this vector has no such component", name); }
            return false;
        }
        i += 1;
    }
    return true;
}

// the letters rgba become xyzw (in place)
void swizzle_letter(char^ name) {
    i64 i = 0;
    while name[i] != 0 {
        if name[i] == 'r' { name[i] = 'x'; }
        else if name[i] == 'g' { name[i] = 'y'; }
        else if name[i] == 'b' { name[i] = 'z'; }
        else if name[i] == 'a' { name[i] = 'w'; }
        i += 1;
    }
}

// the variable id_name was found (v_*): x0 = its address, then follow
// [index], ^, .field and .method(...)
void parse_lvalue() {
    lv_done = 0;
    lv_row = 0;                              // a row of an array of arrays that an earlier lvalue left (for i = 0 < g[0].len; i++ { s += ..; }) is not this target
    lv_swz = 0;
    lv_self = 0;
    lv_fresh = 1;
    lv_serial += 1;
    str_copy(lv_base, id_name, 256);
    if str_eq(id_name, "self") { lv_self = 1; }
    i64 ali = find_local(id_name);
    if ali >= 0 && lalias[ali] == 1 { lv_self = 1; }
    addr_of_var();
    lv_code = v_elem;
    lv_fl32 = v_fl32;
    lv_kind = v_kind;
    lv_ptr = v_ptr;
    lv_tid = v_tid;
    lv_nd = v_nd;
    lv_st1 = v_st1;
    lv_st2 = v_st2;
    lv_cnt = v_cnt;
    lv_dyn = v_dyn;
    lv_base_off = v_off;
    lv_base_local = v_local;
    lv_abs = v_abs;
    lvalue_loop();
}

// the variable that this lvalue starts with was moved (it is null now) and is used again: p[i], p^, p.f
void check_moved_use() {
    if lv_fresh == 1 && lv_base_local == 1 && lv_kind != 1 {
        i64 oi = own_find(lv_base_off);
        if oi >= 0 && own_moved[oi] == 1 { warn("this variable was moved and is used afterwards (it is null now)", "moved"); }
        if oi >= 0 && own_moved[oi] == 2 { if in_free_call == 1 { warn("this variable was already freed by Mem::free and is freed again (it is null now)", "moved"); } else { warn("this variable was freed by Mem::free and is used afterwards (it is null now)", "moved"); } }
    }
}

// the object whose address is in x0 is described by lv_*: follow [index], ^, .field, .method(...)
void lvalue_loop() {
    while true {
        if tok_is(".") && lc(0) == '.' { return; }       // .. is a range (for i in lo..hi), not a field
        if tok_is("[") || tok_is(".") || tok_is("^") { lv_fl32 = 0; lv_abs = 0; }
        if lv_kind == 3 && tok_is("[") {
            dyn_index();
        } else if lv_kind == 3 && tok_is(".") {
            dyn_member();
            if lv_done == 1 { return; }
        } else if tok_is("[") {
            check_moved_use();
            i64 s_code = lv_code;
            i64 s_ptr = lv_ptr;
            i64 s_tid = lv_tid;
            i64 s_self = lv_self;
            i64 s_isarr = lv_kind;
            v_nd = lv_nd;
            v_st1 = lv_st1;
            v_st2 = lv_st2;
            chk_cnt = 0;
            chk_len_off = 0 - 1;
            if s_isarr == 1 { chk_cnt = lv_cnt; }
            if s_isarr == 0 && lv_fresh == 1 && opt_debug == 1 {
                // an array parameter: its hidden length is the limit
                char lim_name[300];
                str_copy(@lim_name, lv_base, 256);
                str_copy(@lim_name + str_len(@lim_name), "__len", 8);
                i64 saved_off = v_off;
                i64 saved_loc = v_local;
                if lookup_var(@lim_name) {
                    chk_len_off = v_off;
                    chk_len_local = v_local;
                }
                v_off = saved_off;
                v_local = saved_loc;
            }
            if s_isarr == 0 {
                if s_ptr == 0 { die_help("this value cannot be indexed with [ ]: it is not an array, a String or a pointer", "only arrays, Strings, dynamic arrays and pointers have elements"); }
                if s_ptr == 10 { die_help("a void^ cannot be indexed", "cast it to a typed pointer first"); }
                v_nd = 1;
                load_through(8);             // x0 = the pointer's value
                s_code = s_ptr;
                s_tid = pointee_tid(s_ptr);
                s_ptr = 0;
            }
            // a literal index (p[1], a[3]): the offset is a number, nothing is calculated at run time
            bool lit_idx = false;
            i64 lit_val = 0;
            if opt_debug == 0 && v_nd == 1 && tok_is("[") {
                // the text after the [ : digits, then ]
                i64 lq = 0;
                while is_space(lc(lq)) { lq += 1; }
                i64 ld = 0;
                while is_digit(lc(lq)) {
                    lq += 1;
                    ld += 1;
                }
                while is_space(lc(lq)) { lq += 1; }
                if ld > 0 && ld < 10 && lc(lq) == ']' && lc(lq + 1) != '[' { lit_idx = true; }
            }
            if lit_idx {
                next();                                  // the number
                lit_val = tok_num;
                check_const_index(1, lit_val, 0, 1, chk_cnt, 0, 0, chk_len_off);
                next();                                  // the ]
                expect("]");
                i64 lit_off = lit_val * size_of(s_code);
                if lit_off != 0 { ins_n("add x0, x0, #", lit_off); }
            } else {
                // the base address waits on the stack, unless it is a fixed address or a plain pointer variable and the index is made
                // of plain things: then it is written again after the index (the index is worked out first)
                i64 bkind = 0;
                i64 bnum = 0;
                i64 bbase = 29;
                if pure_raw_ahead(100) {
                    i64 tn = tail_add_base();
                    if tn >= 0 && tn < 16777216 {
                        bkind = 1;
                        bnum = tn;
                        bbase = tail_base;
                        out_len = tail_start;
                    } else {
                        i64 ln = tail_ldr_base();
                        if ln >= 0 {
                            bkind = 2;
                            bnum = ln;
                            bbase = tail_base;
                            out_len = tail_start;
                        }
                    }
                }
                if bkind == 0 { push_x0(); }       // the base address
                parse_index_chain();
                i64 es = size_of(s_code);
                if es == 1 {
                    // nothing to multiply
                } else if es == 2 || es == 4 || es == 8 || es == 16 {
                    i64 sk = 1;
                    if es == 4 { sk = 2; }
                    if es == 8 { sk = 3; }
                    if es == 16 { sk = 4; }
                    ins_n("lsl x0, x0, #", sk);
                } else {
                    ins_n("mov x1, ", es);
                    emit_line("mul x0, x0, x1");
                }
                if bkind == 0 {
                    pop_x1();
                    emit_line("add x0, x0, x1");
                } else if bkind == 1 {
                    emit_str("add x0, x");
                    emit_int(bbase);
                    emit_line(", x0");
                    if bnum != 0 { ins_n("add x0, x0, #", bnum); }
                } else {
                    emit_str("ldr x1, [x");
                    emit_int(bbase);
                    emit_str(", #");
                    emit_int(bnum);
                    emit_line("]");
                    emit_line("add x0, x0, x1");
                }
            }
            if s_code >= 400 {
                // an element that is itself a pointer (T^^ p; p[i])
                s_ptr = s_code - 400;
                s_code = 8;
                s_tid = 0;
            }
            lv_done = 0;                     // an index like  arr.len - 1  set lv_done on its own
            lv_fresh = 0;
            lv_code = s_code;
            lv_ptr = s_ptr;
            lv_tid = s_tid;
            lv_self = s_self;
            lv_kind = 0;
            lv_nd = 1;
        } else if tok_is("^") {
            check_moved_use();
            if lv_ptr == 0 || lv_kind == 1 { die_help("this value is not a pointer, so ^ cannot follow it", "only a pointer (int^ p) can be followed by ^ to reach the value it points to; the bitwise xor of two numbers is written  a xor b"); }
            if lv_ptr == 10 { die_help("a void^ cannot be dereferenced", "cast it to a typed pointer first"); }
            next();
            lv_fresh = 0;
            load_through(8);
            lv_code = lv_ptr;
            lv_tid = pointee_tid(lv_ptr);
            lv_ptr = 0;
            if lv_code >= 400 {
                // p^ is itself a pointer (T^^ p)
                lv_ptr = lv_code - 400;
                lv_code = 8;
                lv_tid = 0;
            }
            lv_self = 0;
        } else if tok_is(".") && lv_len_next() {
            // name.len : the number of elements of an array (or array parameter)
            next();                          // "."
            next();                          // "len"
            if lv_kind == 1 {
                i64 first_dim = lv_cnt;
                if lv_nd > 1 { first_dim = lv_cnt / lv_st1; }
                ins_n("mov x0, ", first_dim);
            } else {
                char ln_name[300];
                str_copy(@ln_name, lv_base, 256);
                str_copy(@ln_name + str_len(@ln_name), "__len", 8);
                if !lookup_var(@ln_name) { die_help("this value has no length: .len works on arrays, Strings and dynamic arrays only", "for a char^ text use str_len(p)"); }
                load_scalar();
            }
            ex_w = 8;
            ex_ty = 0;
            lv_done = 1;
            return;
        } else if tok_is(".") {
            if lv_kind == 0 && lv_code < 16 && lv_ptr >= 16 && lv_self == 1 {
                load_through(8);             // self is a pointer: self.x works directly
                lv_code = lv_ptr;
                lv_ptr = 0;
            }
            if lv_code < 16 || lv_kind == 1 { die_help("this value has no fields", "only a struct (or a pointer to a struct) has fields; check the name before the dot"); }
            next();
            if tok_kind != T_IDENT { die_help("a field or method name was expected", "write the name after the dot"); }
            i64 st = lv_code - 16;
            char m_name[256];
            str_copy(@m_name, tok_text, 256);
            next();
            i64 fld_try = find_field(st, @m_name);
            if tok_is("(") && !(fld_try >= 0 && fldtid[fld_try] < 0) {
                // a method call: x0 = the object's address is `self`
                push_x0();
                char m_full[256];
                str_copy(@m_full, sname + st * 64, 64);
                str_copy(@m_full + str_len(@m_full), "__", 4);
                str_copy(@m_full + str_len(@m_full), @m_name, 100);
                i64 m_fn = find_method_in(st, @m_name, @m_full);          // also a method of a base struct (m_full gets its name)
                if m_fn < 0 { str_copy(@m_full, sname + st * 64, 64); str_copy(@m_full + str_len(@m_full), "__", 4); str_copy(@m_full + str_len(@m_full), @m_name, 100); }
                if find_func(@m_full) < 0 && pass_no >= 2 { die_no_member(st, 1, @m_name); }
                if pass_no >= 2 && fself[find_func(@m_full)] == 0 { die_name("this function is static: call it as Struct::name(...)", @m_name); }
                str_copy(id_name, @m_full, 256);
                if lv_fresh == 1 && lv_base_local == 1 {
                    i64 mvi = own_find(lv_base_off);
                    if mvi >= 0 && own_moved[mvi] == 1 { warn("this variable was moved and is used afterwards (it is empty now)", "moved"); }
                }
                call_pre = 1;
                call_method = 1;
                vcall_slot = virt_slot(st, @m_name);
                if vcall_slot >= 0 { vcall_off = svoff[st] - 1; }
                gen_call();
                if ex_ty >= 100 && (tok_is(".") || tok_is("[")) {
                    // obj.method().field : the result struct (a temporary) is the new object
                    lv_code = 16 + ex_ty - 100;
                    lv_kind = 0;
                    lv_ptr = 0;
                    lv_tid = ex_ty;
                    lv_self = 0;
                    lv_fresh = 0;
                    continue;
                }
                lv_done = 1;
                return;
            }
            i64 fi = find_field(st, @m_name);
            if fi < 0 && swizzle_ok(st, @m_name) {
                i64 sl = str_len(@m_name);
                if sl == 1 {
                    swizzle_letter(@m_name);             // v.r is v.x, and so on
                    fi = find_field(st, @m_name);
                } else {
                    // v.xy, c.rgb, v.zyx : a new vector with those components (the source stays as it is)
                    i64 ns = find_struct_n("vec", sl);
                    if ns < 0 { die("a swizzle makes a vec2, vec3 or vec4: it must be loaded (using math::vector)"); }
                    ty_tid = 0;
                    add_local("..swizzle", 0, 16 + ns, ssize[ns], 0);
                    i64 sw_off = loff[lcount - 1];
                    emit_line("mov x1, x0");
                    i64 sj = 0;
                    while sj < sl {
                        char one[2];
                        one[0] = m_name[sj];
                        one[1] = 0;
                        swizzle_letter(@one);
                        i64 sf = find_field(st, @one);
                        ins_mem("ldr", "x2", "x1", fldoff[sf]);
                        ins_mem("str", "x2", "x29", sw_off + sj * 8);
                        sj += 1;
                    }
                    ins_n("add x0, x29, #", sw_off);
                    lv_code = 16 + ns;
                    lv_kind = 0;
                    lv_ptr = 0;
                    lv_tid = 100 + ns;
                    lv_self = 0;
                    lv_fresh = 0;
                    lv_swz = 1;
                    continue;
                }
            }
            if fi < 0 { die_no_member(st, 0, @m_name); }
            if fldoff[fi] != 0 { ins_n("add x0, x0, #", fldoff[fi]); }
            lv_code = fldcode[fi];
            lv_kind = fldkind[fi];
            lv_ptr = fldptr[fi];
            lv_tid = fldtid[fi];
            lv_nd = fldnd[fi];
            lv_st1 = fldst1[fi];
            lv_st2 = fldst2[fi];
            lv_cnt = fldcnt[fi];
            lv_dyn = flddyn[fi];
            lv_self = 0;
            lv_fresh = 0;
        } else {
            break;
        }
    }
}

// the token is `::` after `Sys`: is the name that follows a function of the struct Sys (`Sys::write(...)`), not a system register?
bool sys_function_follows() {
    i64 sp = cur_pos;
    while sp < cur_len && (src_bufs[cur_base + sp] == ' ' || src_bufs[cur_base + sp] == 9) { sp += 1; }
    char nm[64];
    char full[96];
    i64 k = 0;
    while sp < cur_len && k < 60 && is_alnum(src_bufs[cur_base + sp]) {
        nm[k] = src_bufs[cur_base + sp];
        k += 1;
        sp += 1;
    }
    nm[k] = 0;
    if k == 0 { return false; }
    str_copy(@full, "Sys__", 96);
    str_copy(@full + 5, @nm, 64);
    return find_func(@full) >= 0;
}

// Struct::function(args) or Enum::Member: the name is in id_name, the token is "::"
// Cpu::crc32 and its relatives work only in a program that says  #require cpu "crc32"  (the extension is not in every ARMv8 CPU)
void check_cpu_ext(char^ full) {
    if full[0] == 'C' && full[1] == 'p' && full[2] == 'u' && full[3] == '_' && full[4] == '_' && full[5] == 'c' && full[6] == 'r' && full[7] == 'c' && req_cpu % 2 == 0 {
        die_help("this function needs the CPU extension crc32", "write  #require cpu \"crc32\"  at the top of the file (ARM64 only)");
    }
}

void gen_scope() {
    if str_eq(id_name, "Reg") {
        gen_reg_read();
        return;
    }
    if str_eq(id_name, "Sys") && !sys_function_follows() {
        gen_sys_read();
        return;
    }
    if find_frame(id_name) >= 0 && gen_frame_size() { return; }
    i64 abx = find_abi(id_name);
    if abx >= 0 {
        // Syscall::call(number, args ...): the values go to the registers that the abi names
        next();
        if tok_kind != T_IDENT || !str_eq(tok_text, "call") { die("an abi has one function: call"); }
        next();
        cur_abi = abx;
        str_copy(id_name, "__abi_call", 256);
        gen_call();
        return;
    }
    i64 en = find_enum(id_name);
    i64 sd = find_struct(id_name);
    if en < 0 && sd < 0 { die_name("unknown name", id_name); }
    next();
    if tok_kind != T_IDENT { die_help("a name was expected after ::", "write the name of a function or a member: Math::sqrt, Color::Red"); }
    if en < 0 && lc(0) == '.' && lc(1) != '.' {
        // Fs::fs.read(p) : the namespace, the module, the function
        i64 mrow = mod_find(id_name, tok_text);
        if mrow >= 0 {
            str_copy(id_name, mod_row(mrow, 2), 64);
            str_copy(mod_prefix, mod_row(mrow, 3), 60);
            next();                              // the module; the dot is the token now
            next();                              // the dot; the function is the token now
            sd = find_struct(id_name);
            if tok_kind != T_IDENT { die_help("a function name was expected after the dot", "write for example Fs::fs.read(path)"); }
        }
    }
    mod_apply_prefix();                          // a module of a merged struct: the function is named <module>_<name>
    if en >= 0 {
        if !find_member(en, tok_text) { die_name("not a member of the enum", tok_text); }
        ins_n("mov x0, ", found_val);
        ex_w = 8;
        ex_ty = 3 + en;
        next();
        return;
    }
    char sc_full[256];
    str_copy(@sc_full, id_name, 64);
    str_copy(@sc_full + str_len(@sc_full), "__", 4);
    str_copy(@sc_full + str_len(@sc_full), tok_text, 100);
    check_cpu_ext(@sc_full);
    if find_func(@sc_full) < 0 && pass_no >= 2 { die_name("the struct has no such function", tok_text); }
    if pass_no >= 2 && fself[find_func(@sc_full)] == 1 { die_name("this method needs an object: call it as object.name(...)", tok_text); }
    next();
    if !tok_is("(") && gen_bare_variant(id_name, @sc_full) {
        // Shape::Empty : a member of a data enum without parameters is a call without ( )
        str_copy(id_name, @sc_full, 256);
        call_bare = 1;
        gen_call();
        return;
    }
    if !tok_is("(") {
        // Struct::function without a call: its address
        i64 sfv = find_func(@sc_full);
        if sfv < 0 { emit_line("mov x0, 0"); ex_ty = 97; ex_w = 8; return; }
        gen_function_value(sfv, @sc_full);
        return;
    }
    str_copy(id_name, @sc_full, 256);
    gen_call();
    call_postfix();
}

// after a call: f(...)(...) , f().field , f().method() , f()[i] , and a String result with a method (f().trim())
void call_postfix() {
    i64 again = 1;
    i64 guard = 0;
    while again == 1 && guard < 8 {
    guard += 1;
    again = 0;
    while ex_ty < 0 && tok_is("(") {
        gen_call_indirect(ex_ty);            // f(...)(...) : call the pointer that f returned
    }
    if ex_ty >= 100 && (tok_is(".") || tok_is("[")) {
        // f().field : the returned struct (a temporary) is the object
        lv_done = 0;
        lv_self = 0;
        lv_fresh = 0;
        lv_code = 16 + ex_ty - 100;
        lv_kind = 0;
        lv_ptr = 0;
        lv_tid = ex_ty;
        lvalue_loop();
        finish_rvalue();
    } else if ex_ty == 99 && tok_is(".") && ex_dyn != 0 {
        // f().len : the array that f returned is a temporary kept in a frame slot until the end of the statement
        i64 tk = 7;
        if is_strarr_dyn(ex_dyn) { tk = 9; }
        if cond_depth > 0 { die("a new array cannot be made on the right of && or ||"); }
        ty_tid = 0;
        add_local(".t", 0, 8, 8, 0);
        i64 toff = loff[lcount - 1];
        ins_mem("str", "x0", "x29", toff);
        own_add(toff, tk, 0);
        last_call_owning = 0;
        lv_done = 0;
        lv_self = 0;
        lv_fresh = 0;
        ins_n("add x0, x29, #", toff);
        lv_code = 8;
        lv_kind = 3;
        lv_ptr = 0;
        lv_tid = 99;
        lv_dyn = ex_dyn;
        lv_nd = 1;
        lvalue_loop();
        finish_rvalue();
    } else if ex_ty == 80 && tok_is(".") && rv_valid == 1 {
        // f().trim() : the String that f returned is a temporary kept in a frame slot: it is the String variable
        lv_done = 0;
        lv_self = 0;
        lv_fresh = 0;
        ins_n("add x0, x29, #", rv_off);
        lv_code = 8;
        lv_kind = 3;
        lv_ptr = 0;
        lv_tid = 99;
        lv_dyn = dyn_pack(2, 0, 70);
        lv_nd = 1;
        lvalue_loop();
        finish_rvalue();
    }
    if (ex_ty == 80 || ex_ty == 99 || ex_ty >= 100) && tok_is(".") && lv_done == 1 { again = 1; }
    }
}

// ---------------------------------------------------------------- the bracket forms of memory
//   alloc[int^ p = n]          int^ p = (int^)Mem::alloc((n) * sizeof(int))      (n is a number of elements; the bytes are not garbage-free)
//   alloc0[int^ p = n]         the same, every byte 0
//   alloc[a[n] >> int^ p]      n elements taken from the pool a (a block made with alloc[..])
//   free[p]                    Mem::free(p)             free[p = n]   Mem::free(p) (a -d build checks that the block holds n elements)
//   grow[p = n]                p becomes a block of n elements with the old content
//   arr[n]                     arr(n)
// The text between the brackets is read from the source, a text with the usual form is made, and the compiler goes on reading it.
char^ sg_in;
char^ sg_out;
char^ sg_tn;
char^ sg_ty;
char^ sg_pt;
char^ sg_cnt;
char^ sg_pool;

// the text that follows the current token is  [ ... ]  : copy what is between the brackets to sg_in (false if there is no [ ); after_open:
// 1 if the current token is already the [
bool sg_read(i64 after_open) {
    i64 k = 0;
    if after_open == 0 {
        while is_space(lc(k)) { k += 1; }
        if lc(k) != '[' { return false; }
        k += 1;
    }
    i64 depth = 1;
    i64 n = 0;
    while true {
        i64 c = lc(k);
        if c == 0 { return false; }
        if c == '[' { depth += 1; }
        if c == ']' {
            depth -= 1;
            if depth == 0 { break; }
        }
        if n >= 280 { die("this [ ] form is too long"); }
        sg_in[n] = c;
        n += 1;
        k += 1;
    }
    sg_in[n] = 0;
    return true;
}

// is the first thing after the current token a [ ?
bool sg_bracket_next() {
    i64 k = 0;
    while is_space(lc(k)) { k += 1; }
    return lc(k) == '[';
}

// skip the tokens from the current one (the word, or the [ if after_open is 1) up to the matching ]: the current token is that ]
// (the text that is pushed next goes in front of what follows it)
void sg_skip(i64 after_open) {
    if after_open == 0 { next(); }                  // the [
    i64 depth = 0;
    while true {
        if tok_kind == T_EOF { die("a ] was expected"); }
        if tok_is("[") { depth += 1; }
        if tok_is("]") {
            depth -= 1;
            if depth == 0 { break; }
        }
        next();
    }
}

// the part sg_in[from .. to) without the spaces at both ends, copied to dst
void sg_part(char^ dst, i64 from, i64 to, i64 cap) {
    while from < to && is_space(sg_in[from]) { from += 1; }
    while to > from && is_space(sg_in[to - 1]) { to -= 1; }
    i64 n = 0;
    while from < to && n < cap - 1 {
        dst[n] = sg_in[from];
        n += 1;
        from += 1;
    }
    dst[n] = 0;
}

// the place of the first  =  (not part of ==, <=, >=, !=) or  >>  that is not inside brackets or parentheses; -1 if none
i64 sg_find(i64 want_shift) {
    i64 depth = 0;
    i64 i = 0;
    while sg_in[i] != 0 {
        i64 c = sg_in[i];
        if c == '(' || c == '[' { depth += 1; }
        if c == ')' || c == ']' { depth -= 1; }
        if depth == 0 {
            if want_shift == 0 && c == '=' && sg_in[i + 1] != '=' && (i == 0 || (sg_in[i - 1] != '=' && sg_in[i - 1] != '<' && sg_in[i - 1] != '>' && sg_in[i - 1] != '!')) { return i; }
            if want_shift == 1 && c == '>' && sg_in[i + 1] == '>' { return i; }
        }
        i += 1;
    }
    return 0 - 1;
}

// "int^ p"  ->  the name in sg_tn and the type in sg_ty (the pointee, without the last ^, in sg_pt); false if it has no name or the type is not a pointer
bool sg_decl(char^ text) {
    i64 n = str_len(text);
    i64 e = n;
    while e > 0 && (is_letter(text[e - 1]) || is_digit(text[e - 1]) || text[e - 1] == '_') { e -= 1; }
    if e == n { return false; }
    i64 k = 0;
    while e + k < n && k < 60 {
        sg_tn[k] = text[e + k];
        k += 1;
    }
    sg_tn[k] = 0;
    i64 te = e;
    while te > 0 && is_space(text[te - 1]) { te -= 1; }
    if te == 0 || text[te - 1] != '^' { return false; }
    k = 0;
    while k < te && k < 120 {
        sg_ty[k] = text[k];
        k += 1;
    }
    sg_ty[k] = 0;
    k = 0;
    while k < te - 1 && k < 120 {
        sg_pt[k] = text[k];
        k += 1;
    }
    while k > 0 && is_space(sg_pt[k - 1]) { k -= 1; }
    sg_pt[k] = 0;
    return true;
}

// the bracket form of the word `kind` (0 alloc, 1 alloc0, 2 free, 3 grow, 4 arr) is in sg_in: make the new text in sg_out
void sg_make(i64 kind) {
    sg_out[0] = 0;
    char left[200];
    if kind == 4 {
        append_text(sg_out, "(");
        append_text(sg_out, sg_in);
        append_text(sg_out, ")");
        return;
    }
    if kind == 2 {
        i64 eq = sg_find(0);
        if eq < 0 {
            append_text(sg_out, "Mem::free(");
            append_text(sg_out, sg_in);
            append_text(sg_out, ")");
        } else {
            char nm[100];
            char cn[200];
            sg_part(@nm, 0, eq, 100);
            sg_part(@cn, eq + 1, str_len(sg_in), 200);
            if opt_debug == 1 {
                // a -d build also checks the size (then the usual free, which makes the variable null)
                append_text(sg_out, "Mem::check_size(");
                append_text(sg_out, @nm);
                append_text(sg_out, ", (");
                append_text(sg_out, @cn);
                append_text(sg_out, ") * sizeof(");
                append_text(sg_out, @nm);
                append_text(sg_out, "^)); ");
            }
            append_text(sg_out, "Mem::free(");
            append_text(sg_out, @nm);
            append_text(sg_out, ")");
        }
        return;
    }
    if kind == 3 {
        i64 eq3 = sg_find(0);
        if eq3 < 0 { die("grow[p = n] : the new size was expected after ="); }
        char nm3[100];
        char cn3[200];
        sg_part(@nm3, 0, eq3, 100);
        sg_part(@cn3, eq3 + 1, str_len(sg_in), 200);
        append_text(sg_out, "Mem::grow_slot((int^)@");
        append_text(sg_out, @nm3);
        append_text(sg_out, ", (");
        append_text(sg_out, @cn3);
        append_text(sg_out, ") * sizeof(");
        append_text(sg_out, @nm3);
        append_text(sg_out, "^))");
        return;
    }
    // alloc / alloc0: a declaration with a size, or a piece of a pool
    i64 sh = sg_find(1);
    if sh >= 0 {
        if kind != 0 { die("alloc0[..] has no pool form: take the piece with alloc[a[n] >> int^ p]"); }
        char src[100];
        char dst[100];
        sg_part(@src, 0, sh, 100);
        sg_part(@dst, sh + 2, str_len(sg_in), 100);
        // src = pool[count]
        i64 ob = 0;
        while src[ob] != 0 && src[ob] != '[' { ob += 1; }
        i64 cl = str_len(@src);
        if src[ob] != '[' || cl == 0 || src[cl - 1] != ']' { die("alloc[a[n] >> int^ p] : the part before >> must be pool[count]"); }
        i64 k = 0;
        while k < ob && k < 60 {
            sg_pool[k] = src[k];
            k += 1;
        }
        sg_pool[k] = 0;
        k = 0;
        while ob + 1 + k < cl - 1 && k < 190 {
            sg_cnt[k] = src[ob + 1 + k];
            k += 1;
        }
        sg_cnt[k] = 0;
        if !sg_decl(@dst) { die("alloc[a[n] >> int^ p] : the part after >> must be a pointer declaration like  int^ p"); }
        append_text(sg_out, sg_ty);
        append_text(sg_out, " ");
        append_text(sg_out, sg_tn);
        append_text(sg_out, " = (");
        append_text(sg_out, sg_ty);
        append_text(sg_out, ")Mem::take((void^)");
        append_text(sg_out, sg_pool);
        append_text(sg_out, ", (");
        append_text(sg_out, sg_cnt);
        append_text(sg_out, ") * sizeof(");
        append_text(sg_out, sg_pt);
        append_text(sg_out, "))");
        return;
    }
    i64 eq2 = sg_find(0);
    if eq2 < 0 { die("alloc[int^ p = n] : the number of elements was expected after ="); }
    sg_part(@left, 0, eq2, 200);
    sg_part(sg_cnt, eq2 + 1, str_len(sg_in), 200);
    if !sg_decl(@left) { die("alloc[int^ p = n] : a pointer declaration like  int^ p  was expected before ="); }
    append_text(sg_out, sg_ty);
    append_text(sg_out, " ");
    append_text(sg_out, sg_tn);
    append_text(sg_out, " = (");
    append_text(sg_out, sg_ty);
    if kind == 1 { append_text(sg_out, ")Mem::alloc0(("); } else { append_text(sg_out, ")Mem::alloc(("); }
    append_text(sg_out, sg_cnt);
    append_text(sg_out, ") * sizeof(");
    append_text(sg_out, sg_pt);
    append_text(sg_out, "))");
}

// several declarations in one: `int a = 1, b = 2;`  is  `int a = 1; int b = 2;`  (docs/syntax-design.md 112: the type is written once and
// belongs to every name, `int^ p, q;` makes two pointers). The text of the statement is read as written, up to the ; (a comma inside (), [], {}, <> or a
// text does not split). Called with the current token = the first word of the declaration; if the statement has a comma at the top, the tokens up
// to the ; are replaced by the separate declarations and true is given (the caller then reads the first one).
char^ dc_out;
bool decl_commas() {
    // the text of the statement: the current word and what follows it
    char txt[420];
    i64 n = 0;
    i64 w = 0;
    while tok_text[w] != 0 && n < 100 {
        txt[n] = tok_text[w];
        n += 1;
        w += 1;
    }
    i64 k = 0;
    i64 depth = 0;
    bool comma = false;
    bool in_init = false;
    while true {
        i64 c = lc(k);
        if c == 0 || n >= 410 { return false; }
        if c == '"' || c == 39 {
            i64 q = c;
            txt[n] = c;
            n += 1;
            k += 1;
            while lc(k) != 0 && lc(k) != q && n < 410 {
                if lc(k) == 92 { txt[n] = lc(k); n += 1; k += 1; }
                txt[n] = lc(k);
                n += 1;
                k += 1;
            }
            if lc(k) == 0 { return false; }
            txt[n] = lc(k);
            n += 1;
            k += 1;
            continue;
        }
        if c == '/' && (lc(k + 1) == '/' || lc(k + 1) == '*') {
            // a comment is not part of the statement: its commas and brackets do not count
            if lc(k + 1) == '/' { while lc(k) != 0 && lc(k) != 10 { k += 1; } }
            else { k += 2; while lc(k) != 0 && !(lc(k) == '*' && lc(k + 1) == '/') { k += 1; } if lc(k) != 0 { k += 2; } }
            txt[n] = ' ';
            n += 1;
            continue;
        }
        if c == '(' || c == '[' || c == '{' { depth += 1; }
        if c == ')' || c == ']' || c == '}' { depth -= 1; }
        if c == '=' && depth == 0 { in_init = true; }
        if c == '<' { return false; }                          // a < anywhere (Result<A, B>, a comparison): not read as a list of names
        if c == ';' && depth <= 0 { break; }
        if c == ',' && depth == 0 { comma = true; in_init = false; }
        txt[n] = c;
        n += 1;
        k += 1;
    }
    txt[n] = 0;
    if !comma { return false; }
    // the first part: TYPE name [= init]; the type is what stands before the name
    i64 e = 0;
    depth = 0;
    i64 eq = 0 - 1;
    while e < n && !(txt[e] == ',' && depth == 0) {
        if txt[e] == '(' || txt[e] == '[' || txt[e] == '{' { depth += 1; }
        if txt[e] == ')' || txt[e] == ']' || txt[e] == '}' { depth -= 1; }
        if txt[e] == '=' && depth == 0 && eq < 0 && txt[e + 1] != '=' { eq = e; }
        e += 1;
    }
    i64 le = eq;
    if le < 0 { le = e; }
    while le > 0 && is_space(txt[le - 1]) { le -= 1; }
    if le > 0 && txt[le - 1] == ']' {
        // an array: skip the [..] groups to find the name
        while le > 0 && txt[le - 1] == ']' {
            while le > 0 && txt[le - 1] != '[' { le -= 1; }
            if le > 0 { le -= 1; }
            while le > 0 && is_space(txt[le - 1]) { le -= 1; }
        }
    }
    i64 ne = le;
    while le > 0 && (is_letter(txt[le - 1]) || is_digit(txt[le - 1]) || txt[le - 1] == '_') { le -= 1; }
    if le == ne || le == 0 { return false; }
    i64 te = le;
    while te > 0 && is_space(txt[te - 1]) { te -= 1; }
    if te == 0 { return false; }
    char ty[120];
    i64 tn = 0;
    while tn < te && tn < 118 {
        ty[tn] = txt[tn];
        tn += 1;
    }
    ty[tn] = 0;
    dc_out[0] = 0;
    i64 st = 0;
    bool first = true;
    while st < n {
        i64 en = st;
        depth = 0;
        while en < n && !(txt[en] == ',' && depth == 0) {
            if txt[en] == '(' || txt[en] == '[' || txt[en] == '{' { depth += 1; }
            if txt[en] == ')' || txt[en] == ']' || txt[en] == '}' { depth -= 1; }
            en += 1;
        }
        i64 a = st;
        i64 b2 = en;
        while a < b2 && is_space(txt[a]) { a += 1; }
        while b2 > a && is_space(txt[b2 - 1]) { b2 -= 1; }
        if b2 > a {
            if !first { append_text(dc_out, @ty); append_text(dc_out, " "); }
            char one[200];
            i64 on = 0;
            while a < b2 && on < 198 {
                one[on] = txt[a];
                on += 1;
                a += 1;
            }
            one[on] = 0;
            append_text(dc_out, @one);
            // `int a, b = 5;`: a name without a value takes the value of the next name that has one (docs/syntax-design.md 114)
            bool has_eq = false;
            i64 dq = b2 - on;
            i64 dd = 0;
            while dq < b2 {
                if txt[dq] == '(' || txt[dq] == '[' || txt[dq] == '{' { dd += 1; }
                if txt[dq] == ')' || txt[dq] == ']' || txt[dq] == '}' { dd -= 1; }
                if txt[dq] == '=' && dd == 0 && txt[dq + 1] != '=' { has_eq = true; }
                dq += 1;
            }
            // an array (int arr[3], n = 3;) does not take the value
            i64 dk2 = b2 - on;
            while dk2 < b2 { if txt[dk2] == '[' { has_eq = true; } dk2 += 1; }
            if !has_eq {
                i64 ns = en + 1;
                bool found = false;
                while ns < n && !found {
                    i64 ne2 = ns;
                    i64 d3 = 0;
                    i64 eqp = 0 - 1;
                    while ne2 < n && !(txt[ne2] == ',' && d3 == 0) {
                        if txt[ne2] == '(' || txt[ne2] == '[' || txt[ne2] == '{' { d3 += 1; }
                        if txt[ne2] == ')' || txt[ne2] == ']' || txt[ne2] == '}' { d3 -= 1; }
                        if txt[ne2] == '=' && d3 == 0 && eqp < 0 && txt[ne2 + 1] != '=' { eqp = ne2; }
                        ne2 += 1;
                    }
                    if eqp >= 0 {
                        found = true;
                        char val[200];
                        i64 vn = 0;
                        i64 vq = eqp;
                        while vq < ne2 && vn < 198 {
                            val[vn] = txt[vq];
                            vn += 1;
                            vq += 1;
                        }
                        val[vn] = 0;
                        append_text(dc_out, " ");
                        append_text(dc_out, @val);
                    }
                    ns = ne2 + 1;
                }
            }
            append_text(dc_out, "; ");
        }
        first = false;
        st = en + 1;
    }
    if str_len(dc_out) > 560 { die("this declaration list is too long"); }
    while !tok_is(";") {
        if tok_kind == T_EOF { die("a ; was expected at the end of the declaration"); }
        next();
    }
    push_macro(dc_out);
    next();
    return true;
}

// The counting loop  for i = A < B; i++ {  : the current token is the name i (after `for`). It is rewritten as
//   for int i = A, __bN = B; i < __bN; i++ {      (B is worked out once; i is an int)
// and the tokens up to the first ; at depth 0 are replaced. Returns true if the rewrite was made.
i64 fc_n;
char^ fc_out;
bool for_count() {
    if tok_kind != T_IDENT { return false; }
    i64 k = 0;
    while is_space(lc(k)) { k += 1; }
    if lc(k) != '=' || lc(k + 1) == '=' { return false; }
    k += 1;
    // the text of A and B: A is up to the first < at depth 0, B up to ; at depth 0
    char ta[200];
    char tb[200];
    i64 na = 0;
    i64 nb = 0;
    i64 depth = 0;
    bool seen_lt = false;
    while true {
        i64 c = lc(k);
        if c == 0 { return false; }
        if c == '"' || c == 39 {
            // a text or a character in A or B: copied whole (a < or ; inside it is not looked at)
            i64 q2 = c;
            while true {
                if na >= 190 || nb >= 190 { return false; }
                if seen_lt { tb[nb] = c; nb += 1; } else { ta[na] = c; na += 1; }
                k += 1;
                c = lc(k);
                if c == 0 || c == 10 { return false; }
                if c == 92 {
                    if seen_lt { tb[nb] = c; nb += 1; } else { ta[na] = c; na += 1; }
                    k += 1;
                    c = lc(k);
                    if c == 0 || c == 10 { return false; }
                    continue;
                }
                if c == q2 { break; }
            }
            if seen_lt { tb[nb] = c; nb += 1; } else { ta[na] = c; na += 1; }
            k += 1;
            continue;
        }
        if c == '(' || c == '[' || c == '{' { depth += 1; }
        if c == ')' || c == ']' || c == '}' { depth -= 1; }
        if c == ';' && depth <= 0 { break; }
        if c == '{' && depth == 0 { return false; }
        if c == '<' && depth == 0 && !seen_lt {
            if lc(k + 1) == '<' || lc(k + 1) == '=' { return false; }
            seen_lt = true;
            k += 1;
            continue;
        }
        if seen_lt {
            if nb >= 190 { return false; }
            tb[nb] = c;
            nb += 1;
        } else {
            if na >= 190 { return false; }
            ta[na] = c;
            na += 1;
        }
        k += 1;
    }
    if !seen_lt { return false; }
    ta[na] = 0;
    tb[nb] = 0;
    fc_n += 1;
    char nm[32];
    str_copy(@nm, "__b", 32);
    char num[16];
    i64 v = fc_n;
    i64 d = 0;
    char rev[16];
    while v > 0 { rev[d] = '0' + v % 10; d += 1; v = v / 10; }
    i64 q = 0;
    while d > 0 { d -= 1; num[q] = rev[d]; q += 1; }
    num[q] = 0;
    append_text(@nm, @num);
    fc_out[0] = 0;
    append_text(fc_out, "int ");
    append_text(fc_out, tok_text);
    append_text(fc_out, " = ");
    append_text(fc_out, @ta);
    append_text(fc_out, ", ");
    append_text(fc_out, @nm);
    append_text(fc_out, " = ");
    append_text(fc_out, @tb);
    append_text(fc_out, "; ");
    append_text(fc_out, tok_text);
    append_text(fc_out, " < ");
    append_text(fc_out, @nm);
    append_text(fc_out, ";");
    if str_len(fc_out) > 560 { die("this for loop head is too long"); }
    while !tok_is(";") {
        if tok_kind == T_EOF { die("a ; was expected in the head of the for loop"); }
        next();
    }
    push_macro(fc_out);
    next();
    return true;
}

// `loop { ... }` is `while true { ... }`: the word loop is a loop only when a { follows it (loop stays a name for a variable); the current token becomes `while` and `true` comes next
void loop_word() {
    if !tok_is("loop") { return; }
    i64 k = 0;
    while is_space(lc(k)) { k += 1; }
    if lc(k) != '{' { return; }
    str_copy(tok_text, "while", 8);
    push_macro("true");
}

// is the first thing after the current token a < ?   (alloc<int n>(50)   free<n>)
bool sg_angle_next() {
    i64 k = 0;
    while is_space(lc(k)) { k += 1; }
    return lc(k) == '<';
}

// the angle form (Jex, docs/syntax-design.md 111) of alloc (kind 0) or free (kind 2): sg_in gets the text of the bracket form
//   alloc<int n>(50)  ->  int^ n = 50  (as alloc[int^ n = 50])        free<n>  ->  n  (as free[n])
bool sg_read_angle(i64 kind) {
    i64 k = 0;
    while is_space(lc(k)) { k += 1; }
    k += 1;
    char head[120];
    i64 hn = 0;
    while true {
        i64 c = lc(k);
        if c == 0 || c == 10 || hn >= 110 { return false; }
        if c == '>' { break; }
        head[hn] = c;
        hn += 1;
        k += 1;
    }
    head[hn] = 0;
    k += 1;
    while hn > 0 && is_space(head[hn - 1]) { hn -= 1; }
    head[hn] = 0;
    sg_in[0] = 0;
    if kind == 2 {
        append_text(sg_in, @head);
        return true;
    }
    while is_space(lc(k)) { k += 1; }
    if lc(k) != '(' { return false; }
    k += 1;
    i64 depth = 1;
    char cnt[200];
    i64 cn = 0;
    while true {
        i64 c2 = lc(k);
        if c2 == 0 || cn >= 190 { return false; }
        if c2 == '(' { depth += 1; }
        if c2 == ')' {
            depth -= 1;
            if depth == 0 { break; }
        }
        cnt[cn] = c2;
        cn += 1;
        k += 1;
    }
    cnt[cn] = 0;
    // head = "int n": the name is the last word, the type is what comes before it
    i64 e = hn;
    while e > 0 && (is_letter(head[e - 1]) || is_digit(head[e - 1]) || head[e - 1] == '_') { e -= 1; }
    if e == hn || e == 0 { return false; }
    i64 te = e;
    while te > 0 && is_space(head[te - 1]) { te -= 1; }
    if te == 0 { return false; }
    i64 j = 0;
    while j < te {
        sg_in[j] = head[j];
        j += 1;
    }
    sg_in[j] = 0;
    append_text(sg_in, "^ ");
    append_text(sg_in, @head + e);
    append_text(sg_in, " = ");
    append_text(sg_in, @cnt);
    return true;
}

// skip the tokens of the angle form up to its last one: the `)` of alloc<..>(..), the `>` of free<..>
void sg_skip_angle(i64 kind) {
    if kind == 2 {
        next();
        next();
        next();
        return;
    }
    i64 depth = 0;
    bool seen = false;
    while true {
        if tok_kind == T_EOF { die("a ) was expected after alloc<type name>("); }
        if tok_is("(") { depth += 1; seen = true; }
        if tok_is(")") {
            depth -= 1;
            if seen && depth == 0 { break; }
        }
        next();
    }
}

// the word `pool` of the language (docs/syntax-design.md 130.2): the library struct Pool<T> of stdlib
//   pool<Bullet> b(1000);        ->  Pool<Bullet> b = Pool<Bullet>::make(1000, 0);
//   pool<Bullet> b(1000, grow);  ->  Pool<Bullet> b = Pool<Bullet>::make(1000, 1);
//   pool<Bullet> b;              ->  Pool<Bullet> b;      (a global: its size comes with b.size(n, grow) in main)
// the current token is `pool`; the text after it is read from the source, like the angle form of alloc
bool pool_read(char^ ty, char^ nm, char^ ar, bool^ has_args) {
    i64 k = 0;
    while is_space(lc(k)) { k += 1; }
    if lc(k) != '<' { return false; }
    k += 1;
    i64 d = 1;
    i64 tn = 0;
    while true {
        i64 c = lc(k);
        if c == 0 || c == 10 || tn >= 100 { return false; }
        if c == '<' { d += 1; }
        if c == '>' {
            d -= 1;
            if d == 0 { break; }
        }
        ty[tn] = c;
        tn += 1;
        k += 1;
    }
    ty[tn] = 0;
    k += 1;
    while is_space(lc(k)) { k += 1; }
    i64 nn = 0;
    while is_letter(lc(k)) || is_digit(lc(k)) || lc(k) == '_' {
        if nn >= 60 { return false; }
        nm[nn] = lc(k);
        nn += 1;
        k += 1;
    }
    nm[nn] = 0;
    if nn == 0 { return false; }
    while is_space(lc(k)) { k += 1; }
    ar[0] = 0;
    has_args[0] = false;
    if lc(k) == ';' { return true; }
    if lc(k) != '(' { return false; }
    k += 1;
    i64 depth = 1;
    i64 an = 0;
    while true {
        i64 c2 = lc(k);
        if c2 == 0 || c2 == 10 || an >= 150 { return false; }
        if c2 == '(' { depth += 1; }
        if c2 == ')' {
            depth -= 1;
            if depth == 0 { break; }
        }
        ar[an] = c2;
        an += 1;
        k += 1;
    }
    ar[an] = 0;
    has_args[0] = true;
    return true;
}

// true when the statement was replaced (the tokens of the form are skipped and its usual text is read next)
bool pool_statement(bool top) {
    if tok_kind != T_IDENT || !str_eq(tok_text, "pool") { return false; }
    if lookup_var(tok_text) { return false; }               // a variable that is called pool
    char ty[110];
    char nm[64];
    char ar[160];
    bool has = false;
    if !pool_read(@ty, @nm, @ar, @has) { return false; }
    // `, grow` at the end of the arguments
    i64 an = str_len(@ar);
    char more = '0';
    i64 e = an;
    while e > 0 && is_space(ar[e - 1]) { e -= 1; }
    if e >= 4 && ar[e - 4] == 'g' && ar[e - 3] == 'r' && ar[e - 2] == 'o' && ar[e - 1] == 'w' {
        i64 b = e - 4;
        while b > 0 && is_space(ar[b - 1]) { b -= 1; }
        if b > 0 && ar[b - 1] == ',' {
            more = '1';
            b -= 1;
            ar[b] = 0;
        }
    }
    if top && has { die_help("a global pool has no size at its declaration", "write  pool<T> name;  here and  name.size(n, 0);  at the start of main"); }
    sg_out[0] = 0;
    append_text(sg_out, "Pool<");
    append_text(sg_out, @ty);
    append_text(sg_out, "> ");
    append_text(sg_out, @nm);
    if has {
        append_text(sg_out, " = Pool<");
        append_text(sg_out, @ty);
        append_text(sg_out, ">::make(");
        append_text(sg_out, @ar);
        append_text(sg_out, ", ");
        char mo[2];
        mo[0] = more;
        mo[1] = 0;
        append_text(sg_out, @mo);
        append_text(sg_out, ")");
    }
    if str_len(sg_out) > 390 { die("this pool form is too long"); }
    // skip the tokens: pool < T > name ( ... )  or  pool < T > name
    i64 depth = 0;
    bool seen = false;
    while true {
        next();
        if tok_kind == T_EOF { die("a ) was expected after pool<T> name("); }
        if has {
            if tok_is("(") { depth += 1; seen = true; }
            if tok_is(")") {
                depth -= 1;
                if seen && depth == 0 { break; }
            }
        } else if tok_kind == T_IDENT && str_eq(tok_text, @nm) {
            break;
        }
    }
    push_macro(sg_out);
    next();
    return true;
}

// the current token is alloc, alloc0, free or grow at the start of a statement, followed by [ : the statement is replaced by its usual
// form (without the ; that follows)
bool sg_statement() {
    if tok_kind != T_IDENT { return false; }
    if pool_statement(false) { return true; }
    i64 kind = 0 - 1;
    if str_eq(tok_text, "alloc") { kind = 0; }
    else if str_eq(tok_text, "alloc0") { kind = 1; }
    else if str_eq(tok_text, "free") { kind = 2; }
    else if str_eq(tok_text, "grow") { kind = 3; }
    if kind < 0 { return false; }
    if lookup_var(tok_text) { return false; }               // a variable of that name: p[i] stays an index
    if (kind == 0 || kind == 2) && sg_angle_next() {
        if !sg_read_angle(kind) { return false; }
        sg_skip_angle(kind);
        sg_make(kind);
        if str_len(sg_out) > 290 { die("this < > form is too long"); }
        push_macro(sg_out);
        next();
        return true;
    }
    if !sg_bracket_next() { return false; }
    if !sg_read(0) { return false; }
    sg_skip(0);
    sg_make(kind);
    if str_len(sg_out) > 290 { die("this [ ] form is too long"); }
    push_macro(sg_out);
    next();
    return true;
}

// an identifier in an expression: a variable, an element, a deref or a call
// `fs.read(p)`, `tcp.listen(8080)`: the name of a module that `using` has opened, a dot, and one of its static functions.
// A variable, a global, a function or an enum of the same name wins. On success `name` is the name of the struct.
// A module that exists but is not open is an error that says how to open it.
bool module_dot(char^ name) {
    if !tok_is(".") || name[0] < 'a' || name[0] > 'z' { return false; }
    if lookup_var(name) || find_func(name) >= 0 || find_device(name) >= 0 || find_enum(name) >= 0 { return false; }
    i64 row = mod_find("", name);
    if row < 0 { return false; }
    char^ stn = mod_row(row, 2);
    // the word after the dot
    i64 k = 0;
    while lc(k) == ' ' || lc(k) == 9 { k += 1; }
    char fnm[64];
    i64 j = 0;
    while (is_alnum(lc(k + j)) || lc(k + j) == '_') && j < 62 {
        fnm[j] = lc(k + j);
        j += 1;
    }
    fnm[j] = 0;
    if j == 0 { return false; }
    char full[200];
    str_copy(@full, stn, 64);
    i64 n = str_len(@full);
    full[n] = '_';
    full[n + 1] = '_';
    str_copy(@full + n + 2, mod_row(row, 3), 20);
    str_copy(@full + str_len(@full), @fnm, 60);
    i64 fi = find_func(@full);
    if fi < 0 { if pass_no < 2 { str_copy(name, stn, 64); str_copy(mod_prefix, mod_row(row, 3), 60); return true; } return false; }
    if fself[fi] == 1 { return false; }
    if !mod_open(row, @fnm) {
        if pass_no < 2 {
            str_copy(name, stn, 64);             // pass 1 only learns: read it as the call it will be
            str_copy(mod_prefix, mod_row(row, 3), 60);
            return true;
        }
        {
            char hp[200];
            str_copy(@hp, "write ", 200);
            append_text(@hp, mod_row(row, 0));
            append_text(@hp, "::");
            append_text(@hp, name);
            append_text(@hp, ".");
            append_text(@hp, @fnm);
            append_text(@hp, "(...), or add  using ");
            append_text(@hp, mod_row(row, 0));
            append_text(@hp, ";  (or  using ");
            append_text(@hp, mod_row(row, 0));
            append_text(@hp, "::");
            append_text(@hp, name);
            append_text(@hp, ".");
            append_text(@hp, @fnm);
            append_text(@hp, ";)");
            begin_msg("error");
            write_err("unknown name '");
            write_err(name);
            write_err("' (the module is not open)");
            end_msg();
            write_err("  help: ");
            write_err(@hp);
            write_err("\n");
            err_count += 1;
            err_summary();
            cos_exit(1);
        }
        return false;
    }
    str_copy(name, stn, 64);
    str_copy(mod_prefix, mod_row(row, 3), 60);
    return true;
}

void gen_identifier() {
    str_copy(id_name, tok_text, 256);
    i64 idl = str_len(id_name);
    if idl > 5 && id_name[idl - 1] == 'n' && id_name[idl - 2] == 'e' && id_name[idl - 3] == 'l' && id_name[idl - 4] == '_' && id_name[idl - 5] == '_' {
        warn("'name__len' is the old way to read the length of an array parameter; use 'name.len'", "oldlen");
    }
    next();
    if tok_is(".") && find_device(id_name) >= 0 && !lookup_var(id_name) {
        gen_device_read();                  // Uart.flags.bit(5)
        return;
    }
    if tok_is("(") && str_eq(id_name, "move") && !lookup_var(id_name) && find_func(id_name) < 0 {
        // move(p) : p gives its memory away (the value is used, p becomes null)
        next();
        parse_expr();
        expect(")");
        i64 mi = 0 - 1;
        if rv_valid == 1 { mi = own_find(rv_off); }
        if mi < 0 && ex_ty >= 100 && struct_has_free(ex_ty - 100) && rv_valid == 0 {
            // move(ps[i]) : an element of a struct that frees itself: copied into a temporary owner, the element is emptied
            i64 mv_s = ex_ty - 100;
            i64 mv_sz = ssize[mv_s];
            push_x0();
            ty_tid = 0;
            add_local("..moved", 0, 16 + mv_s, mv_sz, 0);
            i64 mv_at = loff[lcount - 1];
            ins_n("add x3, x29, #", mv_at);
            ins_n("mov x2, ", mv_sz);
            emit_copy_call(mv_s);
            emit_line("ldr x0, [sp, #0]");
            emit_line("add sp, sp, #16");
            emit_line("mov x1, 0");
            i64 mv_k = 0;
            while mv_k < mv_sz {
                ins_mem("str", "x1", "x0", mv_k);
                mv_k += 8;
            }
            struct_owner_at(mv_at, mv_s);
            ins_n("add x0, x29, #", mv_at);
            rv_valid = 1;
            rv_off = mv_at;
            return;
        }
        if mi < 0 && pass_no >= 2 { die("move(...) needs a local variable that owns memory (made by alloc or arr)"); }
        if mi >= 0 {
            emit_owner_null(mi);
            if own_blk[mi] == cur_blk { own_moved[mi] = 1; }
        }
        rv_valid = 0;
        return;
    }
    if tok_is("(") && str_eq(id_name, "__hash") && !lookup_var(id_name) {
        // __hash(x) : a number for a key of a Map / Set (a whole number, a pointer, a float or a String)
        next();
        parse_expr();
        expect(")");
        if ex_ty == 80 {
            rt_call("__Str__hash");
        } else {
            rt_call("__Str__hashint");
        }
        ex_w = 8;
        ex_ty = 0;
        rv_valid = 0;
        return;
    }
    if tok_is("(") && str_eq(id_name, "stg") && !lookup_var(id_name) && find_func(id_name) < 0 {
        // stg(x) : a new String with the number, the character, the bool or the String x
        next();
        parse_expr();
        expect(")");
        i64 sx_ty = ex_ty;
        i64 sx_w = ex_w;
        if sx_ty == 80 {
            rt_call("__Str__clone");
        } else if sx_w == 9 {
            rt_call("__Str__from");                      // a text
        } else if is_float(sx_ty) {
            if sx_ty == 90 { f32_to_f64(0); }
            rt_call("__Str__from_double");
        } else if sx_ty == 1 {
            // a bool: true or false
            i64 lt = new_label();
            i64 le = new_label();
            emit_line("cmp x0, 0");
            jump_if("eq", lt);
            place_text("true", 4);
            jump(le);
            place_label(lt);
            place_text("false", 5);
            place_label(le);
            rt_call("__Str__from");
        } else if sx_w == 2 && !is_float(sx_ty) {
            rt_call("__Str__from_char");
        } else if sx_ty == 0 || sx_ty == 2 || sx_ty == 96 || is_unsigned(sx_ty) || (sx_ty >= 3 && sx_ty < 80) {
            emit_line("mov x1, 0");
            if sx_ty == 95 { emit_line("mov x1, 1"); }
            rt_call("__Str__from_int");
        } else if pass_no >= 3 {                         // before that a name that is not known has no type yet
            die_help("stg(x) works on numbers, characters, bools and Strings", "write stg(n) for a number, stg(c) for a char, str(s) for a String");
        }
        str_temp();
        return;
    }
    if tok_is("[") && str_eq(id_name, "arr") && !lookup_var(id_name) && find_func(id_name) < 0 {
        // arr[n] is arr(n)
        if sg_read(1) {
            sg_skip(1);
            sg_make(4);
            push_macro(sg_out);
            next();
        }
    }
    if tok_is("(") && str_eq(id_name, "arr") && !lookup_var(id_name) && find_func(id_name) < 0 {
        // arr(n) : a new dynamic array with room for n elements
        next();
        i64 esz = arr_esize;
        arr_esize = 0;
        if esz == 0 && pass_no >= 2 { die("arr(...) needs to know its element type: write  T[] x = arr(n);"); }
        parse_expr();
        expect(")");
        bin_type(0, ex_ty);
        emit_line("mov x1, x0");
        ins_n("mov x0, ", esz);
        rt_call("__Arr__make");
        ex_w = 8;
        ex_ty = 99;
        last_call_owning = 1;
        rv_valid = 0;
        return;
    }
    if tok_is("(") && !(lookup_var(id_name) && v_tid < 0 && v_kind != 2) {
        resolve_callee();
        gen_call();
        call_postfix();
        return;
    }
    if tok_is("::") || module_dot(id_name) {
        gen_scope();
        return;
    }
    if !lookup_var(id_name) {
        if find_using_member(id_name) {
            ins_n("mov x0, ", found_val);
            ex_w = 8;
            return;
        }
        // a function name used as a value
        resolve_callee();
        i64 fv = find_func(id_name);
        if fv >= 0 {
            gen_function_value(fv, id_name);
            return;
        }
        if str_eq(id_name, "self") { die("self can only be used in a method that has it as its first parameter: write  int name(self) { ... }"); }
        if pass_no < 2 {
            emit_line("mov x0, 0");
            ex_ty = 97;
            ex_w = 8;
            return;
        }
        die_name("unknown name", id_name);
    }
    if v_local >= 1 && v_kind == 0 { uninit_read(find_local(id_name)); }
    if v_local >= 1 { loan_read(find_local(id_name)); }
    char gi_name[256];
    str_copy(@gi_name, id_name, 256);
    parse_lvalue();
    if try_indirect_call() { return; }
    finish_rvalue();
    if lv_done == 1 && tok_is(".") { call_postfix(); }       // s.trim().len : go on with the result of a method
}

// the function f used as a value (its name without a call): x0 = its address,
// ex_ty = the type of its signature
void gen_function_value(i64 fi, char^ name) {
    if pass_no < 2 { ex_ty = 97; ex_w = 8; emit_line("mov x0, 0"); return; }
    if fself[fi] == 1 || farr[fi] != 0 { die_name("the address of a method or of a function with an array parameter cannot be taken", name); }
    if fnpar[fi] > 8 { die_name("a function with more than 8 parameters cannot be used as a value", name); }
    i64 k = 0;
    while k < fnpar[fi] {
        sg_tmp[k] = fptid[fi * 8 + k];
        k += 1;
    }
    i64 r = fret[fi];
    if fvoid[fi] == 1 { r = 98; }
    i64 sg = sig_intern(r, fnpar[fi]);
    note_call(name);                     // the function is used: keep it in the program
    emit_str("adr x0, ");
    emit_line(name);
    ex_w = 8;
    ex_ty = 0 - sg - 1;
}

// a call through a function pointer: its value is in x0, the token is "("
void gen_call_indirect(i64 tid) {
    i64 sg = 0 - tid - 1;
    push_x0();                           // the address waits under the arguments
    expect("(");
    i64 pre = 0;
    i64 tmp_off = 0;
    i64 r = sig_ret[sg];
    if r >= 100 && r < 200 {
        ty_tid = 0;
        add_local("..result", 0, 16 + r - 100, ssize[r - 100], 0);
        tmp_off = loff[lcount - 1];
        ins_n("add x0, x29, #", tmp_off);
        push_x0();
        pre = 1;
    }
    call_sig = sg;
    call_fi = 0 - 1;
    call_skip = 0;
    i64 n = parse_args();
    if n != sig_n[sg] && pass_no >= 2 { die("wrong number of arguments for this function pointer"); }
    n += pre;
    pop_args(n);
    if n <= 8 {
        emit_line("ldr x9, [sp, #0]");
        emit_line("add sp, sp, #16");
        emit_line("blr x9");
    } else {
        ins_mem("ldr", "x9", "sp", n * 16);       // the address is under the argument slots
        emit_line("blr x9");
        ins_n("add sp, sp, #", n * 16 + 16);
    }
    if tmp_off != 0 { ins_n("add x0, x29, #", tmp_off); }
    ex_w = 8;
    ex_ty = r;
    if r == 98 { ex_ty = 0; }
}

// ---------------------------------------------------------- dynamic arrays
// A variable of type T[] holds the address of a header [length, capacity, data, element size]
// (see std/prelude.j, struct __Arr). The packed element type: code | ptr << 8 | (tid + 1024) << 17.

i64 dyn_pack(i64 code, i64 ptr, i64 tid) {
    return code + ptr * 1024 + (tid + 1024) * 1048576;
}

i64 dyn_code(i64 info) {
    return info % 1024;
}

i64 dyn_ptr(i64 info) {
    return (info / 1024) % 1024;
}

i64 dyn_tid(i64 info) {
    return info / 1048576 - 1024;
}

// A value of a struct that frees itself (it has a method free(self)) cannot be copied. It moves: a fresh value (the result of
// a call, a constructor) is taken over, a plain local variable is emptied (zeroed) after its bytes were copied, anything
// else is an error. Returns 1 for a fresh value, 2 for a local variable (its frame offset in own_src_off), else dies.
i64 struct_source(i64 sidx) {
    if last_call_struct == 1 && last_call_struct_off != 0 {
        own_src_off = last_call_struct_off;
        return 2;
    }
    if rv_valid == 1 {
        i64 oi = own_find(rv_off);
        if oi >= 0 && own_kind[oi] == 4 {
            own_src_off = rv_off;
            return 2;
        }
    }
    if pass_no >= 2 { die_name("a value that frees itself can only be taken from a call or from a local variable (it moves); use a pointer for the rest", sname + sidx * 64); }
    return 1;
}

// the local variable at frame offset off (a struct of size bytes) becomes empty: zeros
void emit_zero_local(i64 off, i64 size) {
    ow_add(5, off, size, 0, 0);          // the tree makes the same zeros (a value that frees itself moved out of the local)
    i64 zk = 0;
    emit_line("mov x1, 0");
    while zk < size {
        ins_mem("str", "x1", "x29", off + zk);
        zk += 8;
    }
}

// ---------------------------------------------------------------- String
// A String is a dynamic array of char (a header on the heap) that is marked by the type id 70 in its
// packed element type. In expressions its type is 80. It is copied when it is assigned (a copy of
// a String variable, a text, or a temporary that is taken over), is freed at the end of its block
// like the other owners, and a String made by an expression (a + b, s.slice(..), a call) is a
// temporary owner of kind 2 that is freed at the end of the statement unless it is taken over.
bool is_str_dyn(i64 info) {
    return info != 0 && dyn_code(info) == 2 && dyn_tid(info) == 70;
}

// T[][] and String[][] (spec 125): a dynamic array whose elements are arrays (8 bytes each, the header of the row); the array owns its rows.
// The type of a row is kept in a table; the element type id of the outer array is 200000 + its place there.
i64^ nest_row;
i64 nest_n;

i64 nest_of(i64 row) {
    for k = 0 < nest_n; k++ { if nest_row[k] == row { return 200000 + k; } }
    if nest_n >= 256 * tbl_mult { die("too many different arrays of arrays in one program"); }
    nest_row[nest_n] = row;
    nest_n += 1;
    return 200000 + nest_n - 1;
}

bool is_nest_dyn(i64 info) {
    return info != 0 && dyn_code(info) == 8 && dyn_ptr(info) == 0 && dyn_tid(info) >= 200000;
}

// the type of a row of an array of arrays
i64 nest_row_of(i64 info) {
    return nest_row[dyn_tid(info) - 200000];
}

// String[]: a dynamic array whose elements are Strings (8 bytes each); the array owns them
bool is_strarr_dyn(i64 info) {
    return info != 0 && dyn_code(info) == 8 && dyn_ptr(info) == 0 && dyn_tid(info) == 71;
}


// x0 = a new String: remember it as a temporary owner
void str_temp() {
    if cond_depth > 0 { die_help("a new String cannot be made on the right of && or ||", "put it in a variable first"); }
    if cur_fidx < 0 { die("a String can only be made inside a function"); }
    ty_tid = 0;
    add_local(".t", 0, 8, 8, 0);
    i64 off = loff[lcount - 1];
    ins_mem("str", "x0", "x29", off);
    own_add(off, 2, 0);
    rv_valid = 1;
    rv_off = off;
    ex_ty = 80;
    ex_w = 8;
}

// how an operand is passed to the String routines: 0 a text, 1 a String, 2 one character
i64 str_kind() {
    if ex_ty == 80 { return 1; }
    if ex_w == 9 { return 0; }
    if ex_w == 2 { return 2; }
    if pass_no >= 2 { die("a String operand must be a String, a text or a char"); }
    return 0;
}

// x0 = the value of an expression that becomes the content of a String variable: afterwards x0 is a
// String that the destination owns (a text is copied, a String variable is copied, a temporary is taken over)
void str_adopt() {
    if pass_no >= 2 {
        if ex_ty == 80 {
            i64 ti = 0 - 1;
            if rv_valid == 1 { ti = own_find(rv_off); }
            if ti >= 0 && own_kind[ti] == 2 {
                ow_nk = 5;
                emit_owner_null(ti);
                own_moved[ti] = 1;
            } else {
                rt_call("__Str__clone");
            }
        } else if ex_w == 9 {
            rt_call("__Str__from");
        } else {
            begin_msg("error");
            write_err("a String cannot be made from ");
            type_name_err(ex_ty);
            end_msg();
            write_err("  help: a String comes from a text or another String; stg(value) makes text from a number\n");
            die_end();
        }
    }
    rv_valid = 0;
    ex_ty = 80;
    ex_w = 8;
}

// the temporaries from own[t0..] are freed (keep = 1: x0 is kept) and leave the list
bool is_temp_kind(i64 k) {
    return k == 2 || k == 6 || k == 7 || k == 9;
}

void str_flush(i64 t0, i64 keep) {
    i64 i = t0;
    i64 any = 0;
    i64 nfree = 0;
    i64 first_tmp = 0 - 1;
    while i < own_count {
        if is_temp_kind(own_kind[i]) && own_moved[i] == 0 {
            any = 1;
            nfree += 1;
        }
        if is_temp_kind(own_kind[i]) && first_tmp < 0 { first_tmp = i; }
        i += 1;
    }
    if first_tmp >= 0 { ow_add(2, 6, keep, own_rec[first_tmp], nfree); }
    if any == 1 {
        if keep == 1 { push_x0(); }
        i = own_count - 1;
        while i >= t0 {
            if is_temp_kind(own_kind[i]) && own_moved[i] == 0 {
                ow_add(3, own_off[i], own_kind[i], own_aux[i], 0);
                emit_owner_free(i);
            }
            i -= 1;
        }
        if keep == 1 {
            emit_line("ldr x0, [sp, #0]");
            emit_line("add sp, sp, #16");
        }
    }
    if first_tmp >= 0 { own_unlink(first_tmp); }
    i64 w = t0;
    i = t0;
    while i < own_count {
        if !is_temp_kind(own_kind[i]) {
            own_off[w] = own_off[i];
            own_kind[w] = own_kind[i];
            own_aux[w] = own_aux[i];
            own_rec[w] = own_rec[i];
            own_blk[w] = own_blk[i];
            own_moved[w] = own_moved[i];
            w += 1;
        }
        i += 1;
    }
    own_count = w;
}

void rt_call(char^ name) {
    if x_nostd == 1 && find_func(name) < 0 { need_std(name); }
    note_call(name);
    emit_str("bl ");
    emit_line(name);
}

// x0 = a header address: stop with an exception if it is null
void dyn_null_check() {
    i64 lok = new_label();
    emit_line("cmp x0, 0");
    jump_if("ne", lok);
    rt_call("__Arr__nullerr");
    place_label(lok);
}

// the loans of a dynamic array (135 m6): int^ first = @a[0]; a.push(x);  first[0]  -- the array may have moved, the pointer dangles
void loan_break() {
    if lv_base_local != 1 { return; }
    i64 al = find_local(lv_base);
    if al < 0 { return; }
    i64 j = 0;
    while j < lcount { if lloan[j] == al { lloanbad[j] = 1; } j += 1; }
}
void loan_read(i64 li) {
    if li < 0 || lloan[li] < 0 || lloanbad[li] == 0 { return; }
    lloanbad[li] = 0;
    char m[300];
    str_copy(@m, "'", 300);
    append_text(@m, lname + li * 64);
    append_text(@m, "' points into the array '");
    append_text(@m, lname + lloan[li] * 64);
    append_text(@m, "' that has grown since (push may move it): take the pointer again after the push");
    warn(@m, "own");
}

// the members of a String that are not those of every dynamic array; true if dm was one of them
// (x0 = the address of the variable, the token is after the name)
bool str_member(char^ dm) {
    if str_eq(dm, "push") {
        loan_break();
        expect("(");
        load_through(8);
        push_x0();
        parse_expr();
        expect(")");
        emit_line("mov x1, x0");
        emit_line("ldr x0, [sp, #0]");
        emit_line("add sp, sp, #16");
        rt_call("__Str__push");
        ex_ty = 0;
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "pop") {
        expect("(");
        expect(")");
        load_through(8);
        rt_call("__Str__pop");
        ex_w = 2;
        ex_ty = 0;
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "clear") {
        expect("(");
        expect(")");
        load_through(8);
        rt_call("__Str__clear");
        ex_ty = 0;
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "append") || str_eq(dm, "find") {
        bool is_find = str_eq(dm, "find");
        expect("(");
        load_through(8);
        push_x0();
        parse_expr();
        expect(")");
        i64 kb = str_kind();
        emit_line("mov x1, x0");
        emit_line("ldr x0, [sp, #0]");
        emit_line("add sp, sp, #16");
        ins_n("mov x2, ", kb);
        if is_find {
            rt_call("__Str__find");
            ex_w = 8;
        } else {
            rt_call("__Str__append");
        }
        ex_ty = 0;
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "slice") {
        expect("(");
        load_through(8);
        push_x0();
        parse_expr();
        push_x0();
        expect(",");
        parse_expr();
        expect(")");
        emit_line("mov x2, x0");
        emit_line("ldr x1, [sp, #0]");
        emit_line("ldr x0, [sp, #16]");
        emit_line("add sp, sp, #32");
        rt_call("__Str__slice");
        str_temp();
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "c") {
        expect("(");
        expect(")");
        load_through(8);
        rt_call("__Str__c");
        ex_w = 9;
        ex_ty = 0;
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "trim") || str_eq(dm, "upper") || str_eq(dm, "lower") {
        expect("(");
        expect(")");
        load_through(8);
        if str_eq(dm, "trim") { rt_call("__Str__trim"); }
        if str_eq(dm, "upper") { rt_call("__Str__upper"); }
        if str_eq(dm, "lower") { rt_call("__Str__lower"); }
        str_temp();
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "count") {
        expect("(");
        expect(")");
        load_through(8);
        rt_call("__Str__count");
        ex_w = 8;
        ex_ty = 0;
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "chars") {
        expect("(");
        expect(")");
        load_through(8);
        rt_call("__Str__chars");
        ex_w = 8;
        ex_ty = 99;
        ex_dyn = dyn_pack(8, 0, 71);       // a String[] that the caller owns
        last_call_owning = 1;
        rv_valid = 0;
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "char_at") {
        expect("(");
        load_through(8);
        push_x0();
        parse_expr();
        expect(")");
        emit_line("mov x1, x0");
        emit_line("ldr x0, [sp, #0]");
        emit_line("add sp, sp, #16");
        rt_call("__Str__char_at");
        str_temp();
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "to_int") || str_eq(dm, "to_double") {
        expect("(");
        expect(")");
        load_through(8);
        if str_eq(dm, "to_int") {
            rt_call("__Str__to_int");
            ex_ty = 0;
        } else {
            rt_call("__Str__to_double");
            ex_ty = 91;
        }
        ex_w = 8;
        rv_valid = 0;
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "starts_with") || str_eq(dm, "ends_with") || str_eq(dm, "contains") {
        expect("(");
        load_through(8);
        push_x0();
        parse_expr();
        expect(")");
        i64 kx = str_kind();
        emit_line("mov x1, x0");
        emit_line("ldr x0, [sp, #0]");
        emit_line("add sp, sp, #16");
        ins_n("mov x2, ", kx);
        if str_eq(dm, "starts_with") { rt_call("__Str__starts_with"); }
        if str_eq(dm, "ends_with") { rt_call("__Str__ends_with"); }
        if str_eq(dm, "contains") {
            rt_call("__Str__find");
            emit_line("mov x1, 0");
            compare("ge");
        }
        ex_w = 8;
        ex_ty = 1;
        rv_valid = 0;
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "replace") {
        expect("(");
        load_through(8);
        push_x0();
        parse_expr();
        i64 ka = str_kind();
        push_x0();
        expect(",");
        parse_expr();
        expect(")");
        i64 kb = str_kind();
        emit_line("mov x3, x0");
        ins_n("mov x4, ", kb);
        emit_line("ldr x1, [sp, #0]");
        ins_n("mov x2, ", ka);
        emit_line("ldr x0, [sp, #16]");
        emit_line("add sp, sp, #32");
        rt_call("__Str__replace");
        str_temp();
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "repeat") {
        expect("(");
        load_through(8);
        push_x0();
        parse_expr();
        expect(")");
        emit_line("mov x1, x0");
        emit_line("ldr x0, [sp, #0]");
        emit_line("add sp, sp, #16");
        rt_call("__Str__repeat");
        str_temp();
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "split") {
        expect("(");
        load_through(8);
        push_x0();
        parse_expr();
        expect(")");
        i64 ks = str_kind();
        emit_line("mov x1, x0");
        emit_line("ldr x0, [sp, #0]");
        emit_line("add sp, sp, #16");
        ins_n("mov x2, ", ks);
        rt_call("__Str__split");
        ex_w = 8;
        ex_ty = 99;
        ex_dyn = dyn_pack(8, 0, 71);       // a String[] that the caller owns
        last_call_owning = 1;
        rv_valid = 0;
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "resize") { die_help("a String has no resize", "use push, append or slice"); }
    return false;
}

// the members of a String[] (x0 = the address of the variable); true if dm was one of them
// a list written where a new array of a known kind is wanted (`return [a, b]`): x0 = the new array, which the receiver owns
void parse_list_value(i64 want) {
    i64 code = dyn_code(want);
    i64 eptr = dyn_ptr(want);
    i64 etid = dyn_tid(want);
    bool texts = is_strarr_dyn(want);
    bool rows = is_nest_dyn(want);
    if !texts && !rows && eptr == 0 && code >= 16 && code < 400 { die_help("a list of structs cannot be written here yet", "make the array first and push the values:  Point[] a = arr(2); a.push(p);"); }
    i64 esz = size_of(code);
    if eptr != 0 || texts || rows { esz = 8; }
    next();                              // "["
    ins_n("mov x0, ", esz);
    emit_line("mov x1, 4");
    rt_call("__Arr__make");
    push_x0();                           // the new array
    while !tok_is("]") {
        emit_line("ldr x0, [sp, #0]");
        push_x0();
        if rows {
            if !tok_is("[") { die_help("every value of this list is a row, written as a list", "return [[1, 2], [3]];"); }
            parse_list_value(nest_row_of(want));
            emit_line("mov x1, x0");
            emit_line("ldr x0, [sp, #0]");
            emit_line("add sp, sp, #16");
            rt_call("__Arr__push_row");
        } else if texts {
            parse_expr();
            str_adopt();                 // the array gets its own String
            emit_line("mov x1, x0");
            emit_line("ldr x0, [sp, #0]");
            emit_line("add sp, sp, #16");
            rt_call("__Str__apush");
        } else {
            parse_expr();
            if eptr == 0 { check_assign(etid); }
            push_x0();
            emit_line("ldr x0, [sp, #16]");
            rt_call("__Arr__slot");      // x0 = the place of the new element
            emit_line("mov x3, x0");
            emit_line("ldr x1, [sp, #0]");
            emit_line("add sp, sp, #32");
            store_through(code);
        }
        if tok_is(",") { next(); } else if !tok_is("]") { die_found("a , or ] in the list", "write the values with commas between them:  [1, 2, 3]"); }
    }
    next();                              // "]"
    emit_line("ldr x0, [sp, #0]");
    emit_line("add sp, sp, #16");
    ex_ty = 99;
    ex_w = 8;
    ex_dyn = want;
    last_call_owning = 1;
    rv_valid = 0;
}

// the members of an array of arrays: push copies the row (push(move(row)) hands it over; a new array is taken as it is)
bool nest_member(char^ dm) {
    if str_eq(dm, "push") {
        loan_break();
        i64 outer = lv_dyn;
        i64 row = nest_row_of(outer);
        expect("(");
        load_through(8);
        push_x0();
        bool moved = tok_is("move") && lc_after_space_lex() == '(' && find_func("move") < 0;
        last_call_owning = 0;
        arr_esize = size_of(dyn_code(row));           // g.push(arr(n)) : a new row of this type
        ex_dyn = 0;                                   // arr(n) does not say what it holds
        parse_expr();
        arr_esize = 0;
        expect(")");
        if ex_ty == 99 && ex_dyn == 0 { ex_dyn = row; }
        if ex_ty != 99 || ex_dyn != row { die_help("push of an array of arrays takes a row of the same kind", "int[][] g = arr(4); int[] row = [1, 2]; g.push(row);   or  g.push(move(row));"); }
        if !moved && last_call_owning != 1 {
            if is_strarr_dyn(row) { rt_call("__Str__aclone"); } else { rt_call("__Arr__clone"); }
        }
        last_call_owning = 0;
        emit_line("mov x1, x0");
        emit_line("ldr x0, [sp, #0]");
        emit_line("add sp, sp, #16");
        rt_call("__Arr__push_row");
        ex_ty = 0;
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "free") || str_eq(dm, "clear") || str_eq(dm, "pop") || str_eq(dm, "insert") || str_eq(dm, "remove") || str_eq(dm, "resize") || str_eq(dm, "clone") || str_eq(dm, "sort") || str_eq(dm, "contains") || str_eq(dm, "index_of") {
        die_help("an array of arrays has push, len, cap and [ ] for now", "work on a row instead:  g[i].clear()");
    }
    return false;
}

bool strarr_member(char^ dm) {
    if str_eq(dm, "push") {
        loan_break();
        expect("(");
        load_through(8);
        push_x0();
        parse_expr();
        expect(")");
        str_adopt();                     // the array gets its own copy (or takes a temporary over)
        emit_line("mov x1, x0");
        emit_line("ldr x0, [sp, #0]");
        emit_line("add sp, sp, #16");
        rt_call("__Str__apush");
        ex_ty = 0;
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "pop") {
        expect("(");
        expect(")");
        load_through(8);
        rt_call("__Str__apop");
        str_temp();                      // the String that came out is a temporary
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "insert") {
        expect("(");
        load_through(8);
        push_x0();
        parse_expr();
        push_x0();
        expect(",");
        parse_expr();
        expect(")");
        str_adopt();
        emit_line("mov x2, x0");
        emit_line("ldr x1, [sp, #0]");
        emit_line("ldr x0, [sp, #16]");
        emit_line("add sp, sp, #32");
        rt_call("__Str__ainsert");
        ex_ty = 0;
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "remove") {
        expect("(");
        load_through(8);
        push_x0();
        parse_expr();
        expect(")");
        emit_line("mov x1, x0");
        emit_line("ldr x0, [sp, #0]");
        emit_line("add sp, sp, #16");
        rt_call("__Str__aremove");
        ex_ty = 0;
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "clear") || str_eq(dm, "sort") {
        expect("(");
        expect(")");
        load_through(8);
        if str_eq(dm, "clear") { rt_call("__Str__clear_all"); } else { rt_call("__Str__asort"); }
        ex_ty = 0;
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "contains") || str_eq(dm, "index_of") {
        bool want_bool = str_eq(dm, "contains");
        expect("(");
        load_through(8);
        push_x0();
        parse_expr();
        expect(")");
        i64 kx = str_kind();
        emit_line("mov x1, x0");
        emit_line("ldr x0, [sp, #0]");
        emit_line("add sp, sp, #16");
        ins_n("mov x2, ", kx);
        rt_call("__Str__aindex");
        ex_w = 8;
        ex_ty = 0;
        if want_bool {
            emit_line("mov x1, 0");
            compare("ge");
            ex_ty = 1;
        }
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "free") {
        expect("(");
        expect(")");
        push_x0();                       // the variable's address
        load_through(8);
        rt_call("__Str__free_all");
        emit_line("ldr x3, [sp, #0]");
        emit_line("add sp, sp, #16");
        emit_line("mov x1, 0");
        store_through(8);
        ex_ty = 0;
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "join") {
        expect("(");
        load_through(8);
        push_x0();
        parse_expr();
        expect(")");
        i64 kj = str_kind();
        emit_line("mov x1, x0");
        emit_line("ldr x0, [sp, #0]");
        emit_line("add sp, sp, #16");
        ins_n("mov x2, ", kj);
        rt_call("__Str__ajoin");
        str_temp();
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "resize") {
        expect("(");
        load_through(8);
        push_x0();
        parse_expr();
        expect(")");
        emit_line("mov x1, x0");
        emit_line("ldr x0, [sp, #0]");
        emit_line("add sp, sp, #16");
        rt_call("__Str__aresize");        // new places are null Strings
        ex_ty = 0;
        lv_done = 1;
        return true;
    }
    return false;
}

// how the array routines compare elements of this type: 0 signed, 1 unsigned (also pointers), 2 float, 3 double
i64 arr_kind(i64 code, i64 eptr) {
    if eptr != 0 { return 1; }
    if code == 6 { return 2; }
    if code == 7 { return 3; }
    if code == 2 || code == 3 || code == 11 || code == 12 || code == 13 || code == 14 { return 1; }
    return 0;
}

// insert remove sort contains index_of on an array of numbers / pointers (x0 = the address of the variable)
bool num_member(char^ dm, i64 code, i64 eptr, i64 etid) {
    if code >= 16 && eptr == 0 {
        if str_eq(dm, "insert") || str_eq(dm, "remove") || str_eq(dm, "sort") || str_eq(dm, "contains") || str_eq(dm, "index_of") {
            die_name("this method works on arrays of numbers, pointers and Strings", dm);
        }
        return false;
    }
    i64 kind = arr_kind(code, eptr);
    if str_eq(dm, "sort") {
        expect("(");
        expect(")");
        load_through(8);
        ins_n("mov x1, ", kind);
        rt_call("__Arr__sort");
        ex_ty = 0;
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "remove") {
        expect("(");
        load_through(8);
        push_x0();
        parse_expr();
        expect(")");
        emit_line("mov x1, x0");
        emit_line("ldr x0, [sp, #0]");
        emit_line("add sp, sp, #16");
        rt_call("__Arr__remove");
        ex_ty = 0;
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "insert") {
        expect("(");
        load_through(8);
        push_x0();
        parse_expr();
        push_x0();
        expect(",");
        parse_expr();
        if eptr == 0 { check_assign(etid); }
        expect(")");
        emit_line("mov x2, x0");
        emit_line("ldr x1, [sp, #0]");
        emit_line("ldr x0, [sp, #16]");
        emit_line("add sp, sp, #32");
        rt_call("__Arr__insert");
        ex_ty = 0;
        lv_done = 1;
        return true;
    }
    if str_eq(dm, "contains") || str_eq(dm, "index_of") {
        bool want_bool = str_eq(dm, "contains");
        expect("(");
        load_through(8);
        push_x0();
        parse_expr();
        if eptr == 0 { check_assign(etid); }
        expect(")");
        emit_line("mov x1, x0");
        emit_line("ldr x0, [sp, #0]");
        emit_line("add sp, sp, #16");
        ins_n("mov x2, ", kind);
        rt_call("__Arr__index");
        ex_w = 8;
        ex_ty = 0;
        if want_bool {
            emit_line("mov x1, 0");
            compare("ge");
            ex_ty = 1;
        }
        lv_done = 1;
        return true;
    }
    return false;
}

// x[i] on a dynamic array: x0 = the address of the variable
void dyn_index() {
    i64 info = lv_dyn;
    i64 code = dyn_code(info);
    i64 eptr = dyn_ptr(info);
    i64 etid = dyn_tid(info);
    if is_str_dyn(info) { etid = 0; }     // the elements of a String are plain chars
    load_through(8);                     // x0 = the header
    dyn_null_check();
    push_x0();
    i64 sv_self = lv_self;
    next();                              // "["
    parse_expr();
    expect("]");
    lv_done = 0;                         // the index may have been  a.len  : that set lv_done and lv_self of its own
    lv_self = sv_self;
    pop_x1();                            // x1 = the header, x0 = the index
    if opt_debug == 1 {
        i64 lok = new_label();
        emit_line("ldr x2, [x1, #0]");
        emit_line("cmp x0, x2");
        jump_if("lo", lok);
        emit_line("mov x1, x2");
        emit_line("bl j2k_oob");
        place_label(lok);
        used_oob = 1;
    }
    emit_line("ldr x2, [x1, #16]");
    i64 esz = size_of(code);
    if esz == 1 {
        // nothing to multiply
    } else if esz == 2 || esz == 4 || esz == 8 || esz == 16 {
        i64 ek = 1;
        if esz == 4 { ek = 2; }
        if esz == 8 { ek = 3; }
        if esz == 16 { ek = 4; }
        ins_n("lsl x0, x0, #", ek);                  // a shift: the lifter can fold it into the address of the load or store
    } else {
        ins_n("mov x3, ", esz);
        emit_line("mul x0, x0, x3");
    }
    emit_line("add x0, x0, x2");
    lv_code = code;
    lv_ptr = eptr;
    lv_tid = etid;
    if eptr != 0 { lv_tid = 0; }
    lv_kind = 0;
    lv_dyn = 0;
    lv_fresh = 0;
    lv_row = 0;
    if is_nest_dyn(info) {
        // an element of an array of arrays is the row: an array variable (grid[i].push(x), grid[i][j])
        lv_code = 8;
        lv_ptr = 0;
        lv_tid = 99;
        lv_kind = 3;
        lv_dyn = nest_row_of(info);
        lv_row = 1;
    }
    if is_strarr_dyn(info) {
        // an element of a String[] is a String variable
        lv_code = 8;
        lv_ptr = 0;
        lv_tid = 99;
        lv_kind = 3;
        lv_dyn = dyn_pack(2, 0, 70);
    }
}

// x.len  x.cap  x.push(v)  x.pop()  x.resize(n)  x.clear()  x.free()  on a dynamic array
// (x0 = the address of the variable). Sets lv_done, or turns a popped struct into the object.
void dyn_member() {
    i64 info = lv_dyn;
    i64 code = dyn_code(info);
    i64 eptr = dyn_ptr(info);
    i64 etid = dyn_tid(info);
    if is_str_dyn(info) { etid = 0; }     // the elements of a String are plain chars
    next();                              // "."
    if tok_kind != T_IDENT { die_help("a member name was expected", "write the name of a field or a method after the dot"); }
    char dm[64];
    str_copy(@dm, tok_text, 64);
    next();
    ex_w = 8;
    ex_ty = 0;
    if is_str_dyn(info) && str_member(@dm) { return; }
    if is_nest_dyn(info) && nest_member(@dm) { return; }
    if is_strarr_dyn(info) && strarr_member(@dm) { return; }
    if str_eq(@dm, "clone") && !is_str_dyn(info) {
        // a copy of an array (a String[] copies its Strings): a new array that the receiver owns
        expect("(");
        expect(")");
        load_through(8);
        if is_strarr_dyn(info) {
            rt_call("__Str__aclone");
        } else if code >= 16 && code < 400 && eptr == 0 && struct_has_free(code - 16) {
            rt_call("__Arr__clone_move");           // the elements free themselves: they move to the copy, the old array is emptied
        } else {
            rt_call("__Arr__clone");
        }
        ex_w = 8;
        ex_ty = 99;
        ex_dyn = info;
        last_call_owning = 1;
        rv_valid = 0;
        lv_done = 1;
        return;
    }
    if !is_str_dyn(info) && !is_strarr_dyn(info) && num_member(@dm, code, eptr, etid) { return; }
    if str_eq(@dm, "len") || str_eq(@dm, "cap") {
        load_through(8);
        dyn_null_check();
        if str_eq(@dm, "len") { emit_line("ldr x0, [x0, #0]"); } else { emit_line("ldr x0, [x0, #8]"); }
        lv_done = 1;
        return;
    }
    if str_eq(@dm, "push") {
        loan_break();
        expect("(");
        load_through(8);
        push_x0();                       // the header
        arr_esize = 0;
        parse_expr();
        if eptr == 0 { check_assign(etid); }
        expect(")");
        i64 push_owner = 0 - 1;
        if rv_valid == 1 { push_owner = own_find(rv_off); }
        // a struct that frees itself (Node::Name("x")) that was just made: it moves into the array, the temporary is emptied below
        i64 push_src = 0 - 1;
        if code >= 16 && code < 400 && eptr == 0 && struct_has_free(code - 16) {
            if last_call_struct == 1 && last_call_struct_off != 0 {
                push_src = last_call_struct_off;
            } else if push_owner >= 0 && own_kind[push_owner] == 4 {
                push_src = rv_off;
            }
        }
        push_x0();                       // the value (the address of a struct)
        emit_line("ldr x0, [sp, #16]");
        if opt_debug == 0 && opt_pushfast == 1 {
            // the common case in line: the array is not null and has room (length < capacity): the place is data + length * size, the length goes up by one.
            // Otherwise (null, full) the call does it and says what is wrong.
            i64 pslow = new_label();
            i64 pdone = new_label();
            i64 psz = size_of(code);
            if eptr != 0 { psz = 8; }
            emit_line("cmp x0, 0");
            jump_if("eq", pslow);
            emit_line("ldr x1, [x0, #0]");
            emit_line("ldr x2, [x0, #8]");
            emit_line("cmp x1, x2");
            jump_if("hs", pslow);
            emit_line("ldr x2, [x0, #16]");
            if psz == 1 {
                emit_line("add x2, x2, x1");
            } else if psz == 2 || psz == 4 || psz == 8 || psz == 16 {
                i64 psk = 1;
                if psz == 4 { psk = 2; }
                if psz == 8 { psk = 3; }
                if psz == 16 { psk = 4; }
                ins_n("lsl x3, x1, #", psk);
                emit_line("add x2, x2, x3");
            } else {
                ins_n("mov x3, ", psz);
                emit_line("madd x2, x1, x3, x2");
            }
            emit_line("add x1, x1, #1");
            emit_line("str x1, [x0, #0]");
            emit_line("mov x0, x2");
            emit_str("b ");
            emit_lab(pdone);
            emit_nl();
            place_label(pslow);
            emit_line("ldr x0, [sp, #16]");
            rt_call("__Arr__slot");          // x0 = the place of the new element
            place_label(pdone);
        } else {
            rt_call("__Arr__slot");          // x0 = the place of the new element
        }
        emit_line("mov x3, x0");
        emit_line("ldr x1, [sp, #0]");
        emit_line("add sp, sp, #32");
        if code >= 16 && code < 400 && eptr == 0 {
            emit_line("mov x0, x1");
            ins_n("mov x2, ", ssize[code - 16]);
            emit_copy_call(code - 16);
            if push_src >= 0 {
                emit_zero_local(push_src, ssize[code - 16]);          // the array owns what the struct owned
                i64 psi = own_find(push_src);
                if psi >= 0 && own_blk[psi] == cur_blk { own_moved[psi] = 1; }
            }
        } else {
            store_through(code);
        }
        if push_owner >= 0 && push_src < 0 {
            ow_nk = 3;
            emit_owner_null(push_owner);       // the array owns the pointer now
            if own_blk[push_owner] == cur_blk { own_moved[push_owner] = 1; }
        }
        ex_ty = 0;
        lv_done = 1;
        return;
    }
    if str_eq(@dm, "pop") {
        expect("(");
        expect(")");
        load_through(8);
        rt_call("__Arr__pop");           // x0 = where the removed element still is
        if code >= 16 && code < 400 && eptr == 0 {
            lv_code = code;              // a struct: it is the object from here on
            lv_kind = 0;
            lv_ptr = 0;
            lv_tid = etid;
            lv_dyn = 0;
            lv_fresh = 0;
            lv_done = 0;
            return;
        }
        load_through(code);
        ex_w = code;
        ex_ty = etid;
        if eptr != 0 { ex_ty = 0; }
        if eptr == 2 { ex_w = 9; }
        lv_done = 1;
        return;
    }
    if str_eq(@dm, "resize") {
        expect("(");
        load_through(8);
        push_x0();
        parse_expr();
        bin_type(0, ex_ty);
        expect(")");
        emit_line("mov x1, x0");
        emit_line("ldr x0, [sp, #0]");
        emit_line("add sp, sp, #16");
        rt_call("__Arr__resize");
        lv_done = 1;
        return;
    }
    if str_eq(@dm, "clear") {
        expect("(");
        expect(")");
        load_through(8);
        dyn_null_check();
        emit_line("mov x1, 0");
        emit_line("str x1, [x0, #0]");
        lv_done = 1;
        return;
    }
    if str_eq(@dm, "free") {
        expect("(");
        expect(")");
        push_x0();                       // the variable's address
        load_through(8);
        if code >= 16 && code < 400 && eptr == 0 && struct_has_free(code - 16) {
            char tn2[128];
            free_thunk_name(@tn2, code - 16);
            rt_call(@tn2);
        } else {
            rt_call("__Arr__free");
        }
        emit_line("ldr x3, [sp, #0]");
        emit_line("add sp, sp, #16");
        emit_line("mov x1, 0");
        store_through(8);                // the variable is null from now on
        lv_done = 1;
        return;
    }
    die_name("a dynamic array has no such member", @dm);
}

// after an l-value chain: if the object is a function pointer and "(" follows, call it
bool try_indirect_call() {
    if lv_done == 1 || lv_kind != 0 || lv_tid >= 0 || lv_code >= 16 { return false; }
    if !tok_is("(") { return false; }
    load_through(lv_code);
    gen_call_indirect(lv_tid);
    return true;
}

// the value of the object found by the l-value chain (x0 = its address)
void finish_rvalue() {
    if lv_done == 1 { return; }
    alias_src = 0;
    if lv_fresh == 1 && lv_kind == 0 && lv_ptr >= 16 && lv_ptr < 1000 && lv_base_local == 1 {
        i64 ali = find_local(lv_base);
        if ali >= 0 && lalias[ali] == 1 {
            // a name bound in a case to a struct that frees itself, read as a whole: the struct (its address)
            load_through(8);
            ex_w = 8;
            ex_ty = 100 + lv_ptr - 16;
            alias_src = 1;
            return;
        }
    }
    if lv_fresh == 1 && lv_base_local == 1 && (lv_kind == 0 || lv_kind == 3) {
        rv_valid = 1;
        rv_off = lv_base_off;
        i64 oi = own_find(lv_base_off);
        if oi >= 0 && own_moved[oi] == 1 { warn("this variable was moved and is used afterwards (it is null now)", "moved"); }
        if oi >= 0 && own_moved[oi] == 2 { if in_free_call == 1 { warn("this variable was already freed by Mem::free and is freed again (it is null now)", "moved"); } else { warn("this variable was freed by Mem::free and is used afterwards (it is null now)", "moved"); } }
    }
    if lv_kind == 3 {
        load_through(8);                 // a dynamic array as a value: its header address
        ex_w = 8;
        ex_ty = 99;
        ex_dyn = lv_dyn;
        if is_str_dyn(lv_dyn) { ex_ty = 80; }
        return;
    }
    if lv_kind == 1 {
        if in_cout == 0 && pass_no >= 2 { die("an array needs an index (or @)"); }
        if lv_nd == 1 {
            ex_arr_cnt = lv_cnt;
            ex_arr_code = lv_code;
        }
        ex_ty = 0;                   // cout << name : the text of a char array
        ex_w = 8;
        if lv_code == 2 { ex_w = 9; }
        return;
    }
    if lv_code >= 16 {
        ex_w = 8;                    // a struct value is its address
        ex_ty = 100 + lv_code - 16;
        return;
    }
    load_through(fl32_code(lv_code));
    ex_w = lv_code;
    ex_ty = lv_tid;
    if lv_ptr != 0 { ex_ty = 0; ex_isptr = 1; }
    if lv_ptr == 2 { ex_w = 9; }
}

// (T)x where T or x is a float; x0 = the value (type src)
void gen_float_cast(i64 to, i64 src, i64 to_width) {
    if is_float(to) && is_float(src) {
        if to == 90 && src == 91 || to == 90 && src == 92 {
            lit_to_f32(0);
        } else if to == 91 && src == 90 {
            f32_to_f64(0);
        }
        return;
    }
    if is_float(to) {
        // number -> float
        if !is_numeric(src) { die("only numbers can be cast to a float"); }
        char cv[8];
        str_copy(@cv, "scvtf", 8);
        if is_unsigned(src) { str_copy(@cv, "ucvtf", 8); }
        if to == 90 {
            emit_str(@cv);
            emit_line(" s0, x0");
            emit_line("fmov w0, s0");
        } else {
            emit_str(@cv);
            emit_line(" d0, x0");
            emit_line("fmov x0, d0");
        }
        return;
    }
    // float -> number (the fraction is cut off)
    if to != 0 && !is_unsigned(to) { die("a float can only be cast to a number type"); }
    char fz[8];
    str_copy(@fz, "fcvtzs", 8);
    if is_unsigned(to) { str_copy(@fz, "fcvtzu", 8); }
    if src == 90 {
        emit_line("fmov s0, w0");
        emit_str(@fz);
        emit_line(" x0, s0");
    } else {
        emit_line("fmov d0, x0");
        emit_str(@fz);
        emit_line(" x0, d0");
    }
    if to_width == 1 { emit_line("sxtb x0, x0"); }
    if to_width == 2 || to_width == 11 { emit_line("uxtb x0, x0"); }
    if to_width == 4 { emit_line("sxtw x0, x0"); }
    if to_width == 12 { emit_line("uxtw x0, x0"); }
    if to_width == 5 { emit_line("sxth x0, x0"); }
    if to_width == 14 { emit_line("uxth x0, x0"); }
}

// sizeof(Type) or sizeof(variable / field / element): the size in bytes, known now
void gen_sizeof() {
    next();                              // "sizeof"
    expect("(");
    i64 size = 0;
    if at_type() {
        parse_type();
        if ty_void == 1 && ty_ptr == 0 { die_help("sizeof(void) has no meaning", "give a type with a size: sizeof(int), sizeof(Point)"); }
        size = 8;
        if ty_ptr == 0 { size = size_of(ty_elem); }
    } else {
        // the operand is read only for its type: the code it makes is thrown away
        i64 sv_out = out_len;
        i64 sv_gl = gl_bytes;
        i64 sv_ginit = ginit_count;
        i64 sv_fp = used_fprint;
        i64 sv_oob = used_oob;
        i64 sv_lcount = lcount;
        i64 serial = lv_serial;
        i64 sv_cout = in_cout;
        in_cout = 1;                     // a whole array is allowed here
        parse_unary();
        in_cout = sv_cout;
        if lv_serial != serial && lv_done == 0 {
            if lv_kind == 1 {
                size = lv_cnt * size_of(lv_code);
            } else if lv_ptr != 0 {
                size = 8;
            } else if lv_tid == 1 {
                size = 1;
            } else {
                size = size_of(lv_code);
            }
        } else if ex_ty == 90 {
            size = 4;
        } else if ex_ty >= 100 {
            size = ssize[ex_ty - 100];
        } else {
            size = 8;
        }
        out_len = sv_out;
        gl_bytes = sv_gl;
        ginit_count = sv_ginit;
        used_fprint = sv_fp;
        used_oob = sv_oob;
        lcount = sv_lcount;
    }
    expect(")");
    ins_n("mov x0, ", size);
    ex_w = 8;
    ex_ty = 96;
}

// a value followed by ? : see gen_try_op
void parse_unary() {
    parse_unary_core();
    while tok_is("?") {
        gen_try_op();
    }
}

// the current token is a struct / enum name followed by :: (Name::call(...), not a type in a cast)?
bool scope_follows() {
    i64 k = 0;
    while lc(k) == 32 || lc(k) == 9 { k += 1; }
    return lc(k) == ':' && lc(k + 1) == ':';
}

// await t: waits for the task and gives its result (the same as t.wait()). The text `.wait()` is put after the operand.
void gen_await() {
    next();
    if tok_is("spawn") && is_letter(lc_after_space_lex()) && find_func("spawn") < 0 {
        spawn_wait = 1;                      // await spawn f(x): one call with .wait() at its end
        parse_unary_core();
        return;
    }
    parse_unary_core();
    // the operand is read; the next token was read too: step back to its start and put .wait() in front of it
    if err_base == cur_base {
        cur_pos = err_ls + err_col - 1;
        cur_line = err_line;
        cur_line_start = err_ls;
    }
    push_macro(".wait()");
    next();
    call_postfix();
}

void parse_unary_core() {
    rv_valid = 0;
    last_call_owning = 0;
    last_call_struct = 0;
    if tok_kind == T_NUM && tok_float == 1 {
        gen_float_literal();
        return;
    }
    if tok_kind == T_NUM {
        ins_n("mov x0, ", tok_num);
        ex_w = 0;
        ex_ty = 96;                      // a whole-number literal: fits a signed or an unsigned type
        if tok_char == 1 { ex_w = 2; }
        if tok_char == 0 && tok_num >= 0 && tok_num <= 1 { ex_ty = 2; }
        next();
        return;
    }
    if tok_kind == T_STR {
        gen_string();
        ex_w = 9;
        ex_ty = 0;
        if tok_is(".") {
            // "text".trim() : the text becomes a String (a temporary) that has the methods
            rt_call("__Str__from");
            str_temp();
            call_postfix();
        }
        return;
    }
    if tok_kind == T_IDENT {
        if lambda_fn_ahead() {
            gen_lambda_fn();
            return;
        }
        if tok_is("sizeof") {
            gen_sizeof();
            return;
        }
        if tok_is("spawn") && is_letter(lc_after_space_lex()) && find_func("spawn") < 0 {
            gen_spawn();
            return;
        }
        if tok_is("await") && (is_letter(lc_after_space_lex()) || lc_after_space_lex() == '(') && find_func("await") < 0 {
            gen_await();
            return;
        }
        if tok_is("true") {
            emit_line("mov x0, 1");
            ex_w = 8;
            ex_ty = 1;
            next();
            return;
        }
        if tok_is("false") {
            emit_line("mov x0, 0");
            ex_w = 8;
            ex_ty = 1;
            next();
            return;
        }
        if tok_is("null") {
            emit_line("mov x0, 0");
            ex_w = 8;
            ex_ty = 97;
            next();
            return;
        }
        if tok_is("nl") && !lookup_var(tok_text) && find_func(tok_text) < 0 {
            // nl : a new line (the character 10), for  cout << x << nl;  without typing a backslash
            emit_line("mov x0, 10");
            ex_w = 2;
            ex_ty = 96;
            next();
            return;
        }
        gen_identifier();
        return;
    }
    if tok_is("(") && lambda_ahead() {
        gen_lambda();
        return;
    }
    if tok_is("(") {
        next();
        if at_type() && !scope_follows() {
            parse_type();
            if ty_void == 1 && ty_ptr == 0 { die_help("a value cannot be cast to void", "remove the cast: a call result that is not needed can be left alone"); }
            expect(")");
            i64 cast_ty = ty_tid;
            i64 cast_ptr = ty_ptr;
            i64 cast_w = ty_width;
            parse_unary();
            if cast_ptr == 0 && pass_no >= 2 {
                if cast_ty == 1 { die_help("a value cannot be cast to bool", "write a comparison"); }
                if ex_ty == 1 { die_help("a bool cannot be cast", "write a comparison instead"); }
            }
            if cast_ptr == 0 && (is_float(cast_ty) || is_float(ex_ty)) {
                gen_float_cast(cast_ty, ex_ty, cast_w);
                ex_w = 8;
                ex_ty = cast_ty;
                return;
            }
            ex_ty = 0;
            if cast_ptr == 0 { ex_ty = cast_ty; }
            ty_width = cast_w;
            ty_ptr = cast_ptr;
            if ty_ptr != 0 {
                ex_w = 8;
                if ty_ptr == 2 { ex_w = 9; }          // (char^)p is a text
            } else {
                if ty_width == 1 { emit_line("sxtb x0, x0"); }
                if ty_width == 2 || ty_width == 11 { emit_line("uxtb x0, x0"); }
                if ty_width == 4 { emit_line("sxtw x0, x0"); }
                if ty_width == 12 { emit_line("uxtw x0, x0"); }
                if ty_width == 5 { emit_line("sxth x0, x0"); }
                if ty_width == 14 { emit_line("uxth x0, x0"); }
                ex_w = ty_width;
            }
            return;
        }
        parse_expr();
        expect(")");
        if tok_is(".") { call_postfix(); }               // (a + b).dot(c) : go on with the value in the parentheses
        return;
    }
    if tok_is("-") {
        next();
        if tok_kind == T_NUM && tok_float == 0 {
            ins_n("mov x0, ", 0 - tok_num);
            ex_w = 0;
            ex_ty = 0;
            next();
            return;
        }
        parse_unary();
        if ex_ty >= 100 && ex_ty < 1000 {
            emit_unary_operator(ex_ty);                  // -v : v.neg(), if the struct has  operator ... neg(self)
            return;
        }
        if is_float(ex_ty) {
            if ex_ty == 90 {
                emit_line("fmov s0, w0");
                emit_line("fneg s0, s0");
                emit_line("fmov w0, s0");
            } else {
                emit_line("fmov d0, x0");
                emit_line("fneg d0, d0");
                emit_line("fmov x0, d0");
            }
            return;
        }
        need_num(ex_ty);
        if is_unsigned(ex_ty) && pass_no >= 2 { die_help("unary minus does not apply to an unsigned number", "use 0 - x with a cast"); }
        ex_ty = 0;
        emit_line("mov x1, 0");
        emit_line("sub x0, x1, x0");
        return;
    }
    if tok_is("!") {
        next();
        parse_unary();
        need_bool();
        i64 lt = new_label();
        emit_line("cmp x0, 0");
        emit_line("mov x0, 1");
        jump_if("eq", lt);
        emit_line("mov x0, 0");
        place_label(lt);
        ex_w = 8;
        ex_ty = 1;
        return;
    }
    if tok_is("~") {
        next();
        parse_unary();
        need_num(ex_ty);
        if !is_unsigned(ex_ty) && ex_ty != 96 { ex_ty = 0; }          // the not of a number written in the program is still such a number
        emit_line("mov x1, -1");
        emit_line("eor x0, x0, x1");
        if ex_ty == 93 { emit_line("uxtb x0, x0"); }
        if ex_ty == 94 { emit_line("uxtw x0, x0"); }
        return;
    }
    if tok_is("@") {
        next();
        if tok_kind != T_IDENT { die("@ needs a variable name"); }
        str_copy(id_name, tok_text, 256);
        next();
        if !lookup_var(id_name) { die_name("unknown name", id_name); }
        i64 pin_i = find_local(id_name);
        if pin_i >= 0 && lpin[pin_i] > 0 { die_name("the address of a pinned variable cannot be taken (it lives in a register)", id_name); }
        uninit_clear(id_name);            // its address is taken: it may be written through it
        parse_lvalue();
        if lv_done == 1 { die("@ needs a variable, element or field"); }
        // a name bound in a case to a struct that frees itself is already a pointer to that struct: @name is that pointer
        i64 al = find_local(lv_base);
        if lv_fresh == 1 && lv_base_local == 1 && lv_kind == 0 && al >= 0 && lalias[al] == 1 { load_through(8); }
        at_arr_li = 0 - 1;
        if lv_fresh == 0 && lv_base_local == 1 && al >= 0 && ldyn[al] != 0 { at_arr_li = al; }
        at_local_plain = 0;
        if lv_fresh == 1 && lv_base_local == 1 && lv_kind == 0 && al >= 0 && lptr[al] == 0 && ldyn[al] == 0 { at_local_plain = 1; }
        ex_w = 8;
        ex_ty = 0;
        ex_isptr = 1;
        return;
    }
    die_found("an expression", "a value is a number, a name, a call, a text, or an expression in ( ); check for a missing value before an operator or a stray ; ) ]");
}

// -------------------------------------------------- binary operator levels

// right operand evaluated; x0 = right, the left value is on the stack:
// leaves x0 = left, x1 = right
void take_operands() {
    rv_valid = 0;
    emit_line("mov x1, x0");
    emit_line("ldr x0, [sp, #0]");
    emit_line("add sp, sp, #16");
}

// the instruction for an arithmetic/bit operator word or symbol applied to
// x0 and x1

// x1 = the divisor: 0 throws "division by zero" (catchable), in every build
i64 div_nonzero;             // 1: the divisor is a literal other than 0: no check
i64 div_lit;                 // the value of that literal (0 if the divisor is not a literal)
void emit_divzero_check() {
    if div_nonzero == 1 { return; }
    i64 lok = new_label();
    emit_line("cmp x1, 0");
    jump_if("ne", lok);
    emit_line("bl j2k_divzero");
    place_label(lok);
    used_divz = 1;
    if x_nostd == 0 { note_call("__panic"); }
}

// the magic number of the division by the constant d (Hacker's Delight, chapter 10): M as a signed 64-bit number in div_mg_m and the shift
// in div_mg_s; used by the text path (emit_div_const) and by the lowering of the tree (jc_astlow.j)
i64 div_mg_m;
i64 div_mg_s;
void div_magic(i64 d) {
    u64 two63 = (u64)1 << 63;
    u64 ad = (u64)d;
    u64 anc = two63 - 1 - two63 % ad;
    i64 p = 63;
    u64 q1 = two63 / anc;
    u64 r1 = two63 - q1 * anc;
    u64 q2 = two63 / ad;
    u64 r2 = two63 - q2 * ad;
    u64 delta = 0;
    bool again = true;
    while again {
        p += 1;
        q1 = q1 * 2;
        r1 = r1 * 2;
        if r1 >= anc {
            q1 = q1 + 1;
            r1 = r1 - anc;
        }
        q2 = q2 * 2;
        r2 = r2 * 2;
        if r2 >= ad {
            q2 = q2 + 1;
            r2 = r2 - ad;
        }
        delta = ad - r2;
        again = q1 < delta || (q1 == delta && r1 == 0);
    }
    div_mg_m = (i64)(q2 + 1);
    div_mg_s = p - 64;
}

// x0 = x0 / d or x0 % d for a whole number d >= 1 known now (signed): without the slow sdiv instruction. A power of two is a shift;
// any other number d is a multiplication by a "magic" number and a shift (Hacker's Delight, chapter 10): the high half of
// x0 * M (smulh), a correction, a shift, and the sign bit added. x1..x4 are used.
void emit_div_const(i64 d, bool is_mod) {
    // the divisor was loaded into x1 just before (mov x1, d): it is not needed
    i64 dl = out_len - 1;
    if dl > 12 && out_buf[dl] == 10 {
        i64 st = dl;
        while st > 0 && out_buf[st - 1] != 10 { st -= 1; }
        if out_buf[st] == 'm' && out_buf[st + 1] == 'o' && out_buf[st + 2] == 'v' && out_buf[st + 3] == ' ' && out_buf[st + 4] == 'x' && out_buf[st + 5] == '1' && out_buf[st + 6] == ',' {
            i64 v = 0;
            i64 q = st + 8;
            bool digits = q < dl;
            while q < dl {
                i64 c = out_buf[q];
                if c < '0' || c > '9' { digits = false; }
                v = v * 10 + (c - '0');
                q += 1;
            }
            if digits && v == d { out_len = st; }
        }
    }
    if d == 1 {
        if is_mod { emit_line("mov x0, 0"); }
        return;
    }
    if (d & (d - 1)) == 0 {
        i64 k = 0;
        while (1 << k) < d { k += 1; }
        emit_line("asr x2, x0, #63");
        ins_n("lsr x2, x2, #", 64 - k);
        emit_line("add x2, x0, x2");
        ins_n("asr x2, x2, #", k);              // x2 = the quotient (cut towards zero)
        if is_mod {
            ins_n("lsl x2, x2, #", k);
            emit_line("sub x0, x0, x2");
        } else {
            emit_line("mov x0, x2");
        }
        return;
    }
    div_magic(d);
    i64 m = div_mg_m;
    i64 sh = div_mg_s;
    ins_n("mov x4, ", m);
    emit_line("smulh x2, x0, x4");
    if m < 0 { emit_line("add x2, x2, x0"); }
    if sh > 0 { ins_n("asr x2, x2, #", sh); }
    emit_line("lsr x3, x2, #63");
    emit_line("add x2, x2, x3");                 // x2 = the quotient (cut towards zero)
    if is_mod {
        ins_n("mov x3, ", d);
        emit_line("msub x0, x2, x3, x0");
    } else {
        emit_line("mov x0, x2");
    }
}

void arith(char^ op) {
    if str_eq(op, "+") { emit_line("add x0, x0, x1"); return; }
    if str_eq(op, "-") { emit_line("sub x0, x0, x1"); return; }
    if str_eq(op, "*") { emit_line("mul x0, x0, x1"); return; }
    if str_eq(op, "/") {
        if div_lit >= 1 && uns_op == 0 && div_lit < 2147483648 {
            emit_div_const(div_lit, false);
            return;
        }
        emit_divzero_check();
        if uns_op == 1 { emit_line("udiv x0, x0, x1"); } else { emit_line("sdiv x0, x0, x1"); }
        return;
    }
    if str_eq(op, "%") {
        if div_lit >= 1 && uns_op == 0 && div_lit < 2147483648 {
            emit_div_const(div_lit, true);
            return;
        }
        emit_divzero_check();
        if uns_op == 1 { emit_line("udiv x2, x0, x1"); } else { emit_line("sdiv x2, x0, x1"); }
        emit_line("mul x2, x2, x1");
        emit_line("sub x0, x0, x2");
        return;
    }
    if str_eq(op, "&") { emit_line("and x0, x0, x1"); return; }
    if str_eq(op, "|") { emit_line("orr x0, x0, x1"); return; }
    if str_eq(op, "xor") { emit_line("eor x0, x0, x1"); return; }
    if str_eq(op, "<<") || str_eq(op, "shl") { emit_line("lsl x0, x0, x1"); return; }
    if str_eq(op, ">>") || str_eq(op, "shr") {
        if uns_op == 1 { emit_line("lsr x0, x0, x1"); } else { emit_line("asr x0, x0, x1"); }
        return;
    }
    die_name("unknown operator", op);
}

// the name of the method that an operator calls
void operator_method(char^ op, char^ out) {
    if str_eq(op, "+") { str_copy(out, "add", 16); }
    else if str_eq(op, "-") { str_copy(out, "sub", 16); }
    else if str_eq(op, "*") { str_copy(out, "mul", 16); }
    else if str_eq(op, "/") { str_copy(out, "div", 16); }
    else if str_eq(op, "==") || str_eq(op, "!=") { str_copy(out, "eq", 16); }
    else { die("this operator does not work on a struct"); }
}

// `left op right` where the left value is a struct: [sp] = the left value (its address), x0 = the right operand.
// 1..4 = f64x2 i64x2 f32x4 i32x4 ::load, 5..8 = the same .store; 0 = something else
i64 simd_mem_kind(char^ n) {
    if str_eq(n, "f64x2__load") { return 1; }
    if str_eq(n, "i64x2__load") { return 2; }
    if str_eq(n, "f32x4__load") { return 3; }
    if str_eq(n, "i32x4__load") { return 4; }
    if str_eq(n, "f64x2__store") { return 5; }
    if str_eq(n, "i64x2__store") { return 6; }
    if str_eq(n, "f32x4__store") { return 7; }
    if str_eq(n, "i32x4__store") { return 8; }
    if str_eq(n, "i8x16__load") { return 9; }
    if str_eq(n, "i8x16__store") { return 10; }
    return 0;
}

// the four types of #import <simd>: 1 = f64x2, 2 = i64x2, 3 = f32x4, 4 = i32x4; 0 = another struct
i64 simd_kind(i64 lt) {
    char^ n = sname + (lt - 100) * 64;
    if str_eq(n, "f64x2") { return 1; }
    if str_eq(n, "i64x2") { return 2; }
    if str_eq(n, "f32x4") { return 3; }
    if str_eq(n, "i32x4") { return 4; }
    if str_eq(n, "i8x16") { return 5; }
    return 0;
}

// the call that copies a struct of the index sidx (x0 = from, x3 = to, x2 = size): a simd value is copied as one 16-byte vector (the IR
// makes ldr q / str q of it, so a value that was written as a vector is read as a vector again)
void emit_copy_call(i64 sidx) {
    if ssize[sidx] == 16 && simd_kind(sidx + 100) != 0 {
        emit_line("bl j2k_copy16");
    } else {
        emit_line("bl j2k_copy");
    }
}

// a + b  a - b  a * b  a / b  on a simd struct: one NEON instruction on the whole 16 bytes. [sp] = the address of the left value,
// x0 = the address of the right value (or a number: the same number is used for every lane); the result is a temporary, x0 = its address
void emit_simd_op(char^ op, i64 lt, i64 kind) {
    bool is_f = kind == 1 || kind == 3;
    char arr[8];
    str_copy(@arr, ".4s", 8);
    if kind == 1 || kind == 2 { str_copy(@arr, ".2d", 8); }
    if kind == 5 { str_copy(@arr, ".16b", 8); }
    char ins[8];
    if str_eq(op, "+") { if is_f { str_copy(@ins, "fadd", 8); } else { str_copy(@ins, "add", 8); } }
    else if str_eq(op, "-") { if is_f { str_copy(@ins, "fsub", 8); } else { str_copy(@ins, "sub", 8); } }
    else if str_eq(op, "*") {
        if kind == 2 { die("i64x2 has no * (NEON has no 64-bit multiply); use f64x2 or i32x4"); }
        if is_f { str_copy(@ins, "fmul", 8); } else { str_copy(@ins, "mul", 8); }
    } else if str_eq(op, "/") {
        if !is_f { die_help("whole-number lanes have no /", "use f64x2 or f32x4"); }
        str_copy(@ins, "fdiv", 8);
    } else { die("a simd value works with + - * / only"); }
    i64 rt = ex_ty;
    bool scalar = rt < 100;
    if !scalar && rt != lt { die("the two simd values must have the same type"); }
    if scalar {
        if kind == 1 && rt != 91 && rt != 92 { die("a number for f64x2 must be a double"); }
        if kind == 3 && rt != 90 && rt != 92 { die("a number for f32x4 must be a float (write (float)x)"); }
        if (kind == 2 || kind == 4 || kind == 5) && !is_numeric(rt) { die("a number for a whole-number simd value must be an int"); }
    }
    add_local("..result", 0, 16 + lt - 100, ssize[lt - 100], 0);
    i64 tmp_off = loff[lcount - 1];
    if scalar && kind == 3 && rt == 92 { lit_to_f32(0); }
    emit_line("ldr x1, [sp, #0]");
    emit_line("add sp, sp, #16");
    emit_line("ldr q0, [x1]");
    if scalar {
        emit_str("dup v1");
        emit_str(@arr);
        if kind == 3 || kind == 4 || kind == 5 { emit_line(", w0"); } else { emit_line(", x0"); }
    } else {
        emit_line("ldr q1, [x0]");
    }
    emit_str(@ins);
    emit_str(" v0");
    emit_str(@arr);
    emit_str(", v0");
    emit_str(@arr);
    emit_str(", v1");
    emit_str(@arr);
    emit_nl();
    ins_n("add x0, x29, #", tmp_off);
    emit_line("str q0, [x0]");
    ex_ty = lt;
}

// The call is  left.method(right)  of a method declared with the word `operator`; the result is left in x0.
void emit_operator_call(char^ op, i64 lt) {
    i64 sk = simd_kind(lt);
    if sk != 0 {
        emit_simd_op(op, lt, sk);
        return;
    }
    char mname[16];
    operator_method(op, @mname);
    char fun[256];
    str_copy(@fun, sname + (lt - 100) * 64, 64);
    append_text(@fun, "__");
    append_text(@fun, @mname);
    i64 fi = find_func(@fun);
    if fi < 0 || fop[fi] == 0 {
        if pass_no >= 2 {
            char m[300];
            str_copy(@m, "'", 300);
            append_text(@m, sname + (lt - 100) * 64);
            append_text(@m, "' has no operator ");
            append_text(@m, @mname);
            append_text(@m, " (declare:  operator ");
            append_text(@m, sname + (lt - 100) * 64);
            append_text(@m, " ");
            append_text(@m, @mname);
            append_text(@m, "(self, ...) { ... })");
            die(@m);
        }
        emit_line("add sp, sp, #16");           // pass 1: the method may be written further down
        ex_ty = lt;
        return;
    }
    if fnpar[fi] != 2 { die("an operator method takes self and one more value"); }
    check_assign(fptid[fi * 8 + 1]);
    push_x0();
    str_copy(id_name, @fun, 256);
    call_pre = 2;
    call_method = 1;
    call_bare = 1;
    gen_call();
    if str_eq(op, "!=") {
        emit_line("mov x1, 1");
        emit_line("eor x0, x0, x1");
    }
}

// -v where v is a struct: the call  v.neg()  of a method declared with the word `operator`; x0 = the address of v
void emit_unary_operator(i64 lt) {
    char fun[256];
    str_copy(@fun, sname + (lt - 100) * 64, 64);
    append_text(@fun, "__neg");
    i64 fi = find_func(@fun);
    if fi < 0 || fop[fi] == 0 {
        if pass_no >= 2 {
            char m[300];
            str_copy(@m, "'", 300);
            append_text(@m, sname + (lt - 100) * 64);
            append_text(@m, "' has no operator neg (declare:  operator ");
            append_text(@m, sname + (lt - 100) * 64);
            append_text(@m, " neg(self) { ... })");
            die(@m);
        }
        ex_ty = lt;
        return;
    }
    if fnpar[fi] != 1 { die("an operator neg takes only self"); }
    push_x0();
    str_copy(id_name, @fun, 256);
    call_pre = 1;
    call_method = 1;
    call_bare = 1;
    gen_call();
}

i64 stash_depth;             // how many left operands wait in registers x10, x11, ... now

// the level of the binary operator that starts at offset o of the text ahead (1 * / %, 2 + -, 3 shifts, 4 &, 5 xor, 6 |, 7 < > <= >=,
// 8 == !=, 9 &&, 10 ||); 99 if there is none (a character that ends an operand); its length goes to op_len
i64 op_len;
i64 op_level_at(i64 o) {
    i64 c = lc(o);
    i64 d = lc(o + 1);
    op_len = 1;
    if c == '*' || c == '/' || c == '%' { return 1; }
    if c == '+' || c == '-' { return 2; }
    if c == '<' {
        if d == '<' { op_len = 2; return 3; }
        if d == '=' { op_len = 2; }
        return 7;
    }
    if c == '>' {
        if d == '>' { op_len = 2; return 3; }
        if d == '=' { op_len = 2; }
        return 7;
    }
    if c == '&' {
        if d == '&' { op_len = 2; return 9; }
        return 4;
    }
    if c == '|' {
        if d == '|' { op_len = 2; return 10; }
        return 6;
    }
    if c == '=' && d == '=' { op_len = 2; return 8; }
    if c == '!' && d == '=' { op_len = 2; return 8; }
    if c == 'x' && d == 'o' && lc(o + 2) == 'r' && !is_letter(lc(o + 3)) { op_len = 3; return 5; }
    if c == 's' && d == 'h' && (lc(o + 2) == 'l' || lc(o + 2) == 'r') && !is_letter(lc(o + 3)) { op_len = 3; return 3; }
    return 99;
}

// is the right operand that comes next made of plain numbers and plain variables only (no call, no parentheses, no strings)?
// Then nothing in it can change a variable or use a register of the stash, so the left operand may wait in a register.
// lvl is the level of the parser of the right operand (see op_level_at: the operators of a lower level belong to the right operand).
// the text at offset o (just after a "(") starts a group or a cast that is safe: a number, a sign, a nested group, a type
// name (a cast) or a plain variable (a whole number, a float, an element of an array of those)
bool pure_group_ok(i64 o) {
    while is_space(lc(o)) { o += 1; }
    i64 c = lc(o);
    if is_digit(c) || c == '-' || c == '(' || c == '!' || c == '~' { return true; }
    if !is_letter(c) && c != '_' { return false; }
    char w[64];
    i64 n = 0;
    while (is_letter(lc(o)) || is_digit(lc(o)) || lc(o) == '_') && n < 62 {
        w[n] = lc(o);
        n += 1;
        o += 1;
    }
    w[n] = 0;
    if str_eq(@w, "int") || str_eq(@w, "double") || str_eq(@w, "float") || str_eq(@w, "flt") || str_eq(@w, "char") || str_eq(@w, "bool") || str_eq(@w, "i8") || str_eq(@w, "i16") || str_eq(@w, "u16") || str_eq(@w, "i32") || str_eq(@w, "u8") || str_eq(@w, "u32") || str_eq(@w, "u64") {
        return true;
    }
    if !lookup_var(@w) { return false; }
    if (v_kind != 0 && v_kind != 1) || v_elem >= 16 || v_tid < 0 || v_ptr >= 16 || v_tid >= 98 { return false; }
    return true;
}

// the raw text at offset o is the rest of a path  [index].field.field  that starts in the struct st: does it end in a plain number field?
bool pure_chain_ok(i64 st, i64 o) {
    i64 depth = 0;
    while is_space(lc(o)) { o += 1; }
    if lc(o) == '[' {
        depth = 1;
        o += 1;
        while depth > 0 && lc(o) != 0 && lc(o) != ';' {
            if lc(o) == '[' { depth += 1; }
            if lc(o) == ']' { depth -= 1; }
            o += 1;
        }
        if depth != 0 { return false; }
    }
    if lc(o) == '^' { o += 1; }
    i64 guard = 0;
    while guard < 6 {
        guard += 1;
        if lc(o) != '.' || !is_letter(lc(o + 1)) { return false; }
        o += 1;
        char fnm[64];
        i64 n = 0;
        while (is_letter(lc(o)) || is_digit(lc(o)) || lc(o) == '_') && n < 62 {
            fnm[n] = lc(o);
            n += 1;
            o += 1;
        }
        fnm[n] = 0;
        i64 f = find_field(st, @fnm);
        if f < 0 { return false; }
        while is_space(lc(o)) { o += 1; }
        if lc(o) == '(' || lc(o) == '[' { return false; }
        if fldkind[f] != 0 || fldptr[f] != 0 || flddyn[f] != 0 { return false; }
        if fldcode[f] < 16 {
            if fldtid[f] >= 98 || fldtid[f] < 0 { return false; }
            if lc(o) == '.' && lc(o + 1) != '.' { return false; }
            return true;
        }
        if fldcode[f] >= 400 { return false; }
        st = fldcode[f] - 16;
    }
    return false;
}

bool pure_right_ahead(i64 lvl) {
    i64 pd0 = 0;
    i64 start0 = 0;
    if tok_kind == T_IDENT && (str_eq(tok_text, "__fsqrt") || str_eq(tok_text, "__ffloor") || str_eq(tok_text, "__fceil") || str_eq(tok_text, "__ftrunc")) && !lookup_var(tok_text) {
        // an intrinsic that is one instruction: its argument is looked at like a group
        i64 q0 = 0;
        while is_space(lc(q0)) { q0 += 1; }
        if lc(q0) != '(' || !pure_group_ok(q0 + 1) { return false; }
        pd0 = 1;
        start0 = q0 + 1;
    } else if tok_kind == T_NUM {
        // a number (a float is a constant now)
    } else if tok_kind == T_IDENT {
        if !lookup_var(tok_text) { return false; }
        i64 cst = 0 - 1;
        if v_kind == 1 && v_elem >= 16 && v_elem < 400 { cst = v_elem - 16; }
        else if v_kind == 0 && v_ptr >= 16 && v_ptr < 400 && v_tid >= 0 && v_tid < 98 { cst = v_ptr - 16; }
        else if v_kind == 0 && v_tid >= 100 && v_tid < 400 && v_ptr == 0 { cst = v_tid - 100; }
        if cst >= 0 {
            // a struct, an array of structs or a pointer to a struct: only a path that ends in a plain number field (b[j].x, p.pos.y)
            if !pure_chain_ok(cst, 0) { return false; }
        } else {
            if (v_kind != 0 && v_kind != 1) || v_elem >= 16 || v_tid < 0 || v_ptr >= 16 { return false; }
            if v_tid >= 98 { return false; }
        }
    } else if tok_is("(") {
        if !pure_group_ok(0) { return false; }
        pd0 = 1;                                           // a group or a cast: looked at as a part of the text that follows
    } else {
        return false;
    }
    return pure_raw_ahead2(lvl, pd0, start0);
}

bool pure_raw_ahead(i64 lvl) {
    return pure_raw_ahead2(lvl, 0, 0);
}

// the same for the raw text that follows the current token (nothing of it is read yet): is it free of calls, parentheses, strings
// and anything else that could change a variable or use the registers of the stash, up to the end of the operand that the
// parser of level lvl reads (or up to ; ) , { } or an unmatched ] )?
bool pure_raw_ahead2(i64 lvl, i64 pd, i64 o0) {
    i64 o = o0;
    i64 bd = 0;
    while o < 240 {
        while is_space(lc(o)) { o += 1; }
        i64 c = lc(o);
        i64 d = lc(o + 1);
        if c == 0 { return false; }
        if c == '(' && o > 0 {
            // a group or a cast, unless it follows a name or a ] (then it is a call)
            i64 pc = o - 1;
            while pc > 0 && is_space(lc(pc)) { pc -= 1; }
            i64 pch = lc(pc);
            if pch == ']' { return false; }
            if is_letter(pch) || is_digit(pch) || pch == '_' {
                // a call, except the intrinsics that are one instruction (their argument is looked at like a group)
                i64 ws = pc;
                while ws > 0 && (is_letter(lc(ws - 1)) || is_digit(lc(ws - 1)) || lc(ws - 1) == '_') { ws -= 1; }
                char wd[16];
                i64 wn = 0;
                while ws <= pc && wn < 15 {
                    wd[wn] = lc(ws);
                    wn += 1;
                    ws += 1;
                }
                wd[wn] = 0;
                if !(str_eq(@wd, "__fsqrt") || str_eq(@wd, "__ffloor") || str_eq(@wd, "__fceil") || str_eq(@wd, "__ftrunc")) { return false; }
            }
            if !pure_group_ok(o + 1) { return false; }
            pd += 1;
            o += 1;
            continue;
        }
        if c == ')' && pd > 0 {
            pd -= 1;
            o += 1;
            continue;
        }
        if c == ';' || c == ')' || c == ',' || c == '{' || c == '}' {
            if bd == 0 && pd == 0 { return true; }
            return false;
        }
        if c == ']' {
            if bd == 0 { return true; }
            bd -= 1;
            o += 1;
        } else if c == '[' {
            bd += 1;
            o += 1;
        } else if c == '.' {
            if d == '.' && bd == 0 { return true; }                   // a range 0..n ends the operand
            if !is_letter(d) { return false; }
            o += 1;
        } else if c == '^' {
            o += 1;
        } else if c == '/' && (d == '/' || d == '*') {
            return false;
        } else if is_letter(c) || is_digit(c) || c == '_' {
            i64 nl0 = 99;
            if bd == 0 { nl0 = op_level_at(o); }
            if nl0 != 99 && !(is_letter(lc(o - 1)) || is_digit(lc(o - 1))) {
                if nl0 >= lvl && pd == 0 { return true; }
                o += op_len;
            } else {
                while is_letter(lc(o)) || is_digit(lc(o)) || lc(o) == '_' { o += 1; }
            }
        } else {
            i64 nl = op_level_at(o);
            if nl == 99 {
                if c == '-' || c == '!' || c == '~' { o += 1; continue; }
                return false;                                            // ( " : @ ? ' or something else: do not guess
            }
            if bd == 0 && pd == 0 && nl >= lvl { return true; }
            o += op_len;
            // a sign in front of the next operand
            while is_space(lc(o)) { o += 1; }
            if lc(o) == '-' || lc(o) == '!' || lc(o) == '~' { o += 1; }
        }
    }
    return false;
}

// the left operand of a binary operator: kept in a register (x10, x11, ...) if the right operand is made of plain numbers and
// variables only, else pushed on the stack. Returns the number of the register, or 0 for the stack. The left value must be a plain
// number, a bool, an enum, a float or a pointer (lt is its type).
i64 stash_left(i64 lt, i64 lvl) {
    if lt >= 0 && lt != 80 && lt != 99 && lt < 98 && stash_depth < 5 && pure_right_ahead(lvl) {
        i64 r = 10 + stash_depth;
        stash_depth += 1;
        if lt == 91 {
            // a double waits in a floating point register (d16, d17, ...): no trip through memory, and the optimiser can use it
            emit_str("fmov d");
            emit_int(r + 6);
            emit_line(", x0");
            return r + 90;
        }
        emit_str("mov x");
        emit_int(r);
        emit_line(", x0");
        return r;
    }
    push_x0();
    return 0;
}

// x0 = the right operand, the left one is in the register st (or on the stack if st == 0): leaves x0 = left, x1 = right
void take_operands_s(i64 st) {
    if st >= 100 {
        // a double on the left (in d16 ..): the two operands go to d0 and d1 straight (fp_binop and fp_compare see fp_in_d)
        rv_valid = 0;
        stash_depth -= 1;
        emit_line("fmov d1, x0");
        emit_str("fmov d0, d");
        emit_int(st - 100 + 16);
        emit_nl();
        fp_in_d = 1;
    } else if st >= 10 {
        rv_valid = 0;
        stash_depth -= 1;
        // the right operand was one instruction that put its value in x0 (a number or a variable): put it in x1 straight
        if !fuse_right_into_x1(st) {
            emit_line("mov x1, x0");
            emit_str("mov x0, x");
            emit_int(st);
            emit_nl();
        }
    } else {
        take_operands();
    }
}

// the last two lines are "mov xS, x0" and "mov x0, N" / "ldr x0, [x29, #N]": they become "mov x1, N" / "ldr x1, [x29, #N]"
bool fuse_right_into_x1(i64 st) {
    i64 e = out_len;
    if e < 24 || out_buf[e - 1] != 10 { return false; }
    i64 ls = e - 1;
    while ls > 0 && out_buf[ls - 1] != 10 { ls -= 1; }
    if ls < 2 { return false; }
    i64 ps = ls - 1;
    while ps > 0 && out_buf[ps - 1] != 10 { ps -= 1; }
    // the line before: mov xS, x0
    char^ want = "mov x";
    i64 i = 0;
    while want[i] != 0 {
        if out_buf[ps + i] != want[i] { return false; }
        i += 1;
    }
    i64 k = ps + i;
    i64 rn = 0;
    while out_buf[k] >= '0' && out_buf[k] <= '9' {
        rn = rn * 10 + (out_buf[k] - '0');
        k += 1;
    }
    if rn != st { return false; }
    char^ tail = ", x0";
    i64 j = 0;
    while tail[j] != 0 {
        if out_buf[k + j] != tail[j] { return false; }
        j += 1;
    }
    if k + j != ls - 1 { return false; }
    // the last line
    bool is_mov = out_buf[ls] == 'm' && out_buf[ls + 1] == 'o' && out_buf[ls + 2] == 'v' && out_buf[ls + 3] == ' ' && out_buf[ls + 4] == 'x' && out_buf[ls + 5] == '0' && out_buf[ls + 6] == ',';
    bool is_ldr = out_buf[ls] == 'l' && out_buf[ls + 1] == 'd' && out_buf[ls + 2] == 'r' && out_buf[ls + 3] == ' ' && out_buf[ls + 4] == 'x' && out_buf[ls + 5] == '0' && out_buf[ls + 6] == ',' && out_buf[ls + 8] == '[' && out_buf[ls + 9] == 'x' && out_buf[ls + 10] == '2';
    if !is_mov && !is_ldr { return false; }
    // do not take a "mov x0, x..." (a register copy): only numbers
    if is_mov && out_buf[ls + 8] == 'x' { return false; }
    // copy the last line with x1 instead of x0, over the line before
    i64 n = e - ls;
    i64 t = 0;
    while t < n {
        out_buf[ps + t] = out_buf[ls + t];
        t += 1;
    }
    out_buf[ps + 5] = '1';
    out_len = ps + n;
    return true;
}

void parse_mul() {
    parse_unary();
    i64 mlw = ex_w;
    i64 mlt = ex_ty;
    while tok_is("*") || tok_is("/") || tok_is("%") {
        char op[8];
        str_copy(@op, tok_text, 8);
        next();
        i64 st = stash_left(mlt, 1);
        i64 rhs_lit = 0;
        i64 rhs_val = 0;
        if tok_kind == T_NUM && tok_float == 0 && tok_num != 0 {
            rhs_lit = 1;
            rhs_val = tok_num;
            if tok_char == 1 { rhs_val = 0; }                  // a character literal: leave it to the general code
        }
        parse_unary();
        if mlt >= 100 && mlt < 1000 {
            emit_operator_call(@op, mlt);
            mlt = ex_ty;
            mlw = 8;
        } else if ex_ty >= 100 && ex_ty < 1000 && str_eq(@op, "*") && mlt < 100 {
            // 2.0 * v : the same as v * 2.0 (the product of a number and a vector does not depend on the order): v.mul(2.0)
            i64 st_ty = ex_ty;                            // the struct
            emit_line("ldr x1, [sp, #0]");               // the number: x1 = the left value, x0 = the struct
            emit_line("str x0, [sp, #0]");               // [sp] = the struct (self)
            emit_line("mov x0, x1");                     // x0 = the number: the right operand of v.mul(number)
            ex_ty = mlt;
            emit_operator_call(@op, st_ty);
            mlt = ex_ty;
            mlw = 8;
        } else if ex_ty >= 100 && ex_ty < 1000 && pass_no >= 2 {
            die("a number on the left of / and a struct on the right: write the struct first (v / 2.0)");
        } else if is_float(mlt) || is_float(ex_ty) {
            if str_eq(@op, "%") { die_help("% does not work on floats", "cast to int first, or use Math::fmod"); }
            i64 mrt = ex_ty;
            take_operands_s(st);
            mlt = fp_binop(@op, mlt, mrt);
            ex_ty = mlt;
            mlw = 8;
            ex_w = 8;
        } else {
            i64 mlt_l = mlt;
            i64 mlt_r = ex_ty;
            i64 mlt_t = bin_type(mlt, ex_ty);
            mlt = mlt_t;
            ex_ty = mlt_t;
            uns_op = 0;
            if is_unsigned(mlt_t) { uns_op = 1; }
            take_operands_s(st);
            div_nonzero = rhs_lit;
            div_lit = rhs_val;
            arith(@op);
            div_nonzero = 0;
            div_lit = 0;
            mlw = res_w(lit_w(mlt_l, mlw), lit_w(mlt_r, ex_w));
            wrap_result(mlw);
        }
    }
}

void parse_add() {
    parse_mul();
    i64 alw = ex_w;
    i64 alt = ex_ty;
    while tok_is("+") || tok_is("-") {
        char aop[8];
        str_copy(@aop, tok_text, 8);
        next();
        i64 st = stash_left(alt, 2);
        parse_mul();
        if alt >= 100 && alt < 1000 {
            emit_operator_call(@aop, alt);
            alt = ex_ty;
            alw = 8;
        } else if ex_ty >= 100 && ex_ty < 1000 && pass_no >= 2 {
            die("a number on the left of + or - and a struct on the right: write the struct first");
        } else if alt == 80 || ex_ty == 80 {
            // String + String / text / char
            if !str_eq(@aop, "+") { die("a String can only be joined with +"); }
            i64 kb = str_kind();
            i64 ka = 0;
            if alt == 80 { ka = 1; } else if alw == 2 { ka = 2; }
            emit_line("mov x2, x0");
            emit_line("ldr x0, [sp, #0]");
            emit_line("add sp, sp, #16");
            ins_n("mov x1, ", ka);
            ins_n("mov x3, ", kb);
            rt_call("__Str__cat");
            str_temp();
            alt = 80;
            alw = 8;
        } else if is_float(alt) || is_float(ex_ty) {
            i64 art = ex_ty;
            take_operands_s(st);
            alt = fp_binop(@aop, alt, art);
            ex_ty = alt;
            alw = 8;
            ex_w = 8;
        } else {
            i64 alt_l = alt;
            i64 alt_r = ex_ty;
            i64 alt_t = bin_type(alt, ex_ty);
            alt = alt_t;
            ex_ty = alt_t;
            uns_op = 0;
            if is_unsigned(alt_t) { uns_op = 1; }
            take_operands_s(st);
            arith(@aop);
            alw = res_w(lit_w(alt_l, alw), lit_w(alt_r, ex_w));
            wrap_result(alw);
        }
    }
}

void parse_shift() {
    parse_add();
    i64 slw = ex_w;
    i64 slt = ex_ty;
    while (tok_is("<<") || tok_is(">>")) && in_cout == 0 || tok_is("shl") || tok_is("shr") {
        char sop[8];
        str_copy(@sop, tok_text, 8);
        next();
        i64 st = stash_left(slt, 3);
        parse_add();
        i64 slt_t = shift_type(slt, ex_ty);
        slt = slt_t;
        ex_ty = slt_t;
        uns_op = 0;
        if is_unsigned(slt_t) { uns_op = 1; }
        take_operands_s(st);
        arith(@sop);
        slw = res_w(slw, ex_w);
        wrap_result(slw);
    }
}

void parse_bitand() {
    parse_shift();
    i64 blw = ex_w;
    i64 blt = ex_ty;
    while tok_is("&") {
        next();
        i64 st = stash_left(blt, 4);
        parse_shift();
        i64 blt_t = bin_type(blt, ex_ty);
        blt = blt_t;
        ex_ty = blt_t;
        uns_op = 0;
        if is_unsigned(blt_t) { uns_op = 1; }
        take_operands_s(st);
        emit_line("and x0, x0, x1");
        blw = res_w(blw, ex_w);
        wrap_result(blw);
    }
}

void parse_bitxor() {
    parse_bitand();
    i64 xlw = ex_w;
    i64 xlt = ex_ty;
    while tok_is("xor") {
        next();
        i64 st = stash_left(xlt, 5);
        parse_bitand();
        i64 xlt_t = bin_type(xlt, ex_ty);
        xlt = xlt_t;
        ex_ty = xlt_t;
        uns_op = 0;
        if is_unsigned(xlt_t) { uns_op = 1; }
        take_operands_s(st);
        emit_line("eor x0, x0, x1");
        xlw = res_w(xlw, ex_w);
        wrap_result(xlw);
    }
}

void parse_bitor() {
    parse_bitxor();
    i64 olw = ex_w;
    i64 olt = ex_ty;
    while tok_is("|") {
        next();
        i64 st = stash_left(olt, 6);
        parse_bitxor();
        i64 olt_t = bin_type(olt, ex_ty);
        olt = olt_t;
        ex_ty = olt_t;
        uns_op = 0;
        if is_unsigned(olt_t) { uns_op = 1; }
        take_operands_s(st);
        emit_line("orr x0, x0, x1");
        olw = res_w(olw, ex_w);
        wrap_result(olw);
    }
}

// x0 = (left cond right): 1 or 0
void compare(char^ cond) {
    i64 ld = new_label();
    emit_line("cmp x0, x1");
    emit_line("mov x0, 1");
    jump_if(cond, ld);
    emit_line("mov x0, 0");
    place_label(ld);
}

void parse_relational() {
    parse_bitor();
    while tok_is("<") || tok_is(">") || tok_is("<=") || tok_is(">=") {
        char rel[4];
        str_copy(@rel, tok_text, 4);
        i64 rel_lt = ex_ty;
        i64 rel_lw = ex_w;
        if !is_float(rel_lt) && rel_lt != 80 { need_num(ex_ty); }
        next();
        i64 st = stash_left(rel_lt, 7);
        parse_bitor();
        i64 rel_rt = ex_ty;
        if rel_lt == 80 || rel_rt == 80 || (rel_lw == 9 && ex_w == 9) {
            // String < String (or a text, or a char): by the codes of the bytes
            i64 kb = str_kind();
            i64 ka = 0;
            if rel_lt == 80 { ka = 1; } else if rel_lw == 2 { ka = 2; }
            emit_line("mov x2, x0");
            emit_line("ldr x0, [sp, #0]");
            emit_line("add sp, sp, #16");
            ins_n("mov x1, ", ka);
            ins_n("mov x3, ", kb);
            rt_call("__Str__order");
            emit_line("mov x1, 0");
            if str_eq(@rel, "<") { compare("lt"); }
            if str_eq(@rel, ">") { compare("gt"); }
            if str_eq(@rel, "<=") { compare("le"); }
            if str_eq(@rel, ">=") { compare("ge"); }
            ex_w = 8;
            ex_ty = 1;
            rv_valid = 0;
            continue;
        }
        if !is_float(rel_lt) && !is_float(rel_rt) { need_num(ex_ty); }
        take_operands_s(st);
        if is_float(rel_lt) || is_float(rel_rt) {
            if str_eq(@rel, "<") { fp_compare("lt", rel_lt, rel_rt); }
            if str_eq(@rel, ">") { fp_compare("gt", rel_lt, rel_rt); }
            if str_eq(@rel, "<=") { fp_compare("le", rel_lt, rel_rt); }
            if str_eq(@rel, ">=") { fp_compare("ge", rel_lt, rel_rt); }
        } else if is_unsigned(rel_lt) || is_unsigned(rel_rt) {
            if !num_compat(rel_lt, rel_rt) && pass_no >= 2 { die_help("cannot compare signed and unsigned numbers", "use a cast"); }
            if str_eq(@rel, "<") { compare("lo"); }
            if str_eq(@rel, ">") { compare("hi"); }
            if str_eq(@rel, "<=") { compare("ls"); }
            if str_eq(@rel, ">=") { compare("hs"); }
        } else {
            if str_eq(@rel, "<") { compare("lt"); }
            if str_eq(@rel, ">") { compare("gt"); }
            if str_eq(@rel, "<=") { compare("le"); }
            if str_eq(@rel, ">=") { compare("ge"); }
        }
        ex_w = 8;
        ex_ty = 1;
    }
}

// == and != need two values of the same kind (the literal 0/1 fits a number or a bool)
void check_comparable(i64 a, i64 b) {
    if pass_no < 2 { return; }
    i64 ok = 0;
    if is_numeric(a) && is_numeric(b) && num_compat(a, b) { ok = 1; }
    if a == 99 && (b == 99 || b == 97) { ok = 1; }
    if b == 99 && a == 97 { ok = 1; }
    if a == 97 && (is_numeric(b) || b < 0 || b == 97) { ok = 1; }          // null
    if b == 97 && (is_numeric(a) || a < 0) { ok = 1; }
    if a < 0 && a == b { ok = 1; }
    if (a == 1 || a == 2) && (b == 1 || b == 2) { ok = 1; }
    if a >= 3 && a == b { ok = 1; }
    if ok == 0 { die_help("cannot compare values of different types", "use a cast"); }
}

void parse_equality() {
    parse_relational();
    while tok_is("==") || tok_is("!=") {
        char eqop[4];
        str_copy(@eqop, tok_text, 4);
        i64 eq_left = ex_ty;
        i64 eq_lw = ex_w;
        next();
        i64 st = stash_left(eq_left, 8);
        parse_relational();
        i64 eq_right = ex_ty;
        if eq_left >= 100 && eq_left < 1000 {
            emit_operator_call(@eqop, eq_left);
            ex_w = 8;
            ex_ty = 1;
            rv_valid = 0;
        } else if eq_left == 80 || eq_right == 80 {
            // String == String / text
            i64 kb = str_kind();
            i64 ka = 0;
            if eq_left == 80 { ka = 1; } else if eq_lw == 2 { ka = 2; }
            emit_line("mov x2, x0");
            emit_line("ldr x0, [sp, #0]");
            emit_line("add sp, sp, #16");
            ins_n("mov x1, ", ka);
            ins_n("mov x3, ", kb);
            rt_call("__Str__eq");
            if str_eq(@eqop, "!=") {
                emit_line("mov x1, 1");
                emit_line("eor x0, x0, x1");
            }
            ex_w = 8;
            ex_ty = 1;
            rv_valid = 0;
        } else {
        if !is_float(eq_left) && !is_float(eq_right) { check_comparable(eq_left, eq_right); }
        take_operands_s(st);
        if is_float(eq_left) || is_float(eq_right) {
            if str_eq(@eqop, "==") { fp_compare("eq", eq_left, eq_right); }
            if str_eq(@eqop, "!=") { fp_compare("ne", eq_left, eq_right); }
        } else {
            if str_eq(@eqop, "==") { compare("eq"); }
            if str_eq(@eqop, "!=") { compare("ne"); }
        }
        ex_w = 8;
        ex_ty = 1;
        }
    }
}

// a && b : the right side only runs if the left side is true
void parse_land() {
    parse_equality();
    if tok_is("&&") {
        i64 lfalse = new_label();
        i64 lend = new_label();
        while tok_is("&&") {
            rv_valid = 0;
            need_bool();
            next();
            emit_line("cmp x0, 0");
            jump_if("eq", lfalse);
            cond_depth += 1;
            parse_equality();
            cond_depth -= 1;
        }
        need_bool();
        emit_line("cmp x0, 0");
        jump_if("eq", lfalse);
        emit_line("mov x0, 1");
        jump(lend);
        place_label(lfalse);
        emit_line("mov x0, 0");
        place_label(lend);
        ex_w = 8;
        ex_ty = 1;
    }
}

// a || b : the right side only runs if the left side is false
void parse_expr() {
    i64 saved_cout = in_cout;
    in_cout = 0;
    parse_land();
    if tok_is("||") {
        i64 ltrue = new_label();
        i64 lend2 = new_label();
        while tok_is("||") {
            rv_valid = 0;
            need_bool();
            next();
            emit_line("cmp x0, 0");
            jump_if("ne", ltrue);
            cond_depth += 1;
            parse_land();
            cond_depth -= 1;
        }
        need_bool();
        emit_line("cmp x0, 0");
        jump_if("ne", ltrue);
        emit_line("mov x0, 0");
        jump(lend2);
        place_label(ltrue);
        emit_line("mov x0, 1");
        place_label(lend2);
        ex_w = 8;
        ex_ty = 1;
    }
    in_cout = saved_cout;
}

// the routines S__free_arr of the structs that need one
void emit_free_thunks() {
    i64 i = 0;
    while i < scount {
        if thunk_need[i] == 1 {
            char tn[128];
            char sf[128];
            str_copy(@tn, sname + i * 64, 64);
            append_text(@tn, "__free_arr");
            str_copy(@sf, sname + i * 64, 64);
            append_text(@sf, "__free");
            emit_str(@tn);
            emit_line(":");
            if x_target == 32 || x_target == 64 {
                // a whole function (the ARM32 and x86-64 back ends make functions that have a frame)
                emit_line("sub sp, sp, #0000032");
                emit_line("str x29, [sp, #0]");
                emit_line("str x30, [sp, #8]");
                emit_line("add x29, sp, #0");
                emit_str("adr x1, ");
                emit_line(@sf);
                emit_line("bl __Arr__free_each");
                emit_line("ldr x29, [sp, #0]");
                emit_line("ldr x30, [sp, #8]");
                emit_line("add sp, sp, #0000032");
                emit_line("ret");
            } else {
                emit_str("adr x1, ");
                emit_line(@sf);
                emit_line("b __Arr__free_each");
            }
        }
        i += 1;
    }
}

// the tables of this file (made by tools/tables_to_reserve.py; a program that imports only this file calls it itself)
void tables_init_jc_expr() {
    ty_txt = (char^)tbl_get((64) * 1);
    frettxt = (char^)tbl_get((8192 * 64) * 1);
    svbody = (i64^)tbl_get((384 * 32) * 8);
    lname = (char^)tbl_get((524288) * 1);
    own_off = (i64^)tbl_get((256) * 8);
    own_kind = (i64^)tbl_get((256) * 8);
    own_aux = (i64^)tbl_get((256) * 8);
    own_rec = (i64^)tbl_get((256) * 8);
    own_blk = (i64^)tbl_get((256) * 8);
    bpar_off = (i64^)tbl_get((128) * 8);
    own_moved = (i64^)tbl_get((256) * 8);
    lalias = (i64^)tbl_get((8192) * 8);
    lused = (i64^)tbl_get((8192) * 8);
    lwarn = (i64^)tbl_get((8192) * 8);
    lw_line = (i64^)tbl_get((8192) * 8);
    lw_col = (i64^)tbl_get((8192) * 8);
    lw_base = (i64^)tbl_get((8192) * 8);
    lw_ls = (i64^)tbl_get((8192) * 8);
    lpin = (i64^)tbl_get((8192) * 8);
    sname = (char^)tbl_get((24576) * 1);
    ssize = (i64^)tbl_get((384) * 8);
    sfirst = (i64^)tbl_get((384) * 8);
    snf = (i64^)tbl_get((384) * 8);
    sitf = (i64^)tbl_get((384) * 8);
    sparent = (i64^)tbl_get((384) * 8);
    svoff = (i64^)tbl_get((384) * 8);
    svcnt = (i64^)tbl_get((384) * 8);
    svname = (char^)tbl_get((786432) * 1);
    fldname = (char^)tbl_get((524288) * 1);
    fldcode = (i64^)tbl_get((8192) * 8);
    fldoff = (i64^)tbl_get((8192) * 8);
    fldkind = (i64^)tbl_get((8192) * 8);
    fldptr = (i64^)tbl_get((8192) * 8);
    fldtid = (i64^)tbl_get((8192) * 8);
    fldnd = (i64^)tbl_get((8192) * 8);
    fldst1 = (i64^)tbl_get((8192) * 8);
    fldst2 = (i64^)tbl_get((8192) * 8);
    fldcnt = (i64^)tbl_get((8192) * 8);
    flddyn = (i64^)tbl_get((8192) * 8);
    ename = (char^)tbl_get((4096) * 1);
    emname = (char^)tbl_get((524288) * 1);
    emval = (i64^)tbl_get((8192) * 8);
    emenum = (i64^)tbl_get((8192) * 8);
    us_g = (i64^)tbl_get((384) * 8);
    us_l = (i64^)tbl_get((384) * 8);
    us1_loc = (i64^)tbl_get((64) * 8);
    us1_name = (char^)tbl_get((4096) * 1);
    mod_prefix = (char^)tbl_get((64) * 1);
    um_g = (i64^)tbl_get((256) * 8);
    um_l = (i64^)tbl_get((256) * 8);
    uf_st = (i64^)tbl_get((64) * 8);
    uf_loc = (i64^)tbl_get((64) * 8);
    uf_name = (char^)tbl_get((4096) * 1);
    ue_g = (i64^)tbl_get((64) * 8);
    ue_l = (i64^)tbl_get((64) * 8);
    sig_ret = (i64^)tbl_get((256) * 8);
    sig_n = (i64^)tbl_get((256) * 8);
    sig_p = (i64^)tbl_get((4096) * 8);
    sg_tmp = (i64^)tbl_get((16) * 8);
    lkind = (i64^)tbl_get((8192) * 8);
    lelem = (i64^)tbl_get((8192) * 8);
    loff = (i64^)tbl_get((8192) * 8);
    lptr = (i64^)tbl_get((8192) * 8);
    lnd = (i64^)tbl_get((8192) * 8);
    lst1 = (i64^)tbl_get((8192) * 8);
    lst2 = (i64^)tbl_get((8192) * 8);
    lblk = (i64^)tbl_get((8192) * 8);
    blk_parent = (i64^)tbl_get((4096) * 8);
    ldyn = (i64^)tbl_get((8192) * 8);
    ltid = (i64^)tbl_get((8192) * 8);
    lcnt = (i64^)tbl_get((8192) * 8);
    gname = (char^)tbl_get((1048576) * 1);
    glocal = (i64^)tbl_get((16384) * 8);
    gfile = (i64^)tbl_get((16384) * 8);
    gkind = (i64^)tbl_get((16384) * 8);
    gelem = (i64^)tbl_get((16384) * 8);
    goff = (i64^)tbl_get((16384) * 8);
    gptr = (i64^)tbl_get((16384) * 8);
    gnd = (i64^)tbl_get((16384) * 8);
    gst1 = (i64^)tbl_get((16384) * 8);
    gst2 = (i64^)tbl_get((16384) * 8);
    gdyn = (i64^)tbl_get((16384) * 8);
    gro = (i64^)tbl_get((16384) * 8);
    gro_a = (i64^)tbl_get((16384) * 8);
    gro_s = (i64^)tbl_get((16384) * 8);
    gtid = (i64^)tbl_get((16384) * 8);
    gcnt = (i64^)tbl_get((16384) * 8);
    gabs = (i64^)tbl_get((16384) * 8);
    ginit_off = (i64^)tbl_get((262144) * 8);
    ginit_val = (i64^)tbl_get((262144) * 8);
    fname = (char^)tbl_get((1048576) * 1);
    fnpar = (i64^)tbl_get((16384) * 8);
    fdefn = (i64^)tbl_get((16384) * 8);
    fdefv = (i64^)tbl_get((2097152) * 8);
    fvoid = (i64^)tbl_get((16384) * 8);
    fbuiltin = (i64^)tbl_get((16384) * 8);
    fpstr = (i64^)tbl_get((131072) * 8);
    fretdyn = (i64^)tbl_get((16384) * 8);
    fretstr = (i64^)tbl_get((16384) * 8);
    fpown = (i64^)tbl_get((2097152) * 8);
    fowned = (i64^)tbl_get((16384) * 8);
    fcharret = (i64^)tbl_get((16384) * 8);
    fret = (i64^)tbl_get((16384) * 8);
    fretw = (i64^)tbl_get((16384) * 8);
    fptid = (i64^)tbl_get((131072) * 8);
    fptid2 = (i64^)tbl_get((1966080) * 8);
    fop = (i64^)tbl_get((16384) * 8);
    fself = (i64^)tbl_get((16384) * 8);
    fpd2 = (i64^)tbl_get((1966080) * 8);
    farr = (i64^)tbl_get((16384) * 8);
    ft_tab = (i64^)tbl_get((65536) * 8);
    gt_tab = (i64^)tbl_get((65536) * 8);
    lfl32 = (i64^)tbl_get((8192) * 8);
    id_name = (char^)tbl_get((256) * 1);
    lloan = (i64^)tbl_get((8192) * 8);
    lloanbad = (i64^)tbl_get((8192) * 8);
    luninit = (i64^)tbl_get((8192) * 8);
    lunloop = (i64^)tbl_get((8192) * 8);
    hint_buf = (char^)tbl_get((16384) * 1);
    ll_off = (i64^)tbl_get((16384) * 8);
    ll_len = (i64^)tbl_get((16384) * 8);
    ll_at = (i64^)tbl_get((16384) * 8);
    ll_used = (i64^)tbl_get((16384) * 8);
    ll_fn = (i64^)tbl_get((16384) * 8);
    ll_txt = (char^)tbl_get((1048576) * 1);
    at_spool = (char^)tbl_get((262144) * 1);
    thunk_need = (i64^)tbl_get((1024) * 8);
    ow_fn = (i64^)tbl_get((16384) * 8);
    ow_ty = (i64^)tbl_get((16384) * 8);
    ow_a = (i64^)tbl_get((16384) * 8);
    ow_b = (i64^)tbl_get((16384) * 8);
    ow_c = (i64^)tbl_get((16384) * 8);
    ow_d = (i64^)tbl_get((16384) * 8);
    edge_from = (i64^)tbl_get((262144) * 8);
    edge_to = (char^)tbl_get((16777216) * 1);
    freach = (i64^)tbl_get((16384) * 8);
    fexport = (i64^)tbl_get((16384) * 8);
    flocal = (i64^)tbl_get((16384) * 8);
    ffile = (i64^)tbl_get((16384) * 8);
    lv_base = (char^)tbl_get((256) * 1);
    sg_in = (char^)tbl_get((300) * 1);
    sg_out = (char^)tbl_get((400) * 1);
    sg_tn = (char^)tbl_get((64) * 1);
    sg_ty = (char^)tbl_get((128) * 1);
    sg_pt = (char^)tbl_get((128) * 1);
    sg_cnt = (char^)tbl_get((200) * 1);
    sg_pool = (char^)tbl_get((64) * 1);
    dc_out = (char^)tbl_get((600) * 1);
    fc_out = (char^)tbl_get((600) * 1);
    nest_row = (i64^)tbl_get((256) * 8);
}
