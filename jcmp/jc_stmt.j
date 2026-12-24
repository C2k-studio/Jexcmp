// jc_stmt.j -- part 4 of the J2K compiler written in J2K: statements,
// functions, global declarations, the program's start stub and main().
//
// usage:  jexcmp input.jex -o output
//
// The language it understands (the subset S, enough to compile itself):
//   top level   import "file"   TYPE name;   TYPE name = literal;
//               TYPE name[N];   RET name(TYPE a, TYPE^ b) { ... }
//   types       int  char  bool  (void for a result), and T^ pointers
//   statements  declarations, name = e;  name op= e;  name[i] = e;
//               p^ = e;  name++;  call;  if / else if / else;  while;
//               break;  continue;  return [e];  { block }
//   expressions numbers (decimal, 0x, 0b), 'c', "text", true false null,
//               names, name[i], p^, @name, calls, syscall(...), argc(), arg(i),
//               - ! ~ * / % + - << >> & xor | < > <= >= == != && ||
//
// Rule for this file (the first compiler has no block scope): a local
// variable name is used only once per function.

// ------------------------------------------------------------ declarations


i64 cf_flag;                 // parse_const found a float constant
i64 cf_mant;
i64 cf_exp;
i64 cf_neg;
i64^ gfi_off;            // global floats set at startup
i64^ gfi_mant;
i64^ gfi_exp;
i64^ gfi_neg;
i64^ gfi_f32;
i64 gfi_count;
i64 cur_in_func;             // 1 while compiling a function body
i64 fn_noparen;              // 1: the next function has no ( ) (see parse_top_item)
i64 using_line;
i64^ gsi_off;            // global structs whose init() runs at startup
i64^ gsi_s;
i64^ gsi_n;
i64 gsi_count;
i64 fn_self_struct = -1;     // set while a struct's method is parsed
i64 cur_ret_off;             // frame slot holding the hidden result address (struct results)
i64^ xp_pos;               // places in the output where the offset of an argument 9.. is patched in
i64^ xp_reg;
i64 xp_count;
i64^ cp_src;               // struct parameters to copy in the prologue
i64^ cp_dst;
i64^ cp_size;
i64^ cp_sidx;
i64 cp_count;
i64 stmt_ends;               // 1 if the statement just parsed never falls through to the next one (or it is not known)
i64 fn_returns;              // 1 once the function has a return with a value or a throw
i64 fn_line;
i64 fn_col;
i64 fn_base;
i64 fn_ls;
i64 cur_ret_str;             // 1 if the function returns a String
i64 cur_ret_isptr;           // 1 if the function returns a pointer or a dynamic array
i64 cur_ret_tid;
i64 cur_ret_w;               // width code of a small whole-number result (fretw)
i64 cur_is_main;             // compiling main?
i64 ret_label;               // label of the current function's epilogue
i64 patch_a;                 // out_buf positions of the frame-size digits
i64 patch_b;

i64 body_pending;            // 1 just before a function body is parsed
i64 for_step;                // 1 while parsing a for-loop step: the assignment has no ';'
i64 try_depth;               // try blocks that are open at this point of the function
i64 used_try;                // 1 if try / throw was used: the exception routines are emitted
i64^ loop_own;            // own_count when each open loop began
i64^ loop_try;            // try_depth when each open loop began
i64^ brk_stack;           // labels for break / continue, one per open loop
i64^ cont_stack;
i64 loop_depth;

i64 parse_fn_type_ok = 1;      // parse_type may read RET(PARAMS)^

// `vec NAME = { a, b, c };` : the number of values in the braces (the current token is `vec`, nothing after it is read yet).
// -1 if the text is not of that shape
i64 vec_count_ahead() {
    i64 o = 0;
    while is_space(lc(o)) { o += 1; }
    if !is_letter(lc(o)) { return -1; }
    while is_letter(lc(o)) || is_digit(lc(o)) || lc(o) == '_' { o += 1; }
    while is_space(lc(o)) { o += 1; }
    if lc(o) != '=' { return -1; }
    o += 1;
    while is_space(lc(o)) { o += 1; }
    if lc(o) != '{' { return -1; }
    return count_values_from(o + 1);
}

// the number of values in { a, b, c } : o is the offset just after the {  (-1 if it never closes)
i64 count_values_from(i64 o) {
    i64 depth = 0;
    i64 n = 0;
    i64 any = 0;
    while lc(o) != 0 {
        i64 c = lc(o);
        if c == '"' || c == 39 {
            i64 q = c;
            o += 1;
            while lc(o) != 0 && lc(o) != q {
                if lc(o) == 92 { o += 1; }
                o += 1;
            }
            any = 1;
        } else if c == '(' || c == '[' || c == '{' {
            depth += 1;
            any = 1;
        } else if c == ')' || c == ']' {
            depth -= 1;
        } else if c == '}' {
            if depth == 0 {
                if any == 1 { return n + 1; }
                return 0;
            }
            depth -= 1;
        } else if c == ',' && depth == 0 {
            n += 1;
        } else if !is_space(c) {
            any = 1;
        }
        o += 1;
    }
    return -1;
}

// the first character after the current token (spaces skipped): reg<int x19> c needs it to tell `reg<` from a name
i64 lc_after_space() {
    i64 o = 0;
    while is_space(lc(o)) { o += 1; }
    return lc(o);
}

// is the current token a type word?
bool at_type() {
    if tok_kind == T_IDENT && tok_is("reg") && find_struct("reg") < 0 && lc_after_space() == '<' { return true; }
    if tok_kind == T_IDENT && tok_is("vec") && find_struct("vec") < 0 && find_struct("vec3") >= 0 { return true; }
    if tok_kind == T_IDENT && find_enum(tok_text) >= 0 { return true; }
    if tok_kind == T_IDENT && find_struct(tok_text) >= 0 { return true; }
    if tok_kind == T_IDENT && tok_is("String") { return true; }
    return tok_is("int") || tok_is("char") || tok_is("bool") || tok_is("void") || tok_is("i8") || tok_is("i16") || tok_is("u16") || tok_is("i32") || tok_is("float") || tok_is("double") || tok_is("f32") || tok_is("f64") || tok_is("u8") || tok_is("u32") || tok_is("u64");
}

// TYPE [^] ; sets the ty_* variables and leaves the token after the type
// f32 / f64 were the first names of float / double: still accepted, with one warning per program
i64 using_warned;
i64 old_float_warned;
i64 using_std_seen;          // 1 after `using std` (the whole module) at the top level
i64 io_warned;
void old_float_name() {
    if old_float_warned == 1 { return; }
    old_float_warned = 1;
    warn("'f32' and 'f64' are now called 'float' and 'double'", "deprecated");
}

// coutf and cinf were the first names for printing / reading floats: cout and cin do it now (one warning per program)
i64 io_float_warned;
void io_float_name() {
    if io_float_warned == 1 { return; }
    io_float_warned = 1;
    warn("coutf and cinf are not needed: cout and cin print and read floats too", "deprecated");
}

// cout and cin need no import and no `using` (owner's decision, 2026-10-13, docs/syntax-design.md 64): nothing to check
void check_io_std() {
    io_warned = 1;
}

// the second [] of a type: T[][] and String[][] (ty_dyn holds the type of the row)
void nest_suffix() {
    next();
    if tok_kind == T_NUM { die_help("the size of a fixed array comes after the name, not after the type", "write  int a[3][4];  (int[][] without sizes is a dynamic array of arrays)"); }
    expect("]");
    i64 row = ty_dyn;
    ty_dyn = dyn_pack(8, 0, nest_of(row));
    if tok_is("[") { die("at most two [] for now (an array of arrays)"); }
}

// is the value of a declaration move(x)? The variable that is declared then owns what x owned (until 1.2.41.9 nothing freed it)
bool decl_moves() {
    return tok_is("move") && lc_after_space_lex() == '(' && find_func("move") < 0;
}

void parse_type() {
    if tok_kind == T_IDENT { str_copy(ty_txt, tok_text, 64); } else { ty_txt[0] = 0; }
    ty_void = 0;
    ty_ptr = 0;
    ty_tid = 0;
    ty_dyn = 0;
    if tok_kind == T_IDENT && tok_is("vec") && find_struct("vec") < 0 && find_struct("vec3") >= 0 {
        // vec pos = { 1.0, 2.0, 3.0 };  the number of values says which one: vec2, vec3 or vec4
        i64 vn = vec_count_ahead();
        if vn < 2 || vn > 4 { die("vec needs its values in { } (2 to 4 of them): vec pos = {1.0, 2.0, 3.0};  elsewhere write vec2, vec3 or vec4"); }
        tok_text[3] = '0' + vn;
        tok_text[4] = 0;
    }
    if tok_kind == T_IDENT && tok_is("String") && find_struct(tok_text) < 0 {
        // String: a dynamic array of char marked with the type id 70 (see is_str_dyn)
        next();
        if tok_is("^") { die_help("String^ is not a type", "a String is already a handle to its text: write String s to pass one (the function borrows it), or char^ for raw bytes"); }
        ty_dyn = dyn_pack(2, 0, 70);
        if tok_is("[") {
            // String[] : an array of Strings (the array owns them)
            next();
            expect("]");
            ty_dyn = dyn_pack(8, 0, 71);
            if tok_is("[") { nest_suffix(); }
        }
        ty_tid = 99;
        ty_elem = 8;
        ty_width = 8;
        return;
    }
    if tok_is("int") {
        ty_elem = 8;
        ty_width = 8;
    } else if tok_is("char") {
        ty_elem = 2;
        ty_width = 2;
    } else if tok_is("i8") {
        ty_elem = 1;
        ty_width = 1;
    } else if tok_is("i16") {
        ty_elem = 5;
        ty_width = 5;
    } else if tok_is("u16") {
        ty_elem = 14;
        ty_width = 14;
        ty_tid = 94;                     // a u16 value is read as a u32 (as C reads it as an int): no wrap inside an expression, it wraps when it is stored
    } else if tok_is("u8") {
        ty_elem = 11;
        ty_width = 11;
        ty_tid = 93;
    } else if tok_is("u32") {
        ty_elem = 12;
        ty_width = 12;
        ty_tid = 94;
    } else if tok_is("u64") {
        ty_elem = 13;
        ty_width = 13;
        ty_tid = 95;
    } else if tok_is("float") || tok_is("f32") {
        if tok_is("f32") { old_float_name(); }
        ty_elem = 6;
        ty_width = 6;
        ty_tid = 90;
    } else if tok_is("double") || tok_is("f64") {
        if tok_is("f64") { old_float_name(); }
        ty_elem = 7;
        ty_width = 7;
        ty_tid = 91;
    } else if tok_is("i32") {
        ty_elem = 4;
        ty_width = 4;
    } else if tok_is("bool") {
        ty_elem = 3;
        ty_width = 8;
        ty_tid = 1;
    } else if tok_is("void") {
        ty_elem = 10;                    // void^ : a pointer to nothing in particular
        ty_width = 8;
        ty_void = 1;
    } else if tok_kind == T_IDENT && find_enum(tok_text) >= 0 {
        ty_tid = 3 + find_enum(tok_text);
        ty_elem = 8;
        ty_width = 8;
    } else if tok_kind == T_IDENT && find_struct(tok_text) >= 0 {
        i64 st = find_struct(tok_text);
        ty_tid = 100 + st;
        ty_elem = 16 + st;
        ty_width = 16 + st;
    } else {
        die_found("a type", "a type is int, char, bool, double, float, String, a struct name, or one of these followed by ^ or []");
    }
    next();
    if tok_is("^") {
        ty_tid = 0;
        next();
        ty_ptr = ty_elem;            // a pointer: the pointee is this type
        ty_elem = 8;
        ty_width = 8;
        if tok_is("^") {
            next();                  // T^^ : a pointer to a pointer to T
            ty_ptr = 400 + ty_ptr;
            if tok_is("^") { die("at most two levels of ^ are supported (T^^)"); }
        }
    }
    if tok_is("(") && parse_fn_type_ok == 1 {
        // RET(PARAMS)^ : a pointer to a function
        i64 r_tid = ty_tid;
        if ty_ptr != 0 { r_tid = 0; }
        if ty_void == 1 && ty_ptr == 0 { r_tid = 98; }
        next();
        i64 pn = 0;
        i64 ptmp[16];
        if !tok_is(")") {
            while true {
                parse_type();
                i64 pt = ty_tid;
                if ty_ptr != 0 { pt = 0; }
                if ty_void == 1 && ty_ptr == 0 { die_help("a parameter type cannot be void", "void is only for functions that give no value; use int, double, ... for a parameter"); }
                if pn >= 8 { die("a function pointer type has at most 8 parameters"); }
                ptmp[pn] = pt;
                pn += 1;
                if tok_is(",") {
                    next();
                } else {
                    break;
                }
            }
        }
        expect(")");
        expect("^");
        i64 pk = 0;
        while pk < pn {
            sg_tmp[pk] = ptmp[pk];
            pk += 1;
        }
        i64 sg = sig_intern(r_tid, pn);
        ty_tid = 0 - sg - 1;
        ty_elem = 8;
        ty_width = 8;
        ty_ptr = 0;
        ty_void = 0;
        ty_dyn = 0;                      // a parameter of type String / T[] left its array type here: the pointer is a plain scalar
    }
    if tok_is("[") {
        // T[] : a dynamic array of T (the elements are T, or T^ ...)
        if ty_void == 1 && ty_ptr == 0 { die("an array of void"); }
        i64 de_tid = ty_tid;
        if ty_ptr != 0 { de_tid = 0; }
        i64 de_code = ty_elem;
        i64 de_ptr = ty_ptr;
        next();
        if tok_kind == T_NUM { die_help("the size of a fixed array comes after the name, not after the type", "write  int a[3];  (int[] without a size is a dynamic array)"); }
        expect("]");
        ty_dyn = dyn_pack(de_code, de_ptr, de_tid);
        ty_tid = 99;
        ty_elem = 8;
        ty_width = 8;
        ty_ptr = 0;
        if tok_is("[") {
            if de_ptr != 0 || (de_code >= 16 && de_code < 400) { die_help("an array of arrays holds numbers, characters, bools or Strings for now", "use a struct with an array field:  struct Row { Point[] v; }"); }
            nest_suffix();
        }
    }
}

// the frame size goes in as seven digits so the text can be patched later
void emit_patch_digits() {
    patch_a = out_len;
    emit_str("0000000");
}

void patch_number(i64 at, i64 value) {
    i64 k = 6;
    while k >= 0 {
        out_buf[at + k] = '0' + value % 10;
        value = value / 10;
        k -= 1;
    }
}

// ------------------------------------------------------------- assignments

// after "name" (already looked up): the rest of an assignment statement, or a
// method call used as a statement:  = e;  op= e;  ++;  --;  name.f(...);
// The target may be name, name[i], p^, a.b.c, a[i].f[j] ...
// a scalar that was declared without a value and has not been written yet is read
void uninit_read(i64 li) {
    if li < 0 || luninit[li] == 0 || lunloop[li] != loop_depth { return; }
    luninit[li] = 0;
    char m[200];
    str_copy(@m, "'", 200);
    append_text(@m, lname + li * 64);
    append_text(@m, "' is read before it is given a value");
    warn(@m, "uninit");
}

void uninit_clear(char^ name) {
    i64 li = find_local(name);
    if li >= 0 { luninit[li] = 0; }
}

void parse_assign(char^ target) {
    i64 li = find_local(target);
    if li >= 0 && tok_is("=") { lloan[li] = 0 - 1; lloanbad[li] = 0; }          // given a new value: no loan any more
    if li >= 0 && luninit[li] == 1 && tok_is("=") {
        parse_assign_core(target);       // the right side is read first: x = x + 1 warns
        luninit[li] = 0;
        return;
    }
    parse_assign_core(target);
}

void parse_assign_core(char^ target) {
    char op[8];
    op[0] = 0;
    str_copy(id_name, target, 256);
    parse_lvalue();
    if lv_done == 1 {
        if for_step == 0 { expect(";"); }
        return;
    }
    if try_indirect_call() {             // f(...) through a function pointer, used as a statement
        if for_step == 0 { expect(";"); }
        return;
    }
    if lv_swz == 1 { die_help("a swizzle with several components can only be read", "assign the parts one by one: v.x = ..."); }
    if lv_base_local == 0 && pass_no >= 2 {
        // a write to a global variable that is read-only (#pragma read): the plain variable, or an element / field of it
        i64 ro_g = find_global(id_name);
        if ro_g >= 0 && gro[ro_g] == 1 && !(gptr[ro_g] != 0 && lv_fresh == 0) { die_name("this variable is read-only (#pragma read) and cannot be written", id_name); }
    }
    i64 a_code = lv_code;
    i64 a_wcode = fl32_code(a_code);       // the width to read and write the target with (a float local: its whole 8-byte slot)
    i64 a_kind = lv_kind;
    i64 lv_dyn_saved = lv_dyn;
    bool a_row = lv_row == 1 && lv_kind == 3 && !tok_is("[");
    lv_row = 0;
    if a_row { die_help("a row of an array of arrays cannot be replaced", "change its places (g[i][j] = x) or add to it (g[i].push(x))"); }
    i64 a_tid = lv_tid;
    i64 a_ptr = lv_ptr;
    i64 a_fresh = lv_fresh;              // the target is a plain variable (no [ ] . ^ in front of the =)
    i64 a_base_local = lv_base_local;
    i64 a_abs = lv_abs;               // the target is a variable at a fixed address: its read and its write are the acquire / release instructions
    i64 a_base_off = lv_base_off;
    if lv_kind == 1 { die_name("an array needs an index", target); }
    i64 tgt_ty = a_tid;
    if a_ptr != 0 { tgt_ty = 0; }
    // the target's address waits on the stack; but a plain variable has a fixed address that can be written again at the end
    i64 tgt_off = 0 - 1;
    i64 tgt_base = 29;
    if a_kind == 0 && a_code < 16 {
        i64 tn = tail_add_base();
        if tn >= 0 {
            tgt_off = tn;
            tgt_base = tail_base;
            out_len = tail_start;
        }
    }
    i64 tgt_reg = 0;
    if tgt_off < 0 && a_kind == 0 && a_code < 16 && stash_depth < 5 && pure_raw_ahead(100) {
        // the value on the right is made of plain things (no call): the address of the target waits in a register
        tgt_reg = 10 + stash_depth;
        stash_depth += 1;
        emit_str("mov x");
        emit_int(tgt_reg);
        emit_line(", x0");
    } else if tgt_off < 0 {
        push_x0();
    }
    i64 is_incr = 0;
    if tok_is("=") {
        next();
        // a pointer that is only lent to this function is stored in a field, an element or a global: the owner may free it, and the copy dangles (135 m5)
        if a_ptr != 0 && (a_fresh == 0 || a_base_local == 0) && tok_kind == T_IDENT && lc_after_space_lex() == ';' && unsafe_depth == 0 {
            i64 lent_i = find_local(tok_text);
            i64 lent_k = 0;
            while lent_i >= 0 && lent_k < bpar_n { if bpar_off[lent_k] == loff[lent_i] { warn("this pointer is only lent to the function; storing it here keeps it after the owner may have freed it (take it with  own  and call f(own(p)), or copy what it points to)", "own"); } lent_k += 1; }
        }
    } else if tok_is("++") || tok_is("--") {
        is_incr = 1;
        if tok_is("++") { str_copy(@op, "+", 8); } else { str_copy(@op, "-", 8); }
        next();
    } else if tok_kind == T_OP && str_len(tok_text) >= 2 && tok_text[str_len(tok_text) - 1] == '=' {
        str_copy(@op, tok_text, 8);
        op[str_len(@op) - 1] = 0;         // "+=" -> "+"
        next();
    } else {
        die_help("an assignment was expected", "a statement that changes a variable: i = 1;  i += 1;  i *= 2;  i++;  (the last part of a for head is such a statement too: for int i = 1; i < 12; i *= 2 { })");
    }
    if a_code >= 16 && a_ptr == 0 {
        // a whole struct: copy from another struct or fill from { ... }
        if op[0] != 0 && (op[1] != 0 || !(op[0] == '+' || op[0] == '-' || op[0] == '*' || op[0] == '/')) { die("a struct can only be assigned with = or + - * / (an operator method)"); }
        if op[0] != 0 {
            // a += b  is  a = a.add(b)
            emit_line("ldr x0, [sp, #0]");
            push_x0();                   // self
            parse_expr();
            emit_operator_call(@op, a_tid);
            emit_line("ldr x3, [sp, #0]");
            ins_n("mov x2, ", ssize[a_code - 16]);
            emit_copy_call(a_code - 16);
        } else if tok_is("{") {
            parse_brace(a_code - 16, 0);
        } else {
            parse_expr();
            check_assign(a_tid);
            i64 how = 0;
            i64 src_off = 0;
            if struct_has_free(a_code - 16) {
                // the old content of the target is freed, then the new one is moved in
                how = struct_source(a_code - 16);
                src_off = own_src_off;
                push_x0();
                emit_line("ldr x0, [sp, #16]");
                char sfree[128];
                str_copy(@sfree, sname + (a_code - 16) * 64, 64);
                append_text(@sfree, "__free");
                rt_call(@sfree);
                emit_line("ldr x0, [sp, #0]");
                emit_line("add sp, sp, #16");
            }
            emit_line("ldr x3, [sp, #0]");
            ins_n("mov x2, ", ssize[a_code - 16]);
            emit_copy_call(a_code - 16);
            if how == 2 {
                emit_zero_local(src_off, ssize[a_code - 16]);
                i64 oi = own_find(src_off);
                if oi >= 0 && own_blk[oi] == cur_blk { own_moved[oi] = 1; }
            }
        }
        emit_line("add sp, sp, #16");
        if for_step == 0 { expect(";"); }
        return;
    }
    if a_kind == 3 && is_str_dyn(lv_dyn_saved) {
        // a String: = copies (frees the old content), += appends
        if is_incr == 1 { die("++ and -- do not work on a String"); }
        if a_fresh == 1 && a_base_local == 1 && own_find(a_base_off) < 0 && own_ok == 1 {
            die_name("this String is only borrowed (a parameter); copy it into a local String first", target);
        }
        parse_expr();
        if op[0] == 0 {
            str_adopt();
            push_x0();                   // [sp] = the new String, [sp+16] = the target's address
            emit_line("ldr x1, [sp, #16]");
            emit_line("ldr x0, [x1, #0]");
            rt_call("__Arr__free");      // the old content goes (null is ignored)
            emit_line("ldr x0, [sp, #0]");
            emit_line("ldr x3, [sp, #16]");
            emit_line("add sp, sp, #32");
            emit_line("str x0, [x3, #0]");
        } else if op[0] == '+' && op[1] == 0 {
            i64 kb = str_kind();
            emit_line("mov x1, x0");
            emit_line("ldr x3, [sp, #0]");
            emit_line("ldr x0, [x3, #0]");
            emit_line("add sp, sp, #16");
            ins_n("mov x2, ", kb);
            rt_call("__Str__append");
        } else {
            die("a String can be changed with = and += only");
        }
        if for_step == 0 { expect(";"); }
        if a_fresh == 1 && a_base_local == 1 && op[0] == 0 {
            i64 me = own_find(a_base_off);
            if me >= 0 { own_moved[me] = 0; }
        }
        return;
    }
    i64 src_owner = 0 - 1;               // the owner variable whose value is being stored, if any
    if is_incr == 1 {
        emit_line("mov x0, 1");
        ex_ty = 0;
        need_num(tgt_ty);
    } else {
        if a_kind == 3 { arr_esize = size_of(dyn_code(lv_dyn_saved)); }
        parse_expr();
        arr_esize = 0;
        if rv_valid == 1 && op[0] == 0 && (a_ptr != 0 || a_kind == 3) { src_owner = own_find(rv_off); }      // only a pointer or an array handle can carry ownership
        if op[0] == 0 {
            check_assign(tgt_ty);
            if a_ptr == 0 && a_kind != 3 { no_text_for_int(tgt_ty); }
            if a_ptr != 0 && a_kind != 3 { no_num_for_ptr(); }
        } else if !is_float(tgt_ty) {
            bin_type(tgt_ty, ex_ty);
        }
    }
    i64 rhs_ty = ex_ty;
    if for_step == 0 { expect(";"); }
    bool direct_fl = tgt_off >= 0 && a_code == 6 && a_wcode == 8;      // a float local: no address register, the slot is read and written where it is
    char^ tgt_bname = "x29";
    if tgt_base == 28 { tgt_bname = "x28"; }
    if direct_fl {
    } else if tgt_off >= 0 {
        emit_str("add x3, x");           // x3 = the target's address, x0 = the value
        emit_int(tgt_base);
        emit_str(", #");
        emit_int(tgt_off);
        emit_nl();
    } else if tgt_reg != 0 {
        stash_depth -= 1;
        emit_str("mov x3, x");           // x3 = the target's address, x0 = the value
        emit_int(tgt_reg);
        emit_nl();
    } else {
        emit_line("ldr x3, [sp, #0]");       // x3 = the target's address, x0 = the value
        emit_line("add sp, sp, #16");
    }
    emit_line("mov x1, x0");
    if op[0] != 0 {
        lv_abs = a_abs;
        if direct_fl { ins_mem("ldr", "x0", tgt_bname, tgt_off); } else { load_from_x3(a_wcode); }
        if is_float(tgt_ty) {
            fp_binop(@op, tgt_ty, rhs_ty);
        } else {
            uns_op = 0;
            if is_unsigned(tgt_ty) { uns_op = 1; }
            arith_op(@op);
        }
        emit_line("mov x1, x0");
    }
    lv_abs = a_abs;
    if direct_fl { ins_mem("str", "x1", tgt_bname, tgt_off); } else { store_through(a_wcode); }
    lv_abs = 0;
    if src_owner >= 0 {
        // p = owner; storing it somewhere that outlives the block (a field, an element, a global,
        // another owner) moves the ownership there; a plain alias variable only borrows it
        i64 tgt_own = 0 - 1;
        if a_fresh == 1 && a_base_local == 1 { tgt_own = own_find(a_base_off); }
        // a plain variable declared in the same or an inner block only borrows; one that outlives the owner's block takes it
        bool borrow = a_fresh == 1 && a_base_local == 1 && tgt_own < 0;
        if borrow && blk_encloses(local_blk(a_base_off), own_blk[src_owner]) { borrow = false; }
        if !borrow {
            ow_nk = 3;
            emit_owner_null(src_owner);
            if own_blk[src_owner] == cur_blk { own_moved[src_owner] = 1; }
        }
    }
    if a_fresh == 1 && a_base_local == 1 && op[0] == 0 {
        i64 me = own_find(a_base_off);
        if me >= 0 { own_moved[me] = 0; }          // it owns something again
    }
}

// { v, v, ... } for struct s: fills the struct whose address is on top of the
// stack, starting `base` bytes into it
void parse_brace(i64 s, i64 base) {
    expect("{");
    i64 k = 0;
    while k < snf[s] {
        i64 fi = sfirst[s] + k;
        if k > 0 { expect(","); }
        if fldkind[fi] == 1 {
            expect("{");
            i64 e = 0;
            i64 esz = size_of(fldcode[fi]);
            while e < fldcnt[fi] {
                if e > 0 { expect(","); }
                parse_expr();
                if fldcode[fi] == 6 && ex_ty == 92 { lit_to_f32(0); }       // a decimal literal for a float field
                emit_line("ldr x3, [sp, #0]");
                ins_n("add x3, x3, #", base + fldoff[fi] + e * esz);
                emit_line("mov x1, x0");
                store_through(fldcode[fi]);
                e += 1;
            }
            expect("}");
        } else if fldcode[fi] >= 16 && fldptr[fi] == 0 {
            parse_brace(fldcode[fi] - 16, base + fldoff[fi]);
        } else {
            parse_expr();
            if fldcode[fi] == 6 && ex_ty == 92 { lit_to_f32(0); }           // a decimal literal for a float field
            if flddyn[fi] != 0 && is_str_dyn(flddyn[fi]) {
                // a String field: a text becomes a String of its own (as in `r.name = "Hall"`); a String variable is copied
                if ex_w == 9 { rt_call("__Str__from"); }
                else if ex_ty == 80 && rv_valid == 1 { rt_call("__Str__clone"); }
            }
            emit_line("ldr x3, [sp, #0]");
            ins_n("add x3, x3, #", base + fldoff[fi]);
            emit_line("mov x1, x0");
            store_through(fldcode[fi]);
        }
        k += 1;
    }
    expect("}");
}

// x0 = x0 op x1 for an operator given as text ("+", "xor", "<<", ...)
void arith_op(char^ opname) {
    arith(opname);
}

// ------------------------------------------------------------- statements

// skip the rest of a statement or item that had an error: to after the next ';' or after the '}' that closes a block opened in it;
// a '}' that closes the block we are in is left alone
void recover_skip() {
    i64 depth = 0;
    while tok_kind != T_EOF {
        if tok_is("{") {
            depth += 1;
        } else if tok_is("}") {
            if depth == 0 { return; }
            depth -= 1;
            if depth == 0 {
                next();
                return;
            }
        } else if tok_is(";") && depth == 0 {
            next();
            return;
        }
        next();
    }
}

// one statement; a mistake in it is written and the reading goes on with the next statement (die_end throws while recover_on is 1)
i64 rec_depth;                       // statements being read inside each other: only the first 16 levels get their own try (the table of try blocks holds 24)
void recover_statement() {
    if recover_on != 1 || rec_depth >= 16 {
        parse_statement();
        return;
    }
    rec_depth += 1;
    i64 at = cur_pos;
    i64 sv_blk = cur_blk;
    i64 sv_base = scope_base;
    i64 sv_ok = own_ok;
    i64 sv_cond = cond_depth;
    i64 sv_loop = loop_depth;
    i64 sv_try = try_depth;
    i64 sv_stash = stash_depth;
    i64 sv_rec = rec_depth - 1;
    bool bad = false;
    try {
        parse_statement();
    } catch (re) {
        bad = true;
    }
    rec_depth = sv_rec;
    if bad {
        gen_pending_busy = 0;
        cur_blk = sv_blk;
        scope_base = sv_base;
        own_ok = sv_ok;
        cond_depth = sv_cond;
        loop_depth = sv_loop;
        try_depth = sv_try;
        stash_depth = sv_stash;
        recover_skip();
        if cur_pos == at && tok_kind != T_EOF && !tok_is("}") { next(); }       // always go forward
    }
}


void parse_block() {
    i64 scope_mark = lcount;             // names declared inside end with the block
    i64 saved_base = scope_base;
    if body_pending == 1 {
        body_pending = 0;                // the function body shares its scope with the parameters
    } else {
        scope_base = lcount;
    }
    i64 saved_blk = cur_blk;
    blk_serial += 1;
    if blk_serial >= 4000 * tbl_mult { die("too many nested or consecutive blocks in one function"); }
    blk_parent[blk_serial] = cur_blk;
    cur_blk = blk_serial;
    i64 saved_ok = own_ok;
    own_ok = 1;
    i64 own_mark = own_count;
    i64 open_line = err_line;
    expect("{");
    stmt_ends = 0;
    while !tok_is("}") {
        if tok_kind == T_EOF {
            begin_msg("error");
            write_err("the file ends inside a block: the '{' on line ");
            write_err_int(open_line);
            write_err(" is never closed");
            end_msg();
            write_err("  help: a '}' is missing; check the braces that follow that line\n");
            cos_exit(1);
        }
        recover_statement();
    }
    expect("}");
    warn_unused(scope_mark);
    ow_site = 1;
    ow_id = cur_blk;
    own_free_from(own_mark, 1);          // the memory that this block owns is given back here
    own_ok = saved_ok;
    cur_blk = saved_blk;
    lcount = scope_mark;
    scope_base = saved_base;
}

// "cond {": the condition value in x0, then a jump to `lfalse` if it is 0
void parse_condition(i64 lfalse) {
    i64 t0 = own_count;
    parse_expr();
    if tok_is("=") && recover_on == 1 {
        // `while x = 2 {` : a single = stores a value; the error is written and the reading goes on at the block
        soft_error_help("a condition compares values, but = stores one", "write == to compare:  while x == 2 {");
        while !tok_is("{") && !tok_is(";") && tok_kind != T_EOF { next(); }
        emit_line("mov x0, 1");
        ex_ty = 1;
    }
    need_bool();
    str_flush(t0, 1);                    // the Strings made by the condition are freed before the jump
    emit_line("cmp x0, 0");
    jump_if("eq", lfalse);
}

void parse_if() {
    i64 lend = new_label();
    i64 lnext = new_label();
    i64 all_end = 1;                     // every branch ends (return/throw)
    next();                              // "if"
    parse_condition(lnext);
    parse_block();
    if stmt_ends == 0 { all_end = 0; }
    i64 has_else = 0;
    while tok_is("else") {
        next();
        jump(lend);
        place_label(lnext);
        if tok_is("if") {
            lnext = new_label();
            next();
            parse_condition(lnext);
            parse_block();
            if stmt_ends == 0 { all_end = 0; }
        } else {
            lnext = 0;
            parse_block();
            if stmt_ends == 0 { all_end = 0; }
            has_else = 1;
            break;
        }
    }
    if lnext != 0 { place_label(lnext); }
    place_label(lend);
    stmt_ends = 0;
    if has_else == 1 && all_end == 1 { stmt_ends = 1; }
}

void parse_while() {
    i64 lstart = new_label();
    i64 lend = new_label();
    next();                              // "while"
    i64 forever = 0;                     // while true: the end of the loop is not reached by falling through
    if tok_is("true") || tok_is("1") { forever = 1; }
    place_label(lstart);
    parse_condition(lend);
    if loop_depth >= 63 { die("loops nested too deeply"); }
    brk_stack[loop_depth] = lend;
    cont_stack[loop_depth] = lstart;
    loop_try[loop_depth] = try_depth;
    loop_own[loop_depth] = own_count;
    loop_depth += 1;
    parse_block();
    loop_depth -= 1;
    jump(lstart);
    place_label(lend);
    stmt_ends = forever;
}

// for TYPE name = e; cond; step { ... }      for name = a < b; name++ { ... }
// for x in list { ... } : the list (x0 = a dynamic array, a String or the address of a fixed array) is
// already evaluated; x is a copy of each element in turn (a String element is only borrowed)
void parse_for_each(char^ f_name, i64 lstart, i64 lbody, i64 lstep, i64 lend, i64 for_mark) {
    i64 is_dyn = 0 - 1;                  // 1 dynamic array / String, 0 fixed array
    i64 code = 8;
    i64 eptr = 0;
    i64 etid = 0;
    i64 info = 0;
    i64 count = 0;
    if (ex_ty == 99 || ex_ty == 80) && ex_dyn != 0 {
        is_dyn = 1;
        info = ex_dyn;
        code = dyn_code(info);
        eptr = dyn_ptr(info);
        etid = dyn_tid(info);
        if is_str_dyn(info) { etid = 0; }
    } else if ex_arr_cnt >= 0 {
        is_dyn = 0;
        count = ex_arr_cnt;
        code = ex_arr_code;
    } else if pass_no >= 2 {
        die_help("for x =  < . needs an array, a dynamic array, a String or a range a..b", "write for i in 0..n; x++ { }, or for x in list { }");
    }
    if code >= 16 && eptr == 0 && pass_no >= 2 { die_help("for x in ... does not work on an array of structs", "use an index"); }
    i64 elem_str = 0;
    if is_strarr_dyn(info) { elem_str = 1; }
    i64 seq_new = 0;
    if is_dyn == 1 && last_call_owning == 1 { seq_new = 1; }     // a list made by a call: freed after the loop
    str_flush(stmt_t0, 1);               // Strings of the list expression are not needed any more
    i64 own_before = own_count;
    ty_tid = 0;
    add_local("..seq", 0, 8, 8, 0);
    i64 seq_off = loff[lcount - 1];
    ins_mem("str", "x0", "x29", seq_off);
    if seq_new == 1 {
        i64 sk = 1;
        if elem_str == 1 { sk = 3; }
        own_add(seq_off, sk, 0);
    }
    add_local("..idx", 0, 8, 8, 0);
    i64 idx_off = loff[lcount - 1];
    emit_line("mov x0, 0");
    ins_mem("str", "x0", "x29", idx_off);
    if is_dyn == 1 {
        ins_mem("ldr", "x0", "x29", seq_off);
        dyn_null_check();
    }
    // the loop variable
    ty_tid = etid;
    if eptr != 0 { ty_tid = 0; }
    i64 v_code = code;
    if is_nest_dyn(info) {
        ty_tid = 99;
        ty_dyn = nest_row_of(info);
        add_local(f_name, 3, 8, 8, 0);
    } else if elem_str == 1 {
        ty_tid = 99;
        ty_dyn = dyn_pack(2, 0, 70);
        add_local(f_name, 3, 8, 8, 0);
    } else {
        add_local(f_name, 0, v_code, 8, eptr);
    }
    i64 var_off = loff[lcount - 1];
    place_label(lstart);
    ins_mem("ldr", "x0", "x29", idx_off);
    if is_dyn == 1 {
        ins_mem("ldr", "x1", "x29", seq_off);
        emit_line("ldr x1, [x1, #0]");
    } else {
        ins_n("mov x1, ", count);
    }
    emit_line("cmp x0, x1");
    jump_if("ge", lend);
    jump(lbody);
    place_label(lstep);
    ins_mem("ldr", "x0", "x29", idx_off);
    emit_line("add x0, x0, #1");
    ins_mem("str", "x0", "x29", idx_off);
    jump(lstart);
    place_label(lbody);
    // x0 = the address of the element, then its value
    ins_mem("ldr", "x0", "x29", idx_off);
    if is_dyn == 1 {
        ins_mem("ldr", "x1", "x29", seq_off);
        emit_line("ldr x2, [x1, #16]");
        ins_n("mov x3, ", size_of(code));
        emit_line("mul x0, x0, x3");
        emit_line("add x0, x0, x2");
    } else {
        ins_mem("ldr", "x1", "x29", seq_off);
        ins_n("mov x3, ", size_of(code));
        emit_line("mul x0, x0, x3");
        emit_line("add x0, x0, x1");
    }
    load_through(code);
    ins_mem("str", "x0", "x29", var_off);
    brk_stack[loop_depth] = lend;
    cont_stack[loop_depth] = lstep;
    loop_try[loop_depth] = try_depth;
    loop_own[loop_depth] = own_count;
    loop_depth += 1;
    parse_block();
    loop_depth -= 1;
    jump(lstep);
    place_label(lend);
    if seq_new == 1 { own_free_from(own_before, 1); }
    lcount = for_mark;
}

char^ for_tmp;           // the text of the condition of a for loop while the step is written

void parse_for() {
    i64 for_mark = lcount;
    i64 lstart = new_label();
    i64 lbody = new_label();
    i64 lstep = new_label();
    i64 lend = new_label();
    next();                              // "for"
    if loop_depth >= 63 { die("loops nested too deeply"); }
    for_count();                       // for i = 0 < n; i++ {  becomes  for int i = 0, __b1 = n; i < __b1; i++ {
    if at_type() {
        if decl_commas() { }               // for int i = 0, n = 5; ... : the head holds the declarations one after the other
        parse_local_decl();              // the declaration ends with ';'
        while at_type() { parse_local_decl(); }
        // the layout:  init; jump to the condition; step; condition (jumps out when false); body; jump to the step.
        // One jump a turn. The condition is read before the step is, so its text is cut out and put back after the step.
        i64 c_start = out_len;
        parse_condition(lend);
        expect(";");
        i64 c_len = out_len - c_start;
        if c_len >= 65536 { die("the condition of this for loop is too long"); }
        i64 c_k = 0;
        while c_k < c_len {
            for_tmp[c_k] = out_buf[c_start + c_k];
            c_k += 1;
        }
        out_len = c_start;
        i64 lcond = new_label();
        jump(lcond);
        place_label(lstep);
        for_step = 1;
        parse_statement();
        for_step = 0;
        place_label(lcond);
        c_k = 0;
        while c_k < c_len {
            out_buf[out_len] = for_tmp[c_k];
            out_len += 1;
            c_k += 1;
        }
    } else {
        // for i in a..b : i counts a, a+1, ... b-1
        if tok_kind != T_IDENT { die_help("a loop variable was expected", "for i = 0 < 10; i++ { }  or  for int i = 0; i < 10; i += 1 { }  (Jex has no parentheses round the head of a for)"); }
        char f_name[256];
        str_copy(@f_name, tok_text, 256);
        next();
        if tok_is("=") { die_help("this for loop mixes two forms: `for i = A; i < B; i++` has no type and no bound after the `<`", "the counting loop is  for i = 1 < 101; i++ { }  (the bound after <)  or with a type  for int i = 1; i < 101; i++ { }  or  for i = 1 < 101; i++ { }"); }
        expect("in");
        ex_arr_cnt = 0 - 1;
        ex_dyn = 0;
        last_call_owning = 0;
        i64 sv_cout = in_cout;
        in_cout = 1;                     // a whole array is allowed here
        parse_bitor();
        in_cout = sv_cout;
        if !tok_is(".") {
            parse_for_each(@f_name, lstart, lbody, lstep, lend, for_mark);
            return;
        }
        ty_tid = 0;
        add_local(@f_name, 0, 8, 8, 0);
        i64 f_off = loff[lcount - 1];
        ins_mem("str", "x0", "x29", f_off);
        expect(".");
        expect(".");
        parse_expr();
        add_local("..end", 0, 8, 8, 0);
        i64 e_off = loff[lcount - 1];
        ins_mem("str", "x0", "x29", e_off);
        // the layout: jump to the condition; body; step; condition (jumps back to the body); one jump a turn
        i64 lcond2 = new_label();
        jump(lcond2);
        place_label(lbody);
        brk_stack[loop_depth] = lend;
        cont_stack[loop_depth] = lstep;
        loop_try[loop_depth] = try_depth;
        loop_own[loop_depth] = own_count;
        loop_depth += 1;
        parse_block();
        loop_depth -= 1;
        place_label(lstep);
        ins_mem("ldr", "x0", "x29", f_off);
        emit_line("add x0, x0, #1");
        ins_mem("str", "x0", "x29", f_off);
        place_label(lcond2);
        ins_mem("ldr", "x0", "x29", f_off);
        ins_mem("ldr", "x1", "x29", e_off);
        emit_line("cmp x0, x1");
        jump_if("lt", lbody);
        place_label(lend);
        lcount = for_mark;
        return;
    }
    brk_stack[loop_depth] = lend;
    cont_stack[loop_depth] = lstep;
    loop_try[loop_depth] = try_depth;
    loop_own[loop_depth] = own_count;
    loop_depth += 1;
    parse_block();
    loop_depth -= 1;
    jump(lstep);
    place_label(lend);
    lcount = for_mark;
}

char^ mt_buf;        // ARM32: the workers of the #multitask loops of the function, as functions of their own (they follow the function)
i64 mt_len;
i64 mt_seq;
i64 mt_active;               // 1 while the body of a #multitask loop is compiled
i64 mt_base;                 // loop_depth at its start

// #multitask  for i = a < b; i++ { body }
// The body becomes a separate routine inside this function's code ("worker"); __Mt::run starts
// several threads that each run it for a part of a..b. Variables of the enclosing function are
// reached through x26 (the enclosing frame); variables made inside the body live in the worker's frame.
// the counting loop of the owner, for i = a < b; i++ {  (docs/syntax-design.md 111), is read as  for i = a < b; i++ {  here
// (the current token is `for`; the text after it is looked at before any token is taken)
void mt_new_form() {
    i64 k = 0;
    while is_space(lc(k)) { k += 1; }
    char nm[64];
    i64 nn = 0;
    while is_letter(lc(k)) || is_digit(lc(k)) || lc(k) == '_' {
        if nn >= 60 { return; }
        nm[nn] = lc(k);
        nn += 1;
        k += 1;
    }
    nm[nn] = 0;
    if nn == 0 { return; }
    while is_space(lc(k)) { k += 1; }
    if lc(k) != '=' || lc(k + 1) == '=' { return; }
    k += 1;
    char ra[200];
    char rb[200];
    i64 an = 0;
    i64 depth = 0;
    while true {
        i64 c = lc(k);
        if c == 0 || c == ';' || c == '{' || c == 10 || an >= 190 { return; }
        if c == '(' || c == '[' { depth += 1; }
        if c == ')' || c == ']' { depth -= 1; }
        if c == '<' && depth == 0 { break; }
        ra[an] = c;
        an += 1;
        k += 1;
    }
    ra[an] = 0;
    k += 1;
    i64 bn = 0;
    depth = 0;
    while true {
        i64 c2 = lc(k);
        if c2 == 0 || c2 == '{' || c2 == 10 || bn >= 190 { return; }
        if c2 == '(' || c2 == '[' { depth += 1; }
        if c2 == ')' || c2 == ']' { depth -= 1; }
        if c2 == ';' && depth == 0 { break; }
        rb[bn] = c2;
        bn += 1;
        k += 1;
    }
    rb[bn] = 0;
    char txt[420];
    txt[0] = 0;
    append_text(@txt, "for ");
    append_text(@txt, @nm);
    append_text(@txt, " in ");
    append_text(@txt, @ra);
    append_text(@txt, "..");
    append_text(@txt, @rb);
    // the tokens of the old text up to the ++ are taken; the { stays in the source
    while !tok_is("++") && !tok_is("{") && tok_kind != T_EOF { next(); }
    if !tok_is("++") { die("#multitask: the loop for i = a < b; i++ { ... } was expected"); }
    push_macro(@txt);
    next();
}

void parse_mt_for() {
    if mt_active == 1 { die("#multitask loops cannot be nested"); }
    mt_new_form();
    i64 for_mark = lcount;
    i64 lworker = new_label();
    i64 lafter = new_label();
    i64 lstart = new_label();
    i64 lstep = new_label();
    i64 lend = new_label();
    next();                              // "for"
    if tok_kind != T_IDENT || at_type() { die("#multitask needs a loop of the form  for i = a < b; i++ { ... }"); }
    char m_name[256];
    str_copy(@m_name, tok_text, 256);
    next();
    if !tok_is("in") { die("#multitask needs a loop of the form  for i = a < b; i++ { ... }"); }
    next();
    // the range is worked out here, by the calling thread
    parse_expr();
    bin_type(0, ex_ty);
    push_x0();
    expect(".");
    expect(".");
    parse_expr();
    bin_type(0, ex_ty);
    emit_line("mov x3, x0");
    emit_line("ldr x2, [sp, #0]");
    emit_line("add sp, sp, #16");
    emit_line("mov x1, x29");
    bool mt_cut = (x_target == 32 || x_target == 64) && pass_no == 3;
    char mt_name[64];
    str_copy(@mt_name, "__mtw_", 64);
    mt_name[6] = 'a' + (mt_seq / 100) % 10;
    mt_name[7] = 'a' + (mt_seq / 10) % 10;
    mt_name[8] = 'a' + mt_seq % 10;
    mt_name[9] = 0;
    emit_str("adr x0, ");
    if mt_cut { emit_str(@mt_name); } else { emit_lab(lworker); }
    emit_nl();
    rt_call("__Mt__run");
    jump(lafter);
    // ---- the worker: x0 = [enclosing frame, from, to]
    i64 wcut = out_len;
    if !mt_cut { place_label(lworker); }
    i64 sv_frame = frame_bytes;
    i64 sv_try = try_depth;
    i64 sv_own = own_count;
    i64 sv_outer = mt_outer;
    i64 sv_base = mt_base;
    i64 sv_ok = own_ok;
    frame_bytes = 16;
    try_depth = 0;
    own_count = 0;
    own_ok = 1;
    mt_outer = lcount;                   // the locals so far belong to the enclosing function
    mt_active = 1;
    mt_base = loop_depth;
    emit_str("sub sp, sp, #");
    i64 pa = out_len;
    emit_str("0000000");
    emit_nl();
    emit_line("str x29, [sp, #0]");
    emit_line("str x30, [sp, #8]");
    emit_line("add x29, sp, #0");
    emit_line("ldr x26, [x0, #0]");
    emit_line("ldr x1, [x0, #8]");
    emit_line("ldr x2, [x0, #16]");
    ty_tid = 0;
    ty_dyn = 0;
    add_local(@m_name, 0, 8, 8, 0);
    i64 i_off = loff[lcount - 1];
    add_local("..end", 0, 8, 8, 0);
    i64 e_off = loff[lcount - 1];
    ins_mem("str", "x1", "x29", i_off);
    ins_mem("str", "x2", "x29", e_off);
    place_label(lstart);
    ins_mem("ldr", "x0", "x29", i_off);
    ins_mem("ldr", "x1", "x29", e_off);
    emit_line("cmp x0, x1");
    jump_if("ge", lend);
    brk_stack[loop_depth] = lend;
    cont_stack[loop_depth] = lstep;
    loop_try[loop_depth] = try_depth;
    loop_own[loop_depth] = own_count;
    loop_depth += 1;
    parse_block();
    loop_depth -= 1;
    place_label(lstep);
    ins_mem("ldr", "x0", "x29", i_off);
    emit_line("add x0, x0, #1");
    ins_mem("str", "x0", "x29", i_off);
    jump(lstart);
    place_label(lend);
    emit_line("ldr x29, [sp, #0]");
    emit_line("ldr x30, [sp, #8]");
    emit_str("add sp, sp, #");
    i64 pb = out_len;
    emit_str("0000000");
    emit_nl();
    emit_line("ret");
    i64 wframe = (frame_bytes + 15) / 16 * 16;
    patch_number(pa, wframe);
    patch_number(pb, wframe);
    if mt_cut {
        // a function of its own: the ARM32 back end makes functions, not routines inside a function
        i64 mk = 0;
        while mt_name[mk] != 0 {
            mt_buf[mt_len] = mt_name[mk];
            mt_len += 1;
            mk += 1;
        }
        mt_buf[mt_len] = ':';
        mt_buf[mt_len + 1] = 10;
        mt_len += 2;
        if mt_len + (out_len - wcut) >= 1048000 { die("too many #multitask loops in one function"); }
        mk = wcut;
        while mk < out_len {
            mt_buf[mt_len] = out_buf[mk];
            mt_len += 1;
            mk += 1;
        }
        out_len = wcut;
        mt_seq += 1;
    }
    frame_bytes = sv_frame;
    try_depth = sv_try;
    own_count = sv_own;
    own_ok = sv_ok;
    mt_outer = sv_outer;
    mt_base = sv_base;
    mt_active = 0;
    place_label(lafter);
    lcount = for_mark;
}

// cout << a << b << ...;   (one number alone also ends the line)
void parse_cout() {
    need_std("jout (printing)");
    used_print = 1;
    check_io_std();
    i64 c_count = 0;
    i64 c_last = 0;
    i64 c_float = 0;
    bool c_err = tok_is("cerr");
    if c_err {
        // cerr: the file of the printing routines is the standard error (the word at 864 of the global area holds the number of the file minus 1)
        emit_line("mov x1, 1");
        emit_line("str x1, [x28, #864]");
    }
    if tok_is("coutf") {
        c_float = 1;
        io_float_name();
    }
    next();                              // "cout" or "coutf"
    while tok_is("<<") || (c_count > 0 && tok_is(",")) {      // jout << a, " ", b << nl;   a comma only joins the next item (it writes nothing)
        next();
        in_cout = 1;
        ex_isptr = 0;
        i64 sq0 = tok_seq;
        bool starts_at = tok_is("@");
        parse_bitor();
        in_cout = 0;
        // a pointer is written 0x...: the item is `@something`, or the name of a pointer variable alone (not p^, not (int)p, not p + 1)
        if ex_isptr == 1 && !starts_at && tok_seq - sq0 != 1 { ex_isptr = 0; }
        c_last = ex_w;
        if ex_ty == 80 {
            dyn_null_check();
            emit_line("ldr x0, [x0, #16]");        // the characters
            emit_line("bl j2k_print_str");
            c_last = 9;
        } else if is_float(ex_ty) {
            if ex_ty == 90 { f32_to_f64(0); }
            emit_line("bl j2k_print_f64");
            note_call("__Fp__huge");               // a double of 2^64 or more is written by this routine of the runtime
            used_fprint = 1;
            used_uprint = 1;
            c_last = 8;
        } else if c_last == 9 {
            emit_line("bl j2k_print_str");
        } else if c_last == 2 {
            emit_line("bl j2k_print_char");
        } else if ex_ty == 1 {
            emit_line("bl __print_bool");
            note_call("__print_bool");
        } else if ex_isptr == 1 && ex_ty == 0 && ex_w == 8 {
            emit_line("bl __print_ptr");
            note_call("__print_ptr");
        } else {
            if ex_ty == 95 {
                emit_line("bl j2k_print_uint");
                used_uprint = 1;
            } else {
                emit_line("bl j2k_print_int");
            }
        }
        c_count += 1;
    }
    if c_count == 0 { die_help("<< expected after cout", "write cout << value;"); }
    if !tok_is(";") {
        if err_line > prev_tok_line && prev_tok_line > 0 { missing_semicolon(1); return; }
        die("expected ';' or '<<' here (is a '<<' missing between two values?)");
    }
    expect(";");
    if (c_count == 1 && c_last != 9 && c_last != 2)  {
        emit_line("mov x0, 10");
        emit_line("bl j2k_print_char");
    }
    if c_err {
        emit_line("mov x1, 0");
        emit_line("str x1, [x28, #864]");
    }
}

// cin >> a >> b;   cinf >> x;   what each variable is read as follows from its type;
// bad or missing input throws "invalid input" / "end of input" / "number out of range"
void read_into_object(i64 is_f) {
    used_try = 1;
    if lv_kind == 3 && is_str_dyn(lv_dyn) {
        load_through(8);                 // the String (cin reads one word into it)
        dyn_null_check();
        rt_call("__In__str");
        return;
    }
    if lv_kind == 1 {
        if lv_code != 2 || lv_nd != 1 { die("cin can read into a char array (a word) but not into other arrays"); }
        push_x0();                       // the array's address
        place_text(lv_base, str_len(lv_base));
        emit_line("mov x2, x0");
        emit_line("ldr x0, [sp, #0]");
        emit_line("add sp, sp, #16");
        ins_n("mov x1, ", lv_cnt);
        rt_call("__In__word");
        return;
    }
    if lv_kind != 0 || lv_ptr != 0 || lv_code >= 16 || lv_tid == 1 || (lv_tid >= 3 && lv_tid < 90) {
        die_help("cin cannot read into this variable", "use a number, a char, a float, a String or a char array");
    }
    i64 code = lv_code;
    bool is_float_code = code == 6 || code == 7;
    push_x0();                           // the object's address
    if is_float_code {
        rt_call("__In__fnum");
        if code == 6 { lit_to_f32(0); }
    } else if code == 2 {
        rt_call("__In__ch");
    } else {
        i64 lo = 1;                      // lo > hi: no limits (a 64-bit number)
        i64 hi = 0;
        i64 uns = 0;
        if code == 1 { lo = 0 - 128; hi = 127; }
        if code == 4 { lo = 0 - 2147483648; hi = 2147483647; }
        if code == 5 { lo = 0 - 32768; hi = 32767; }
        if code == 14 { lo = 0; hi = 65535; uns = 1; }
        if code == 11 { lo = 0; hi = 255; uns = 1; }
        if code == 12 { lo = 0; hi = 4294967295; uns = 1; }
        if code == 13 { uns = 1; }
        ins_n("mov x0, ", lo);
        ins_n("mov x1, ", hi);
        ins_n("mov x2, ", uns);
        rt_call("__In__num");
    }
    emit_line("ldr x3, [sp, #0]");
    emit_line("add sp, sp, #16");
    emit_line("mov x1, x0");
    store_through(code);
}

void parse_cin() {
    need_std("jin (reading the keyboard)");
    check_io_std();
    i64 is_f = 0;
    if tok_is("cinf") {
        is_f = 1;
        io_float_name();
    }
    next();                              // "cin" or "cinf"
    i64 count = 0;
    while tok_is(">>") {
        next();
        if tok_kind != T_IDENT { die("a variable was expected after >>"); }
        char ci_name[256];
        str_copy(@ci_name, tok_text, 256);
        str_copy(id_name, tok_text, 256);
        next();
        if !lookup_var(@ci_name) { die_name("unknown name", @ci_name); }
        uninit_clear(@ci_name);
        parse_lvalue();
        if lv_done == 1 { die_help("cin needs a variable to read into", "write cin >> name;"); }
        read_into_object(is_f);
        count += 1;
    }
    if count == 0 { die_help(">> expected after cin", "write cin >> name;"); }
    if !tok_is(";") {
        if err_line > prev_tok_line && prev_tok_line > 0 { missing_semicolon(1); return; }
        die("expected ';' or '>>' here (is a '>>' missing between two variables?)");
    }
    expect(";");
}

i64 dim_nd;                  // dimensions found by parse_dims
i64 dim_s1;
i64 dim_s2;

// "[N]", "[N][M]", "[N][M][K]" or "[]": the token is the first "["; returns the
// number of elements in all (-1 for an empty "[]" that a string will size)
i64 parse_dims() {
    i64 dims[3];
    i64 nd = 0;
    i64 pd_total = 1;
    while tok_is("[") {
        if nd >= 3 { die("an array has at most 3 dimensions"); }
        next();
        if tok_is("]") {
            if nd > 0 { die("only the first dimension can be empty"); }
            next();
            dims[0] = 0 - 1;
            pd_total = 0 - 1;
            nd = 1;
        } else {
            i64 dsz = const_int_expr("an array size (a number) was expected");
            if dsz <= 0 { die_help("bad array size", "the size must be a number (or a #define of a number) greater than 0"); }
            dims[nd] = dsz;
            if pd_total >= 0 { pd_total = pd_total * dsz; }
            nd += 1;
            expect("]");
        }
    }
    dim_nd = nd;
    dim_s1 = 0;
    dim_s2 = 0;
    if nd == 2 { dim_s1 = dims[1]; }
    if nd == 3 {
        dim_s1 = dims[1] * dims[2];
        dim_s2 = dims[2];
    }
    return pd_total;
}

// 8 bytes of the string token starting at byte k (0 beyond its end)
i64 str_chunk(i64 k) {
    i64 chunk = 0;
    i64 b = 7;
    while b >= 0 {
        chunk = chunk * 256;
        if k + b < tok_str_len { chunk = chunk + tok_str[k + b]; }
        b -= 1;
    }
    return chunk;
}

// enum class Name { A = 0, B, C = 10 };   (numbers go on from the last one)
void parse_enum() {
    next();                              // "enum"
    expect("class");
    if tok_kind != T_IDENT { die("an enum name was expected"); }
    i64 en = find_enum(tok_text);
    if en < 0 {
        if ecount >= 64 { die("too many enums"); }
        en = ecount;
        str_copy(ename + en * 64, tok_text, 64);
        ecount += 1;
    }
    i64 register_members = 0;
    if pass_no == 1 { register_members = 1; }
    next();
    expect("{");
    i64 next_val = 0;
    while !tok_is("}") {
        if tok_kind != T_IDENT { die_help("an enum member name was expected", "write the names of the members: enum class Color { Red, Green }"); }
        i64 mi = emcount;
        if register_members == 1 {
            if emcount >= 8192 * tbl_mult { die("too many enum members"); }
            str_copy(emname + mi * 64, tok_text, 64);
            emenum[mi] = en;
        }
        next();
        if tok_is("=") {
            next();
            i64 neg = 0;
            if tok_is("-") {
                neg = 1;
                next();
            }
            if tok_kind != T_NUM { die("an enum value (a number) was expected"); }
            next_val = tok_num;
            if neg == 1 { next_val = 0 - next_val; }
            next();
        }
        if register_members == 1 {
            emval[mi] = next_val;
            emcount += 1;
        }
        next_val += 1;
        if tok_is(",") {
            next();
        } else {
            break;
        }
    }
    expect("}");
    accept(";");
}

// using enum Name;   |   using ...; (other forms are skipped)
// using A, B, C;  is  using A; using B; using C;  (docs/syntax-design.md 112). The text of the statement is read as it is written; if there is a
// comma in it, the current token (using) up to the ; is replaced by the separate statements.
char^ ul_out;
bool using_list() {
    i64 k = 0;
    i64 parts = 0;
    i64 depth = 0;
    char part[100];
    i64 pn = 0;
    ul_out[0] = 0;
    bool comma = false;
    while true {
        i64 c = lc(k);
        if c == 0 || k > 300 { return false; }
        if c == '(' || c == '<' { depth += 1; }
        if c == ')' || c == '>' { depth -= 1; }
        if c == ';' || (c == ',' && depth == 0) {
            if c == ',' { comma = true; }
            while pn > 0 && is_space(part[pn - 1]) { pn -= 1; }
            part[pn] = 0;
            if pn > 0 {
                append_text(ul_out, "using ");
                append_text(ul_out, @part);
                append_text(ul_out, "; ");
                parts += 1;
            }
            pn = 0;
            if c == ';' { break; }
        } else {
            if !(pn == 0 && is_space(c)) {
                if pn >= 90 { return false; }
                part[pn] = c;
                pn += 1;
            }
        }
        k += 1;
    }
    if !comma || parts < 2 { return false; }
    if str_len(ul_out) > 380 { die("this using list is too long"); }
    while !tok_is(";") {
        if tok_kind == T_EOF { die("a ; was expected at the end of using"); }
        next();
    }
    push_macro(ul_out);
    next();
    return true;
}

void parse_using() {
    if using_list() { return; }
    using_line = err_line;
    next();                              // "using"
    if tok_is("gfx") {
        if cur_in_func == 1 { die("using gfx must be written outside functions"); }
        using_gfx();
        return;
    }
    if tok_is("math") {
        if cur_in_func == 1 { die("using math must be written outside functions"); }
        using_math();
        return;
    }
    if tok_is("enum") {
        next();
        i64 en = find_enum(tok_text);
        i64 dden = dv_find_enum(tok_text);
        if dden >= 0 {
            dv_set_using(dden, cur_in_func);        // a data enum: its members can be named without Name::
            next();
            expect(";");
            return;
        }
        if en < 0 { die_name("unknown enum", tok_text); }
        if cur_in_func == 1 {
            ue_l[en] = 1;
        } else {
            ue_g[en] = 1;
        }
        next();
        expect(";");
        return;
    }
    // using std / using std::fs / using Struct
    i64 us_s = -1;
    if tok_is("cpu") {
        // using cpu::thread / cpu::mutex, or using cpu : both
        next();
        if tok_is("::") {
            next();
            if tok_is("thread") { us_s = find_struct("Thread"); }
            else if tok_is("mutex") { us_s = find_struct("Mutex"); }
            else { die_name("unknown cpu module", tok_text); }
            next();
        } else {
            i64 uc = find_struct("Thread");
            i64 ud = find_struct("Mutex");
            if cur_in_func == 1 {
                if uc >= 0 { us_l[uc] = 1; }
                if ud >= 0 { us_l[ud] = 1; }
            } else {
                if uc >= 0 { us_g[uc] = 1; }
                if ud >= 0 { us_g[ud] = 1; }
            }
        }
    } else if tok_is("std") || tok_is("stdlib") {
        if tok_is("std") && using_warned == 0 {
            using_warned = 1;
            warn("the library 'std' is now called 'stdlib': write using stdlib", "deprecated");
        }
        next();
        if tok_is("::") {
            // using std::fs / mem / str / sys / math : the struct of that module
            next();
            if tok_is("fs") { us_s = find_struct("File"); }
            else if tok_is("mem") { us_s = find_struct("Mem"); }
            else if tok_is("str") { us_s = find_struct("Str"); }
            else if tok_is("sys") { us_s = find_struct("Sys"); }
            else if tok_is("math") { us_s = find_struct("Math"); }
            else if tok_is("cpu") { us_s = find_struct("Cpu"); }
            else if tok_kind == T_IDENT {
                // using stdlib::alloc;  one function of the library opens alone
                char u1full[256];
                if us1_n >= 63 { die("too many single functions in use"); }
                str_copy(us1_name + us1_n * 64, tok_text, 64);
                us1_loc[us1_n] = cur_in_func;
                us1_n += 1;
                if pass_no >= 2 && !us1_resolve(tok_text, @u1full) { die_name("unknown std module or function", tok_text); }
            }
            else { die_name("unknown std module", tok_text); }
            next();
        } else {
            // using std : every module
            if cur_in_func == 0 { using_std_seen = 1; }
            i64 um = 0;
            while um < scount {
                char^ mn = sname + um * 64;
                if str_eq(mn, "Sys") || str_eq(mn, "Mem") || str_eq(mn, "Str") || str_eq(mn, "Math") || str_eq(mn, "File") {
                    if cur_in_func == 1 {
                        us_l[um] = 1;
                    } else {
                        us_g[um] = 1;
                    }
                }
                um += 1;
            }
        }
    } else if tok_kind == T_IDENT && mod_is_namespace(tok_text) && find_struct(tok_text) >= 0 {
        // using Fs;  (the modules of Fs are open, and the names of its own functions are bare)   using Fs::fs;   using Fs::fs.read;
        char ns[64];
        str_copy(@ns, tok_text, 64);
        next();
        if tok_is("::") {
            next();
            if tok_kind != T_IDENT { die_help("a module name was expected after ::", "write for example  using Fs::fs;  or  using Fs::fs.read;"); }
            i64 mrow = mod_find(@ns, tok_text);
            if mrow < 0 { die_name("this namespace has no such module", tok_text); }
            next();
            if tok_is(".") {
                next();
                if tok_kind != T_IDENT { die_help("a function name was expected after the dot", "write for example  using Fs::fs.read;"); }
                if uf_n >= 63 { die("too many single functions in use"); }
                uf_st[uf_n] = mrow;
                uf_loc[uf_n] = cur_in_func;
                str_copy(uf_name + uf_n * 64, tok_text, 64);
                uf_n += 1;
                next();
            } else if cur_in_func == 1 {
                um_l[mrow] = 1;
            } else {
                um_g[mrow] = 1;
            }
        } else {
            // the namespace alone: every module of it, and (as before) the struct of the same name
            i64 mi = 0;
            while mi < mod_count() {
                if str_eq(mod_row(mi, 0), @ns) {
                    if cur_in_func == 1 { um_l[mi] = 1; } else { um_g[mi] = 1; }
                }
                mi += 1;
            }
            us_s = find_struct(@ns);
        }
    } else if tok_kind == T_IDENT {
        us_s = find_struct(tok_text);
        if us_s < 0 && tok_text[0] >= 'a' && tok_text[0] <= 'z' {
            // using net;  the name of a module: the struct with the same name and a capital letter (Net)
            char capn[64];
            str_copy(@capn, tok_text, 64);
            capn[0] = capn[0] - 32;
            us_s = find_struct(@capn);
        }
        if us_s < 0 && pass_no >= 2 { die_name("unknown struct", tok_text); }
        next();
    }
    if us_s >= 0 {
        if cur_in_func == 1 {
            us_l[us_s] = 1;
        } else {
            us_g[us_s] = 1;
        }
    }
    expect(";");
}

// ---- a constant whole number expression: numbers, ( ), unary - and ~, * / % + - << >> & xor | (the array sizes: `int a[N * 2 + 1];`)
i64 ci_primary(char^ what) {
    if tok_is("(") {
        next();
        i64 v = ci_level(0, what);
        expect(")");
        return v;
    }
    if tok_is("-") {
        next();
        return 0 - ci_primary(what);
    }
    if tok_is("~") {
        next();
        return ~ci_primary(what);
    }
    if tok_kind != T_NUM || tok_float == 1 { die(what); }
    i64 n = tok_num;
    next();
    return n;
}

// level 0: |   1: xor   2: &   3: << >>   4: + -   5: * / %
i64 ci_level(i64 lvl, char^ what) {
    if lvl > 5 { return ci_primary(what); }
    i64 v = ci_level(lvl + 1, what);
    while true {
        if lvl == 0 && tok_is("|") { next(); v = v | ci_level(1, what); }
        else if lvl == 1 && tok_is("xor") { next(); v = v xor ci_level(2, what); }
        else if lvl == 2 && tok_is("&") { next(); v = v & ci_level(3, what); }
        else if lvl == 3 && tok_is("<<") { next(); i64 sh = ci_level(4, what); if sh < 0 || sh > 62 { die_help("a shift is 0 .. 63 places", "write a number from 0 to 63 after << or >>"); } v = v << sh; }
        else if lvl == 3 && tok_is(">>") { next(); i64 sh2 = ci_level(4, what); if sh2 < 0 || sh2 > 62 { die_help("a shift is 0 .. 63 places", "write a number from 0 to 63 after << or >>"); } v = v >> sh2; }
        else if lvl == 4 && tok_is("+") { next(); v = v + ci_level(5, what); }
        else if lvl == 4 && tok_is("-") { next(); v = v - ci_level(5, what); }
        else if lvl == 5 && tok_is("*") { next(); v = v * ci_level(6, what); }
        else if lvl == 5 && tok_is("/") {
            next();
            i64 dv = ci_level(6, what);
            if dv == 0 { die_help("division by zero in a constant", "the right side of / or % is 0"); }
            v = v / dv;
        } else if lvl == 5 && tok_is("%") {
            next();
            i64 dm = ci_level(6, what);
            if dm == 0 { die_help("division by zero in a constant", "the right side of / or % is 0"); }
            v = v % dm;
        } else { break; }
    }
    return v;
}

i64 const_int_expr(char^ what) {
    return ci_level(0, what);
}

// the value of a case label or global initializer: a number, 'c', -n, an enum
// member (Enum::Member or a bare member after using enum); leaves the type in ex_ty
i64 parse_const() {
    i64 neg = 0;
    if tok_is("-") {
        neg = 1;
        next();
    }
    i64 v = 0;
    ex_ty = 0;
    cf_flag = 0;
    if tok_kind == T_NUM && tok_float == 1 {
        cf_flag = 1;                     // a float constant: the caller stores it
        cf_mant = tok_mant;
        cf_exp = tok_exp;
        cf_neg = neg;
        ex_ty = 92;
        next();
        return 0;
    }
    if tok_kind == T_NUM {
        v = tok_num;
        ex_ty = 96;
        if tok_char == 0 && tok_num >= 0 && tok_num <= 1 { ex_ty = 2; }
        next();
    } else if tok_is("true") {
        v = 1;
        ex_ty = 1;
        next();
    } else if tok_is("false") {
        ex_ty = 1;
        next();
    } else if tok_is("null") {
        next();
    } else if tok_kind == T_IDENT {
        i64 en = find_enum(tok_text);
        char cn[256];
        str_copy(@cn, tok_text, 256);
        next();
        if en >= 0 && tok_is("::") {
            next();
            if !find_member(en, tok_text) { die_name("not a member of the enum", tok_text); }
            v = found_val;
            ex_ty = 3 + en;
            next();
        } else if find_using_member(@cn) {
            v = found_val;
        } else {
            die_help("a constant was expected", "write a number, a character or an enum member here");
        }
    } else {
        die_help("a constant was expected", "write a number, a character or an enum member here");
    }
    if neg == 1 { v = 0 - v; }
    return v;
}

// switch e { 1, 2: stmt;  Kind::A: { ... }  _: stmt; }
// a switch on a data enum (a struct with a tag, see gen_data_enum): the cases are  Name::Member  or
// Name::Member(a, b)  which also makes a and b (copies of the members' values) for the case
void parse_switch_data(i64 sw_off, i64 sd, i64 sv_line, i64 sv_col, i64 sv_base, i64 sv_ls) {
    i64 d = dv_find(sname + sd * 64);
    i64 covered[64];
    i64 ci = 0;
    while ci < 64 {
        covered[ci] = 0;
        ci += 1;
    }
    i64 lend = new_label();
    i64 ldef = 0;
    expect("{");
    while !tok_is("}") {
        if tok_kind == T_EOF { die_help("} expected", "a '{' was opened and is not closed; check the braces above this place"); }
        i64 lbody = new_label();
        i64 lnext = new_label();
        i64 mark = lcount;
        i64 saved_base = scope_base;
        i64 bind_gv = 0 - 1;
        char bind_name[512];             // up to 8 names of 64
        i64 bind_n = 0;
        if tok_is("_") {
            next();
            expect(":");
            ldef = new_label();
            jump(lnext);
            place_label(ldef);
        } else {
            i64 labels = 0;
            while true {
                i64 gv = 0 - 1;
                if tok_kind == T_IDENT && dv_using(d) && dv_variant(d, tok_text) >= 0 && !dv_label_ok(d, tok_text) {
                    gv = dv_variant(d, tok_text);               // after  using enum Name;  the member alone
                    next();
                } else {
                    if tok_kind != T_IDENT || !dv_label_ok(d, tok_text) {
                        die_name("a case of this switch is written Enum::Member; the enum is", dv_name_of(d));
                    }
                    next();
                    expect("::");
                    if tok_kind != T_IDENT { die_help("a member name was expected", "write the name of a field or a method after the dot"); }
                    gv = dv_variant(d, tok_text);
                    if gv < 0 { die_name("not a member of the enum", tok_text); }
                    next();
                }
                i64 vi = gv - dv_first_of(d);
                covered[vi] = 1;
                ins_mem("ldr", "x0", "x29", sw_off);
                emit_line("ldr x0, [x0, #0]");
                ins_n("mov x1, ", vi);
                emit_line("cmp x0, x1");
                jump_if("eq", lbody);
                labels += 1;
                if tok_is("(") {
                    next();
                    bind_gv = gv;
                    if !tok_is(")") {
                        while true {
                            if tok_kind != T_IDENT { die("a name was expected (or _ to ignore a value)"); }
                            if bind_n >= 8 { die("a case can name at most 8 values"); }
                            str_copy(@bind_name + bind_n * 64, tok_text, 64);
                            bind_n += 1;
                            next();
                            if tok_is(",") {
                                next();
                            } else {
                                break;
                            }
                        }
                    }
                    expect(")");
                    if bind_n != dv_nparam_of(gv) && pass_no >= 2 {
                        die_name("this member has a different number of values", dv_vname(gv));
                    }
                }
                if tok_is(",") {
                    if bind_gv >= 0 { die("a case that names values must stand alone"); }
                    next();
                } else {
                    break;
                }
            }
            expect(":");
            jump(lnext);
            place_label(lbody);
            if bind_gv >= 0 {
                // the values: new variables, copies of the members (a String or array is only borrowed)
                scope_base = lcount;
                i64 k = 0;
                while k < bind_n {
                    if !str_eq(@bind_name + k * 64, "_") && pass_no >= 1 {
                        i64 fi = 0 - 1;
                        i64 fk = sfirst[sd];
                        char^ want = dv_pfield(bind_gv, k);
                        while fk < sfirst[sd] + snf[sd] {
                            if str_eq(fldname + fk * 64, want) { fi = fk; }
                            fk += 1;
                        }
                        if fi < 0 {
                            if pass_no >= 2 { die("internal: a member of a data enum has no field"); }
                        } else {
                            ins_mem("ldr", "x0", "x29", sw_off);
                            if fldoff[fi] != 0 { ins_n("add x0, x0, #", fldoff[fi]); }
                            if flddyn[fi] != 0 {
                                emit_line("ldr x0, [x0, #0]");
                                ty_tid = 99;
                                ty_dyn = flddyn[fi];
                                add_local(@bind_name + k * 64, 3, 8, 8, 0);
                                ins_mem("str", "x0", "x29", loff[lcount - 1]);
                            } else if fldcode[fi] >= 16 && fldptr[fi] == 0 {
                                if struct_has_free(fldcode[fi] - 16) {
                                    // a value that frees itself is only looked at: the name is a pointer to it (used like the struct)
                                    ty_tid = 0;
                                    add_local(@bind_name + k * 64, 0, 8, 8, fldcode[fi]);
                                    lalias[lcount - 1] = 1;
                                    ins_mem("str", "x0", "x29", loff[lcount - 1]);
                                } else {
                                    ty_tid = fldtid[fi];
                                    add_local(@bind_name + k * 64, 0, fldcode[fi], ssize[fldcode[fi] - 16], 0);
                                    ins_n("add x3, x29, #", loff[lcount - 1]);
                                    ins_n("mov x2, ", ssize[fldcode[fi] - 16]);
                                    emit_copy_call(fldcode[fi] - 16);
                                }
                            } else {
                                load_through(fldcode[fi]);
                                ty_tid = fldtid[fi];
                                i64 lcode = fldcode[fi];
                                if fldptr[fi] != 0 { lcode = 8; }
                                add_local(@bind_name + k * 64, 0, lcode, 8, fldptr[fi]);
                                ins_mem("str", "x0", "x29", loff[lcount - 1]);
                            }
                        }
                    }
                    k += 1;
                }
            }
        }
        i64 sv_ok = own_ok;
        if !tok_is("{") { own_ok = 0; }
        parse_statement();
        own_ok = sv_ok;
        lcount = mark;
        scope_base = saved_base;
        jump(lend);
        place_label(lnext);
    }
    expect("}");
    if ldef != 0 { jump(ldef); }
    place_label(lend);
    if ldef == 0 && pass_no >= 2 {
        char wmsg[600];
        wmsg[0] = 0;
        i64 missing = 0;
        i64 mm = 0;
        while mm < dv_nvar_of(d) {
            if covered[mm] == 0 {
                if missing > 0 { append_text(@wmsg, ", "); }
                append_text(@wmsg, "'");
                append_text(@wmsg, dv_vname(dv_first_of(d) + mm));
                append_text(@wmsg, "'");
                missing += 1;
            }
            mm += 1;
        }
        if missing > 0 {
            char wfull[700];
            str_copy(@wfull, "enumeration value(s) ", 700);
            append_text(@wfull, @wmsg);
            append_text(@wfull, " not handled in switch");
            err_line = sv_line;
            err_col = sv_col;
            err_base = sv_base;
            err_ls = sv_ls;
            warn(@wfull, "switch");
        }
    }
}

void parse_switch() {
    i64 sv_line = err_line;              // where the switch is, for a warning
    i64 sv_col = err_col;
    i64 sv_base = err_base;
    i64 sv_ls = err_ls;
    next();                              // "switch"
    parse_expr();
    i64 sw_ty = ex_ty;
    i64 covered[8192];
    i64 ci_ = 0;
    while ci_ < 8192 {
        covered[ci_] = 0;
        ci_ += 1;
    }
    ty_tid = 0;
    add_local("..switch", 0, 8, 8, 0);
    i64 sw_off = loff[lcount - 1];
    ins_mem("str", "x0", "x29", sw_off);
    if sw_ty >= 100 && dv_find(sname + (sw_ty - 100) * 64) >= 0 {
        parse_switch_data(sw_off, sw_ty - 100, sv_line, sv_col, sv_base, sv_ls);
        return;
    }
    i64 lend = new_label();
    i64 ldef = 0;
    expect("{");
    while !tok_is("}") {
        if tok_kind == T_EOF { die_help("} expected", "a '{' was opened and is not closed; check the braces above this place"); }
        i64 lbody = new_label();
        i64 lnext = new_label();
        if tok_is("_") {
            next();
            expect(":");
            ldef = new_label();
            jump(lnext);
            place_label(ldef);
        } else {
            while true {
                i64 cv = parse_const();
                if sw_ty >= 3 && sw_ty < 90 {
                    i64 mk = 0;
                    while mk < emcount {
                        if emenum[mk] == sw_ty - 3 && emval[mk] == cv { covered[mk] = 1; }
                        mk += 1;
                    }
                }
                ins_mem("ldr", "x0", "x29", sw_off);
                ins_n("mov x1, ", cv);
                emit_line("cmp x0, x1");
                jump_if("eq", lbody);
                if tok_is(",") {
                    next();
                } else {
                    break;
                }
            }
            expect(":");
            jump(lnext);
            place_label(lbody);
        }
        i64 sv_ok = own_ok;
        if !tok_is("{") { own_ok = 0; }  // a case body without braces: it may not run, nothing declared there owns memory
        parse_statement();
        own_ok = sv_ok;
        jump(lend);
        place_label(lnext);
    }
    expect("}");
    if ldef != 0 { jump(ldef); }
    place_label(lend);
    if sw_ty >= 3 && sw_ty < 90 && ldef == 0 && pass_no >= 2 {
        // an enum switch without `_` must name every member
        char wmsg[600];
        wmsg[0] = 0;
        i64 missing = 0;
        i64 mm = 0;
        while mm < emcount {
            if emenum[mm] == sw_ty - 3 && covered[mm] == 0 {
                if missing > 0 { append_text(@wmsg, ", "); }
                append_text(@wmsg, "'");
                append_text(@wmsg, emname + mm * 64);
                append_text(@wmsg, "'");
                missing += 1;
            }
            mm += 1;
        }
        if missing > 0 {
            char wfull[700];
            str_copy(@wfull, "enumeration value(s) ", 700);
            append_text(@wfull, @wmsg);
            append_text(@wfull, " not handled in switch");
            err_line = sv_line;
            err_col = sv_col;
            err_base = sv_base;
            err_ls = sv_ls;
            warn(@wfull, "switch");
        }
    }
}

// does struct s have an init(self) method?
// does struct s have a method free(self)? Then a local variable of it is freed by the compiler at the end of its block
bool struct_has_free(i64 s) {
    char nm[128];
    str_copy(@nm, sname + s * 64, 64);
    append_text(@nm, "__free");
    return find_func(@nm) >= 0;
}

// the struct at frame offset off (a parameter copy) is an owner of kind 4 if it frees itself
void struct_owner_at(i64 off, i64 s) {
    if own_ok == 1 && struct_has_free(s) { own_add(off, 4, s); }
}

// the struct variable just declared (the last local) is an owner of kind 4
void struct_owner(i64 s) {
    if own_ok == 1 && struct_has_free(s) {
        own_add(loff[lcount - 1], 4, s);
    }
}

// does a local variable of this struct have to start as zeros? A struct that frees itself, and a struct with a String or a dynamic array in it
// (assigning to such a field frees the old value, so the old value must be null, not what the stack held before)
bool struct_needs_zero(i64 s) {
    if struct_has_free(s) { return true; }
    i64 f = sfirst[s];
    i64 last = sfirst[s] + snf[s];
    while f < last {
        if flddyn[f] != 0 { return true; }
        if fldcode[f] >= 16 && fldcode[f] < 400 && fldptr[f] == 0 && fldcode[f] - 16 != s {
            if struct_needs_zero(fldcode[f] - 16) { return true; }
        }
        f += 1;
    }
    return false;
}

bool struct_has_init(i64 s) {
    char hn[64];
    str_copy(@hn, sname + s * 64, 64);
    str_copy(@hn + str_len(@hn), "__init", 8);
    if find_func(@hn) >= 0 {
        note_call(@hn);                  // an init() runs where a variable of this struct is made
        return true;
    }
    return false;
}

// run init() on the struct whose address is in x0
void emit_init_call(i64 s) {
    emit_str("bl ");
    emit_str(sname + s * 64);
    emit_line("__init");
}

// run init() on each element of the local struct array at frame offset off
void emit_init_array(i64 s, i64 off, i64 count) {
    ty_tid = 0;
    add_local("..i", 0, 8, 8, 0);
    i64 c_off = loff[lcount - 1];
    i64 lk = new_label();
    i64 le = new_label();
    emit_line("mov x0, 0");
    ins_mem("str", "x0", "x29", c_off);
    place_label(lk);
    ins_mem("ldr", "x0", "x29", c_off);
    ins_n("cmp x0, ", count);
    jump_if("ge", le);
    ins_n("mov x1, ", ssize[s]);
    emit_line("mul x0, x0, x1");
    ins_n("add x1, x29, #", off);
    emit_line("add x0, x0, x1");
    emit_init_call(s);
    ins_mem("ldr", "x0", "x29", c_off);
    emit_line("add x0, x0, #1");
    ins_mem("str", "x0", "x29", c_off);
    jump(lk);
    place_label(le);
}

// leaving n open try blocks early (return / break / continue)
void leave_tries(i64 n) {
    while n > 0 {
        emit_line("bl j2k_try_leave");
        n -= 1;
    }
}

// the registers that a function keeps for its caller (x19 .. x25, d8 .. d15) are written to / read from 15 words of the frame at
// `at`: a throw leaves the functions in between without giving their registers back, so the function that catches puts them as they
// were when the try began (the variables of this function are in the frame: a function with a try has no variables in registers)
void try_regs(char^ op, i64 at) {
    char rn[8];
    i64 k = 0;
    while k < 7 {
        rn[0] = 'x';
        rn[1] = '1';
        rn[2] = '9' + k;
        rn[3] = 0;
        if 19 + k >= 20 {
            rn[1] = '2';
            rn[2] = '0' + (19 + k - 20);
        }
        ins_mem(op, @rn, "x29", at + k * 8);
        k += 1;
    }
    k = 0;
    while k < 8 {
        rn[0] = 'd';
        if 8 + k < 10 {
            rn[1] = '8' + k;
            rn[2] = 0;
        } else {
            rn[1] = '1';
            rn[2] = '0' + (8 + k - 10);
            rn[3] = 0;
        }
        ins_mem(op, @rn, "x29", at + 56 + k * 8);
        k += 1;
    }
}

// try { ... } catch (e) { ... }     e is the text that was thrown (a char^)
void parse_try() {
    need_std("try / catch");
    used_try = 1;
    next();                              // "try"
    i64 lcatch = new_label();
    i64 lend = new_label();
    i64 snap = frame_bytes;
    hint_add(snap, 120, 0);
    frame_bytes += 120;
    try_regs("str", snap);
    emit_line("bl j2k_try_enter");       // returns 0 now, and 1 again after a throw
    emit_line("cmp x0, 0");
    jump_if("ne", lcatch);
    try_depth += 1;
    parse_block();
    try_depth -= 1;
    emit_line("bl j2k_try_leave");
    jump(lend);
    place_label(lcatch);
    try_regs("ldr", snap);
    if !tok_is("catch") { die_help("catch expected after the try block", "write catch (e) { ... } right after the block of try"); }
    next();
    expect("(");
    if tok_kind != T_IDENT { die("a name for the thrown text was expected"); }
    i64 catch_mark = lcount;
    char c_name[256];
    str_copy(@c_name, tok_text, 256);
    next();
    expect(")");
    ty_tid = 0;
    add_local(@c_name, 0, 8, 8, 2);
    ins_mem("ldr", "x0", "x27", 0);
    ins_mem("str", "x0", "x29", loff[lcount - 1]);
    parse_block();
    lcount = catch_mark;
    place_label(lend);
}

// throw "text";   (the nearest catch gets the text; nothing to catch = the program stops)
void parse_throw() {
    need_std("throw");
    used_try = 1;
    fn_returns = 1;
    next();                              // "throw"
    parse_expr();
    if ex_w != 9 && pass_no >= 2 { die_help("throw needs text (a string or a char array)", "write throw \"what went wrong\";"); }
    expect(";");
    emit_line("bl j2k_throw");
}

// a local declaration:  TYPE name;  TYPE name = e;  TYPE name[N];
// a struct without fields only groups functions: a variable of it does nothing
i64^ nofree_warned;                // 1 when the struct was already named in the warning "holds memory and has no free"

// a variable of a struct that holds a String or an array in a field and has no free(self): what it holds is not freed by itself
// (LANGUAGE.md, "Values that free themselves"): easy to forget, so it is said once for each struct
void warn_owns_memory(i64 s) {
    if pass_no != 3 || s < 0 || s >= 2048 || nofree_warned[s] == 1 || snf[s] == 0 { return; }
    if struct_has_free(s) || !struct_needs_zero(s) { return; }
    char^ hn = sname + s * 64;                 // Channel<T> and Chan<T> (tasks library) are handles: a copy shares the queue, release() frees it by hand
    if hn[0] == 'C' && hn[1] == 'h' && hn[2] == 'a' && hn[3] == 'n' && (hn[4] == '_' || (hn[4] == 'n' && hn[5] == 'e' && hn[6] == 'l' && hn[7] == '_')) { return; }
    nofree_warned[s] = 1;
    char nmsg[300];
    str_copy(@nmsg, "'", 300);
    append_text(@nmsg, sname + s * 64);
    append_text(@nmsg, "' holds a String or an array but has no free(self): a variable of it does not free what it holds (add  void free(self) { ... }, see LANGUAGE.md, 'Values that free themselves')");
    warn(@nmsg, "struct-no-free");
}

void warn_static_only(i64 s) {
    if snf[s] == 0 && pass_no >= 2 {
        char smsg[200];
        str_copy(@smsg, "'", 200);
        append_text(@smsg, sname + s * 64);
        append_text(@smsg, "' is a static-only struct, instantiating it has no effect");
        warn(@smsg, "static-struct");
    }
}

// the variables from index `from` up that were declared and never used
void warn_unused(i64 from) {
    i64 i = from;
    while i < lcount {
        if lwarn[i] == 1 && lused[i] == 0 {
            i64 sl = err_line;
            i64 sc = err_col;
            i64 sb = err_base;
            i64 ss = err_ls;
            err_line = lw_line[i];
            err_col = lw_col[i];
            err_base = lw_base[i];
            err_ls = lw_ls[i];
            char um[200];
            str_copy(@um, "'", 200);
            append_text(@um, lname + i * 64);
            append_text(@um, "' is declared but never used");
            warn(@um, "unused");
            err_line = sl;
            err_col = sc;
            err_base = sb;
            err_ls = ss;
        }
        i += 1;
    }
}

void parse_local_decl() {
    if decl_commas() { return; }              // int a = 1, b = 2;  is read as  int a = 1; int b = 2;
    track_unused = 1;
    parse_local_decl_core();
    track_unused = 0;
}

void parse_local_decl_core() {
    char first_word[256];
    str_copy(@first_word, tok_text, 256);
    i64 reg_pr = 0;
    if tok_is("reg") && find_struct("reg") < 0 && lc_after_space() == '<' {
        // reg<int x19> c = 0;  the variable lives in that register (x18, x19 .. x25) for its whole life
        next();
        expect("<");
        parse_type();
        if tok_kind != T_IDENT { die("a register (x18, x19 .. x25) was expected after the type in reg< >"); }
        reg_pr = nk_xnum(tok_text);
        if reg_pr != 18 && !(reg_pr >= 19 && reg_pr <= 25) { die_name("a variable can be pinned to x18 or x19 .. x25 only (the other registers are used by the code of every expression)", tok_text); }
        next();
        expect(">");
    } else {
        parse_type();
    }
    if tok_is("::") && ty_ptr == 0 {         // Struct::function(...);
        str_copy(id_name, @first_word, 256);
        gen_scope();
        expect(";");
        return;
    }
    if ty_void == 1 && ty_ptr == 0 { die_help("a variable cannot be void", "void is only for functions that give no value; use int, double, ... for a variable"); }
    i64 d_elem = ty_elem;
    i64 d_width = ty_width;
    i64 d_ptr = ty_ptr;
    i64 d_tid = ty_tid;
    i64 d_dyn = ty_dyn;
    if tok_kind != T_IDENT { die_help("a variable name was expected", "after the type comes a name made of letters, digits and _ (not starting with a digit), for example: int i = 0;  or in a for: for int i = 0; i < 12; i += 1 { }"); }
    char d_name[256];
    str_copy(@d_name, tok_text, 256);
    decl_line = err_line;                // where a warning about the unused variable will point
    decl_col = err_col;
    decl_base = err_base;
    decl_ls = err_ls;
    check_local_name(@d_name);
    next();
    i64 d_pin = 0;
    if reg_pr > 0 {
        if tok_is("[") || d_dyn != 0 || (d_width >= 16 && d_ptr == 0) || d_tid == 91 { die("only a whole number, a pointer, a bool, a char or an enum can be pinned to a register"); }
        d_pin = reg_pr;
        pin_used = 1;
        next_pin = 0;
    }
    if tok_is("@") {
        // int n @ x19 = 0;  the variable lives in that register (x18, x19 .. x25) for its whole life
        next();
        if tok_kind != T_IDENT { die("a register (x18, x19 .. x25) was expected after @"); }
        i64 pr = nk_xnum(tok_text);
        if pr != 18 && !(pr >= 19 && pr <= 25) { die_name("a variable can be pinned to x18 or x19 .. x25 only (the other registers are used by the code of every expression)", tok_text); }
        if tok_is("[") || d_dyn != 0 || (d_width >= 16 && d_ptr == 0) || d_tid == 91 { die("only a whole number, a pointer, a bool, a char or an enum can be pinned to a register"); }
        d_pin = pr;
        pin_used = 1;
        next();
        next_pin = 0;
    }
    if tok_is("[") {
        if d_pin > 0 { die("an array cannot be pinned to a register"); }
        i64 d_count = parse_dims();
        i64 d_nd = dim_nd;
        i64 d_s1 = dim_s1;
        i64 d_s2 = dim_s2;
        i64 d_str = 0;
        i64 d_list = 0;
        if tok_is("=") {
            next();
            if tok_is("{") {
                // double a[3] = {1.0, 2.0, 3.0};   (a[] takes its size from the number of values)
                if d_nd != 1 { die("only a one-dimensional array can start from a list of values"); }
                if d_elem >= 16 && d_ptr == 0 { die("an array of structs cannot start from a list of values yet"); }
                d_list = count_values_from(0);                  // the current token is the {: its characters are already read
                if d_list < 0 { die_help("a } was expected", "a '{' was opened and is not closed; check the braces above this place"); }
                if d_count < 0 { d_count = d_list; }
                if d_list > d_count { die_help("more values than the array can hold", "make the array bigger or give fewer values"); }
            } else {
            if tok_kind != T_STR { die("a string was expected"); }
            if size_of(d_elem) != 1 { die_help("only a char array can start from a string", "write char name[N] = \"text\"; for other arrays give a list {{a, b, c}}"); }
            if d_nd != 1 { die("only a one-dimensional array can start from a string"); }
            d_str = 1;
            if d_count < 0 { d_count = tok_str_len + 1; }
            if tok_str_len + 1 > d_count { die_help("the string does not fit in the array", "make the char array bigger: the text and its end mark (0) must fit"); }
            }
        } else {
            if d_count < 0 { die_help("an array size (a number) was expected", "write the number of elements between [ ]: int a[10]"); }
            expect(";");
        }
        ty_tid = d_tid;
        add_local(@d_name, 1, d_elem, d_count * size_of(d_elem), d_ptr);
        lnd[lcount - 1] = d_nd;
        lst1[lcount - 1] = d_s1;
        lst2[lcount - 1] = d_s2;
        if d_list > 0 || (d_list == 0 && tok_is("{")) {
            i64 l_off = loff[lcount - 1];
            i64 l_es = size_of(d_elem);
            i64 l_tid = d_tid;
            if d_ptr != 0 { l_tid = 0; }
            next();                      // the {
            i64 l_i = 0;
            while !tok_is("}") {
                if l_i >= d_count { die_help("more values than the array can hold", "make the array bigger or give fewer values"); }
                parse_expr();
                check_assign(l_tid);
                emit_line("mov x1, x0");
                ins_n("add x3, x29, #", l_off + l_i * l_es);
                store_through(d_elem);
                l_i += 1;
                if tok_is(",") { next(); } else { break; }
            }
            if !tok_is("}") { die("} expected at the end of the list of values"); }
            next();
            // the values that are not given are zero
            if l_i < d_count {
                if d_count - l_i > 64 { die("give all the values of a big array, or none (the rest would not be zeroed)"); }
                emit_line("mov x1, 0");
                while l_i < d_count {
                    ins_n("add x3, x29, #", l_off + l_i * l_es);
                    store_through(d_elem);
                    l_i += 1;
                }
            }
            expect(";");
        }
        if d_elem >= 16 && d_str == 0 && d_list == 0 && d_ptr == 0 && struct_needs_zero(d_elem - 16) {
            // elements that free themselves start empty (zeros), so that free(self) and an assignment are always safe
            i64 z_words = d_count * ssize[d_elem - 16] / 8;
            i64 z_lab = new_label();
            ins_n("add x2, x29, #", loff[lcount - 1]);
            ins_n("mov x3, ", z_words);
            emit_line("mov x1, 0");
            place_label(z_lab);
            emit_line("str x1, [x2, #0]");
            emit_line("add x2, x2, #8");
            emit_line("sub x3, x3, #1");
            emit_line("cmp x3, 0");
            jump_if("ne", z_lab);
        }
        if d_elem >= 16 && d_str == 0 && struct_has_init(d_elem - 16) {
            emit_init_array(d_elem - 16, loff[lcount - 1], d_count);
        }
        if d_str == 1 {
            i64 d_off = loff[lcount - 1];
            i64 d_w = 0;
            while d_w * 8 < d_count {
                ins_n("mov x0, ", str_chunk(d_w * 8));
                ins_mem("str", "x0", "x29", d_off + d_w * 8);
                d_w += 1;
            }
            next();
            expect(";");
        }
        return;
    }
    if d_dyn != 0 && is_str_dyn(d_dyn) {
        // String name;   String name = "text";   String name = other (a copy) / a + b (taken over)
        if tok_is("=") {
            next();
            parse_expr();
            str_adopt();
        } else {
            place_text("", 0);
            rt_call("__Str__from");
        }
        expect(";");
        ty_tid = 99;
        ty_dyn = d_dyn;
        add_local(@d_name, 3, 8, 8, 0);
        ins_mem("str", "x0", "x29", loff[lcount - 1]);
        if own_ok == 1 { own_add(loff[lcount - 1], 1, 0); }
        return;
    }
    if d_dyn != 0 {
        // T[] name;   T[] name = arr(n);   T[] name = other;
        i64 dd_start = 0;                // 1: this variable owns the array
        if tok_is("=") {
            next();
            bool moved_in = decl_moves();          // T[] b = move(a);  b owns what a owned
            arr_esize = size_of(dyn_code(d_dyn));
            parse_expr();
            arr_esize = 0;
            check_assign(99);
            if (last_call_owning == 1 || moved_in) && own_ok == 1 { dd_start = 1; }
        } else {
            emit_line("mov x0, 0");
        }
        expect(";");
        ty_tid = 99;
        ty_dyn = d_dyn;
        add_local(@d_name, 3, 8, 8, 0);
        ins_mem("str", "x0", "x29", loff[lcount - 1]);
        if dd_start == 1 {
            i64 dk = 1;
            i64 dax = 0;
            if is_strarr_dyn(d_dyn) { dk = 3; }
            if is_nest_dyn(d_dyn) { dk = 11; if is_strarr_dyn(nest_row_of(d_dyn)) { dk = 12; } }
            if dyn_code(d_dyn) >= 16 && dyn_code(d_dyn) < 400 && dyn_ptr(d_dyn) == 0 && struct_has_free(dyn_code(d_dyn) - 16) {
                dk = 10;                        // the elements free themselves: they are freed first
                dax = dyn_code(d_dyn) - 16;
            }
            own_add(loff[lcount - 1], dk, dax);
        }
        return;
    }
    if d_width >= 16 && d_ptr == 0 {
        // a struct variable
        i64 d_sidx = d_width - 16;
        warn_static_only(d_sidx);
        warn_owns_memory(d_sidx);
        if tok_is("=") {
            next();
            if tok_is("{") {
                ty_tid = d_tid;
                add_local(@d_name, 0, d_width, ssize[d_sidx], 0);
                ins_n("add x0, x29, #", loff[lcount - 1]);
                push_x0();
                parse_brace(d_sidx, 0);
                emit_line("add sp, sp, #16");
                struct_owner(d_sidx);
            } else {
                parse_expr();
                check_assign(d_tid);
                i64 how = 0;
                i64 src_off = 0;
                if struct_has_free(d_sidx) {
                    how = struct_source(d_sidx);
                    src_off = own_src_off;
                }
                ty_tid = d_tid;
                add_local(@d_name, 0, d_width, ssize[d_sidx], 0);
                ins_n("add x3, x29, #", loff[lcount - 1]);
                ins_n("mov x2, ", ssize[d_sidx]);
                emit_copy_call(d_sidx);
                if how == 2 {
                    emit_zero_local(src_off, ssize[d_sidx]);       // the value moved: the old variable is empty
                    i64 oi = own_find(src_off);
                    if oi >= 0 && own_blk[oi] == cur_blk { own_moved[oi] = 1; }
                }
                struct_owner(d_sidx);
            }
            expect(";");
            return;
        }
        expect(";");
        ty_tid = d_tid;
        add_local(@d_name, 0, d_width, ssize[d_sidx], 0);
        if struct_needs_zero(d_sidx) {
            // it will be freed at the end of the block (or a field is freed when it is assigned): start from zeros so that free(self) is always safe
            i64 zk = 0;
            emit_line("mov x1, 0");
            while zk < ssize[d_sidx] {
                ins_mem("str", "x1", "x29", loff[lcount - 1] + zk);
                zk += 8;
            }
        }
        if struct_has_init(d_sidx) {
            ins_n("add x0, x29, #", loff[lcount - 1]);
            emit_init_call(d_sidx);
        }
        struct_owner(d_sidx);
        return;
    }
    if tok_is("=") {
        next();
        bool moved_ptr = decl_moves();            // int^ q = move(p);  q owns what p owned
        char alias_nm[256];
        alias_nm[0] = 0;
        if tok_kind == T_IDENT { str_copy(@alias_nm, tok_text, 256); }
        bool d_at = tok_is("@");
        at_arr_li = 0 - 1;
        parse_expr();
        i64 d_loan = 0 - 1;
        if d_ptr != 0 && d_at && at_arr_li >= 0 { d_loan = at_arr_li; }
        if d_ptr != 0 && own_ok == 1 && !moved_ptr && rv_valid == 1 {
            // int^ q = p;  where p owns a block: q is a second name for it (an alias): a use after the free, or a second free, can follow (docs/syntax-design.md 135)
            i64 aoi = own_find(rv_off);
            if aoi >= 0 && own_moved[aoi] == 0 {
                char amsg[400];
                str_copy(@amsg, "'", 400);
                append_text(@amsg, @d_name);
                append_text(@amsg, "' is a second name for the block that '");
                append_text(@amsg, @alias_nm);
                append_text(@amsg, "' owns; write move(");
                append_text(@amsg, @alias_nm);
                append_text(@amsg, ") to give the block to it, or lend it through a parameter");
                warn(@amsg, "own");
            }
        }
        if d_ptr == 0 { check_assign(d_tid); no_text_for_int(d_tid); } else { no_num_for_ptr(); }
        i64 d_own = 0;
        if d_ptr != 0 && (last_call_owning == 1 || moved_ptr) && own_ok == 1 { d_own = 1; }     // the variable owns what alloc gave
        expect(";");
        ty_tid = d_tid;
        next_pin = d_pin;
        add_local(@d_name, 0, d_width, 8, d_ptr);
        lookup_var(@d_name);
        lused[lcount - 1] = 0;           // the declaration itself is not a use
        lloan[lcount - 1] = d_loan;
        store_scalar();
        if d_own == 1 { own_add(v_off, 0, 0); }
        return;
    }
    expect(";");
    ty_tid = d_tid;
    next_pin = d_pin;
    add_local(@d_name, 0, d_width, 8, d_ptr);
    if d_width < 16 {
        luninit[lcount - 1] = 1;
        lunloop[lcount - 1] = loop_depth;
    }
}

// -xlines: ".line LINE FILE" for a mark made by ln_mark
void emit_line_mark(i64 mk) {
    char lnb[48] = ".line ";
    append_int(@lnb, mk % 1048576);
    i64 le = 0;
    while lnb[le] != 0 { le += 1; }
    lnb[le] = 32;
    lnb[le + 1] = 0;
    append_int(@lnb, mk / 1048576);
    emit_line(@lnb);
}

// a statement; the Strings that its expressions made are freed at its end
void parse_statement() {
    stash_depth = 0;                     // no operand waits in a register between two statements
    i64 t0 = own_count;
    i64 saved_t0 = stmt_t0;
    stmt_t0 = t0;
    if x_lines != null && cur_in_func == 1 && pass_no == 3 && !tok_is("}") { i64 mk0 = ln_mark(); if mk0 != 0 { emit_line_mark(mk0); } }
    i64 plain = 1;                       // anything but a block, if or while: "ends" is not known, so it counts as ending
    if tok_is("{") || tok_is("if") || tok_is("while") { plain = 0; }
    parse_statement_inner();
    if plain == 1 { stmt_ends = 1; }
    stmt_t0 = saved_t0;
    str_flush(t0, 0);
}

i64 in_defer;                // > 0 while a deferred statement is compiled
i64 defer_loop_base;         // loop_depth where it began

// defer statement;   defer { ... }   : runs when the block is left (also by return, break, continue or a throw),
// the last defer first; it sees the variables as they are then
void parse_defer() {
    if in_defer > 0 { die("a defer cannot contain a defer"); }
    if cur_in_func == 0 || mt_active == 1 { die("defer is used inside a function (not in a #multitask loop)"); }
    next();                              // "defer"
    i64 lskip = new_label();
    i64 ldef = new_label();
    jump(lskip);
    place_label(ldef);
    emit_line("sub sp, sp, #16");
    emit_line("str x30, [sp, #0]");
    in_defer += 1;
    defer_loop_base = loop_depth;
    i64 sv_ok = own_ok;
    own_ok = 0;
    parse_statement();
    own_ok = sv_ok;
    in_defer -= 1;
    emit_line("ldr x30, [sp, #0]");
    emit_line("add sp, sp, #16");
    emit_line("ret");
    place_label(lskip);
    own_add(0 - 1, 5, ldef);
}

void parse_statement_inner() {
    sg_statement();                      // alloc[..] free[..] grow[..] become their usual form
    if tok_is("chan") && lc_after_space_lex() == '<' && find_func("chan") < 0 && find_struct("chan") < 0 {
        gen_chan_decl();
        parse_statement_inner();
        return;
    }
    if tok_is("await") && is_letter(lc_after_space_lex()) && find_func("await") < 0 {
        // await t;  : wait for the task and drop the result
        parse_expr();
        expect(";");
        return;
    }
    if tok_is("else") { die_help("else has no if before it", "an else follows the closing brace of an if (on the same line or the next one); look for a missing or an extra } above"); }
    if tok_is("defer") && in_func_stmt_ok() {
        parse_defer();
        return;
    }
    if mt_pending == 1 {
        mt_pending = 0;
        if !tok_is("for") { die("#multitask must be followed by a for loop"); }
        parse_mt_for();
        return;
    }
    if tok_is("register") {
        parse_register_block();
        return;
    }
    if tok_is("_") {
        // _. { ... }  is a register block;   _.name;  calls the block _.name { ... }
        char us_c = lc(0);
        if us_c == '.' {
            next();                          // _
            next();                          // .
            if tok_is("{") {
                rb_alias = 1;
                parse_register_block();
                return;
            }
            if tok_kind != T_IDENT { die("_. { ... } or _.name; was expected"); }
            char ub[256];
            str_copy(@ub, "__blk_", 256);
            append_text(@ub, tok_text);
            next();
            expect(";");
            note_call(@ub);
            emit_str("bl ");
            emit_str(@ub);
            emit_nl();
            return;
        }
    }
    if tok_kind == T_IDENT && tok_is("asm") && asm_block_ahead() {
        read_asm_block();                // lines of assembly written as they are
        return;
    }
    if tok_is("@") {
        parse_no_reorder();
        return;
    }
    if tok_is("unsafe") && lc_after_space_lex() == '{' && find_func("unsafe") < 0 && !lookup_var("unsafe") {
        next();                              // unsafe { ... }: a block in which the unchecked pointer operations are written (135.1)
        unsafe_depth += 1;
        parse_block();
        unsafe_depth -= 1;
        return;
    }
    if tok_is("{") {
        parse_block();
        return;
    }
    if tok_is("if") {
        parse_if();
        return;
    }
    loop_word();                       // loop { }  is  while true { }
    if tok_is("while") {
        parse_while();
        return;
    }
    if tok_is("for") {
        parse_for();
        return;
    }
    if tok_is("switch") {
        parse_switch();
        return;
    }
    if tok_is("using") {
        parse_using();
        return;
    }
    if tok_is("cin") || tok_is("cinf") {
        parse_cin();
        return;
    }
    if tok_is("cout") || tok_is("coutf") || tok_is("cerr") {
        parse_cout();
        return;
    }
    if tok_is("break") {
        if loop_depth == 0 { die_help("'break' can only be used inside a loop (while, for)", "remove it, or put it in the body of a loop"); }
        next();
        expect(";");
        if in_defer > 0 && loop_depth <= defer_loop_base { die("a deferred statement cannot break out of a loop around it"); }
        if mt_active == 1 && loop_depth - 1 == mt_base { die("break cannot be used in a #multitask loop (every iteration runs on its own)"); }
        leave_tries(try_depth - loop_try[loop_depth - 1]);
        ow_brkn += 1;
        ow_site = 3;
        ow_id = ow_brkn;
        own_free_from(loop_own[loop_depth - 1], 0);
        jump(brk_stack[loop_depth - 1]);
        return;
    }
    if tok_is("continue") {
        if loop_depth == 0 { die_help("'continue' can only be used inside a loop (while, for)", "remove it, or put it in the body of a loop"); }
        next();
        expect(";");
        if in_defer > 0 && loop_depth <= defer_loop_base { die("a deferred statement cannot continue a loop around it"); }
        leave_tries(try_depth - loop_try[loop_depth - 1]);
        ow_brkn += 1;
        ow_site = 4;
        ow_id = ow_brkn;
        own_free_from(loop_own[loop_depth - 1], 0);
        jump(cont_stack[loop_depth - 1]);
        return;
    }
    if tok_is("return") {
        if in_defer > 0 { die("a deferred statement cannot return"); }
        if mt_active == 1 { die("return cannot be used inside a #multitask loop"); }
        next();
        ow_retn += 1;
        i64 ret_mv = 0 - 1;
        if tok_is(";") {
            next();
            if cur_is_main == 1 { emit_line("mov x0, 0"); }
        } else {
            fn_returns = 1;
            if cur_fidx >= 0 && fvoid[cur_fidx] == 1 && cur_is_main == 0 && pass_no >= 2 {
                die_help("a void function cannot return a value", "remove the value, or declare a return type");
            }
            if tok_is("[") && cur_ret_str == 0 && cur_fidx >= 0 && fretdyn[cur_fidx] != 0 {
                parse_list_value(fretdyn[cur_fidx]);          // return [a, b];  a new array for the caller
                fowned[cur_fidx] = 1;
            } else {
                at_local_plain = 0;
                bool ret_at = tok_is("@");
                parse_expr();
                if ret_at && at_local_plain == 1 && tok_is(";") && unsafe_depth == 0 { warn("this returns the address of a local variable; it is gone when the function returns (return the value, or a block from Mem::alloc)", "own"); }
            }
            if cur_ret_str == 1 && pass_no >= 2 {
                // a String result: an owner or a temporary moves out, anything else is copied
                if ex_ty == 80 {
                    i64 rv_own = 0 - 1;
                    if rv_valid == 1 { rv_own = own_find(rv_off); }
                    if rv_own < 0 { rt_call("__Str__clone"); }
                } else if ex_w == 9 {
                    rt_call("__Str__from");
                    ex_ty = 80;
                    rv_valid = 0;
                } else {
                    begin_msg("error");
                    write_err("this function returns a String, but this 'return' gives ");
                    type_name_err(ex_ty);
                    end_msg();
                    write_err("  help: return a text or a String, or change the return type of the function\n");
                    die_end();
                }
            }
            if cur_ret_isptr == 1 && cur_ret_str == 0 && ex_ty == 99 && rv_valid == 1 && pass_no >= 2 && own_find(rv_off) < 0 {
                // a dynamic array that is only a name (taken out of a data enum, or a borrowed parameter) does not own its memory:
                // the caller gets a copy, so that the memory is freed once (by the enum / by the owner of the parameter)
                if is_strarr_dyn(ex_dyn) {
                    rt_call("__Str__aclone");
                } else if !(dyn_code(ex_dyn) >= 16 && dyn_code(ex_dyn) < 400 && dyn_ptr(ex_dyn) == 0 && struct_has_free(dyn_code(ex_dyn) - 16)) {
                    rt_call("__Arr__clone");
                }
                ex_ty = 99;
                last_call_owning = 1;
                if cur_fidx >= 0 { fowned[cur_fidx] = 1; }      // this function hands a new array out
            }
            check_assign(cur_ret_tid);
            if cur_ret_isptr == 0 { no_text_for_int(cur_ret_tid); } else { no_num_for_ptr(); }
            if cur_ret_w == 1 { emit_line("sxtb x0, x0"); }
            if cur_ret_w == 2 || cur_ret_w == 11 { emit_line("uxtb x0, x0"); }
            if cur_ret_w == 5 { emit_line("sxth x0, x0"); }
            if cur_ret_w == 14 { emit_line("uxth x0, x0"); }
            if rv_valid == 1 && cur_ret_isptr == 1 { ret_mv = own_find(rv_off); }
            i64 rhow = 0;
            i64 rsrc = 0;
            if cur_ret_tid >= 100 && struct_has_free(cur_ret_tid - 100) {
                if alias_src == 1 {
                    rhow = 3;                                  // taken out of a data enum: copied, and the enum's copy is emptied
                } else {
                    rhow = struct_source(cur_ret_tid - 100);   // a value that frees itself moves out
                    rsrc = own_src_off;
                }
            }
            if rhow == 3 { push_x0(); }
            if cur_ret_tid >= 100 {
                ins_mem("ldr", "x3", "x29", cur_ret_off);
                ins_n("mov x2, ", ssize[cur_ret_tid - 100]);
                emit_copy_call(cur_ret_tid - 100);
            }
            if rhow == 2 { emit_zero_local(rsrc, ssize[cur_ret_tid - 100]); }
            if rhow == 3 {
                emit_line("ldr x1, [sp, #0]");
                emit_line("add sp, sp, #16");
                emit_line("mov x2, 0");
                i64 zk3 = 0;
                while zk3 < ssize[cur_ret_tid - 100] {
                    ins_mem("str", "x2", "x1", zk3);
                    zk3 += 8;
                }
            }
            expect(";");
        }
        leave_tries(try_depth);
        if ret_mv >= 0 && cur_fidx >= 0 { fowned[cur_fidx] = 1; }     // this function hands memory out
        if own_count > 0 {
            push_x0();                   // keep the result while the owned memory is given back
            if ret_mv >= 0 {
                ow_nk = 1;
                emit_owner_null(ret_mv);
            }
            ow_site = 2;
            ow_id = ow_retn;
            own_free_from(0, 0);
            emit_line("ldr x0, [sp, #0]");
            emit_line("add sp, sp, #16");
        }
        jump(ret_label);
        return;
    }
    if tok_is("try") {
        parse_try();
        return;
    }
    if tok_is("throw") {
        parse_throw();
        return;
    }
    if at_type() {
        parse_local_decl();
        return;
    }
    if tok_kind != T_IDENT { die_found("a statement", "a statement starts with a name, a type (a declaration), or one of if while for loop switch return; check for a stray ; } or ) before this place"); }
    char s_name[256];
    str_copy(@s_name, tok_text, 256);
    str_copy(id_name, tok_text, 256);
    next();
    if tok_is("(") && !(lookup_var(@s_name) && v_tid < 0 && v_kind != 2) {   // a call used as a statement
        resolve_callee();
        gen_call();
        if tok_is(".") { call_postfix(); }               // pair(@p).unwrap(); : go on with the result of the call
        if last_call_owning == 1 { warn("the memory returned here is not kept, so it can never be freed", "leak"); }
        expect(";");
        return;
    }
    if tok_is(".") && find_device(@s_name) >= 0 && !lookup_var(@s_name) {
        parse_device_assign(@s_name);        // Uart.data = 'A';
        return;
    }
    if tok_is("::") && str_eq(@s_name, "Sys") && !sys_function_follows() {
        parse_sys_assign();              // Sys::name = value;
        return;
    }
    if tok_is("::") && str_eq(@s_name, "Reg") {
        parse_reg_assign();              // Reg::x18 = value;
        return;
    }
    if tok_is("::") || module_dot(@s_name) {   // Struct::function(...);  or  module.function(...);
        str_copy(id_name, @s_name, 256);
        gen_scope();
        if last_call_owning == 1 { warn("the memory returned here is not kept, so it can never be freed", "leak"); }
        expect(";");
        return;
    }
    if !lookup_var(@s_name) { die_name("unknown name", @s_name); }
    parse_assign(@s_name);
}

// ------------------------------------------------------------- top level

// a function: the type was read, the name is in d_fname, the token is "("
char^ d_fname;

// store incoming parameter number `reg` into the frame slot `off`: the first 8 arrive
// in x0..x7, the others in the overflow area of the global block (see pop_args)
void emit_param_store(i64 rg, i64 off) {
    if rg < 8 {
        emit_str("str x");
        emit_int(rg);
        emit_str(", [x29, #");
        emit_int(off);
        emit_str("]\n");
    } else {
        // arguments 9.. were left on the caller's stack; their distance from x29 is only known at the
        // end of the function (frame size and number of arguments): patched in parse_function
        emit_str("ldr x9, [x29, #");
        if xp_count >= 128 * tbl_mult { die("too many parameters"); }
        xp_pos[xp_count] = out_len;
        xp_reg[xp_count] = rg;
        xp_count += 1;
        emit_str("0000000]\n");
        ins_mem("str", "x9", "x29", off);
    }
}

i64 blk_virtual;               // 1: a function made from  _.name { ... }  (no parameters, naked)

char^ ovr_names;          // the names of the library functions that a function of the user replaced
i64 ovr_n;
bool ovr_has(char^ name) {
    i64 i = 0;
    while i < ovr_n {
        if str_eq(ovr_names + i * 64, name) { return true; }
        i += 1;
    }
    return false;
}

void parse_function() {
    char f_rtxt[64];
    str_copy(@f_rtxt, ty_txt, 64);
    if ty_ptr == 1 && str_len(@f_rtxt) < 62 { append_text(@f_rtxt, "^"); }
    if ty_dyn != 0 { f_rtxt[0] = 0; }
    if str_eq(@f_rtxt, "fn") { str_copy(@f_rtxt, "int", 64); }
    i64 f_void = ty_void;
    i64 f_rettid = ty_tid;
    i64 f_retw = 0;
    if ty_void == 0 && ty_ptr == 0 && ty_dyn == 0 && (ty_width == 1 || ty_width == 2 || ty_width == 5 || ty_width == 11 || ty_width == 14) && ty_tid != 90 && ty_tid != 91 { f_retw = ty_width; }
    cur_ret_isptr = 0;
    cur_ret_str = 0;
    if is_str_dyn(ty_dyn) { cur_ret_str = 1; }
    if ty_ptr != 0 || ty_dyn != 0 { cur_ret_isptr = 1; }
    if ty_ptr != 0 { f_rettid = 0; }
    cur_ret_tid = f_rettid;
    cur_ret_w = f_retw;
    // a function of the user that has the name of a function of the built-in library replaces it (1.2.13): the library one is kept
    // under the name NAME__std (nothing calls it by that name) so that new functions of the library never break old programs
    if lvl_lib[lx_depth] == 1 && ovr_n > 0 && pass_no >= 2 && ovr_has(d_fname) { append_text(d_fname, "__std"); }
    i64 f_idx = find_func(d_fname);
    if f_idx >= 0 && pass_no == 1 {
        if fbuiltin[f_idx] == 1 && lvl_lib[lx_depth] == 0 && ovr_n < 32 {
            str_copy(ovr_names + ovr_n * 64, d_fname, 64);
            ovr_n += 1;
            append_text(fname + f_idx * 64, "__std");
            ft_add(f_idx);
            f_idx = 0 - 1;
        } else {
            die_name("this function is defined twice (a name can be used for one function only)", d_fname);
        }
    }
    i64 f_oper = op_pending;
    op_pending = 0;
    i64 f_naked = fn_naked;
    fn_naked = 0;
    i64 f_interrupt = fn_interrupt;
    fn_interrupt = 0;
    i64 f_align = fn_align;
    fn_align = 0;
    char f_sec[32];
    str_copy(@f_sec, sec_want, 32);                       // section("name") before a function (134.2): its text goes to that section of the layout file
    sec_want[0] = 0;
    i64 f_export = fn_export;
    i64 f_local = fn_local;
    fn_export = 0;
    if f_interrupt == 1 && f_naked == 1 { die("a function is naked or interrupt, not both (an interrupt function has a prologue that saves the registers)"); }
    if f_idx < 0 {
        if fcount >= 16384 * tbl_mult { die("too many functions"); }
        fop[fcount] = 0;
        str_copy(fname + fcount * 64, d_fname, 64);
        farr[fcount] = 0;
        fvoid[fcount] = 0;
        fbuiltin[fcount] = lvl_lib[lx_depth];
        if ty_void == 1 && ty_ptr == 0 { fvoid[fcount] = 1; }
        fself[fcount] = 0;
        fnpar[fcount] = 0;
        fret[fcount] = f_rettid;
        str_copy(frettxt + fcount * 64, @f_rtxt, 64);
        fretw[fcount] = f_retw;
        fcharret[fcount] = 0;
        fretstr[fcount] = 0;
        fretdyn[fcount] = ty_dyn;
        if is_str_dyn(ty_dyn) { fretstr[fcount] = 1; }
        if ty_elem == 2 && ty_ptr == 0 && ty_dyn == 0 && ty_void == 0 { fcharret[fcount] = 1; }
        if ty_ptr == 2 && ty_dyn == 0 && ty_void == 0 { fcharret[fcount] = 2; }
        f_idx = fcount;
        ft_add(fcount);
        fcount += 1;
    }
    if f_export == 1 && f_idx >= 0 && f_idx < 16384 { fexport[f_idx] = 1; }
    if f_local == 1 && f_idx >= 0 && f_idx < 16384 { flocal[f_idx] = 1; ffile[f_idx] = cur_file_id(); }
    if expect_pending > 0 && f_idx >= 0 && f_idx < 16384 {
        fexp_n[f_idx] = expect_pending;
        fexp_line[f_idx] = expect_line;
        str_copy(fexp_file + f_idx * 128, expect_file, 128);
    }
    expect_pending = 0;
    i64 f_declared = 0;
    fdefn[f_idx] = 0;
    // pass 3: a function that main cannot reach is parsed but not emitted
    i64 f_skip = 0;
    i64 sv_out = out_len;
    i64 sv_gl = gl_bytes;
    i64 sv_ginit = ginit_count;
    i64 sv_fp = used_fprint;
    i64 sv_oob = used_oob;
    i64 sv_dz = used_divz;
    i64 sv_nr = used_noret;
    i64 sv_try = used_try;
    i64 sv_up = used_uprint;
    i64 sv_thr = used_thread;
    if pass_no == 3 && freach[f_idx] == 0 { f_skip = 1; }
    // the ownership events of this function are kept from here (the owners of the parameters are made before the body)
    ll_on = 0;
    if pass_no == 3 && ast_lower_on == 1 && f_skip == 0 { ll_on = 1; }
    ll_cur = f_idx;
    ow_retn = 0;
    ow_brkn = 0;
    ow_site = 0;
    ow_id = 0;
    ow_nk = 0;
    if f_oper == 1 { fop[f_idx] = 1; }
    cur_fidx = f_idx;
    i64 f_self = fn_self_struct;
    fn_self_struct = 0 - 1;
    cp_count = 0;
    xp_count = 0;
    cur_in_func = 1;
    i64 ue_i = 0;
    while ue_i < 64 {
        ue_l[ue_i] = 0;
        ue_i += 1;
    }
    ue_i = 0;
    while ue_i < 256 {
        us_l[ue_i] = 0;
        um_l[ue_i] = 0;
        ue_i += 1;
    }
    {                                        // the single functions of the standard library opened inside the previous function close with it
        i64 w1 = 0;
        i64 r1 = 0;
        while r1 < us1_n {
            if us1_loc[r1] == 0 {
                if w1 != r1 { str_copy(us1_name + w1 * 64, us1_name + r1 * 64, 64); us1_loc[w1] = 0; }
                w1 += 1;
            }
            r1 += 1;
        }
        us1_n = w1;
    }
    ue_i = 0;
    while ue_i < uf_n {                      // the functions opened inside the previous function close with it
        if uf_loc[ue_i] == 1 { uf_st[ue_i] = 0 - 1; }
        ue_i += 1;
    }
    dv_clear_local();
    lcount = 0;
    frame_bytes = 16;
    hint_len = 0;
    hint_buf[0] = 0;
    loop_depth = 0;
    try_depth = 0;
    own_count = 0;
    cur_blk = 0;
    blk_serial = 0;
    own_ok = 1;
    cur_is_main = 0;
    if str_eq(d_fname, "main") {
        cur_is_main = 1;
        if x_os == 1 && x_nostd == 0 { note_call("rt_win_args"); }            // Windows: main is called after the library has made argc / argv from the command line
        // a .j file is a component to import, not a program
        i64 fl = str_len(lvl_name + lx_depth * 128);
        if fl >= 2 && lvl_name[lx_depth * 128 + fl - 1] == 'j' && lvl_name[lx_depth * 128 + fl - 2] == '.' {
            die("a .j component file cannot define main");
        }
    }
    ret_label = new_label();
    if x_layout != null && pass_no == 3 {
        emit_str(".sec ");                                  // the function begins a chunk of the section (-layout is used): the chunks are put in order at the end
        if f_sec[0] != 0 { emit_str(@f_sec); } else { emit_str("-"); }
        emit_nl();
    }
    if f_align != 0 {
        emit_str(".align ");
        emit_int(f_align);
        emit_nl();
    }
    emit_str(d_fname);
    emit_str(":\n");
    if pass_no == 3 && f_skip == 0 && ft_count < 4096 {
        str_copy(ft_names + ft_count * 64, d_fname, 64);
        ft_count += 1;
    }
    if f_naked == 1 {
        // no prologue, no epilogue: the body (jc_low.j) is all there is
        if blk_virtual == 1 {
            blk_virtual = 0;
            fnpar[f_idx] = 0;
            parse_naked_block();
            nk_emit("ret");
        } else {
            expect("(");
            parse_naked_function(f_idx);
        }
        cur_in_func = 0;
        cur_fidx = 0 - 1;
        if f_skip == 1 {
            out_len = sv_out;
            gl_bytes = sv_gl;
            ginit_count = sv_ginit;
            used_fprint = sv_fp;
            used_oob = sv_oob;
            used_divz = sv_dz;
            used_noret = sv_nr;
            used_try = sv_try;
            used_uprint = sv_up;
            used_thread = sv_thr;
        }
        return;
    }
    emit_str("sub sp, sp, #");
    emit_patch_digits();
    emit_nl();
    emit_line("str x29, [sp, #0]");
    emit_line("str x30, [sp, #8]");
    emit_line("add x29, sp, #0");
    i64 int_off = 0;
    if f_interrupt == 1 {
        // an interrupt handler: the registers x0 .. x18 are saved in the frame and given back by the epilogue, which ends with eret
        if cur_is_main == 1 { die("main cannot be an interrupt function"); }
        int_off = frame_bytes;
        frame_bytes += 152;
        i64 ir = 0;
        while ir < 18 {
            emit_str("stp x");
            emit_int(ir);
            emit_str(", x");
            emit_int(ir + 1);
            emit_str(", [x29, #");
            emit_int(int_off + ir * 8);
            emit_line("]");
            ir += 2;
        }
        emit_str("str x18, [x29, #");
        emit_int(int_off + 144);
        emit_line("]");
    }
    bool noparen = fn_noparen == 1;          // `int main {` : the ( ) are missing (an error was written), read it as a function without parameters
    fn_noparen = 0;
    if !noparen { expect("("); }
    i64 nparams = 0;
    bpar_n = 0;
    if f_rettid >= 100 {
        // a struct result is written through a hidden first parameter
        ty_tid = 0;
        add_local("..ret", 0, 8, 8, 0);
        cur_ret_off = loff[lcount - 1];
        ins_mem("str", "x0", "x29", cur_ret_off);
        nparams = 1;
    }
    if f_self >= 0 && tok_is("self") {
        ty_tid = 0;
        add_local("self", 0, 8, 8, 16 + f_self);
        emit_param_store(nparams, loff[lcount - 1]);
        fself[f_idx] = 1;
        fptid[f_idx * 8] = 0;
        nparams = nparams + 1;
        f_declared = 1;
        next();
        if tok_is(",") { next(); }
    }
    if !noparen && !tok_is(")") {
        while true {
            bool p_own = false;                  // own int^ p : the function takes the ownership and frees it at its end (135)
            if tok_is("own") && find_struct("own") < 0 && lc_after_space_lex() != ',' && lc_after_space_lex() != ')' { p_own = true; next(); }
            parse_type();
            if p_own && (ty_ptr == 0 || ty_dyn != 0) { die_help("an own parameter is a pointer for now", "write  own int^ p  (other kinds come later)"); }
            if ty_void == 1 && ty_ptr == 0 { die("a parameter cannot be void"); }
            if tok_kind != T_IDENT { die_help("a parameter name was expected", "write the type and then the name: int count (the words in and out are reserved for register blocks: do not use them as names)"); }
            if nparams >= 128 { die_help("too many parameters (128 at most)", "pass a struct or a pointer to a struct instead of many values"); }
            char p_name[256];
            str_copy(@p_name, tok_text, 256);
            i64 p_tid = ty_tid;
            i64 p_dyn = ty_dyn;
            if ty_ptr != 0 { p_tid = 0; }
            if f_declared < 8 { fptid[f_idx * 8 + f_declared] = p_tid; }
            if f_declared >= 8 && f_declared < 128 { fptid2[f_idx * 120 + f_declared - 8] = p_tid; }
            if f_declared >= 8 && f_declared < 128 { fpd2[f_idx * 120 + f_declared - 8] = 0; if ty_ptr == 0 && p_tid == 91 && ty_dyn == 0 { fpd2[f_idx * 120 + f_declared - 8] = 1; } }
            if f_declared < 8 { fpstr[f_idx * 8 + f_declared] = 0; if ty_ptr != 0 { fpstr[f_idx * 8 + f_declared] = 2; } if is_str_dyn(p_dyn) { fpstr[f_idx * 8 + f_declared] = 1; } }
            next();
            if tok_is("=") {
                // a default value: a constant; the call may leave this parameter (and the ones after it) out
                next();
                fdefv[f_idx * 128 + f_declared] = parse_const();
                if cf_flag == 1 { die("a default value must be a whole number, a bool, a char or null"); }
                if fdefn[f_idx] == 0 { fdefn[f_idx] = f_declared + 1; }
            } else if fdefn[f_idx] != 0 {
                die_help("a parameter after one with a default value needs a default value too", "write the parameters with defaults last: void f(int a, int b = 0)");
            }
            if tok_is("[") {
                // T name[] : an address and a length (name__len) arrive together
                next();
                expect("]");
                if nparams >= 127 { die_help("too many parameters (128 at most)", "pass a struct or a pointer to a struct instead of many values"); }
                ty_tid = 0;
                add_local(@p_name, 0, 8, 8, ty_elem);
                emit_param_store(nparams, loff[lcount - 1]);
                char p_len[256];
                str_copy(@p_len, @p_name, 256);
                str_copy(@p_len + str_len(@p_name), "__len", 8);
                add_local(@p_len, 0, 8, 8, 0);
                emit_param_store(nparams + 1, loff[lcount - 1]);
                nparams += 2;
                f_declared += 1;
                if f_declared > 62 { die_help("an array parameter must be among the first 62 parameters", "pass a struct or a pointer for the later ones"); }
                farr[f_idx] = farr[f_idx] | (1 << (f_declared - 1));
                if tok_is(",") {
                    next();
                    continue;
                }
                break;
            }
            if p_dyn != 0 {
                ty_tid = 99;
                ty_dyn = p_dyn;
                add_local(@p_name, 3, 8, 8, 0);
                emit_param_store(nparams, loff[lcount - 1]);
                nparams += 1;
                f_declared += 1;
                if tok_is(",") {
                    next();
                    continue;
                }
                break;
            }
            ty_tid = p_tid;
            if p_tid >= 100 && ty_ptr == 0 {
                // a struct by value: the caller passes its address, we copy it
                ty_tid = 0;
                add_local("..src", 0, 8, 8, 0);
                i64 p_srcoff = loff[lcount - 1];
                emit_param_store(nparams, p_srcoff);
                ty_tid = p_tid;
                add_local(@p_name, 0, ty_width, ssize[p_tid - 100], 0);
                if cp_count >= 8 { die("too many struct parameters"); }
                if ssize[p_tid - 100] > 64 && pass_no >= 2 && lvl_inst[lx_depth] == 0 {
                    char bmsg[300];
                    str_copy(@bmsg, "passing '", 300);
                    append_text(@bmsg, sname + (p_tid - 100) * 64);
                    append_text(@bmsg, "' (");
                    append_int(@bmsg, ssize[p_tid - 100]);
                    append_text(@bmsg, " bytes) by value; consider a pointer to avoid the copy");
                    warn(@bmsg, "large-by-value");
                }
                cp_src[cp_count] = p_srcoff;
                cp_dst[cp_count] = loff[lcount - 1];
                cp_size[cp_count] = ssize[p_tid - 100];
                cp_sidx[cp_count] = p_tid - 100;
                cp_count += 1;
                nparams += 1;
                f_declared += 1;
                if tok_is(",") {
                    next();
                    continue;
                }
                break;
            }
            add_local(@p_name, 0, ty_width, 8, ty_ptr);
            emit_param_store(nparams, loff[lcount - 1]);
            if !p_own && ty_ptr != 0 && bpar_n < 128 { bpar_off[bpar_n] = loff[lcount - 1]; bpar_n += 1; }
            if p_own { own_add(loff[lcount - 1], 0, 0); if f_idx >= 0 && f_declared < 128 { fpown[f_idx * 128 + f_declared] = 1; } }
            nparams += 1;
            f_declared += 1;
            if tok_is(",") {
                next();
            } else {
                break;
            }
        }
    }
    if !noparen { expect(")"); }
    if f_interrupt == 1 && f_declared > 0 { die("an interrupt function takes no parameters"); }
    fnpar[f_idx] = f_declared;
    scope_base = 0;
    body_pending = 1;
    i64 cp_i = 0;
    while cp_i < cp_count {
        ins_mem("ldr", "x0", "x29", cp_src[cp_i]);
        ins_n("add x3, x29, #", cp_dst[cp_i]);
        ins_n("mov x2, ", cp_size[cp_i]);
        emit_copy_call(cp_sidx[cp_i]);
        struct_owner_at(cp_dst[cp_i], cp_sidx[cp_i]);        // a value that frees itself is the callee's now
        cp_i += 1;
    }
    in_lambda = 0;
    if d_fname[0] == '_' && d_fname[1] == '_' && d_fname[2] == 'l' && d_fname[3] == 'a' && d_fname[4] == 'm' { in_lambda = 1; }
    fn_returns = 0;
    fn_line = err_line;
    fn_col = err_col;
    fn_base = err_base;
    fn_ls = err_ls;
    if cur_is_main == 1 && x_nostd == 0 && (x_target == 32 || x_target == 64) && find_func("__heap_tables") >= 0 { rt_call("__heap_tables"); }       // ARM32 / x86-64: the global tables of the heap are made at the start of main
    if cur_is_main == 1 && req_cpu != 0 && x_target != 64 { rt_call("rt_cpu_require"); }                // #require cpu "...": stop at once when the CPU lacks the extension
    if cur_is_main == 1 && opt_debug == 1 { rt_call("Mem__debug_on"); }       // the checks of the heap are on
    if cur_is_main == 1 && (x_target == 32 || x_target == 64) && pass_no >= 2 { emit_vtable_fill(); }           // ARM32: the tables of the virtual methods are filled here (the start only copies numbers)
    if abs_body_ok == 1 && tok_is(";") {
        // a virtual method without a body (always in an itf): a body that stops the program with a message is made here
        push_macro("{ throw \"a method without a body was called\"; }");
        abs_semi = 1;
        next();
    }
    if pass_no >= 2 && f_self >= 0 && f_self < scount && svcnt[f_self] > 0 && tok_is("{") {
        i64 dl = str_len(d_fname);
        if dl > 6 && d_fname[dl - 1] == 't' && d_fname[dl - 2] == 'i' && d_fname[dl - 3] == 'n' && d_fname[dl - 4] == 'i' && d_fname[dl - 5] == '_' && d_fname[dl - 6] == '_' {
            // init of a struct with virtual methods: its first statement sets the pointer to the table of the methods
            char inj[300];
            str_copy(@inj, "{ self.__vt = (int)@__vtab_", 40);
            append_text(@inj, sname + f_self * 64);
            append_text(@inj, "; ");
            push_macro(@inj);
            next();
        }
    }
    if pass_no == 3 && f_skip == 0 && f_naked == 0 && f_interrupt == 0 && !(cur_is_main == 1 && req_cpu != 0) && !(cur_is_main == 1 && (x_target == 32 || x_target == 64) && any_virtual() == 1) && (ast_report != 0 || ast_lower_on != 0) && (lvl_lib[lx_depth] == 0 || (x_target == 32 || x_target == 64)) { ast_probe(f_idx); }
    parse_block();
    ow_site = 5;
    ow_id = 0;
    own_free_from(0, 1);                 // what the parameters own (the body's own variables were given back at its end)
    if hint_len > 0 && hint_len < 16383 {
        emit_str(";H ");
        emit_str(hint_buf);
        emit_nl();
    }
    if fvoid[f_idx] == 0 && cur_is_main == 0 && fn_returns == 1 && stmt_ends == 0 && in_lambda == 0 && pass_no >= 2 {
        err_line = fn_line;
        err_col = fn_col;
        err_base = fn_base;
        err_ls = fn_ls;
        char em[200];
        str_copy(@em, "function '", 200);
        append_text(@em, d_fname);
        append_text(@em, "' can reach its end without returning a value (add a return at the end, or an else branch)");
        die(@em);
    }
    if fvoid[f_idx] == 0 && cur_is_main == 0 && fn_returns == 0 {
        err_line = fn_line;
        err_col = fn_col;
        err_base = fn_base;
        err_ls = fn_ls;
        char rm[200];
        str_copy(@rm, "function '", 200);
        append_text(@rm, d_fname);
        append_text(@rm, "' must return a value but has no return statement (make it void, or return something)");
        if pass_no >= 2 { die(@rm); }
    }
    if fvoid[f_idx] == 0 && cur_is_main == 1 && fn_returns == 0 && pass_no >= 2 && in_lambda == 0 {
        // Jex (docs/syntax-design.md 111): a main without `return` gives 0; the warning says so (write `fnv main()` for a main with no result)
        err_line = fn_line;
        err_col = fn_col;
        err_base = fn_base;
        err_ls = fn_ls;
        warn("main has no return: it returns 0 (write  return 0;  or use  fnv main()  for no result)", "main-return");
    }
    in_lambda = 0;
    patch_b = 0;
    cur_in_func = 0;
    if cur_is_main == 1 {
        emit_line("mov x0, 0");
        place_label(ret_label);
        if opt_debug == 1 {
            push_x0();                   // the exit code
            rt_call("Mem__report");
            emit_line("ldr x0, [sp, #0]");
            emit_line("add sp, sp, #16");
        }
        if !(tg_on == 1 && used_print == 0) && x_nostd == 0 {
            push_x0();                   // the exit code: the buffered output goes out first
            rt_call("__flush");
            emit_line("ldr x0, [sp, #0]");
            emit_line("add sp, sp, #16");
        }
        emit_line("mov x8, 94");
        emit_line("svc 0");
    } else {
        if fvoid[f_idx] == 0 && bare_mode == 0 {          // (a raw file has no runtime to stop in: no check there)
            // the body ended without a return: that is an error at run time (a normal return jumps over this)
            emit_line("bl j2k_noret");
            used_noret = 1;
            if x_nostd == 0 { note_call("__panic"); }
        }
        place_label(ret_label);
        if f_interrupt == 1 {
            i64 ir2 = 0;
            while ir2 < 18 {
                emit_str("ldp x");
                emit_int(ir2);
                emit_str(", x");
                emit_int(ir2 + 1);
                emit_str(", [x29, #");
                emit_int(int_off + ir2 * 8);
                emit_line("]");
                ir2 += 2;
            }
            emit_str("ldr x18, [x29, #");
            emit_int(int_off + 144);
            emit_line("]");
        }
        emit_line("ldr x29, [sp, #0]");
        emit_line("ldr x30, [sp, #8]");
        emit_str("add sp, sp, #");
        patch_b = out_len;
        emit_str("0000000");
        emit_nl();
        if f_interrupt == 1 { emit_line("eret"); } else { emit_line("ret"); }
    }
    i64 frm = (frame_bytes + 15) / 16 * 16;
    patch_number(patch_a, frm);
    if patch_b != 0 { patch_number(patch_b, frm); }
    i64 xi = 0;
    while xi < xp_count {
        // argument k (counted from 0, n arguments in all) is at entry_sp + 16 * (n - 1 - k) = x29 + frame + ...
        patch_number(xp_pos[xi], frm + 16 * (nparams - 1 - xp_reg[xi]));
        xi += 1;
    }
    cur_fidx = 0 - 1;
    if f_skip == 1 {
        out_len = sv_out;
        gl_bytes = sv_gl;
        ginit_count = sv_ginit;
        used_fprint = sv_fp;
        used_oob = sv_oob;
        used_divz = sv_dz;
        used_noret = sv_nr;
        used_try = sv_try;
        used_uprint = sv_up;
        used_thread = sv_thr;
        mt_len = 0;
    }
    if mt_len > 0 {
        i64 mf = 0;
        while mf < mt_len {
            out_buf[out_len] = mt_buf[mf];
            out_len += 1;
            mf += 1;
        }
        mt_len = 0;
    }
    f_void = f_void + 0;
}

// a global: TYPE name; / TYPE name = literal; / TYPE name[N];
void parse_global(char^ name) {
    i64 g_elem = ty_elem;
    i64 g_width = ty_width;
    i64 g_ptr = ty_ptr;
    i64 g_tid = ty_tid;
    i64 g_dyn = ty_dyn;
    if is_nest_dyn(g_dyn) { die_help("a global array of arrays is not built yet", "make it in main and give it to the functions"); }
    if tok_is("@") {
        // int reg @ 0x40020014;   a variable at a fixed address of the machine (a register of the hardware): no place is given to it in the global area,
        // and every read and every write in the text is one access that is not joined, moved, repeated or left out
        next();
        i64 g_at = parse_const();
        if cf_flag == 1 { die("an address (a whole number) was expected after @"); }
        if g_dyn != 0 || (g_width >= 16 && g_ptr == 0) || g_elem == 6 || g_elem == 7 || g_tid == 90 || g_tid == 91 { die_help("only a whole number, a pointer, a bool or a char can be at an address", "a float or a struct at an address is not built yet; use a whole number and read the bits"); }
        if g_at < 0 { die("the address must not be negative"); }
        if tok_is("=") { die_help("a variable at an address has no start value", "it is a register of the machine: write it in a function (main or the start of the program)"); }
        i64 g_size = size_of(g_width);
        if g_ptr != 0 { g_size = 8; }
        if g_at % g_size != 0 { die_help("the address is not a multiple of the size of the variable", "a register of 4 bytes is at an address that is a multiple of 4"); }
        ty_tid = g_tid;
        i64 g_saved = gl_bytes;
        add_global(name, 0, g_width, 8, g_ptr);
        gl_bytes = g_saved;
        goff[gcount - 1] = g_at;
        gabs[gcount - 1] = 1;
        expect(";");
        return;
    }
    if tok_is("[") {
        i64 g_count = parse_dims();
        i64 g_nd = dim_nd;
        i64 g_s1 = dim_s1;
        i64 g_s2 = dim_s2;
        i64 g_str = 0;
        i64 g_list = 0 - 1;
        if tok_is("=") {
            next();
            if tok_is("{") {
                // double dist[3] = {1.0, 2.0, 3.0};   constants only
                if g_nd != 1 { die("only a one-dimensional array can start from a list of values"); }
                if g_elem >= 16 && g_ptr == 0 { die("an array of structs cannot start from a list of values yet"); }
                if g_elem == 6 { die_help("a global float array cannot start from a list of values", "use double, or set it in main"); }
                g_list = count_values_from(0);
                if g_list < 0 { die_help("a } was expected", "a '{' was opened and is not closed; check the braces above this place"); }
                if g_count < 0 { g_count = g_list; }
                if g_list > g_count { die_help("more values than the array can hold", "make the array bigger or give fewer values"); }
            } else {
            if tok_kind != T_STR { die("a string was expected"); }
            if size_of(g_elem) != 1 { die_help("only a char array can start from a string", "write char name[N] = \"text\"; for other arrays give a list {{a, b, c}}"); }
            if g_nd != 1 { die("only a one-dimensional array can start from a string"); }
            g_str = 1;
            if g_count < 0 { g_count = tok_str_len + 1; }
            if tok_str_len + 1 > g_count { die_help("the string does not fit in the array", "make the char array bigger: the text and its end mark (0) must fit"); }
            }
        } else {
            if g_count < 0 { die_help("an array size (a number) was expected", "write the number of elements between [ ]: int a[10]"); }
            expect(";");
        }
        ty_tid = g_tid;
        add_global(name, 1, g_elem, g_count * size_of(g_elem), g_ptr);
        gnd[gcount - 1] = g_nd;
        gst1[gcount - 1] = g_s1;
        gst2[gcount - 1] = g_s2;
        if g_list >= 0 {
            i64 gl_off = goff[gcount - 1];
            i64 gl_es = size_of(g_elem);
            i64 gl_tid = g_tid;
            if g_ptr != 0 { gl_tid = 0; }
            next();                      // the {
            i64 gl_i = 0;
            i64 gl_word = 0;
            while !tok_is("}") {
                i64 gv = parse_const();
                i64 gl_at = gl_off + gl_i * gl_es;
                if cf_flag == 1 {
                    if g_tid != 91 { die("a float constant needs a double array"); }
                    if gfi_count >= 4096 * tbl_mult { die("too many global float initializers"); }
                    if pass_no >= 2 {
                        gfi_off[gfi_count] = gl_at;
                        gfi_mant[gfi_count] = cf_mant;
                        gfi_exp[gfi_count] = cf_exp;
                        gfi_neg[gfi_count] = cf_neg;
                        gfi_f32[gfi_count] = 0;
                        gfi_count += 1;
                    }
                } else {
                    if g_ptr == 0 { check_assign(gl_tid); }
                    if g_elem == 2 || g_elem == 11 { gv = gv & 255; }
                    if g_elem == 12 { gv = gv & 4294967295; }
                    if g_elem == 1 { gv = (gv & 255) xor 128; gv = gv - 128; gv = gv & 255; }
                    if g_elem == 4 { gv = gv & 4294967295; }
                    if g_elem == 5 { gv = (gv & 65535) xor 32768; gv = gv - 32768; gv = gv & 65535; }
                    if g_elem == 14 { gv = gv & 65535; }
                    if gl_es == 8 {
                        if gv != 0 { add_ginit(gl_at, gv); }
                    } else {
                        // small elements: the 8 bytes around are put together and stored once
                        gl_word = gl_word | (gv << ((gl_at % 8) * 8));
                        if (gl_at + gl_es) % 8 == 0 {
                            if gl_word != 0 { add_ginit(gl_at + gl_es - 8, gl_word); }
                            gl_word = 0;
                        }
                    }
                }
                gl_i += 1;
                if gl_i > g_count { die_help("more values than the array can hold", "make the array bigger or give fewer values"); }
                if tok_is(",") { next(); } else { break; }
            }
            if !tok_is("}") { die("} expected at the end of the list of values"); }
            if gl_es < 8 && gl_word != 0 {
                add_ginit(((gl_off + gl_i * gl_es - 1) / 8) * 8, gl_word);
            }
            next();
            expect(";");
        }
        if g_elem >= 16 && g_str == 0 && pass_no >= 2 && struct_has_init(g_elem - 16) {
            if gsi_count >= 4096 * tbl_mult { die("too many global structs with init()"); }
            gsi_off[gsi_count] = goff[gcount - 1];
            gsi_s[gsi_count] = g_elem - 16;
            gsi_n[gsi_count] = g_count;
            gsi_count += 1;
        }
        if g_str == 1 {
            i64 g_w = 0;
            while g_w * 8 < g_count {
                i64 g_chunk = str_chunk(g_w * 8);
                if g_chunk != 0 { add_ginit(goff[gcount - 1] + g_w * 8, g_chunk); }
                g_w += 1;
            }
            next();
            expect(";");
        }
        return;
    }
    if g_dyn != 0 {
        // a global dynamic array starts as null
        ty_tid = 99;
        ty_dyn = g_dyn;
        add_global(name, 3, 8, 8, 0);
        expect(";");
        return;
    }
    ty_tid = g_tid;
    if g_width >= 16 && g_ptr == 0 {
        // a global struct (init() runs at startup)
        warn_static_only(g_width - 16);
        add_global(name, 0, g_width, ssize[g_width - 16], 0);
        if pass_no >= 2 && struct_has_init(g_width - 16) {
            if gsi_count >= 4096 * tbl_mult { die("too many global structs with init()"); }
            gsi_off[gsi_count] = goff[gcount - 1];
            gsi_s[gsi_count] = g_width - 16;
            gsi_n[gsi_count] = 1;
            gsi_count += 1;
        }
        expect(";");
        return;
    }
    add_global(name, 0, g_width, 8, g_ptr);
    if tok_is("=") {
        next();
        i64 value = parse_const();
        if cf_flag == 1 {
            if g_tid != 90 && g_tid != 91 { die("a float constant needs a float or double variable"); }
            if gfi_count >= 4096 * tbl_mult { die("too many global float initializers"); }
            if pass_no >= 2 {
                gfi_off[gfi_count] = goff[gcount - 1];
                gfi_mant[gfi_count] = cf_mant;
                gfi_exp[gfi_count] = cf_exp;
                gfi_neg[gfi_count] = cf_neg;
                gfi_f32[gfi_count] = 0;
                if g_tid == 90 { gfi_f32[gfi_count] = 1; }
                gfi_count += 1;
            }
            expect(";");
            return;
        }
        if g_ptr == 0 { check_assign(g_tid); }
        if g_width == 2 || g_width == 11 { value = value & 255; }
        if g_width == 12 { value = value & 4294967295; }
        if g_width == 1 { value = (value & 255) xor 128; value = value - 128; }
        if g_width == 4 { value = (value & 4294967295) xor 2147483648; value = value - 2147483648; }
        if g_width == 5 { value = (value & 65535) xor 32768; value = value - 32768; }
        if g_width == 14 { value = value & 65535; }
        if value != 0 { add_ginit(goff[gcount - 1], value); }
    }
    expect(";");
}

// impl Name for Type { methods }  (spec 138 A3): the interface Name is added to a struct that exists already; the methods are plain methods of that struct
// (written here instead of inside it). A call through a bound of a generic (`T largest<T impl Name>`) is static; a pointer `Name^` to it is NOT possible,
// because the table of the methods is made with the struct (write `struct Type impl Name` for that).
i64^ imp_ty;                         // the struct and the interface of each `impl ... for ...` (spec 138)
i64^ imp_it;
i64 imp_count;

bool type_has_itf(i64 sd, i64 ib) {
    if sparent[sd] > 0 && sparent[sd] - 1 == ib && sitf[ib] == 1 { return true; }
    i64 k = 0;
    while k < imp_count {
        if imp_ty[k] == sd && imp_it[k] == ib { return true; }
        k += 1;
    }
    return false;
}

void parse_impl_for() {
    next();                              // impl
    if tok_kind != T_IDENT { die("the name of an interface was expected after impl"); }
    i64 ib = find_struct(tok_text);
    if ib < 0 || sitf[ib] == 0 { die_help("impl names an interface (itf) that is not known here", "write the itf before it:  itf Shape { double area(self); }"); }
    next();
    if !tok_is("for") { die_help("for was expected after the name of the interface", "write  impl Shape for Circle { ... }"); }
    next();
    if tok_kind != T_IDENT { die("the name of a struct was expected after for"); }
    i64 sd = find_struct(tok_text);
    if sd < 0 { die_help("impl ... for: this type is not a struct that is known here", "only a struct can get an interface this way for now (a number type cannot yet); write the struct before it"); }
    if sitf[sd] == 1 { die("an interface cannot get an interface"); }
    next();
    expect("{");
    while !tok_is("}") {
        if tok_kind == T_EOF { die_help("} expected", "a '{' was opened and is not closed; check the braces above this place"); }
        i64 is_static = 0;
        if tok_is("static") { is_static = 1; next(); }
        if tok_kind == T_IDENT && tok_is("fn") && lambda_fn_ahead_name() { str_copy(tok_text, "i32", 8); }
        else if tok_kind == T_IDENT && tok_is("fnv") && lambda_fn_ahead_name() { str_copy(tok_text, "void", 8); }
        else if tok_kind == T_IDENT && tok_is("fnf") && lambda_fn_ahead_name() { str_copy(tok_text, "float", 8); }
        else if tok_kind == T_IDENT && tok_is("fnd") && lambda_fn_ahead_name() { str_copy(tok_text, "double", 8); }
        parse_type();
        if tok_kind != T_IDENT { die_help("the name of a method was expected", "write the type, the name and the parameters:  double area(self) { ... }"); }
        char m_name[256];
        str_copy(@m_name, tok_text, 256);
        next();
        if !tok_is("(") { die_help("a method was expected: ( after the name", "an impl block holds methods only (no fields)"); }
        str_copy(d_fname, sname + sd * 64, 64);
        str_copy(d_fname + str_len(d_fname), "__", 4);
        str_copy(d_fname + str_len(d_fname), @m_name, 100);
        fn_self_struct = sd;
        if is_static == 1 { fn_self_struct = 0 - 1; }
        parse_function();
    }
    expect("}");
    accept(";");
    if pass_no == 1 {
        if imp_count >= 1024 { die("too many impl ... for blocks (1024 at most)"); }
        imp_ty[imp_count] = sd;
        imp_it[imp_count] = ib;
        imp_count += 1;
    }
    if pass_no >= 2 {
        i64 ik = 0;
        while ik < svcnt[ib] {
            char imn[160];
            str_copy(@imn, sname + sd * 64, 64);
            append_text(@imn, "__");
            append_text(@imn, svname + (ib * 32 + ik) * 64);
            if find_func(@imn) < 0 { die_name("this impl does not write a method of its interface (a default method of the itf is used by `struct X impl Name` only, for now: write every method here)", svname + (ib * 32 + ik) * 64); }
            ik += 1;
        }
    }
}

// struct Name { TYPE field; TYPE field[N]; [static] RET method([self,] params) { ... } }
i64 st_packed = 0;                   // 1 while a `packed struct` is read: no filling between the fields, the size is the sum (spec 133)

void parse_struct() {
    i64 is_itf = 0;
    if tok_is("itf") { is_itf = 1; }
    next();                              // "struct" or "itf"
    if tok_kind != T_IDENT { die("a struct name was expected"); }
    i64 sd = find_struct(tok_text);
    if pass_no == 1 {
        if sd >= 0 { die_name("this struct already exists", tok_text); }
        if scount >= 384 { die_help("too many structs (384 at most; the instances of generic structs count)", "the codes that tell the type of a value hold a struct number below 400: the limit is lifted when the codes are made wider (docs/plan-parts.md L2b)"); }
        sd = scount;
        str_copy(sname + sd * 64, tok_text, 64);
        sfirst[sd] = fldcount;
        snf[sd] = 0;
        ssize[sd] = 8;
        sitf[sd] = is_itf;
        scount += 1;
    }
    if sd < 0 { die("internal: struct not registered"); }
    next();
    i64 off = 0;
    if pass_no == 1 { sparent[sd] = 0; svoff[sd] = 0; svcnt[sd] = 0; }
    i64 via_impl = 0;
    if tok_is(":") || tok_is("impl") {
        if tok_is("impl") { via_impl = 1; }
        // struct Dog : Animal { ... }: the fields of the base come first (the same places), then the fields of Dog; a Dog uses the methods of the base
        next();
        if tok_kind != T_IDENT { die_help("the name of the base struct was expected after the colon", "write struct Dog : Animal { ... }"); }
        i64 bs = find_struct(tok_text);
        if bs < 0 { die_help("the base struct is not known here", "the base struct must be written before the struct that inherits from it"); }
        if bs == sd { die("a struct cannot inherit from itself"); }
        if via_impl == 1 && sitf[bs] == 0 { die_help("impl names an interface (itf), and this is a struct", "declare it with itf, or write struct Dog : Base"); }
        if pass_no == 1 {
            sparent[sd] = bs + 1;
            i64 bi = sfirst[bs];
            i64 bend = sfirst[bs] + snf[bs];
            while bi < bend {
                if fldcount >= 8192 * tbl_mult { die("too many struct fields"); }
                i64 dx = fldcount;
                str_copy(fldname + dx * 64, fldname + bi * 64, 64);
                fldcode[dx] = fldcode[bi];
                fldoff[dx] = fldoff[bi];
                fldkind[dx] = fldkind[bi];
                fldptr[dx] = fldptr[bi];
                fldtid[dx] = fldtid[bi];
                fldnd[dx] = fldnd[bi];
                fldst1[dx] = fldst1[bi];
                fldst2[dx] = fldst2[bi];
                fldcnt[dx] = fldcnt[bi];
                flddyn[dx] = flddyn[bi];
                fldcount += 1;
                snf[sd] += 1;
                bi += 1;
            }
        }
        off = ssize[bs];
        if pass_no == 1 {
            svoff[sd] = svoff[bs];                         // the pointer to the table is at the same place; the list of virtual methods is the base's
            svcnt[sd] = svcnt[bs];
            i64 vk = 0;
            while vk < svcnt[bs] {
                str_copy(svname + (sd * 32 + vk) * 64, svname + (bs * 32 + vk) * 64, 64);
                vk += 1;
            }
        }
        next();
        if tok_is("impl") { die_help("a struct has one base or one interface in this version", "write struct Dog impl Speaker { ... } or struct Dog : Animal { ... }; several interfaces are planned"); }
    }
    expect("{");
    if pass_no >= 2 && svcnt[sd] > 0 {
        // the table of the virtual methods of this struct is a global array (filled when the program starts)
        char vtn[80];
        str_copy(@vtn, "__vtab_", 16);
        append_text(@vtn, sname + sd * 64);
        ty_tid = 0;
        ty_dyn = 0;
        add_global(@vtn, 1, 8, svcnt[sd] * 8, 0);
    }
    while !tok_is("}") {
        if tok_kind == T_EOF { die_help("} expected", "a '{' was opened and is not closed; check the braces above this place"); }
        i64 is_static = 0;
        i64 is_virtual = 0;
        i64 is_override = 0;
        op_pending = 0;
        if tok_is("virtual") { is_virtual = 1; next(); }
        else if tok_is("override") { is_override = 1; next(); }
        else if is_itf == 1 && !tok_is("static") && !tok_is("operator") { is_virtual = 1; }          // in an itf every method is virtual and has no body
        if tok_is("operator") {
            op_pending = 1;              // operator vec3 add(self, vec3 o) { ... }: usable as a + b
            next();
        }
        if tok_is("static") {
            is_static = 1;
            next();
        }
        // `fn name(...)` returns int and `fnv name(...)` returns nothing in a struct too (docs/syntax-design.md 111); a field or a method that is called fn / fnv is not touched when no ( follows
        if tok_kind == T_IDENT && tok_is("fn") && lambda_fn_ahead_name() { str_copy(tok_text, "i32", 8); }
        else if tok_kind == T_IDENT && tok_is("fnv") && lambda_fn_ahead_name() { str_copy(tok_text, "void", 8); }
        else if tok_kind == T_IDENT && tok_is("fnf") && lambda_fn_ahead_name() { str_copy(tok_text, "float", 8); }
        else if tok_kind == T_IDENT && tok_is("fnd") && lambda_fn_ahead_name() { str_copy(tok_text, "double", 8); }
        parse_type();
        if tok_kind != T_IDENT { die_help("a field or method name was expected", "write the name after the dot"); }
        char m_name[256];
        str_copy(@m_name, tok_text, 256);
        i64 f_code = ty_elem;
        i64 f_wid = ty_width;
        i64 f_ptr = ty_ptr;
        i64 f_tid = ty_tid;
        i64 f_dynf = ty_dyn;
        next();
        if tok_is("(") && is_virtual == 0 && is_override == 0 && is_static == 0 && sparent[sd] > 0 && sitf[sparent[sd] - 1] == 1 && virt_slot(sd, @m_name) >= 0 { is_override = 1; }       // a method of a struct that implements an itf: no word needed
        if tok_is("(") && (is_virtual == 1 || is_override == 1) {
            if is_static == 1 { die("a static function cannot be virtual"); }
            i64 vs0 = virt_slot(sd, @m_name);
            i64 nbase = 0;
            if sparent[sd] > 0 { nbase = svcnt[sparent[sd] - 1]; }
            if vs0 >= nbase { vs0 = 0 - 1; }                // declared by this struct itself (the same struct is read more than once)
            if is_virtual == 1 && vs0 >= 0 { die_name("this method is virtual in a base struct already: write override", @m_name); }
            if is_override == 1 && vs0 < 0 { die_name("override: no virtual method of this name in a base struct", @m_name); }
            if is_virtual == 1 && virt_slot(sd, @m_name) < 0 {
                if svcnt[sd] >= 32 { die("a struct can have 32 virtual methods at most"); }
                if svoff[sd] == 0 {
                    // the first virtual method of the family: the pointer to the table of the methods is a hidden field (8 bytes) here
                    if fldcount >= 8192 * tbl_mult { die("too many struct fields"); }
                    off = (off + 7) / 8 * 8;
                    i64 vx = fldcount;
                    str_copy(fldname + vx * 64, "__vt", 64);
                    fldcode[vx] = 8;
                    fldoff[vx] = off;
                    fldkind[vx] = 0;
                    fldptr[vx] = 0;
                    fldtid[vx] = 0;
                    fldnd[vx] = 1;
                    fldst1[vx] = 0;
                    fldst2[vx] = 0;
                    fldcnt[vx] = 1;
                    flddyn[vx] = 0;
                    svoff[sd] = off + 1;
                    off += 8;
                    fldcount += 1;
                    snf[sd] += 1;
                }
                str_copy(svname + (sd * 32 + svcnt[sd]) * 64, @m_name, 64);
                svcnt[sd] += 1;
            }
        }
        if tok_is("(") {
            str_copy(d_fname, sname + sd * 64, 64);
            str_copy(d_fname + str_len(d_fname), "__", 4);
            str_copy(d_fname + str_len(d_fname), @m_name, 100);
            fn_self_struct = sd;
            if is_static == 1 { fn_self_struct = 0 - 1; }
            if is_virtual == 1 { abs_body_ok = 1; }
            abs_semi = 0;
            parse_function();
            if abs_semi == 0 && is_itf == 1 && is_virtual == 1 {
                i64 sl = virt_slot(sd, @m_name);
                if sl >= 0 { svbody[sd * 32 + sl] = 1; }          // a default method: the body is in the itf
            }
            abs_body_ok = 0;
            continue;
        }
        i64 f_kind = 0;
        i64 f_count = 1;
        i64 f_nd = 1;
        i64 f_s1 = 0;
        i64 f_s2 = 0;
        i64 f_store = f_wid;
        if f_tid == 1 && f_ptr == 0 { f_store = 3; }       // a bool field takes one byte
        if tok_is("[") {
            f_kind = 1;
            f_count = parse_dims();
            if f_count < 0 { die("a field array needs a size"); }
            f_nd = dim_nd;
            f_s1 = dim_s1;
            f_s2 = dim_s2;
            f_store = f_code;
        }
        expect(";");
        if pass_no == 1 {
            if fldcount >= 8192 * tbl_mult { die("too many struct fields"); }
            i64 f_size = size_of(f_store);
            i64 f_align = f_size;
            if f_store >= 16 || f_align > 8 { f_align = 8; }
            if f_ptr != 0 && f_kind == 0 { f_size = 8; f_align = 8; f_store = 8; }
            if st_packed == 1 { f_align = 1; }
            off = (off + f_align - 1) / f_align * f_align;
            i64 fx = fldcount;
            str_copy(fldname + fx * 64, @m_name, 64);
            fldcode[fx] = f_store;
            if f_kind == 0 && f_ptr == 0 && f_wid == 8 && f_tid != 1 { fldcode[fx] = 8; }       // a bool field stays one byte (code 3): it was read and written with 8 bytes over its neighbours
            fldoff[fx] = off;
            fldkind[fx] = f_kind;
            fldptr[fx] = f_ptr;
            fldtid[fx] = f_tid;
            if f_ptr != 0 { fldtid[fx] = 0; }
            fldnd[fx] = f_nd;
            fldst1[fx] = f_s1;
            fldst2[fx] = f_s2;
            fldcnt[fx] = f_count;
            if is_nest_dyn(f_dynf) { die_help("a field that is an array of arrays is not built yet", "use  struct Row { int[] v; }  and a Row[] field"); }
            flddyn[fx] = f_dynf;
            if f_dynf != 0 {
                fldkind[fx] = 3;
                fldcode[fx] = 8;
                fldtid[fx] = 99;
                fldptr[fx] = 0;
            }
            off += f_size * f_count;
            fldcount += 1;
            snf[sd] += 1;
        }
    }
    expect("}");
    accept(";");
    if pass_no >= 2 && svcnt[sd] > 0 && sitf[sd] == 0 {
        char vin[80];
        str_copy(@vin, sname + sd * 64, 64);
        append_text(@vin, "__init");
        if find_func(@vin) < 0 { die_name("a struct with virtual methods needs a method  void init(self) { }  (it sets the pointer to the table of the methods; a derived struct needs its own)", sname + sd * 64); }
    }
    if pass_no >= 2 && sitf[sd] == 0 && sparent[sd] > 0 && sitf[sparent[sd] - 1] == 1 {
        // struct Dog impl Speaker: every method of the interface must be written
        i64 ik = 0;
        while ik < svcnt[sd] {
            char imn[160];
            str_copy(@imn, sname + sd * 64, 64);
            append_text(@imn, "__");
            append_text(@imn, svname + (sd * 32 + ik) * 64);
            if find_func(@imn) < 0 && svbody[(sparent[sd] - 1) * 32 + ik] == 0 { die_name("this struct does not write a method of its interface", svname + (sd * 32 + ik) * 64); }
            ik += 1;
        }
    }
    if pass_no == 1 { ssize[sd] = (off + 7) / 8 * 8; if st_packed == 1 { ssize[sd] = off; } }
    st_packed = 0;
    if pass_no == 1 && ssize[sd] == 0 { ssize[sd] = 8; }
}


// ------------------------------------------------- sections of variables (decision 134.2)
// -layout FILE has one line for each section:   section .name at ADDRESS      (# starts a comment; the number is decimal or 0x...)
// A variable written as  section(".name") int x;  gets the next place of that section (its address is fixed like `int x @ ADDRESS;`, nothing is loaded:
// it has no start value). Not built yet: `after .other` and `align` in the layout file, and `section` for functions (they need the assembler to write several parts).
char^ lay_buf;
char^ lay_name;                 // 16 sections, 32 bytes each
i64^ lay_addr;
i64^ lay_cur;                    // the next free address of each section
i64 lay_n;
i64 lay_loaded;

i64 lay_num(i64 p, i64 e) {
    i64 v = 0;
    if p + 1 < e && lay_buf[p] == '0' && lay_buf[p + 1] == 'x' {
        p += 2;
        while p < e {
            i64 c = lay_buf[p];
            i64 d = 0 - 1;
            if c >= '0' && c <= '9' { d = c - '0'; }
            else if c >= 'a' && c <= 'f' { d = c - 'a' + 10; }
            else if c >= 'A' && c <= 'F' { d = c - 'A' + 10; }
            if d < 0 { die("-layout: a bad number in the address"); }
            v = v * 16 + d;
            p += 1;
        }
        return v;
    }
    while p < e {
        if lay_buf[p] < '0' || lay_buf[p] > '9' { die("-layout: a bad number in the address"); }
        v = v * 10 + (lay_buf[p] - '0');
        p += 1;
    }
    return v;
}

i64^ lay_has_at;
i64^ lay_after;                  // index + 1 of the section named after `after`, 0 = none
i64^ lay_alignv;

// is the text lay_buf[ws..we) the word w?
bool lay_is(i64 ws, i64 we, char^ w) {
    i64 n = 0;
    while w[n] != 0 { n += 1; }
    if we - ws != n { return false; }
    i64 k = 0;
    while k < n { if lay_buf[ws + k] != w[k] { return false; } k += 1; }
    return true;
}

i64 lay_find_n(i64 ws, i64 we) {
    i64 i = 0;
    while i < lay_n {
        i64 k = 0;
        while k < we - ws && lay_name[i * 32 + k] == lay_buf[ws + k] { k += 1; }
        if k == we - ws && lay_name[i * 32 + k] == 0 { return i; }
        i += 1;
    }
    return 0 - 1;
}

void layout_load() {
    lay_loaded = 1;
    if x_layout == null { die_help("section(\"name\") needs a layout file", "give the addresses of the sections with  -layout FILE  (a line: section .name at 0x40000000)"); }
    i64 n = read_file(x_layout, lay_buf, 16383);
    if n < 0 { die("-layout: the file cannot be read"); }
    lay_buf[n] = 10;
    i64 p = 0;
    while p < n {
        i64 e = p;
        while lay_buf[e] != 10 { e += 1; }
        i64 ws[16]; i64 we[16]; i64 wc = 0;
        i64 q = p;
        while q < e && wc < 16 {
            while q < e && (lay_buf[q] == ' ' || lay_buf[q] == 9 || lay_buf[q] == 13) { q += 1; }
            if q >= e || lay_buf[q] == '#' { break; }
            ws[wc] = q;
            while q < e && lay_buf[q] != ' ' && lay_buf[q] != 9 && lay_buf[q] != 13 { q += 1; }
            we[wc] = q;
            wc += 1;
        }
        if wc > 0 {
            if !lay_is(ws[0], we[0], "section") { die("-layout: a line starts with the word section"); }
            if wc < 4 { die_help("-layout: the line is  section .name at ADDRESS  or  section .name after .other [align N]", "at least a name and one of at, after"); }
            if lay_n >= 16 { die("-layout: at most 16 sections"); }
            if we[1] - ws[1] > 31 { die("-layout: the name of a section is at most 31 characters"); }
            i64 k = 0;
            while k < we[1] - ws[1] { lay_name[lay_n * 32 + k] = lay_buf[ws[1] + k]; k += 1; }
            lay_name[lay_n * 32 + k] = 0;
            lay_has_at[lay_n] = 0; lay_after[lay_n] = 0; lay_alignv[lay_n] = 0; lay_addr[lay_n] = 0;
            i64 w = 2;
            while w < wc {
                if lay_is(ws[w], we[w], "at") && w + 1 < wc { lay_addr[lay_n] = lay_num(ws[w + 1], we[w + 1]); lay_has_at[lay_n] = 1; }
                else if lay_is(ws[w], we[w], "after") && w + 1 < wc {
                    i64 af = lay_find_n(ws[w + 1], we[w + 1]);
                    if af < 0 { die_help("-layout: after names a section that is not above this line", "write the sections in the order of the memory: the first one has at"); }
                    lay_after[lay_n] = af + 1;
                }
                else if lay_is(ws[w], we[w], "align") && w + 1 < wc { lay_alignv[lay_n] = lay_num(ws[w + 1], we[w + 1]); }
                else { die_help("-layout: a word that is not known", "a line is  section .name  then  at ADDRESS,  after .other,  align N"); }
                w += 2;
            }
            if lay_has_at[lay_n] == 0 && lay_after[lay_n] == 0 { die("-layout: a section needs at ADDRESS or after .other"); }
            lay_cur[lay_n] = lay_addr[lay_n];
            lay_n += 1;
        }
        p = e + 1;
    }
}

void layout_reset() {
    i64 i = 0;
    while i < lay_n { lay_cur[i] = lay_addr[i]; i += 1; }
}

// the address for a variable of `size` bytes in the section sec_want (and the next place moves on)
i64 section_place(i64 size, i64 al) {
    if lay_loaded == 0 { layout_load(); }
    i64 i = 0;
    while i < lay_n {
        if str_eq((lay_name + (i * 32)), sec_want) {
            if lay_has_at[i] == 0 { die_help("a variable is in a section that has no address", "a section of variables needs  at ADDRESS  in the layout file (after is for the code of functions)"); }
            i64 a = lay_cur[i];
            if al < 1 { al = 1; }
            a = (a + al - 1) / al * al;
            lay_cur[i] = a + size;
            return a;
        }
        i += 1;
    }
    die_help("the section is not in the layout file", "add a line  section NAME at ADDRESS  to the file of -layout");
    return 0;
}

void parse_top_item() {
    if tok_kind == T_IDENT && tok_is("asm") && asm_block_ahead() { read_asm_block(); return; }
    pool_statement(true);                    // pool<T> name;  becomes  Pool<T> name;  (a global pool is sized in main with name.size(n, grow))
    fn_naked = 0;
    fn_noreturn = 0;
    fn_interrupt = 0;
    fn_align = 0;
    fn_export = 0;
    fn_local = 0;
    sec_want[0] = 0;
    while tok_is("section") && lc(0) == '(' { next(); next(); if tok_kind != T_STR || tok_str_len < 1 || tok_str_len > 31 { die("section(\"name\") takes a name of 1 to 31 characters"); } str_copy(sec_want, tok_str, 32); next(); if !tok_is(")") { die(") expected after section(\"name\""); } next(); }
    while tok_is("naked") || tok_is("noreturn") || tok_is("interrupt") || tok_is("isr") || tok_is("align") || tok_is("export") || tok_is("local") {
        if tok_is("export") { fn_export = 1; }
        else if tok_is("local") { fn_local = 1; }
        else if tok_is("naked") { fn_naked = 1; }
        else if tok_is("noreturn") { fn_noreturn = 1; }
        else if tok_is("interrupt") || tok_is("isr") { fn_interrupt = 1; }          // isr is the word the owner chose (134.3); interrupt is the older name of the same
        else {
            next();
            expect("(");
            if tok_kind != T_NUM || tok_num < 4 || tok_num > 4096 || (tok_num & (tok_num - 1)) != 0 { die("align(N) takes a power of two from 4 to 4096"); }
            fn_align = tok_num;
            next();
            if !tok_is(")") { die(") expected after align(N"); }
        }
        next();
    }
    // Jex (docs/syntax-design.md 111): `fn name(...)` returns int, `fnv name(...)` returns nothing; only where a function can start
    if tok_kind == T_IDENT && tok_is("fn") { str_copy(tok_text, "i32", 8); }
    else if tok_kind == T_IDENT && tok_is("fnv") { str_copy(tok_text, "void", 8); }
    else if tok_kind == T_IDENT && tok_is("fnf") { str_copy(tok_text, "float", 8); }
    else if tok_kind == T_IDENT && tok_is("fnd") { str_copy(tok_text, "double", 8); }
    parse_type();
    if tok_kind != T_IDENT { die_found("the name of the function", "write the name after the return type:  int name(...) { ... }"); }
    str_copy(d_fname, tok_text, 256);
    next();
    if tok_is("(") {
        parse_function();
        return;
    }
    if tok_is("{") && !(ty_void == 0 && ty_ptr == 0 && false) {
        // `int main {` : a function whose ( ) are missing
        soft_error_here("a function needs ( ) after its name (write  int main() {  ), the body is read as if they were there");
        fn_noparen = 1;
        parse_function();
        return;
    }
    if fn_naked == 1 || fn_noreturn == 1 || fn_interrupt == 1 || fn_export == 1 { die("naked, noreturn, interrupt and export are for functions"); }
    if ty_void == 1 && ty_ptr == 0 { die_help("a variable cannot be void", "void is only for functions that give no value; use int, double, ... for a variable"); }
    i64 sg_align = fn_align;
    fn_align = 0;
    if sec_want[0] != 0 {
        // a variable in a section: it gets a fixed address, no start value (it is not loaded)
        i64 sg_k = 0;
        while lc(sg_k) != ';' && lc(sg_k) != 0 { if lc(sg_k) == '=' && lc(sg_k + 1) != '=' { die_help("a variable in a section has no start value", "a section is not loaded: write the value in a function"); } sg_k += 1; }
        i64 sg_saved = gl_bytes;
        i64 sg_n0 = gcount;
        parse_global(d_fname);
        i64 sg_delta = gl_bytes - sg_saved;
        gl_bytes = sg_saved;
        i64 sg_gi = sg_n0;
        while sg_gi < gcount {
            i64 sg_sz = sg_delta;
            i64 sg_al = sg_align;
            if sg_al == 0 { sg_al = 8; if sg_sz < 8 { sg_al = sg_sz; } if sg_al < 1 { sg_al = 1; } }
            goff[sg_gi] = section_place(sg_sz, sg_al);
            gabs[sg_gi] = 1;
            sg_gi += 1;
        }
        sec_want[0] = 0;
        return;
    }
    if sg_align != 0 { gl_bytes = (gl_bytes + sg_align - 1) / sg_align * sg_align; }       // align(N) before a variable: its place in the global area starts at a multiple of N
    parse_global(d_fname);
}

// one top-level item (generic declarations and the instances an item needs are handled first)
// at the top level of a file: does the token start a statement (while, if, cout ..., or `name = ...;` / `name(...);`) instead of an item?
bool top_statement_follows() {
    if tok_kind != T_IDENT { return false; }
    if tok_is("while") || tok_is("if") || tok_is("for") || tok_is("loop") || tok_is("switch") || tok_is("return") || tok_is("break") || tok_is("continue") { return true; }
    if tok_is("cout") || tok_is("cerr") || tok_is("cin") || tok_is("coutf") || tok_is("cinf") || tok_is("defer") || tok_is("try") || tok_is("throw") { return true; }
    if find_struct(tok_text) >= 0 || find_enum(tok_text) >= 0 || at_type() { return false; }
    // a name that is not a type, then = or ( : an assignment or a call
    i64 k = 0;
    while lc(k) == ' ' || lc(k) == 9 { k += 1; }
    i64 c = lc(k);
    if c == '=' && lc(k + 1) != '=' { return true; }
    if c == '(' { return find_func(tok_text) >= 0 || lookup_var(tok_text); }
    if (c == '+' || c == '-') && lc(k + 1) == c { return true; }
    return false;
}

// alias Busy = Spinner;  (spec 139): a second name for a type that exists already; the name is the same type everywhere. Made as a #define of the
// compiler: the text of the type replaces the name where it is read. A struct or a function with the name of the alias is an error.
void parse_alias() {
    next();
    if tok_kind != T_IDENT { die_help("alias: the new name was expected", "write  alias Busy = Spinner;"); }
    char al_name[64];
    str_copy(@al_name, tok_text, 64);
    if find_struct(@al_name) >= 0 || find_func(@al_name) >= 0 { die_name("alias: a struct or a function has this name already", @al_name); }
    next();
    if !tok_is("=") { die_help("alias: = was expected after the new name", "write  alias Busy = Spinner;"); }
    char^ b = src_bufs + cur_base;
    i64 q = cur_pos;
    while q < cur_len && b[q] != ';' && b[q] != 10 { q += 1; }
    if q >= cur_len || b[q] != ';' { die_help("alias: ; was expected at the end of the line", "write  alias Busy = Spinner;"); }
    i64 st = cur_pos;
    while st < q && is_space(b[st]) { st += 1; }
    i64 en = q;
    while en > st && is_space(b[en - 1]) { en -= 1; }
    if en <= st { die_help("alias: the type was expected after =", "write  alias Busy = Spinner;"); }
    char al_val[256];
    if en - st >= 250 { die("alias: the type is too long"); }
    i64 z = 0;
    while st + z < en { al_val[z] = b[st + z]; z += 1; }
    al_val[z] = 0;
    add_define(@al_name, @al_val);
    cur_pos = q + 1;
    next();
}

void parse_one_item() {
    gen_item();
    if tok_kind == T_EOF { return; }
    if tok_is("import") {
        lex_import();
    } else if tok_is("enum") {
        parse_enum();
    } else if tok_is("packed") {
        next();
        if !tok_is("struct") { die_help("packed must be followed by struct", "write packed struct Name { ... }"); }
        st_packed = 1;
        parse_struct();
    } else if tok_is("async") && is_letter(lc_after_space_lex()) && find_func("async") < 0 && find_struct("async") < 0 {
        // async RESULT name(...) { ... }: a function that may be started with spawn and waited for with await (spec 130.3). It is
        // an ordinary function today: spawn runs it on a thread of the library tasks, so the word only marks the intention.
        next();
        return;
    } else if tok_is("alias") && is_letter(lc_after_space_lex()) && find_func("alias") < 0 && find_struct("alias") < 0 {
        parse_alias();
    } else if tok_is("impl") && is_letter(lc_after_space_lex()) {
        parse_impl_for();
    } else if tok_is("struct") || tok_is("itf") {
        parse_struct();
    } else if tok_is("using") {
        parse_using();
    } else if tok_is("abi") {
        parse_abi();
    } else if tok_is("device") {
        parse_device();
    } else if tok_is("frame") {
        parse_frame();
    } else if tok_is("_") {
        // _.name { ... }: a block with a name, a function without parameters made of low-level statements; call it with  _.name;
        next();
        expect(".");
        if tok_kind != T_IDENT { die("a name was expected after _.  (_.name { ... })"); }
        str_copy(d_fname, "__blk_", 256);
        append_text(d_fname, tok_text);
        next();
        if !tok_is("{") { die("{ was expected after _.name"); }
        ty_void = 1; ty_ptr = 0; ty_dyn = 0; ty_tid = 0; ty_elem = 0;
        fn_naked = 1;
        fn_noreturn = 0;
        fn_interrupt = 0;
        fn_align = 0;
        blk_virtual = 1;
        parse_function();
    } else {
        if top_statement_follows() {
            die_help("a statement cannot be written here, outside a function", "lines like this run inside a function: write  int main() {  before them and  }  after them");
        }
        parse_top_item();
    }
    gen_lambdas();                       // the lambdas written in this item become functions now
    gen_pending();                       // so do the generic instances found by a call without <...>
}

void parse_program() {
    while tok_kind != T_EOF {
        if recover_on != 1 {
            parse_one_item();
        } else {
            i64 at = cur_pos;
            bool bad = false;
            try {
                parse_one_item();
            } catch (re) {
                bad = true;
            }
            if bad {
                gen_pending_busy = 0;                    // an error inside an instance leaves the loop of gen_pending
                cur_in_func = 0;
                loop_depth = 0;
                try_depth = 0;
                cond_depth = 0;
                recover_skip();
                if cur_pos == at && tok_kind != T_EOF { next(); }
                if tok_is("}") { next(); }       // a '}' with no block to close
            }
        }
    }
}

// the entry point: sets x28 (the global area), keeps the initial sp (argc /
// argv live there), stores the global initial values, then runs main
// division by zero: throw the text (the caller used bl; the exception routine does not return here)
// a function ended without return (the value would be junk): throw
void emit_noret_helper() {
    emit_line("j2k_noret:");
    if x_nostd == 1 {                                  // no runtime to say it: the program ends with the code 252
        emit_line("mov x0, 252");
        emit_line("mov x8, 94");
        emit_line("svc 0");
        return;
    }
    place_text("a function ended without returning a value", 42);
    emit_line("b __panic");
}

void emit_divzero_helper() {
    emit_line("j2k_divzero:");
    if x_nostd == 1 {                                  // no runtime to say it: the program ends with the code 254
        emit_line("mov x0, 254");
        emit_line("mov x8, 94");
        emit_line("svc 0");
        return;
    }
    place_text("division by zero", 16);
    emit_line("b __panic");
}

// SIGSEGV (a null pointer, or a stack that ran out): say so and stop (the handler runs on its own stack)
char^ segv_text;
// writes  text  and the value that the line `load` puts in x5, as 16 hexadecimal digits and a newline, to the standard error
void emit_segv_hex(char^ text, i64 n, char^ load, i64 k) {
    emit_text_chunks(text, n);
    emit_line("mov x0, 2");
    emit_line("add x1, sp, #0");
    ins_n("mov x2, ", n);
    emit_line("mov x8, 64");
    emit_line("svc 0");
    emit_line(load);
    emit_line("add x6, sp, #64");
    emit_line("mov x7, 15");
    emit_str("j2k_sh");
    emit_int(k);
    emit_line("a:");
    emit_line("mov x11, 15");
    emit_line("and x10, x5, x11");
    emit_line("cmp x10, 10");
    emit_str("b.lt j2k_sh");
    emit_int(k);
    emit_line("b");
    emit_line("add x10, x10, #87");
    emit_str("b j2k_sh");
    emit_int(k);
    emit_line("c");
    emit_str("j2k_sh");
    emit_int(k);
    emit_line("b:");
    emit_line("add x10, x10, #48");
    emit_str("j2k_sh");
    emit_int(k);
    emit_line("c:");
    emit_line("add x12, x6, x7");
    emit_line("strb x10, [x12, #0]");
    emit_line("lsr x5, x5, #4");
    emit_line("sub x7, x7, #1");
    emit_line("cmp x7, 0");
    emit_str("b.ge j2k_sh");
    emit_int(k);
    emit_line("a");
    emit_line("mov x10, 10");
    emit_line("strb x10, [x6, #16]");
    emit_line("mov x0, 2");
    emit_line("add x1, sp, #64");
    emit_line("mov x2, 17");
    emit_line("mov x8, 64");
    emit_line("svc 0");
}

void emit_segv_handler() {
    str_copy(segv_text, "runtime error: segmentation fault (null pointer, stack overflow, or a write to read-only data)\n", 120);
    if opt_debug == 1 { str_copy(segv_text, "runtime error: segmentation fault (null pointer, stack overflow, a memory block used after free or past its end, or a write to read-only data)\n", 190); }
    i64 n = str_len(segv_text);
    emit_line("j2k_segv:");
    emit_line("sub sp, sp, #128");
    emit_line("mov x20, x1");                  // the siginfo and the saved state (SA_SIGINFO)
    emit_line("mov x21, x2");
    if x_nostd == 0 { rt_call("__flush"); }          // (-nostd: no runtime, nothing was buffered)
    // an address near the stack pointer (64 KB either side) = the stack ran out; anything else = a null pointer, a freed block, read-only data
    emit_line("ldr x5, [x21, #432]");
    emit_line("ldr x6, [x20, #16]");
    emit_line("sub x7, x6, x5");
    emit_line("mov x9, 65536");
    emit_line("add x7, x7, x9");
    emit_line("mov x9, 131072");
    emit_line("cmp x7, x9");
    emit_line("b.hs j2k_segv_plain");
    str_copy(segv_text, "runtime error: stack overflow (a function calls itself too deep, or an array on the stack is too big)\n", 120);
    i64 n2 = str_len(segv_text);
    emit_text_chunks(segv_text, n2);
    emit_line("mov x0, 2");
    emit_line("add x1, sp, #0");
    emit_str("mov x2, ");
    emit_int(n2);
    emit_nl();
    emit_line("mov x8, 64");
    emit_line("svc 0");
    emit_line("b j2k_segv_tail");
    emit_line("j2k_segv_plain:");
    str_copy(segv_text, "runtime error: segmentation fault (null pointer, or a write to read-only data)\n", 120);
    if opt_debug == 1 { str_copy(segv_text, "runtime error: segmentation fault (null pointer, a memory block used after free or past its end, or a write to read-only data)\n", 160); }
    n = str_len(segv_text);
    emit_text_chunks(segv_text, n);
    emit_line("mov x0, 2");
    emit_line("add x1, sp, #0");
    emit_str("mov x2, ");
    emit_int(n);
    emit_nl();
    emit_line("mov x8, 64");
    emit_line("svc 0");
    emit_line("j2k_segv_tail:");
    if opt_debug == 1 {
        // where it happened: "  pc 0x..." and "  address 0x..." (16 hexadecimal digits each)
        emit_segv_hex("  pc 0x", 7, "ldr x5, [x21, #440]", 1);
        emit_segv_hex("  address 0x", 12, "ldr x5, [x20, #16]", 2);
        emit_segv_hex("  caller (x30) 0x", 17, "ldr x5, [x21, #424]", 3);
    }
    emit_line("mov x0, 139");
    emit_line("mov x8, 94");
    emit_line("svc 0");
}

// the values the global variables start with (and the constants of the floats and the structs), the pages that are made read-only:
// the same for a program (at its start) and for a library (when it is loaded)
// 1 when some struct has virtual methods (then main, on ARM32, is made from text: it begins by filling the tables)
i64 any_virtual() {
    i64 k = 0;
    while k < scount {
        if svcnt[k] > 0 { return 1; }
        k += 1;
    }
    return 0;
}

// the tables of the virtual methods: the address of the method of every slot (of the struct itself, or of the base it takes it from).
// On ARM32 the start of the program only copies numbers into the global area, so main fills the tables when it begins.
void emit_vtable_fill() {
    i64 vts = 0;
    while vts < scount {
        if svcnt[vts] > 0 {
            char vtn[80];
            str_copy(@vtn, "__vtab_", 16);
            append_text(@vtn, sname + vts * 64);
            i64 vg = find_global(@vtn);
            i64 vk = 0;
            while vg >= 0 && vk < svcnt[vts] {
                char vfull[128];
                i64 vf = find_method_in(vts, svname + (vts * 32 + vk) * 64, @vfull);
                if vf >= 0 {
                    emit_str("adr x9, ");
                    emit_line(@vfull);
                    ins_mem("str", "x9", "x28", goff[vg] + vk * 8);
                }
                vk += 1;
            }
        }
        vts += 1;
    }
}

void emit_global_init() {
    if (x_target != 32 && x_target != 64) { emit_vtable_fill(); }
    i64 i = 0;
    while i < ginit_count {
        ins_n("mov x9, ", ginit_val[i]);
        ins_mem("str", "x9", "x28", ginit_off[i]);
        i += 1;
    }
    i64 gf_k = 0;
    while gf_k < gfi_count {
        ins_n("mov x0, ", gfi_mant[gf_k]);
        emit_line("scvtf d0, x0");
        if gfi_exp[gf_k] != 0 {
            i64 gf_p = 1;
            i64 gf_i = 0;
            i64 gf_e = gfi_exp[gf_k];
            if gf_e < 0 { gf_e = 0 - gf_e; }
            if gf_e <= 18 {
                while gf_i < gf_e {
                    gf_p = gf_p * 10;
                    gf_i += 1;
                }
                ins_n("mov x1, ", gf_p);
                emit_line("scvtf d1, x1");
            } else {
                ins_n("mov x1, ", pow10_bits(gf_e));
                emit_line("fmov d1, x1");
            }
            if gfi_exp[gf_k] < 0 {
                emit_line("fdiv d0, d0, d1");
            } else {
                emit_line("fmul d0, d0, d1");
            }
        }
        if gfi_neg[gf_k] == 1 { emit_line("fneg d0, d0"); }
        if gfi_f32[gf_k] == 1 {
            emit_line("fcvt s0, d0");
            emit_line("fmov w0, s0");
        } else {
            emit_line("fmov x0, d0");
        }
        ins_mem("str", "x0", "x28", gfi_off[gf_k]);
        gf_k += 1;
    }
    i64 gi_k = 0;
    while gi_k < gsi_count {
        i64 gi_n = 0;
        while gi_n < gsi_n[gi_k] {
            ins_n("add x0, x28, #", gsi_off[gi_k] + gi_n * ssize[gsi_s[gi_k]]);
            emit_str("bl ");
            emit_str(sname + gsi_s[gi_k] * 64);
            emit_line("__init");
            gi_n += 1;
        }
        gi_k += 1;
    }
    // #pragma read: the pages of the read-only variables are made not writable (after every initial value is stored)
    i64 ro_i = 0;
    while ro_i < gcount {
        if gro[ro_i] == 1 {
            i64 ro_len = gro_s[ro_i];
            ins_n("mov x0, ", gro_a[ro_i] + 4095);
            emit_line("add x0, x28, x0");
            emit_line("lsr x0, x0, #12");
            emit_line("lsl x0, x0, #12");
            ins_n("mov x2, ", gro_a[ro_i] + ro_len);
            emit_line("add x2, x28, x2");
            emit_line("lsr x2, x2, #12");
            emit_line("lsl x2, x2, #12");
            emit_line("sub x1, x2, x0");
            emit_line("mov x2, 1");
            emit_line("mov x8, 226");
            emit_line("svc 0");
        }
        ro_i += 1;
    }
}

// -l: no start. Every function marked `export` gets an entry that follows the C rules of the platform: it keeps x27 and x28
// (the registers the generated code keeps for itself), points x28 at the global area of the library (the .bss, label j2k_gl) and
// calls the function. The arguments (x0 .. x7, d0 .. d7) and the result stay where they are.
void emit_lib_stub() {
    // the function the loader runs first: it gives the variables of the library their first values (the same code as the start of a program)
    emit_line(".init j2k_lib_init");
    emit_line("j2k_lib_init:");
    emit_line("sub sp, sp, #32");
    emit_line("str x30, [sp, #0]");
    emit_line("str x28, [sp, #8]");
    emit_line("str x27, [sp, #16]");
    emit_line("adr x28, j2k_gl");
    emit_line("add x27, x28, #72");
    if find_func("__heap_tables") >= 0 { rt_call("__heap_tables"); }
    emit_global_init();
    emit_line("mov x9, 2");                       // the output of a library is not buffered (nobody would flush it at the end)
    emit_line("str x9, [x28, #888]");
    emit_line("ldr x27, [sp, #16]");
    emit_line("ldr x28, [sp, #8]");
    emit_line("ldr x30, [sp, #0]");
    emit_line("add sp, sp, #32");
    emit_line("ret");
    i64 k = 0;
    while k < fcount {
        if fexport[k] == 1 && freach[k] == 1 {
            char^ en = fname + k * 64;
            if fnpar[k] > 8 { die_name("an export function takes 8 parameters at most", en); }
            i64 ci = 0;
            i64 cf = 0;
            i64 src[8];
            i64 isd[8];
            i64 pi = 0;
            while pi < fnpar[k] {
                i64 pt = fptid[k * 8 + pi];
                if fpstr[k * 8 + pi] == 1 || ((farr[k] >> pi) & 1) == 1 || pt >= 92 { die_name("an export function takes int, bool, char, pointers, float and double parameters (String, arrays and structs come later)", en); }
                if pt == 91 { isd[pi] = 1; src[pi] = cf; cf += 1; }
                else if pt == 90 { isd[pi] = 2; src[pi] = cf; cf += 1; }
                else { isd[pi] = 0; src[pi] = ci; ci += 1; }
                pi += 1;
            }
            if fvoid[k] == 0 && (fretstr[k] == 1 || fretdyn[k] != 0 || fret[k] >= 92) { die_name("an export function gives int, bool, char, a pointer, float or double (the other types come later)", en); }
            emit_str(".export ");
            emit_str(en);
            emit_str(" j2k_x_");
            emit_line(en);
            emit_str("j2k_x_");
            emit_str(en);
            emit_line(":");
            emit_line("sub sp, sp, #32");
            emit_line("str x30, [sp, #0]");
            emit_line("str x28, [sp, #8]");
            emit_line("str x27, [sp, #16]");
            emit_line("adr x28, j2k_gl");
            emit_line("add x27, x28, #72");
            // J2K gives parameter i in x_i (a double as its bits); C gives the integers in x0 .. and the doubles in d0 ..
            pi = fnpar[k] - 1;
            while pi >= 0 {
                if isd[pi] == 1 {
                    emit_str("fmov x");
                    emit_int(pi);
                    emit_str(", d");
                    emit_int(src[pi]);
                    emit_nl();
                } else if isd[pi] == 2 {                                  // a float: J2K keeps its 32 bits in w_i
                    emit_str("fmov w");
                    emit_int(pi);
                    emit_str(", s");
                    emit_int(src[pi]);
                    emit_nl();
                } else if src[pi] != pi {
                    emit_str("mov x");
                    emit_int(pi);
                    emit_str(", x");
                    emit_int(src[pi]);
                    emit_nl();
                }
                pi -= 1;
            }
            emit_str("bl ");
            emit_line(en);
            if fvoid[k] == 0 && fret[k] == 91 { emit_line("fmov d0, x0"); }
            if fvoid[k] == 0 && fret[k] == 90 { emit_line("fmov s0, w0"); }
            emit_line("ldr x27, [sp, #16]");
            emit_line("ldr x28, [sp, #8]");
            emit_line("ldr x30, [sp, #0]");
            emit_line("add sp, sp, #32");
            emit_line("ret");
        }
        k += 1;
    }
    emit_stub_tail();
}

// the start code of a machine without an OS (#target): the entry (`b j2k_start` is the first instruction of the program) comes here: the base of the global area
// and the stack are the RAM of the target, the global area is made zero, the values of the globals are stored, main runs, its result goes to the exit device
// a #target program has a small kernel under it (j2k_bare_svc below): memory from the heap, bytes to the console and from the input, the end to the exit device, so
// alloc, arrays, String, Arena, jout and jin work; what cannot work is a thread (one core, no scheduler)
void tg_check_reach() {
    i64 e = 0;
    while e < edge_count {
        char^ to = edge_to + e * 64;
        if str_eq(to, "__thread_start") || str_eq(to, "j2k_thread_start") {
            i64 f = edge_from[e];
            if f >= 0 && f < fcount && fbuiltin[f] == 0 {
                char msg[200];
                str_copy(@msg, "the function ", 200);
                append_text(@msg, fname + f * 64);
                append_text(@msg, " of a #target program starts a thread");
                die_help(@msg, "the machine has one core and no scheduler: tasks are written by the kernel (see docs/BARE.md)");
            }
        }
        e += 1;
    }
}

// the start code and the small kernel of a machine without an OS (#target). The runtime asks for the system with `svc 0` as on Linux; the assembler makes that a
// call of j2k_bare_svc, which knows the few calls that the runtime makes: mmap (a block of the heap, whole pages, zero), munmap / mprotect / yield / madvise
// (nothing), write (the bytes go to the console register), read (bytes from the input register, up to the end of the line), exit (the code goes to the exit device,
// then the CPU waits).
void emit_target_stub() {
    i64 kf = find_func("main");
    char^ kname = "main";
    if !str_eq(@tg_start, "main") { kf = find_func("j2k_kernel"); kname = "j2k_kernel"; }
    if kf < 0 { die_help("a #target program needs a main function", "main is called when the machine starts; #start NAME names another function"); }
    i64 heap_top = tg_ram + tg_ram_size - tg_stack;
    i64 heap_lo = (heap_top - tg_heap + 4095) / 4096 * 4096;       // whole pages (the first page keeps the state of the allocator)
    if tg_heap == 0 { heap_lo = 0; }
    bool heap_on = heap_lo > 0 && heap_top > heap_lo;
    emit_line("j2k_start:");
    ins_n("mov x28, ", tg_ram);
    emit_line("add x27, x28, #72");            // this thread's block (thrown text, try handlers)
    ins_n("mov x9, ", tg_ram + tg_ram_size);
    emit_line("mov sp, x9");
    // the FP / SIMD unit is trapped when a machine starts (CPACR_EL1): the compiler writes SIMD stores for plain loops, so the start code turns it on
    if opt_nofp == 0 {
        emit_line("mov x0, 3145728");
        emit_line("msr cpacr_el1, x0");
        emit_line("isb");
    }
    // the global area and the heap are zero
    i64 blocks = (gl_bytes + 15) / 16;
    if blocks > 0 {
        emit_line("mov x0, x28");
        ins_n("mov x1, ", blocks);
        emit_line("j2k_tz1:");
        emit_line("stp xzr, xzr, [x0, #0]");
        emit_line("add x0, x0, #16");
        emit_line("sub x1, x1, #1");
        emit_line("cbnz x1, j2k_tz1");
    }
    if heap_on {
        ins_n("mov x0, ", heap_lo);
        ins_n("mov x1, ", (heap_top - heap_lo) / 16);
        emit_line("j2k_tz2:");
        emit_line("stp xzr, xzr, [x0, #0]");
        emit_line("add x0, x0, #16");
        emit_line("sub x1, x1, #1");
        emit_line("cbnz x1, j2k_tz2");
        ins_n("mov x16, ", heap_lo);
        emit_line("add x17, x16, #4096");
        emit_line("str x17, [x16, #0]");
    }
    // argc() is 0: the word at the start of the global area points to an empty list of arguments
    emit_line("sub sp, sp, #32");
    emit_line("str xzr, [sp, #0]");
    emit_line("str xzr, [sp, #8]");
    emit_line("add x9, sp, #0");
    emit_line("str x9, [x28, #0]");
    emit_global_init();
    if heap_on && find_func("__heap_tables") >= 0 { rt_call("__heap_tables"); }      // the size classes of the heap
    // the heap asks the system for pieces of std_chunk bytes: on this machine a piece is an eighth of the heap
    i64 cg = find_global("std_chunk");
    if heap_on && cg >= 0 {
        i64 chunk = (tg_heap / 8) / 4096 * 4096;
        if chunk < 4096 { chunk = 4096; }
        ins_n("mov x9, ", chunk);
        emit_str("str x9, [x28, #");
        emit_int(goff[cg]);
        emit_line("]");
    }
    emit_str("bl ");
    emit_line(kname);
    if str_eq(kname, "j2k_kernel") {
        if fvoid[kf] == 1 { emit_line("mov x0, 0"); }          // a function without a result ends the machine with 0
        i64 ff = find_func("__flush");
        if ff >= 0 && freach[ff] == 1 && x_nostd == 0 {
            emit_line("mov x19, x0");
            emit_line("bl __flush");                            // what jout kept goes out
            emit_line("mov x0, x19");
        }
        emit_line("mov x8, 94");
        emit_line("svc 0");
    }
    emit_line("j2k_halt:");
    emit_line("wfi");
    emit_line("b j2k_halt");
    // the small kernel
    emit_line("j2k_bare_svc:");
    emit_line("cmp x8, 222");
    emit_line("b.eq j2k_bs_mmap");
    emit_line("cmp x8, 64");
    emit_line("b.eq j2k_bs_write");
    emit_line("cmp x8, 63");
    emit_line("b.eq j2k_bs_read");
    emit_line("cmp x8, 94");
    emit_line("b.eq j2k_bs_exit");
    emit_line("cmp x8, 93");
    emit_line("b.eq j2k_bs_exit");
    emit_line("cmp x8, 215");
    if find_func("os_unmap") >= 0 { emit_line("b.eq os_unmap"); } else { emit_line("b.eq j2k_bs_zero"); }          // os_unmap(address, length)
    emit_line("cmp x8, 226");
    emit_line("b.eq j2k_bs_zero");
    emit_line("cmp x8, 233");
    emit_line("b.eq j2k_bs_zero");
    emit_line("cmp x8, 124");
    emit_line("b.eq j2k_bs_zero");
    emit_line("mov x0, -38");
    emit_line("ret");
    emit_line("j2k_bs_zero:");
    emit_line("mov x0, 0");
    emit_line("ret");
    emit_line("j2k_bs_mmap:");
    if find_func("os_map") >= 0 { emit_line("b os_map"); }          // the program takes the memory over: os_map(address, length) gives a block or a negative number
    else if heap_on {
        ins_n("mov x16, ", heap_lo);
        emit_line("ldr x17, [x16, #0]");
        emit_line("add x0, x1, #4095");
        emit_line("lsr x0, x0, #12");
        emit_line("lsl x0, x0, #12");
        emit_line("add x0, x17, x0");
        ins_n("mov x16, ", heap_top);
        emit_line("cmp x0, x16");
        emit_line("b.hi j2k_bs_nomem");
        ins_n("mov x16, ", heap_lo);
        emit_line("str x0, [x16, #0]");
        emit_line("mov x0, x17");
        emit_line("ret");
    }
    emit_line("j2k_bs_nomem:");
    emit_line("mov x0, -12");
    emit_line("ret");
    emit_line("j2k_bs_write:");
    if find_func("os_write") >= 0 { emit_line("b os_write"); }          // os_write(file, buffer, count) gives the count
    else if tg_has_console == 1 {
        emit_line("sub sp, sp, #32");
        emit_line("stp x3, x4, [sp, #0]");
        emit_line("mov x3, x1");
        emit_line("mov x4, x2");
        ins_n("mov x16, ", tg_console);
        emit_line("j2k_bs_wl:");
        emit_line("cbz x4, j2k_bs_wd");
        emit_line("ldrb x17, [x3, #0]");
        emit_line("strb x17, [x16, #0]");
        emit_line("add x3, x3, #1");
        emit_line("sub x4, x4, #1");
        emit_line("b j2k_bs_wl");
        emit_line("j2k_bs_wd:");
        emit_line("ldp x3, x4, [sp, #0]");
        emit_line("add sp, sp, #32");
    }
    emit_line("mov x0, x2");
    emit_line("ret");
    emit_line("j2k_bs_read:");
    if find_func("os_read") >= 0 { emit_line("b os_read"); }            // os_read(file, buffer, count) gives the number of bytes
    else if tg_has_input == 1 {
        emit_line("sub sp, sp, #32");
        emit_line("stp x3, x4, [sp, #0]");
        emit_line("mov x3, x1");
        emit_line("mov x4, 0");
        ins_n("mov x16, ", tg_input);
        emit_line("j2k_bs_rl:");
        emit_line("cmp x4, x2");
        emit_line("b.hs j2k_bs_rd");
        emit_line("j2k_bs_rw:");
        emit_line("ldr x17, [x16, #24]");
        emit_line("and x17, x17, #16");
        emit_line("cbnz x17, j2k_bs_rw");
        emit_line("ldrb x17, [x16, #0]");
        emit_line("add x0, x3, x4");
        emit_line("strb x17, [x0, #0]");
        emit_line("add x4, x4, #1");
        emit_line("cmp x17, 10");
        emit_line("b.ne j2k_bs_rl");
        emit_line("j2k_bs_rd:");
        emit_line("mov x0, x4");
        emit_line("ldp x3, x4, [sp, #0]");
        emit_line("add sp, sp, #32");
        emit_line("ret");
    } else {
        emit_line("mov x0, 0");
        emit_line("ret");
    }
    emit_line("j2k_bs_exit:");
    if find_func("os_exit") >= 0 { emit_line("b os_exit"); }            // os_exit(code) ends the machine: it must not return
    else if tg_has_exit == 1 {
        ins_n("mov x16, ", tg_exit);
        emit_line("str x0, [x16, #0]");
    }
    emit_line("b j2k_halt");
    emit_stub_tail();                      // the names of the functions (when something asks for them) and the size of the global area
}

// is the word in the assembler text that was written so far?
bool out_has(char^ w) {
    i64 n = 0;
    while w[n] != 0 { n += 1; }
    i64 i = 0;
    while i + n <= out_len {
        if out_buf[i] == w[0] {
            i64 k = 1;
            while k < n && out_buf[i + k] == w[k] { k += 1; }
            if k == n { return true; }
        }
        i += 1;
    }
    return false;
}

void emit_start_stub() {
    i64 alt = (gl_bytes + 15) / 16 * 16;       // the stack of the SIGSEGV handler
    gl_bytes = alt + 32768;
    emit_line("j2k_start:");
    if x_dyn == 1 { emit_line("adr x28, j2k_gl"); } else { emit_line("mov x28, 268435456"); }
    emit_line("add x27, x28, #72");            // x27: this thread's block (thrown text, try handlers)
    emit_line("add x9, sp, #0");
    emit_line("str x9, [x28, #0]");
    // SIGSEGV handler: rt_sigaction(11, {j2k_segv, SA_ONSTACK}) and sigaltstack
    emit_line("sub sp, sp, #64");
    emit_line("adr x0, j2k_segv");
    emit_line("str x0, [sp, #0]");
    emit_line("mov x0, 134217732");          // SA_ONSTACK | SA_SIGINFO: the handler tells a stack that ran out from a null pointer     // SA_ONSTACK (and SA_SIGINFO in a -d build)
    emit_line("str x0, [sp, #8]");
    emit_line("mov x0, 0");
    emit_line("str x0, [sp, #16]");
    emit_line("str x0, [sp, #24]");
    emit_line("mov x0, 11");
    emit_line("add x1, sp, #0");
    emit_line("mov x2, 0");
    emit_line("mov x3, 8");
    emit_line("mov x8, 134");
    emit_line("svc 0");
    ins_n("mov x9, ", alt);
    emit_line("add x0, x28, x9");
    emit_line("str x0, [sp, #32]");
    emit_line("mov x0, 0");
    emit_line("str x0, [sp, #40]");
    emit_line("mov x0, 32768");
    emit_line("str x0, [sp, #48]");
    emit_line("add x0, sp, #32");
    emit_line("mov x1, 0");
    emit_line("mov x8, 132");
    emit_line("svc 0");
    emit_line("add sp, sp, #64");
    if x_nostd == 0 && find_func("__heap_tables") >= 0 { rt_call("__heap_tables"); }      // the size classes of the heap (a loop: the 282 values written in the source cost 2.2 KB in every program)
    emit_global_init();
    emit_line("b main");
    emit_stub_tail();
}

// the names of the functions (for the trace of a panic) and the size of the global area; the end of the text
void emit_stub_tail() {
    if used_fntab == 1 {
        // the names of the functions, for the trace that a panic prints
        emit_line("j2k_fntab:");
        i64 ft_i = 0;
        while ft_i < ft_count {
            emit_str(".quad ");
            emit_line(ft_names + ft_i * 64);
            emit_str(".quad j2k_fs");
            emit_int(ft_i);
            emit_nl();
            ft_i += 1;
        }
        emit_line(".quad 0");
        emit_line(".quad 0");
        ft_i = 0;
        while ft_i < ft_count {
            emit_str("j2k_fs");
            emit_int(ft_i);
            emit_line(":");
            emit_str(".asciz \"");
            emit_str(ft_names + ft_i * 64);
            emit_line("\"");
            ft_i += 1;
        }
    }
    emit_str(".bss ");
    emit_int(gl_bytes);
    emit_nl();
}

// the output routines that cout uses (always emitted; they only touch x0-x8)
void emit_print_helpers() {
    emit_line("j2k_print_int:");
    emit_line("sub sp, sp, #48");
    emit_line("str x30, [sp, #40]");
    emit_line("mov x1, 0");
    emit_line("cmp x0, 0");
    emit_line("b.ge j2k_pi1");
    emit_line("mov x2, 0");
    emit_line("sub x0, x2, x0");
    emit_line("mov x1, 1");
    emit_line("j2k_pi1:");
    emit_line("mov x3, 40");
    emit_line("mov x4, 10");
    emit_line("j2k_pi2:");
    emit_line("udiv x5, x0, x4");
    emit_line("mul x6, x5, x4");
    emit_line("sub x6, x0, x6");
    emit_line("add x6, x6, #48");
    emit_line("sub x3, x3, #1");
    emit_line("add x7, sp, #0");
    emit_line("add x7, x7, x3");
    emit_line("strb x6, [x7, #0]");
    emit_line("mov x0, x5");
    emit_line("cmp x0, 0");
    emit_line("b.ne j2k_pi2");
    emit_line("cmp x1, 0");
    emit_line("b.eq j2k_pi3");
    emit_line("sub x3, x3, #1");
    emit_line("add x7, sp, #0");
    emit_line("add x7, x7, x3");
    emit_line("mov x6, 45");
    emit_line("strb x6, [x7, #0]");
    emit_line("j2k_pi3:");
    emit_line("mov x2, 40");
    emit_line("sub x2, x2, x3");
    emit_line("add x1, sp, #0");
    emit_line("add x1, x1, x3");
    emit_line("ldr x0, [x28, #864]");
    emit_line("add x0, x0, #1");
    rt_call("__wr");
    emit_line("ldr x30, [sp, #40]");
    emit_line("add sp, sp, #48");
    emit_line("ret");
    emit_line("j2k_print_str:");
    emit_line("mov x1, x0");
    emit_line("mov x2, 0");
    emit_line("j2k_ps1:");
    emit_line("add x3, x1, x2");
    emit_line("ldrb x4, [x3, #0]");
    emit_line("cmp x4, 0");
    emit_line("b.eq j2k_ps2");
    emit_line("add x2, x2, #1");
    emit_line("b j2k_ps1");
    emit_line("j2k_ps2:");
    emit_line("ldr x0, [x28, #864]");
    emit_line("add x0, x0, #1");
    emit_line("b __wr");
    emit_line("j2k_print_char:");
    emit_line("sub sp, sp, #16");
    emit_line("str x30, [sp, #8]");
    emit_line("strb x0, [sp, #0]");
    emit_line("add x1, sp, #0");
    emit_line("ldr x0, [x28, #864]");
    emit_line("add x0, x0, #1");
    emit_line("mov x2, 1");
    rt_call("__wr");
    emit_line("ldr x30, [sp, #8]");
    emit_line("add sp, sp, #16");
    emit_line("ret");
}

// printing floats (only emitted when the program uses coutf: it needs the FP instructions)
void emit_fprint_helper() {
    emit_line("j2k_print_f64:");
    emit_line("sub sp, sp, #48");
    emit_line("str x30, [sp, #0]");
    emit_line("mov x1, 52");
    emit_line("lsr x2, x0, x1");
    emit_line("mov x3, 2047");
    emit_line("and x2, x2, x3");
    emit_line("cmp x2, x3");
    emit_line("b.ne j2k_pf_num");
    emit_line("mov x4, 4503599627370495");
    emit_line("and x4, x0, x4");
    emit_line("cmp x4, 0");
    emit_line("b.ne j2k_pf_nan");
    emit_line("mov x1, 63");
    emit_line("lsr x1, x0, x1");
    emit_line("cmp x1, 0");
    emit_line("b.eq j2k_pf_inf1");
    emit_line("mov x0, 45");
    emit_line("bl j2k_print_char");
    emit_line("j2k_pf_inf1:");
    emit_line("mov x0, 105");
    emit_line("bl j2k_print_char");
    emit_line("mov x0, 110");
    emit_line("bl j2k_print_char");
    emit_line("mov x0, 102");
    emit_line("bl j2k_print_char");
    emit_line("b j2k_pf_done");
    emit_line("j2k_pf_nan:");
    emit_line("mov x0, 110");
    emit_line("bl j2k_print_char");
    emit_line("mov x0, 97");
    emit_line("bl j2k_print_char");
    emit_line("mov x0, 110");
    emit_line("bl j2k_print_char");
    emit_line("b j2k_pf_done");
    emit_line("j2k_pf_num:");
    emit_line("mov x1, 63");
    emit_line("lsr x1, x0, x1");
    emit_line("cmp x1, 0");
    emit_line("b.eq j2k_pf_pos");
    emit_line("mov x5, 9223372036854775807");
    emit_line("and x0, x0, x5");
    emit_line("str x0, [sp, #8]");
    emit_line("mov x0, 45");
    emit_line("bl j2k_print_char");
    emit_line("ldr x0, [sp, #8]");
    emit_line("j2k_pf_pos:");
    emit_line("fmov d0, x0");
    emit_line("mov x1, 4890909195324358656");
    emit_line("fmov d1, x1");
    emit_line("fcmp d0, d1");
    emit_line("b.ge j2k_pf_big");
    emit_line("fcvtzs x1, d0");
    emit_line("scvtf d1, x1");
    emit_line("fsub d2, d0, d1");
    emit_line("mov x2, 1000000");
    emit_line("scvtf d3, x2");
    emit_line("fmul d2, d2, d3");
    emit_line("mov x3, 4602678819172646912");
    emit_line("fmov d4, x3");
    emit_line("fadd d2, d2, d4");
    emit_line("fcvtzs x2, d2");
    emit_line("mov x3, 1000000");
    emit_line("cmp x2, x3");
    emit_line("b.lt j2k_pf_nocarry");
    emit_line("sub x2, x2, x3");
    emit_line("add x1, x1, #1");
    emit_line("j2k_pf_nocarry:");
    emit_line("str x2, [sp, #16]");
    emit_line("mov x0, x1");
    emit_line("bl j2k_print_int");
    emit_line("mov x0, 46");
    emit_line("bl j2k_print_char");
    emit_line("mov x3, 100000");
    emit_line("str x3, [sp, #24]");
    emit_line("j2k_pf_loop:");
    emit_line("ldr x2, [sp, #16]");
    emit_line("ldr x3, [sp, #24]");
    emit_line("udiv x4, x2, x3");
    emit_line("mul x5, x4, x3");
    emit_line("sub x2, x2, x5");
    emit_line("str x2, [sp, #16]");
    emit_line("add x0, x4, #48");
    emit_line("bl j2k_print_char");
    emit_line("ldr x3, [sp, #24]");
    emit_line("mov x4, 10");
    emit_line("udiv x3, x3, x4");
    emit_line("str x3, [sp, #24]");
    emit_line("cmp x3, 0");
    emit_line("b.ne j2k_pf_loop");
    emit_line("b j2k_pf_done");
    emit_line("j2k_pf_big:");
    emit_line("mov x1, 4895412794951729152");
    emit_line("fmov d1, x1");
    emit_line("fcmp d0, d1");
    emit_line("b.ge j2k_pf_huge");
    emit_line("fcvtzu x0, d0");
    emit_line("bl j2k_print_uint");
    emit_line("mov x0, 46");
    emit_line("bl j2k_print_char");
    emit_line("mov x0, 48");
    emit_line("bl j2k_print_char");
    emit_line("mov x0, 48");
    emit_line("bl j2k_print_char");
    emit_line("mov x0, 48");
    emit_line("bl j2k_print_char");
    emit_line("mov x0, 48");
    emit_line("bl j2k_print_char");
    emit_line("mov x0, 48");
    emit_line("bl j2k_print_char");
    emit_line("mov x0, 48");
    emit_line("bl j2k_print_char");
    emit_line("b j2k_pf_done");
    emit_line("j2k_pf_huge:");
    emit_line("bl __Fp__huge");              // x0 still holds the bits of the value (the sign is written already)
    emit_line("j2k_pf_done:");
    emit_line("ldr x30, [sp, #0]");
    emit_line("add sp, sp, #48");
    emit_line("ret");
}

// text of the bounds error, written before the size
char^ oob_text;
i64 oob_len;

// store `text` (len bytes) at the stack pointer, 8 bytes at a time
void emit_text_chunks(char^ text, i64 len) {
    i64 k = 0;
    while k * 8 < len {
        i64 chunk = 0;
        i64 b = 7;
        while b >= 0 {
            chunk = chunk * 256;
            if k * 8 + b < len { chunk = chunk + text[k * 8 + b]; }
            b -= 1;
        }
        ins_n("mov x3, ", chunk);
        ins_mem("str", "x3", "sp", k * 8);
        k += 1;
    }
}

void emit_oob_chunks() {
    emit_text_chunks(oob_text, oob_len);
}

// -d : the routine that reports an index out of range (x1 = the array size)
void emit_oob_helper() {
    str_copy(oob_text, "runtime error: index out of bounds, array size is ", 64);
    oob_len = str_len(oob_text);
    emit_line("j2k_oob:");
    emit_line("sub sp, sp, #16");
    emit_line("stp x0, x1, [sp, #0]");
    rt_call("__flush");
    emit_line("ldp x0, x1, [sp, #0]");
    emit_line("add sp, sp, #16");
    emit_line("sub sp, sp, #160");
    emit_line("mov x6, x1");
    // the message text, 8 bytes at a time
    emit_oob_chunks();
    emit_line("mov x0, 2");
    emit_line("add x1, sp, #0");
    emit_str("mov x2, ");
    emit_int(oob_len);
    emit_nl();
    emit_line("mov x8, 64");
    emit_line("svc 0");
    emit_line("mov x3, 127");
    emit_line("mov x4, 10");
    emit_line("add x7, sp, #0");
    emit_line("add x7, x7, x3");
    emit_line("strb x4, [x7, #0]");
    emit_line("mov x0, x6");
    emit_line("j2k_oob1:");
    emit_line("sub x3, x3, #1");
    emit_line("udiv x1, x0, x4");
    emit_line("mul x2, x1, x4");
    emit_line("sub x2, x0, x2");
    emit_line("add x2, x2, #48");
    emit_line("add x7, sp, #0");
    emit_line("add x7, x7, x3");
    emit_line("strb x2, [x7, #0]");
    emit_line("mov x0, x1");
    emit_line("cmp x0, 0");
    emit_line("b.ne j2k_oob1");
    emit_line("mov x2, 128");
    emit_line("sub x2, x2, x3");
    emit_line("add x1, sp, #0");
    emit_line("add x1, x1, x3");
    emit_line("mov x0, 2");
    emit_line("mov x8, 64");
    emit_line("svc 0");
    emit_line("mov x0, 134");
    emit_line("mov x8, 94");
    emit_line("svc 0");
}

char^ exc_text;
i64 exc_len;

// try / throw: handler records live in the global block (depth at 80, thrown text at 72,
// records of 3 words from 88); a throw restores sp and x29 of the try and returns again
// to the instruction after its `bl j2k_try_enter`, now with x0 = 1
void emit_exc_helper() {
    str_copy(exc_text, "uncaught exception: ", 64);
    exc_len = str_len(exc_text);
    emit_line("j2k_try_enter:");
    emit_line("ldr x1, [x27, #8]");
    emit_line("cmp x1, 24");
    emit_line("b.ge j2k_exc_full");
    emit_line("mov x2, 32");
    emit_line("mul x2, x1, x2");
    emit_line("add x3, x27, #0");
    emit_line("add x3, x3, x2");
    emit_line("add x4, sp, #0");
    emit_line("str x4, [x3, #16]");
    emit_line("str x29, [x3, #24]");
    emit_line("str x30, [x3, #32]");
    emit_line("ldr x4, [x27, #784]");
    emit_line("str x4, [x3, #40]");
    emit_line("add x1, x1, #1");
    emit_line("str x1, [x27, #8]");
    emit_line("mov x0, 0");
    emit_line("ret");
    emit_line("j2k_exc_full:");
    emit_line("mov x0, 2");
    emit_line("mov x8, 94");
    emit_line("svc 0");
    emit_line("j2k_try_leave:");
    emit_line("ldr x1, [x27, #8]");
    emit_line("sub x1, x1, #1");
    emit_line("str x1, [x27, #8]");
    emit_line("ret");
    emit_line("j2k_throw:");
    emit_line("str x0, [x27, #0]");
    emit_line("ldr x1, [x27, #8]");
    emit_line("cmp x1, 0");
    emit_line("b.eq j2k_uncaught");
    emit_line("sub x1, x1, #1");
    emit_line("str x1, [x27, #8]");
    emit_line("mov x2, 32");
    emit_line("mul x2, x1, x2");
    emit_line("add x3, x27, #0");
    emit_line("add x3, x3, x2");
    // free what the frames that are left owned (the cleanup chain down to the head saved by the try)
    emit_line("sub sp, sp, #16");
    emit_line("str x3, [sp, #0]");
    emit_line("ldr x9, [x3, #40]");
    emit_line("str x9, [sp, #8]");
    emit_line("j2k_th1:");
    emit_line("ldr x5, [x27, #784]");
    emit_line("ldr x9, [sp, #8]");
    emit_line("cmp x5, x9");
    emit_line("b.eq j2k_th3");
    emit_line("cmp x5, 0");
    emit_line("b.eq j2k_th3");
    emit_line("ldr x6, [x5, #0]");
    emit_line("str x6, [x27, #784]");
    emit_line("ldr x7, [x5, #8]");
    emit_line("ldr x8, [x5, #16]");
    emit_line("ldr x10, [x5, #24]");
    emit_line("mov x0, x7");
    emit_line("cmp x10, 0");
    emit_line("b.ne j2k_th2");
    emit_line("ldr x0, [x7, #0]");
    emit_line("j2k_th2:");
    emit_line("cmp x10, 2");
    emit_line("b.ne j2k_th4");
    emit_line("mov x29, x7");               // a deferred statement works on the frame it was written in
    emit_line("j2k_th4:");
    emit_line("blr x8");
    emit_line("b j2k_th1");
    emit_line("j2k_th3:");
    emit_line("ldr x3, [sp, #0]");
    emit_line("add sp, sp, #16");
    emit_line("ldr x4, [x3, #16]");
    emit_line("ldr x29, [x3, #24]");
    emit_line("ldr x30, [x3, #32]");
    emit_line("add sp, x4, #0");
    emit_line("mov x0, 1");
    emit_line("ret");
    emit_line("j2k_uncaught:");
    emit_line("sub sp, sp, #16");
    emit_line("stp x0, x1, [sp, #0]");
    rt_call("__flush");
    emit_line("ldp x0, x1, [sp, #0]");
    emit_line("add sp, sp, #16");
    emit_line("mov x6, x0");
    emit_line("sub sp, sp, #64");
    emit_text_chunks(exc_text, exc_len);
    emit_line("mov x0, 2");
    emit_line("add x1, sp, #0");
    emit_str("mov x2, ");
    emit_int(exc_len);
    emit_nl();
    emit_line("mov x8, 64");
    emit_line("svc 0");
    emit_line("mov x2, 0");
    emit_line("j2k_unc1:");
    emit_line("add x3, x6, x2");
    emit_line("ldrb x4, [x3, #0]");
    emit_line("cmp x4, 0");
    emit_line("b.eq j2k_unc2");
    emit_line("add x2, x2, #1");
    emit_line("b j2k_unc1");
    emit_line("j2k_unc2:");
    emit_line("mov x0, 2");
    emit_line("mov x1, x6");
    emit_line("mov x8, 64");
    emit_line("svc 0");
    emit_line("mov x4, 10");
    emit_line("strb x4, [sp, #0]");
    emit_line("mov x0, 2");
    emit_line("add x1, sp, #0");
    emit_line("mov x2, 1");
    emit_line("mov x8, 64");
    emit_line("svc 0");
    emit_line("mov x0, 1");
    emit_line("mov x8, 94");
    emit_line("svc 0");
}

// printing an unsigned 64-bit number (only emitted when needed)
void emit_uprint_helper() {
    emit_line("j2k_print_uint:");
    emit_line("sub sp, sp, #48");
    emit_line("str x30, [sp, #40]");
    emit_line("mov x3, 40");
    emit_line("mov x4, 10");
    emit_line("j2k_pu1:");
    emit_line("udiv x5, x0, x4");
    emit_line("mul x6, x5, x4");
    emit_line("sub x6, x0, x6");
    emit_line("add x6, x6, #48");
    emit_line("sub x3, x3, #1");
    emit_line("add x7, sp, #0");
    emit_line("add x7, x7, x3");
    emit_line("strb x6, [x7, #0]");
    emit_line("mov x0, x5");
    emit_line("cmp x0, 0");
    emit_line("b.ne j2k_pu1");
    emit_line("mov x2, 40");
    emit_line("sub x2, x2, x3");
    emit_line("add x1, sp, #0");
    emit_line("add x1, x1, x3");
    emit_line("ldr x0, [x28, #864]");
    emit_line("add x0, x0, #1");
    rt_call("__wr");
    emit_line("ldr x30, [sp, #40]");
    emit_line("add sp, sp, #48");
    emit_line("ret");
}

// start a thread: x0 = function, x1 = argument, x2 = top of its stack, x3 = address of its id word,
// x4 = its thread block. clone(VM|FS|FILES|SIGHAND|SYSVSEM|THREAD|PARENT_SETTID|CHILD_CLEARTID);
// the child runs function(argument) on the new stack, then ends only itself (exit, not exit_group)
void emit_thread_helper() {
    emit_line("j2k_thread_start:");
    emit_line("sub x2, x2, #32");
    emit_line("str x0, [x2, #0]");
    emit_line("str x1, [x2, #8]");
    emit_line("str x4, [x2, #16]");
    emit_line("mov x6, x3");
    emit_line("mov x0, 3477248");
    emit_line("mov x1, x2");
    emit_line("mov x2, x6");
    emit_line("mov x3, 0");
    emit_line("mov x4, x6");
    emit_line("mov x8, 220");
    emit_line("svc 0");
    emit_line("cmp x0, 0");
    emit_line("b.ne j2k_ts_parent");
    emit_line("ldr x27, [sp, #16]");
    emit_line("ldr x9, [sp, #0]");
    emit_line("ldr x0, [sp, #8]");
    emit_line("blr x9");
    emit_line("mov x0, 0");
    emit_line("mov x8, 93");
    emit_line("svc 0");
    emit_line("j2k_ts_parent:");
    emit_line("ret");
}

// the struct copy routine: x0 = from, x3 = to, x2 = bytes (a multiple of 8)
void emit_copy_helper() {
    emit_line("j2k_copy16:");
    emit_line("j2k_copy:");
    emit_line("cmp x2, 8");
    emit_line("b.lt j2k_cp3");
    emit_line("j2k_cp1:");
    emit_line("ldr x4, [x0, #0]");
    emit_line("str x4, [x3, #0]");
    emit_line("add x0, x0, #8");
    emit_line("add x3, x3, #8");
    emit_line("sub x2, x2, #8");
    emit_line("cmp x2, 8");
    emit_line("b.ge j2k_cp1");
    emit_line("j2k_cp3:");
    emit_line("cmp x2, 0");
    emit_line("b.eq j2k_cp2");
    emit_line("ldrb x4, [x0, #0]");           // the end of a packed struct: byte by byte
    emit_line("strb x4, [x3, #0]");
    emit_line("add x0, x0, #1");
    emit_line("add x3, x3, #1");
    emit_line("sub x2, x2, #1");
    emit_line("b j2k_cp3");
    emit_line("j2k_cp2:");
    emit_line("ret");
}

bool in_func_stmt_ok() {
    return cur_in_func == 1;
}

// the tables of this file (made by tools/tables_to_reserve.py; a program that imports only this file calls it itself)
void tables_init_jc_stmt() {
    imp_ty = (i64^)tbl_get((1024) * 8);
    imp_it = (i64^)tbl_get((1024) * 8);
    gfi_off = (i64^)tbl_get((4096) * 8);
    gfi_mant = (i64^)tbl_get((4096) * 8);
    gfi_exp = (i64^)tbl_get((4096) * 8);
    gfi_neg = (i64^)tbl_get((4096) * 8);
    gfi_f32 = (i64^)tbl_get((4096) * 8);
    gsi_off = (i64^)tbl_get((4096) * 8);
    gsi_s = (i64^)tbl_get((4096) * 8);
    gsi_n = (i64^)tbl_get((4096) * 8);
    xp_pos = (i64^)tbl_get((128) * 8);
    xp_reg = (i64^)tbl_get((128) * 8);
    cp_src = (i64^)tbl_get((8) * 8);
    cp_dst = (i64^)tbl_get((8) * 8);
    cp_size = (i64^)tbl_get((8) * 8);
    cp_sidx = (i64^)tbl_get((8) * 8);
    loop_own = (i64^)tbl_get((64) * 8);
    loop_try = (i64^)tbl_get((64) * 8);
    brk_stack = (i64^)tbl_get((64) * 8);
    cont_stack = (i64^)tbl_get((64) * 8);
    for_tmp = (char^)tbl_get((65536) * 1);
    mt_buf = (char^)tbl_get((1048576) * 1);
    ul_out = (char^)tbl_get((400) * 1);
    nofree_warned = (i64^)tbl_get((2048) * 8);
    d_fname = (char^)tbl_get((256) * 1);
    ovr_names = (char^)tbl_get((2048) * 1);
    lay_buf = (char^)tbl_get((16384) * 1);
    lay_name = (char^)tbl_get((512) * 1);
    lay_addr = (i64^)tbl_get((16) * 8);
    lay_cur = (i64^)tbl_get((16) * 8);
    lay_has_at = (i64^)tbl_get((16) * 8);
    lay_after = (i64^)tbl_get((16) * 8);
    lay_alignv = (i64^)tbl_get((16) * 8);
    segv_text = (char^)tbl_get((192) * 1);
    oob_text = (char^)tbl_get((64) * 1);
    exc_text = (char^)tbl_get((64) * 1);
}
