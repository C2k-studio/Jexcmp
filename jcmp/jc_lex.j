// jc_lex.j -- part 2 of the J2K compiler written in J2K: the tokenizer.
//
// next() reads the next token into tok_kind / tok_text / tok_num / tok_str.
// Words (identifiers and keywords alike) are T_IDENT; the parser compares
// the text (tok_is("while")). Operators are T_OP with their text. A character
// literal is a T_NUM. "import" is handled here too: lex_import() switches to
// the named file and goes back to the importing file when it ends.

// ----------------------------------------------------- token kinds (as data)
i64 T_EOF = 0;
i64 T_IDENT = 1;
i64 T_NUM = 2;
i64 T_STR = 3;
i64 T_OP = 4;

// ------------------------------------------------------------ source buffers
// 16 nested files, each in its own 512 KB slice of src_bufs
char^ src_bufs;
i64 cur_base;                // start of the current file's slice
i64 cur_len;
i64 cur_pos;
i64 cur_line;
i64 cur_line_start;
i64 lx_depth;                // 0 = the main file
i64^ stk_pos;             // saved positions of the files below the current one
i64^ stk_line;
i64^ stk_ls;
i64^ stk_len;            // the length of the file below (so that returning to it does not need a scan of its whole text)
char^ lvl_name;         // path of the file at each level (16 x 128)
char^ inc_names;        // paths already imported (64 x 128)
i64 inc_count;
i64^ lvl_inst;            // 1 = the level is the text of a generic instance: its end is an end of items, not a return to the file below
i64 mt_pending;              // 1 after #multitask until the for loop it belongs to is parsed
i64 cpu_loaded;              // 1 once `import cpu` has been read
i64 simd_loaded;             // 1 once `import <simd>` has been read
i64^ lvl_lib;             // 1 for a level that is a built-in library (its warnings are not shown)
i64 vector_loaded;           // 1 once `import <vector>` has been read
i64 matrix_loaded;
i64 quat_loaded;
i64 cplx_loaded;
i64 stats_loaded;
i64 gfx_loaded;              // 1 once `#import <gfx>` has been read
i64 canvas_loaded;
i64 screen_loaded;
i64 tasks_loaded;             // 1 once the library tasks (spawn, await, chan, Task, Chan) was read: by `#import <tasks>` or by one of its words (gen_item)
i64 math_loaded;             // 1 once `#import <math>` has been read (using math::vector loads the parts)           // 1 once `import <matrix>` has been read
i64 std_loaded;              // 1 once `import std` has been read
i64 std_units;               // the units of the standard library that are read (bit n = unit n, see gen_std.sh): 511 = all

// ---------------------------------------------------------------- #define
char^ def_name;         // 256 names x 64
char^ def_val;         // 256 values x 256
i64 def_count;
char^ def_fc;             // 1: some #define name begins with this character (find_define answers "no" at once for the others)
i64 reserve_mask;            // #reserve x18, x19 ...: bit n = register xn is never used by the compiler (x18, x19 .. x25)

// a #define whose text is an arithmetic expression of several tokens (`2+3`, `N * 4 - 1`) is kept in parentheses, so that `N * 2` is
// `(2+3) * 2`, as everybody reads it (owner, 2026-10-15). Texts that are not an expression (a type, an argument list, a statement, a
// string, an assignment) stay as written.
bool define_is_expr(char^ s, i64 n) {
    if n < 3 { return false; }
    bool has_op = false;
    i64 depth = 0;
    i64 i = 0;
    while i < n {
        i64 c = s[i];
        if c == ',' || c == ';' || c == '{' || c == '}' || c == '"' || c == 39 || c == '=' || c == '[' || c == ']' || c == '#' || c == '@' || c == '^' || c == ':' || c == '?' { return false; }
        if c == '(' { depth += 1; }
        if c == ')' { depth -= 1; if depth < 0 { return false; } }
        if (c == '+' && i + 1 < n && s[i + 1] == '+') || (c == '-' && i + 1 < n && s[i + 1] == '-') { return false; }
        if c == '+' || c == '-' || c == '*' || c == '/' || c == '%' || c == '<' || c == '>' || c == '&' || c == '|' { has_op = true; }
        i += 1;
    }
    if depth != 0 || !has_op { return false; }
    // the first word must not be a keyword of a statement
    char w[16];
    i64 k = 0;
    i64 j = 0;
    while j < n && (s[j] == ' ' || s[j] == 9) { j += 1; }
    while j < n && k < 15 && ((s[j] >= 'a' && s[j] <= 'z') || (s[j] >= 'A' && s[j] <= 'Z') || s[j] == '_') {
        w[k] = s[j];
        k += 1;
        j += 1;
    }
    w[k] = 0;
    if str_eq(@w, "return") || str_eq(@w, "if") || str_eq(@w, "else") || str_eq(@w, "while") || str_eq(@w, "for") || str_eq(@w, "loop") || str_eq(@w, "switch") || str_eq(@w, "case") || str_eq(@w, "break") || str_eq(@w, "continue") || str_eq(@w, "goto") || str_eq(@w, "defer") || str_eq(@w, "throw") || str_eq(@w, "try") || str_eq(@w, "catch") || str_eq(@w, "cout") || str_eq(@w, "cerr") || str_eq(@w, "cin") { return false; }
    return true;
}

i64 find_define(char^ name) {
    char c0 = name[0];
    if def_fc[c0 & 255] == 0 { return -1; }
    i64 i = def_count - 1;                       // the newest first: a #define of a program replaces one that the compiler made
    while i >= 0 {
        if def_name[i * 64] == c0 && str_eq(def_name + i * 64, name) { return i; }
        i -= 1;
    }
    return -1;
}

// ---------------------------------------------------------------- the constants of the compiler and  #if ... #else ... #end
// A name that the compiler defines before the program is read (they are ordinary #define lines: the text replaces the name):
//   ARCH "arm64" | "arm32"   VERSION "1.2.39.0"   POINTER_BITS 64 | 32   BIG_ENDIAN 0   DEBUG 1 with -d, else 0
void add_define(char^ name, char^ val) {
    if def_count >= 2040 { return; }
    str_copy(def_name + def_count * 64, name, 64);
    def_fc[def_name[def_count * 64] & 255] = 1;
    str_copy(def_val + def_count * 256, val, 256);
    def_count += 1;
}

// ---------------------------------------------------------------- #target NAME { entry A; ram A S; stack S; heap S; console A; exit A; format elf|bin; }
// A machine without an OS (spec 120): the compiler writes the start code (the stack, the global area, `main`, the exit), the program is a raw file (as #!library).
// The values are also names for the program (TARGET_RAM, TARGET_CONSOLE ...): `char uart @ TARGET_CONSOLE;`
i64 tg_ram_size;
i64 tg_stack;
i64 tg_heap;
i64 tg_console;
i64 tg_exit;
i64 tg_has_console;
i64 tg_input;
i64 tg_has_input;
i64 tg_has_exit;
char^ tg_name;
char tg_start[64] = "main";            // the function where a #target program or a raw file starts (#start NAME)
i64 tg_start_set;

void tg_skip() {
    while true {
        i64 c = lc(0);
        if c == 32 || c == 9 || c == 10 || c == 13 { adv(); }
        else if c == '/' && lc(1) == '/' { while cur_pos < cur_len && lc(0) != 10 { adv(); } }
        else { return; }
    }
}

// a number: 123, 0x4000_0000, with the suffix K or M (x 1024, x 1048576)
i64 tg_number() {
    i64 v = 0;
    i64 nd = 0;
    if lc(0) == '0' && (lc(1) == 'x' || lc(1) == 'X') {
        adv();
        adv();
        while true {
            i64 c = lc(0);
            i64 d = 0 - 1;
            if c >= '0' && c <= '9' { d = c - '0'; }
            else if c >= 'a' && c <= 'f' { d = c - 'a' + 10; }
            else if c >= 'A' && c <= 'F' { d = c - 'A' + 10; }
            else if c == '_' { adv(); continue; }
            if d < 0 { break; }
            v = v * 16 + d;
            nd += 1;
            adv();
        }
    } else {
        while true {
            i64 c = lc(0);
            if c == '_' { adv(); continue; }
            if c < '0' || c > '9' { break; }
            v = v * 10 + (c - '0');
            nd += 1;
            adv();
        }
    }
    if nd == 0 { die_help("a number was expected in #target", "write an address (0x40000000) or a size (64K, 1M)"); }
    if lc(0) == 'K' || lc(0) == 'k' { v = v * 1024; adv(); }
    else if lc(0) == 'M' || lc(0) == 'm' { v = v * 1048576; adv(); }
    return v;
}

void tg_define(char^ name, i64 v) {
    char vb[32];
    i64 n = 0;
    char dg[24];
    i64 dn = 0;
    if v == 0 { dg[0] = '0'; dn = 1; }
    while v > 0 { dg[dn] = '0' + v % 10; dn += 1; v = v / 10; }
    while dn > 0 { dn -= 1; vb[n] = dg[dn]; n += 1; }
    vb[n] = 0;
    add_define(name, @vb);
}

// 1 when the word `fnos` is the first word on its line (the cursor is on its f)
bool fnos_at_line_start() {
    i64 q = cur_base + cur_pos - 1;
    while q >= cur_base && (src_bufs[q] == 32 || src_bufs[q] == 9) { q -= 1; }
    return q < cur_base || src_bufs[q] == 10;
}

void tg_read_block() {
    if x_target == 32 { die("#target is for ARM64 for now (the ARM32 and Thumb-2 targets of a board come later)"); }
    tg_skip();
    i64 k = 0;
    while is_alnum(lc(0)) || lc(0) == '_' {
        if k < 62 { tg_name[k] = lc(0); k += 1; }
        adv();
    }
    tg_name[k] = 0;
    if str_eq(tg_name, "bare") {                      // #target bare: the language only, no runtime (nostd_marker saw it); the rest of the line is ignored
        while lc(0) == 32 || lc(0) == 9 { adv(); }
        if lc(0) != '{' { x_nostd = 1; while lc(0) != 10 && lc(0) != 0 { adv(); } return; }
    }
    tg_skip();
    if lc(0) != '{' { die_help("a { was expected after the name of the target", "write  #target virt { entry 0x40000000; ram 0x40100000 1M; stack 64K; }"); }
    adv();
    tg_entry = 4194304;
    tg_ram = 268435456;
    tg_ram_size = 0;
    tg_stack = 65536;
    tg_heap = 0;
    tg_has_console = 0;
    tg_console = 0;
    tg_exit = 0;
    tg_input = 0;
    tg_has_input = 0;
    tg_has_exit = 0;
    tg_format = 0;
    while true {
        tg_skip();
        if lc(0) == '}' { adv(); break; }
        if cur_pos >= cur_len { die_help("the #target block is not closed", "end it with a }"); }
        char key[32];
        i64 kn = 0;
        while is_alnum(lc(0)) || lc(0) == '_' {
            if kn < 30 { key[kn] = lc(0); kn += 1; }
            adv();
        }
        key[kn] = 0;
        if kn == 0 { die_help("a word was expected in #target", "the words are: entry ram stack heap console input exit format"); }
        tg_skip();
        if str_eq(@key, "format") {
            char fw[16];
            i64 fun = 0;
            while is_alnum(lc(0)) { if fun < 14 { fw[fun] = lc(0); fun += 1; } adv(); }
            fw[fun] = 0;
            if str_eq(@fw, "elf") { tg_format = 0; }
            else if str_eq(@fw, "bin") { tg_format = 1; }
            else { die_help("the format of a target is elf or bin", "elf: a program that a loader (jemu, a bootloader) reads; bin: the bytes of the code only (a flash image)"); }
        } else if str_eq(@key, "cpu") {
            // cpu arm64;  the CPU of the machine (the block of an OS: fnos). Only arm64 has a start code for a machine today
            char cw[16];
            i64 cn = 0;
            while is_alnum(lc(0)) || lc(0) == '_' { if cn < 14 { cw[cn] = lc(0); cn += 1; } adv(); }
            cw[cn] = 0;
            if str_eq(@cw, "arm32") || str_eq(@cw, "x86_64") || str_eq(@cw, "x64") || str_eq(@cw, "riscv") { die_help("the start code of a machine is written for arm64 only so far", "write  cpu arm64;  (arm32 and x86_64 come with their own start code; the programs for Linux and Windows use  -target)"); }
            if !str_eq(@cw, "arm64") { die_help("the CPU of a machine is not known", "the CPU is arm64 (the others are not built yet)"); }
        } else if str_eq(@key, "start") {
            // start NAME;  the function where the program starts (the same as  #start NAME  outside the block; owner 2026-12-13: "say it in fnos")
            if !is_letter(lc(0)) { die_help("start needs the name of a function", "write  start kernel_main;"); }
            i64 sk2 = 0;
            while is_alnum(lc(0)) || lc(0) == '_' {
                if sk2 < 62 { tg_start[sk2] = lc(0); sk2 += 1; }
                adv();
            }
            tg_start[sk2] = 0;
            tg_start_set = 1;
        } else if str_eq(@key, "entry") { tg_entry = tg_number(); }
        else if str_eq(@key, "ram") { tg_ram = tg_number(); tg_skip(); tg_ram_size = tg_number(); }
        else if str_eq(@key, "stack") { tg_stack = tg_number(); }
        else if str_eq(@key, "heap") { tg_heap = tg_number(); }
        else if str_eq(@key, "console") { tg_console = tg_number(); tg_has_console = 1; }
        else if str_eq(@key, "input") { tg_input = tg_number(); tg_has_input = 1; }
        else if str_eq(@key, "exit") { tg_exit = tg_number(); tg_has_exit = 1; }
        else { die_name("a word of #target that is not known (cpu start entry ram stack heap console input exit format)", @key); }
        tg_skip();
        if lc(0) != ';' { die_help("a ; was expected after the value", "every line of the #target block ends with a ;"); }
        adv();
    }
    if tg_ram_size == 0 { die_help("the target has no RAM", "write  ram ADDRESS SIZE;  for example  ram 0x40100000 1M;"); }
    if tg_entry % 65536 != 0 { die_help("the entry address must be a multiple of 64K", "the file is mapped as a whole: 0x40000000, 0x08000000"); }
    if tg_ram % 4096 != 0 || tg_ram_size % 16 != 0 { die("the RAM starts at a multiple of 4096 and its size is a multiple of 16"); }
    if tg_stack + tg_heap + 4096 > tg_ram_size { die_help("the stack and the heap do not fit in the RAM", "make the RAM bigger or the stack and the heap smaller (the global area needs room too)"); }
    tg_on = 1;
    // the names of the target for the program
    tg_define("TARGET_ENTRY", tg_entry);
    tg_define("TARGET_RAM", tg_ram);
    tg_define("TARGET_RAM_SIZE", tg_ram_size);
    tg_define("TARGET_STACK", tg_stack);
    tg_define("TARGET_HEAP_SIZE", tg_heap);
    tg_define("TARGET_HEAP_START", tg_ram + tg_ram_size - tg_stack - tg_heap);
    tg_define("TARGET_STACK_TOP", tg_ram + tg_ram_size);
    tg_define("TARGET_CONSOLE", tg_console);          // 0 when the target has no console line (the library <os> writes nothing then)
    tg_define("TARGET_INPUT", tg_input);              // 0 when the target has no input line (Console::get gives -1 then)
    tg_define("TARGET_INPUT_FLAGS", tg_input + 24);   // the flags register of the input UART (bit 4: nothing to read)
    tg_define("TARGET_EXIT", tg_exit);
}

// ---------------------------------------------------------------- asm { ... }: lines of assembly written as they are (spec 120, the raw block)
// The block can stand in a function (best a naked one: the compiler has no register in it) or between functions (a table of vectors). Every line, or every part
// between `;`, goes to the assembler as it is. A `//` ends a line with a comment. Braces inside a line (`{v0.4s}`) are counted: the block ends with the matching }.
bool asm_block_ahead() {
    char^ fb = src_bufs + cur_base;
    i64 i = gen_blanks(fb, cur_pos, cur_len);
    return i < cur_len && fb[i] == '{';
}

void read_asm_block() {
    while lc(0) == 32 || lc(0) == 9 || lc(0) == 10 || lc(0) == 13 { adv(); }
    if lc(0) != '{' { die_help("a { was expected after asm", "write  asm { mov x0, 1 }"); }
    adv();
    i64 depth = 1;
    char line[256];
    i64 n = 0;
    while true {
        if cur_pos >= cur_len { die_help("the asm block is not closed", "end it with a }"); }
        i64 c = lc(0);
        bool flush = false;
        if c == '/' && lc(1) == '/' {
            while cur_pos < cur_len && lc(0) != 10 { adv(); }
            flush = true;
        } else if c == 10 || c == 13 || (c == ';' && depth == 1) {
            adv();
            flush = true;
        } else if c == '}' {
            depth -= 1;
            if depth == 0 {
                adv();
                flush = true;
            } else {
                if n < 250 { line[n] = '}'; n += 1; }
                adv();
            }
        } else {
            if c == '{' { depth += 1; }
            if n < 250 { line[n] = c; n += 1; } else { die("a line of an asm block is too long (250 characters)"); }
            adv();
        }
        if flush {
            while n > 0 && (line[n - 1] == 32 || line[n - 1] == 9) { n -= 1; }
            i64 s0 = 0;
            while s0 < n && (line[s0] == 32 || line[s0] == 9) { s0 += 1; }
            if n > s0 {
                line[n] = 0;
                as_user_add(@line + s0);
                emit_line(@line + s0);
            }
            n = 0;
            if depth == 0 { break; }
        }
    }
    next();
}

void predefine_constants() {
    if x_target == 32 { add_define("ARCH", "\"arm32\""); add_define("POINTER_BITS", "32"); }
    else if x_target == 64 && x_rv == 1 { add_define("ARCH", "\"rv64\""); add_define("POINTER_BITS", "64"); }
    else if x_target == 64 { add_define("ARCH", "\"x64\""); add_define("POINTER_BITS", "64"); }
    else { add_define("ARCH", "\"arm64\""); add_define("POINTER_BITS", "64"); }
    if x_os == 1 { add_define("OS", "\"win\""); } else { add_define("OS", "\"linux\""); }
    char vq[64];
    str_copy(@vq, "\"", 64);
    append_text(@vq, JCMP_VERSION);
    append_text(@vq, "\"");
    add_define("VERSION", @vq);
    add_define("BIG_ENDIAN", "0");
    if opt_debug == 1 { add_define("DEBUG", "1"); } else { add_define("DEBUG", "0"); }
}

// the condition of an #if: numbers, "texts", names (a name that is not defined is 0), == != < > <= >= && || ! and ( )
char^ ce_line;
i64 ce_pos;
i64 ce_kind;                     // the value just read: 0 a number, 1 a text
i64 ce_num;
char^ ce_txt;
i64 ce_depth;

void ce_skip() { while ce_line[ce_pos] == ' ' || ce_line[ce_pos] == 9 { ce_pos += 1; } }


void ce_primary() {
    ce_skip();
    i64 c = ce_line[ce_pos];
    ce_kind = 0;
    ce_num = 0;
    if c == '(' {
        ce_pos += 1;
        ce_or();
        ce_skip();
        if ce_line[ce_pos] != ')' { die_help("a ) is missing in the condition of #if", "write #if (A && B) || C"); }
        ce_pos += 1;
    } else if c == '!' {
        ce_pos += 1;
        ce_primary();
        if ce_kind == 1 { ce_num = 1; if ce_txt[0] != 0 { ce_num = 0; } ce_kind = 0; }
        else if ce_num == 0 { ce_num = 1; }
        else { ce_num = 0; }
    } else if c == '"' {
        ce_pos += 1;
        i64 n = 0;
        while ce_line[ce_pos] != '"' && ce_line[ce_pos] != 0 { if n < 250 { ce_txt[n] = ce_line[ce_pos]; n += 1; } ce_pos += 1; }
        ce_txt[n] = 0;
        if ce_line[ce_pos] == '"' { ce_pos += 1; }
        ce_kind = 1;
    } else if c >= '0' && c <= '9' {
        while ce_line[ce_pos] >= '0' && ce_line[ce_pos] <= '9' { ce_num = ce_num * 10 + (ce_line[ce_pos] - '0'); ce_pos += 1; }
    } else if is_letter(c) {
        char nm[64];
        i64 n = 0;
        while is_alnum(ce_line[ce_pos]) { if n < 62 { nm[n] = ce_line[ce_pos]; n += 1; } ce_pos += 1; }
        nm[n] = 0;
        i64 di = find_define(@nm);
        if di >= 0 && ce_depth < 6 {
            char sv[512];
            str_copy(@sv, ce_line, 512);
            i64 sp = ce_pos;
            str_copy(ce_line, def_val + di * 256, 512);
            ce_pos = 0;
            ce_depth += 1;
            ce_or();
            ce_depth -= 1;
            str_copy(ce_line, @sv, 512);
            ce_pos = sp;
        }
    } else {
        die_help("this cannot be read in the condition of #if", "a number, a \"text\", a name, ! && || == != < > <= >= and ( ) can be used");
    }
}

void ce_cmp() {
    ce_primary();
    ce_skip();
    i64 c = ce_line[ce_pos];
    i64 c2 = ce_line[ce_pos + 1];
    i64 op = 0;                                  // 1 == 2 != 3 < 4 > 5 <= 6 >=
    if c == '=' && c2 == '=' { op = 1; } else if c == '!' && c2 == '=' { op = 2; }
    else if c == '<' && c2 == '=' { op = 5; } else if c == '>' && c2 == '=' { op = 6; }
    else if c == '<' { op = 3; } else if c == '>' { op = 4; }
    if op == 0 { return; }
    ce_pos += 2;
    if op == 3 || op == 4 { ce_pos -= 1; }
    i64 lk = ce_kind;
    i64 ln = ce_num;
    char lt[256];
    str_copy(@lt, ce_txt, 256);
    ce_primary();
    i64 r = 0;
    if lk != ce_kind { r = 0; if op == 2 { r = 1; } }
    else if lk == 1 {
        if op == 1 { if str_eq(@lt, ce_txt) { r = 1; } }
        else if op == 2 { if !str_eq(@lt, ce_txt) { r = 1; } }
        else { die_help("texts can only be compared with == and !=", "compare numbers with < > <= >="); }
    } else {
        if op == 1 && ln == ce_num { r = 1; }
        if op == 2 && ln != ce_num { r = 1; }
        if op == 3 && ln < ce_num { r = 1; }
        if op == 4 && ln > ce_num { r = 1; }
        if op == 5 && ln <= ce_num { r = 1; }
        if op == 6 && ln >= ce_num { r = 1; }
    }
    ce_kind = 0;
    ce_num = r;
}

void ce_and() {
    ce_cmp();
    while true {
        ce_skip();
        if !(ce_line[ce_pos] == '&' && ce_line[ce_pos + 1] == '&') { return; }
        ce_pos += 2;
        i64 l = ce_num;
        if ce_kind == 1 { l = 1; if ce_txt[0] == 0 { l = 0; } }
        ce_cmp();
        i64 r = ce_num;
        if ce_kind == 1 { r = 1; if ce_txt[0] == 0 { r = 0; } }
        ce_kind = 0;
        ce_num = 0;
        if l != 0 && r != 0 { ce_num = 1; }
    }
}

void ce_or() {
    ce_and();
    while true {
        ce_skip();
        if !(ce_line[ce_pos] == '|' && ce_line[ce_pos + 1] == '|') { return; }
        ce_pos += 2;
        i64 l = ce_num;
        if ce_kind == 1 { l = 1; if ce_txt[0] == 0 { l = 0; } }
        ce_and();
        i64 r = ce_num;
        if ce_kind == 1 { r = 1; if ce_txt[0] == 0 { r = 0; } }
        ce_kind = 0;
        ce_num = 0;
        if l != 0 || r != 0 { ce_num = 1; }
    }
}

// read the rest of the line as the condition of an #if: true or false
bool cond_true() {
    i64 n = 0;
    while cur_pos < cur_len && lc(0) != 10 && !(lc(0) == '/' && lc(1) == '/') {
        if n < 500 { ce_line[n] = lc(0); n += 1; }
        adv();
    }
    ce_line[n] = 0;
    while cur_pos < cur_len && lc(0) != 10 { adv(); }
    ce_pos = 0;
    ce_depth = 0;
    ce_or();
    ce_skip();
    if ce_line[ce_pos] != 0 { die_help("something is left after the condition of #if", "check the ( ) and the operators"); }
    if ce_kind == 1 { return ce_txt[0] != 0; }
    return ce_num != 0;
}

// the lines up to the #end (or the #else when stop_else = true) that belong to this #if are not read; returns 1 at #else, 2 at #end
i64 cond_skip(bool stop_else) {
    i64 nest = 0;
    while cur_pos < cur_len {
        while lc(0) == 32 || lc(0) == 9 { adv(); }
        if lc(0) == '#' {
            adv();
            char w[16];
            i64 wn = 0;
            while is_letter(lc(0)) && wn < 15 { w[wn] = lc(0); wn += 1; adv(); }
            w[wn] = 0;
            if str_eq(@w, "if") { nest += 1; }
            else if str_eq(@w, "end") {
                if nest == 0 { while cur_pos < cur_len && lc(0) != 10 { adv(); } return 2; }
                nest -= 1;
            } else if str_eq(@w, "else") && nest == 0 && stop_else {
                while cur_pos < cur_len && lc(0) != 10 { adv(); }
                return 1;
            }
        }
        while cur_pos < cur_len && lc(0) != 10 { adv(); }
        if cur_pos < cur_len { adv(); }
    }
    die_help("an #if has no #end", "close it with  #end  on a line of its own");
    return 2;
}

// ------------------------------------------------------------- the token
i64 tok_kind;
char^ tok_text;          // identifier / operator text
i64 tok_num;                 // number or character value
i64 tok_float;               // 1 if the number is a float literal: value = tok_mant * 10^tok_exp
i64 tok_mant;
i64 tok_exp;
i64 tok_char;                // 1 if the number was written as a character literal
char^ tok_str;          // string literal, decoded
i64 tok_str_len;

// -------------------------------------------------------------- characters

i64 lc(i64 off) {
    i64 p = cur_pos + off;
    if p < cur_len { return src_bufs[cur_base + p]; }
    return 0;
}

void adv() {
    if cur_pos < cur_len {
        if src_bufs[cur_base + cur_pos] == 10 {
            cur_line += 1;
            cur_line_start = cur_pos + 1;
        }
        cur_pos += 1;
    }
}

i64 err_base;                // where the source of the error position is
i64 err_ls;

void mark_pos() {
    err_line = cur_line;
    err_col = cur_pos - cur_line_start + 1;
    err_base = cur_base;
    err_ls = cur_line_start;
}

// ------------------------------------------------- errors and warnings
// format:  file:line:col: error: message      (then the source line and a ^)

void begin_msg(char^ kind) {
    msg_kind = 1;
    if str_eq(kind, "warning") { msg_kind = 2; }
    set_color("[1m");
    if err_file[0] != 0 {
        write_err(err_file);
        write_err(":");
        write_err_int(err_line);
        write_err(":");
        write_err_int(err_col);
    } else {
        write_err("jexcmp");                  // no source file yet (the file named on the command line cannot be read)
    }
    write_err(": ");
    kind_color();
    write_err(kind);
    write_err(":");
    color_reset();
    set_color("[1m");
    write_err(" ");
}

// the end of a message: the source line and a ^ under the column
void end_msg() {
    color_reset();
    write_err("\n");
    i64 a = err_base + err_ls;
    i64 e = a;
    while src_bufs[e] != 0 && src_bufs[e] != 10 { e += 1; }
    if e > a {
        // "  12 | source line" and "     | ^" under the column
        char num[24];
        num[0] = 0;
        append_int(@num, err_line);
        i64 w = str_len(@num);
        set_color("[36m");
        write_err(" ");
        write_err(@num);
        write_err(" | ");
        color_reset();
        cos_write(2, src_bufs + a, e - a);
        write_err("\n");
        set_color("[36m");
        write_err(" ");
        i64 g = 0;
        while g < w {
            write_err(" ");
            g += 1;
        }
        write_err(" | ");
        color_reset();
        i64 k = 0;
        while k < err_col - 1 && k < e - a {
            if src_bufs[a + k] == 9 { write_err("\t"); } else { write_err(" "); }
            k += 1;
        }
        kind_color();
        write_err("^");
        color_reset();
        write_err("\n");
    }
}

// errors that the compiler survived (a missing ';'): counted in pass 1, all of them are shown, then the compiler stops
i64 err_count;
void err_summary() {
    if err_count == 0 { return; }
    msg_kind = 1;
    kind_color();
    write_err_int(err_count);
    if err_count == 1 { write_err(" error generated."); } else { write_err(" errors generated."); }
    color_reset();
    write_err("\n");
}

// the end of every error message: with the recovery on (passes 1 and 2) the error is counted and thrown to the loop that reads
// statements and items, which skips to the next one and goes on (so that all the mistakes of a file are shown, at most 20);
// otherwise the summary is written and the compiler stops
i64 recover_on;
void die_end() {
    err_count += 1;
    if recover_on == 1 && err_count < 20 { throw "error already written"; }
    if err_count >= 20 { write_err("too many errors, the compiler stops here\n"); }
    err_summary();
    cos_exit(1);
}

void die(char^ msg) {
    begin_msg("error");
    write_err(msg);
    end_msg();
    die_end();
}

// an error after which the parser can go on (the token that is missing is taken as written): shown once, in pass 1
void soft_error(char^ msg) {
    if pass_no != 1 { return; }
    if err_count >= 10 { die("too many errors, the compiler stops here"); }
    begin_msg("error");
    write_err(msg);
    end_msg();
    err_count += 1;
}

// an error that is written in every pass where it is met (pass 1 and 2), counted, and the reading goes on as if it were not there
void soft_error_here(char^ msg) {
    if pass_no != 1 { return; }
    begin_msg("error");
    write_err(msg);
    end_msg();
    err_count += 1;
}

void soft_error_help(char^ msg, char^ help) {
    if pass_no != 1 { return; }
    begin_msg("error");
    write_err(msg);
    end_msg();
    write_err("  help: ");
    write_err(help);
    write_err("\n");
    err_count += 1;
}

// an error with a second line  help: ...  under the source line
void die_help(char^ msg, char^ help) {
    begin_msg("error");
    write_err(msg);
    end_msg();
    write_err("  help: ");
    write_err(help);
    write_err("\n");
    die_end();
}

// what the parser sees now, for a message:  the end of the file / a text / 'token'
void write_found() {
    if tok_kind == T_EOF {
        write_err("the end of the file");
    } else if tok_kind == T_STR {
        write_err("a text");
    } else if tok_kind == T_NUM {
        write_err("the number ");
        write_err_int(tok_num);
    } else {
        write_err("'");
        write_err(tok_text);
        write_err("'");
    }
}

// "<what> was expected, but found <token>" with a help line
void die_found(char^ what, char^ help) {
    begin_msg("error");
    write_err(what);
    write_err(" was expected, but found ");
    write_found();
    end_msg();
    write_err("  help: ");
    write_err(help);
    write_err("\n");
    die_end();
}

// the closest known name to `name` (at most 1 edit away, 2 for names of 5+ letters): in sug_buf, 1 if there is one
char^ sug_buf;
i64 sug_best;                // the distance of the best one so far
i64^ sug_row;
i64 edit_distance(char^ a, char^ b) {
    i64 la = str_len(a);
    i64 lb = str_len(b);
    if la > 62 || lb > 62 { return 99; }
    i64 j = 0;
    while j <= lb {
        sug_row[j] = j;
        j += 1;
    }
    i64 i = 1;
    while i <= la {
        i64 prev = sug_row[0];
        sug_row[0] = i;
        j = 1;
        while j <= lb {
            i64 cur = sug_row[j];
            i64 cost = 1;
            if a[i - 1] == b[j - 1] { cost = 0; }
            i64 best = prev + cost;
            if sug_row[j] + 1 < best { best = sug_row[j] + 1; }
            if sug_row[j - 1] + 1 < best { best = sug_row[j - 1] + 1; }
            sug_row[j] = best;
            prev = cur;
            j += 1;
        }
        i += 1;
    }
    return sug_row[lb];
}

// offer one candidate (called for each known name)
void sug_try(char^ name, char^ cand) {
    if cand[0] == 0 || cand[0] == '_' { return; }
    i64 lim = 1;
    if str_len(name) >= 5 { lim = 2; }
    i64 d = edit_distance(name, cand);
    if d == 0 || d > lim { return; }
    if d < sug_best {
        sug_best = d;
        str_copy(sug_buf, cand, 64);
    }
}

// die with a name in the message:  error: msg 'name'
i64 in_lambda;               // 1 while the function being compiled is a lambda
void die_name(char^ msg, char^ name) {
    if str_eq(msg, "unknown name") || str_eq(msg, "unknown function") {
        i64 hidden = lcl_hidden(name);
        if hidden == 1 { die_help("this function is local to another file", "it is marked `local` where it is declared: only that file may call it; remove `local` there if it should be public"); }
        if hidden == 0 { die_help("this variable is local to another file", "it is marked `local` where it is declared: only that file may use it; remove `local` there if it should be public"); }
    }
    begin_msg("error");
    bool as_type = false;
    if str_eq(msg, "unknown name") && cur_pos < cur_len {
        // `Name other` is a declaration: the word is a type that does not exist
        i64 sp = cur_pos;
        while sp < cur_len && (src_bufs[cur_base + sp] == ' ' || src_bufs[cur_base + sp] == 9) { sp += 1; }
        i64 c = src_bufs[cur_base + sp];
        if sp < cur_len && sp > cur_pos && ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_') { as_type = true; }
    }
    // the parser has read the next word already: `Foo f;` stops at `f`
    if str_eq(msg, "unknown name") && tok_kind == T_IDENT && !str_eq(tok_text, name) && name[0] >= 'A' && name[0] <= 'Z' { as_type = true; }
    if as_type { write_err("unknown type"); } else { write_err(msg); }
    if in_lambda == 1 && str_eq(msg, "unknown name") { write_err(" (a lambda cannot use the variables around it)"); }
    write_err(" '");
    write_err(name);
    write_err("'");
    end_msg();
    sug_best = 99;
    sug_buf[0] = 0;
    if str_eq(msg, "unknown name") || str_eq(msg, "unknown function") { sug_names(name); }
    if msg[0] == 'l' && msg[1] == 'i' && msg[2] == 'b' {
        sug_try(name, "stdlib");
        sug_try(name, "gfx");
        sug_try(name, "math");
        sug_try(name, "cpu");
    }
    if sug_buf[0] != 0 {
        write_err("  help: did you mean '");
        write_err(sug_buf);
        write_err("'?\n");
    } else if as_type {
        write_err("  help: declare it with struct or enum class, check the spelling, or add the #import that holds it\n");
    } else if str_eq(msg, "unknown function") && (str_eq(name, "alloc") || str_eq(name, "free") || str_eq(name, "arr")) {
        write_err("  help: this is part of the standard library: write #import <stdlib> at the top of the file\n");
    }
    if str_eq(msg, "this is not a system register that jexcmp knows (see docs/LANGUAGE.md; the general form is s3_0_c12_c0_0)") {
        write_err("  help: Sys:: is also the system layer of the library: write #import <stdlib> and using stdlib; (or using system;) to call Sys::name(...)\n");
    }
    if str_eq(msg, "library not found") {
        write_err("  help: install it with:  jex install ");
        write_err(name);
        write_err("   (and run the same command again)\n");
    }
    if msg[0] == 'l' && msg[1] == 'i' && msg[2] == 'b' {
        write_err("  help: looked in the -I folders, J2K_PATH, ~/.j2k/Library and the Library folder next to the compiler (jex install NAME fetches a library from the index; jex list shows them); built in: stdlib, core, number, text, files, system, time, data, crypto, math, gfx, cpu, simd\n");
    }
    die_end();
}

// the program has no main function (a message about the whole file, so it has no line)
void die_no_main(char^ path) {
    msg_kind = 1;
    set_color("[1m");
    kind_color();
    write_err("error:");
    color_reset();
    write_err(" no main function found in '");
    write_err(path);
    write_err("'\n  help: every program needs `void main()` or `int main()`\n");
    cos_exit(1);
}

// text += the decimal digits of v (v >= 0)
void append_int(char^ dst, i64 v) {
    char tmp[24];
    i64 n = 0;
    if v == 0 {
        tmp[0] = '0';
        n = 1;
    }
    while v > 0 {
        tmp[n] = '0' + v % 10;
        v = v / 10;
        n += 1;
    }
    i64 at = str_len(dst);
    while n > 0 {
        n -= 1;
        dst[at] = tmp[n];
        at += 1;
    }
    dst[at] = 0;
}

void append_text(char^ dst, char^ more) {
    i64 at = str_len(dst);
    i64 k = 0;
    while more[k] != 0 {
        dst[at] = more[k];
        at += 1;
        k += 1;
    }
    dst[at] = 0;
}

// a warning (with -st it is an error); `flag` names it, e.g. "switch"
void warn(char^ msg, char^ flag) {
    if pass_no != 3 { return; }          // each warning once
    if lvl_lib[lx_depth] == 1 { return; } // not in a built-in library: the user cannot change it
    if opt_strict == 1 {
        begin_msg("error");
        write_err(msg);
        write_err(" [-W");
        write_err(flag);
        write_err(", -st]");
        end_msg();
        cos_exit(1);
    }
    begin_msg("warning");
    write_err(msg);
    write_err(" [-W");
    write_err(flag);
    write_err("]");
    end_msg();
    warn_count += 1;
}

void set_err_file(i64 level) {
    str_copy(err_file, lvl_name + level * 128, 128);
}

// blanks, // comments and /* comments */
void skip_blanks() {
    while cur_pos < cur_len {
        i64 c = lc(0);
        if is_space(c) {
            adv();
        } else if c == '/' && lc(1) == '/' {
            while cur_pos < cur_len && lc(0) != 10 { adv(); }
        } else if c == '/' && lc(1) == '*' {
            adv();
            adv();
            while cur_pos < cur_len && !(lc(0) == '*' && lc(1) == '/') { adv(); }
            adv();
            adv();
        } else {
            return;
        }
    }
}

// ---------------------------------------------------------- files / imports

i64 tok_seq;                 // counts the tokens read (a literal followed by ']' is one step)
i64 ro_block;                // 1 between #pragma read begin and end
i64 ro_next;                 // 1: the next global variable is read-only
i64 ro_file;                 // bit d: the file at depth d has #pragma read as its first line
i64^ lvl_seq0;            // tok_seq when the file at this depth was entered

// the files of the folder of `path` that are named almost like it: the closest in sug_buf (with the folder in front)
void sug_files(char^ path) {
    char dir[256];
    char base[128];
    i64 n = str_len(path);
    i64 slash = 0 - 1;
    i64 i = 0;
    while i < n { if path[i] == '/' { slash = i; } i += 1; }
    if slash < 0 {
        dir[0] = '.';
        dir[1] = 0;
        str_copy(@base, path, 128);
    } else {
        str_copy(@dir, path, 256);
        dir[slash] = 0;
        if slash == 0 { dir[0] = '/'; dir[1] = 0; }
        str_copy(@base, path + slash + 1, 128);
    }
    i64 fd = cos_open(@dir, 0, 0);
    if fd < 0 { return; }
    char ents[4096];
    i64 guard = 0;
    while guard < 64 {
    guard += 1;
    i64 got = cos_getdents(fd, @ents, 4096);
    if got <= 0 { break; }
    i64 off = 0;
    while off < got {
        i64 reclen = (ents[off + 16] & 255) | ((ents[off + 17] & 255) << 8);
        char^ nm = @ents[off + 19];
        if nm[0] != '.' {
            // the name with or without its ending (.jex .jk .j)
            sug_try(@base, nm);
            i64 ln = str_len(nm);
            i64 el = source_ext_len(nm, ln);
            if el > 0 {
                char stem[128];
                str_copy(@stem, nm, 128);
                stem[ln - el] = 0;
                sug_try(@base, @stem);
            }
        }
        if reclen <= 0 { break; }
        off += reclen;
    }
    }
    cos_close(fd);
    if sug_buf[0] != 0 && slash >= 0 {
        // the folder goes in front of the name
        char whole[256];
        str_copy(@whole, path, 256);
        whole[slash + 1] = 0;
        i64 wl = str_len(@whole);
        str_copy(@whole + wl, sug_buf, 256 - wl);
        str_copy(sug_buf, @whole, 64);
    }
}

// error: the file `path` cannot be read; says why, and offers a file of almost the same name
void die_file(char^ path) {
    begin_msg("error");
    write_err("cannot read file '");
    write_err(path);
    write_err("': ");
    i64 e = file_errno;
    if e == 2 { write_err("there is no file with this name"); }
    else if e == 13 { write_err("permission denied (no right to read it)"); }
    else if e == 21 { write_err("this is a folder, not a file"); }
    else if e == 20 { write_err("a part of the path is a file, not a folder"); }
    else if e == 36 { write_err("the name is too long"); }
    else if e == 40 { write_err("too many symbolic links"); }
    else { write_err("the system could not read it (error "); write_err_int(e); write_err(")"); }
    end_msg();
    sug_best = 99;
    sug_buf[0] = 0;
    if e == 2 || e == 20 { sug_files(path); }
    if sug_buf[0] != 0 {
        write_err("  help: did you mean '");
        write_err(sug_buf);
        write_err("'?\n");
    } else if e == 2 {
        char cwd[256];
        i64 cl = cos_getcwd(@cwd, 256);
        write_err("  help: check the spelling; looked in the folder ");
        if cl > 0 { write_err("'"); write_err(@cwd); write_err("'"); } else { write_err("(this one)"); }
        write_err("\n");
    } else if e == 21 {
        write_err("  help: give the program file, for example main.jex\n");
    }
    die_end();
}

// i64 is another name of int while int is 64 bits (owner's decision 2026-11-06, docs/syntax-design.md 110). The word is changed in the text of the source
// (both have 3 letters, so no position moves) so that generic instances, error lines and everything that reads the raw text see one name.
// Not in comments, strings or characters. Removed on the day int becomes 32 bits and i64 a type of its own.
i64 alias_on = 1;                // 0 for -showlib: the text is shown as it is written
void alias_i64(char^ b, i64 n) {
    if alias_on == 0 { return; }
    i64 i = 0;
    while i < n {
        char c = b[i];
        if c == '/' && i + 1 < n && b[i + 1] == '/' {
            while i < n && b[i] != 10 { i += 1; }
            continue;
        }
        if c == '/' && i + 1 < n && b[i + 1] == '*' {
            i += 2;
            while i + 1 < n && !(b[i] == '*' && b[i + 1] == '/') { i += 1; }
            i += 2;
            continue;
        }
        if c == '"' || c == 39 {
            char q = c;
            i += 1;
            while i < n && b[i] != q && b[i] != 10 {
                if b[i] == 92 { i += 1; }
                i += 1;
            }
            i += 1;
            continue;
        }
        if (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_' {
            i64 j = i;
            while j < n && ((b[j] >= 'a' && b[j] <= 'z') || (b[j] >= 'A' && b[j] <= 'Z') || b[j] == '_' || (b[j] >= '0' && b[j] <= '9')) { j += 1; }
            if j - i == 3 && b[i] == 'i' && b[i + 1] == '6' && b[i + 2] == '4' {
                b[i + 1] = 'n';
                b[i + 2] = 't';
            } else if j - i == 3 && b[i] == 'i' && b[i + 1] == 'n' && b[i + 2] == 't' {
                b[i + 1] = '3';
                b[i + 2] = '2';
            }
            i = j;
            continue;
        }
        i += 1;
    }
}

// ---------------------------------------------------------------- `local` (docs/syntax-design.md 127)
// A name that is hidden in its file is that file's own: when a file is read, its `local` functions and global variables are written with a mark
// that no program can use by chance (name__lclN), in that file only. So another file may use the same word for its own thing, and two files
// may each have a hidden `count`. A member after `.` or `::` and the fields and methods of a struct keep their names.
char^ lcl_names;         // the hidden names of the file that is read now (256 of 64)
i64 lcl_n;
char^ lcl_files;         // the files that have hidden names (256 of 128): the number in the mark
i64 lcl_nfiles;
char^ lcl_all;           // every hidden name of the program (1024 of 64), for the message when another file uses one
i64^ lcl_all_fn;
i64 lcl_nall;
char^ lcl_out;
i64 lcl_o;

bool lcl_char(i64 c) { return is_letter(c) || is_digit(c); }

// after a comment, a text or a character that starts at p: the place after it (p itself when none starts here)
i64 lcl_skip(i64 p, i64 n) {
    i64 c = src_bufs[cur_base + p];
    if c == '/' && p + 1 < n && src_bufs[cur_base + p + 1] == '/' {
        while p < n && src_bufs[cur_base + p] != 10 { p += 1; }
        return p;
    }
    if c == '/' && p + 1 < n && src_bufs[cur_base + p + 1] == '*' {
        p += 2;
        while p + 1 < n && !(src_bufs[cur_base + p] == '*' && src_bufs[cur_base + p + 1] == '/') { p += 1; }
        return p + 2;
    }
    if c == '"' || c == 39 {
        i64 q = p + 1;
        while q < n && src_bufs[cur_base + q] != c && src_bufs[cur_base + q] != 10 {
            if src_bufs[cur_base + q] == 92 { q += 1; }
            q += 1;
        }
        return q + 1;
    }
    return p;
}

// the next place at or after p that is not a blank or a comment
i64 lcl_peek(i64 p, i64 n) {
    while p < n {
        i64 c = src_bufs[cur_base + p];
        if c == ' ' || c == 9 || c == 10 || c == 13 { p += 1; continue; }
        if c == '/' && p + 1 < n && (src_bufs[cur_base + p + 1] == '/' || src_bufs[cur_base + p + 1] == '*') { p = lcl_skip(p, n); continue; }
        return p;
    }
    return n;
}

// the word at p..q is the text w
bool lcl_is(i64 p, i64 q, char^ w) {
    i64 k = 0;
    while p + k < q {
        if w[k] != src_bufs[cur_base + p + k] { return false; }
        k += 1;
    }
    return w[k] == 0;
}

void lcl_add(i64 p, i64 q, i64 is_fn) {
    if p < 0 || q - p >= 60 || lcl_n >= 256 { return; }
    char^ d = lcl_names + lcl_n * 64;
    for k = 0 < (q - p); k++ { d[k] = src_bufs[cur_base + p + k]; }
    d[q - p] = 0;
    lcl_n += 1;
    for k = 0 < lcl_nall; k++ { if str_eq(lcl_all + k * 64, d) { return; } }
    if lcl_nall < 1024 { str_copy(lcl_all + lcl_nall * 64, d, 64); lcl_all_fn[lcl_nall] = is_fn; lcl_nall += 1; }
}

// 1: a hidden function of some file has this name, 0: a hidden variable, -1: no
i64 lcl_hidden(char^ name) {
    for k = 0 < lcl_nall; k++ { if str_eq(lcl_all + k * 64, name) { return lcl_all_fn[k]; } }
    return 0 - 1;
}

// after the word local at p: the names that the declaration makes
void lcl_declaration(i64 p, i64 n) {
    i64 angle = 0;
    i64 ws = 0 - 1;
    i64 we = 0 - 1;
    i64 r = lcl_peek(p, n);
    while r < n {
        i64 c = src_bufs[cur_base + r];
        if is_letter(c) {
            i64 q = r;
            while q < n && lcl_char(src_bufs[cur_base + q]) { q += 1; }
            if angle == 0 { ws = r; we = q; }
            r = lcl_peek(q, n);
            continue;
        }
        if c == '<' { angle += 1; r = lcl_peek(r + 1, n); continue; }
        if c == '>' { angle -= 1; r = lcl_peek(r + 1, n); continue; }
        if angle == 0 && c == '(' { lcl_add(ws, we, 1); return; }
        if angle == 0 && c == '[' {
            i64 t = lcl_peek(r + 1, n);
            if t < n && src_bufs[cur_base + t] == ']' { r = lcl_peek(t + 1, n); continue; }          // int[] : part of the type
        }
        if angle == 0 && (c == '[' || c == ';' || c == '=' || c == ',' || c == '@') {
            lcl_add(ws, we, 0);
            // the rest of this name (a size, a start value, an address), up to , or ;
            i64 depth = 0;
            while r < n {
                i64 s = lcl_skip(r, n);
                if s != r { r = s; continue; }
                i64 e = src_bufs[cur_base + r];
                if e == '(' || e == '[' || e == '{' { depth += 1; }
                if e == ')' || e == ']' || e == '}' { depth -= 1; }
                if depth <= 0 && (e == ';' || e == ',') { break; }
                r += 1;
            }
            if r >= n || src_bufs[cur_base + r] == ';' { return; }
            r = lcl_peek(r + 1, n);
            continue;
        }
        r = lcl_peek(r + 1, n);
    }
}

void lcl_put(i64 c) {
    if lcl_o >= 524280 { die("a file with local names is too big"); }
    lcl_out[lcl_o] = (char)c;
    lcl_o += 1;
}

// the word p..q goes to the new text; with the mark of the file when it is one of the hidden names
void lcl_word(i64 p, i64 q, i64 file, bool keep) {
    for k = p < q; k++ { lcl_put(src_bufs[cur_base + k]); }
    if keep { return; }
    for i = 0 < lcl_n; i++ {
        if lcl_is(p, q, lcl_names + i * 64) {
            char mark[32];
            mark[0] = 0;
            append_text(@mark, "__lcl");
            append_int(@mark, file);
            i64 m = 0;
            while mark[m] != 0 { lcl_put(mark[m]); m += 1; }
            return;
        }
    }
}

// the file just read (n bytes at cur_base) when it has hidden names: the new length
i64 lcl_rewrite(i64 n) {
    lcl_n = 0;
    i64 p = 0;
    i64 depth = 0;
    i64 round = 0;
    while p < n {
        i64 s = lcl_skip(p, n);
        if s != p { p = s; continue; }
        i64 c = src_bufs[cur_base + p];
        if c == '{' { depth += 1; }
        if c == '}' { depth -= 1; }
        if c == '(' { round += 1; }
        if c == ')' { round -= 1; }
        if lcl_char(c) {
            i64 q = p;
            while q < n && lcl_char(src_bufs[cur_base + q]) { q += 1; }
            if depth == 0 && round == 0 && lcl_is(p, q, "local") {
                // the word of a declaration is followed by another word (a type or a modifier); a name that is spelled local is not
                i64 t = lcl_peek(q, n);
                if t < n && is_letter(src_bufs[cur_base + t]) { lcl_declaration(q, n); }
            }
            p = q;
            continue;
        }
        p += 1;
    }
    if lcl_n == 0 { return n; }
    i64 file = 0;
    while file < lcl_nfiles && !str_eq(lcl_files + file * 128, lvl_name + lx_depth * 128) { file += 1; }
    if file == lcl_nfiles && lcl_nfiles < 256 { str_copy(lcl_files + file * 128, lvl_name + lx_depth * 128, 128); lcl_nfiles += 1; }
    lcl_o = 0;
    p = 0;
    depth = 0;
    i64 paren = 0;
    i64 body = 0 - 1;              // the depth of the struct body that we are in
    bool opening = false;
    i64 b1 = 0;                    // the last two signs that are not blanks
    i64 b2 = 0;
    while p < n {
        i64 s = lcl_skip(p, n);
        if s != p {
            if src_bufs[cur_base + p] == '"' {
                // a text: the names inside { } are code (interpolation)
                i64 k = p;
                while k < s && k < n {
                    i64 tc = src_bufs[cur_base + k];
                    if tc == 92 { lcl_put(tc); k += 1; if k < s { lcl_put(src_bufs[cur_base + k]); k += 1; } continue; }
                    if tc == '{' && k + 1 < s && src_bufs[cur_base + k + 1] == '{' { lcl_put(tc); lcl_put(tc); k += 2; continue; }
                    if tc == '{' && k + 1 < s && (is_letter(src_bufs[cur_base + k + 1]) || src_bufs[cur_base + k + 1] == '(') {
                        lcl_put(tc);
                        k += 1;
                        i64 d = 1;
                        i64 last = '{';
                        while k < s && d > 0 {
                            i64 e = src_bufs[cur_base + k];
                            if lcl_char(e) {
                                i64 q2 = k;
                                while q2 < s && lcl_char(src_bufs[cur_base + q2]) { q2 += 1; }
                                lcl_word(k, q2, file, last == '.' || last == ':' || is_digit(e));
                                k = q2;
                                last = 'a';
                                continue;
                            }
                            if e == '{' { d += 1; }
                            if e == '}' { d -= 1; }
                            if e != ' ' { last = e; }
                            lcl_put(e);
                            k += 1;
                        }
                        continue;
                    }
                    lcl_put(tc);
                    k += 1;
                }
            } else {
                for k = p < s; k++ { if k < n { lcl_put(src_bufs[cur_base + k]); } }
            }
            b2 = b1;
            b1 = '"';
            if src_bufs[cur_base + p] == '/' { b1 = b2; }
            p = s;
            continue;
        }
        i64 c = src_bufs[cur_base + p];
        if lcl_char(c) {
            i64 q = p;
            while q < n && lcl_char(src_bufs[cur_base + q]) { q += 1; }
            if depth == 0 && (lcl_is(p, q, "struct") || lcl_is(p, q, "itf") || lcl_is(p, q, "enum")) { opening = true; }
            bool keep = is_digit(c) || (b1 == '.' && b2 != '.') || (b1 == ':' && b2 == ':');
            if body >= 0 && depth == body && paren == 0 {
                i64 t = lcl_peek(q, n);
                if t < n {
                    i64 nx = src_bufs[cur_base + t];
                    if nx == '(' || nx == ';' || nx == '[' || nx == '=' || nx == ',' || nx == '<' { keep = true; }          // a field or a method
                }
            }
            lcl_word(p, q, file, keep);
            b2 = b1;
            b1 = 'a';
            p = q;
            continue;
        }
        if c == '{' { depth += 1; if opening { body = depth; opening = false; } }
        if c == '}' { if depth == body { body = 0 - 1; } depth -= 1; }
        if c == ';' && depth == 0 { opening = false; }
        if c == '(' { paren += 1; }
        if c == ')' { paren -= 1; }
        lcl_put(c);
        if c != ' ' && c != 9 && c != 10 && c != 13 { b2 = b1; b1 = c; }
        p += 1;
    }
    for k = 0 < lcl_o; k++ { src_bufs[cur_base + k] = lcl_out[k]; }
    src_bufs[cur_base + lcl_o] = 0;
    return lcl_o;
}

// a text that was rewritten while it was read (a[lo..hi], "{x}", [1, 2]) is longer: how often each level was rewritten and its newest length,
// for a look ahead that is undone
i64^ grow_count;
i64^ grow_len;

// make `path` the current file (a new level); the old one is saved
void push_file(char^ path) {
    if lx_depth >= 15 { die("imports nested too deeply"); }
    stk_pos[lx_depth] = cur_pos;
    stk_line[lx_depth] = cur_line;
    stk_ls[lx_depth] = cur_line_start;
    stk_len[lx_depth] = cur_len;
    lx_depth += 1;
    lvl_lib[lx_depth] = 0;
    lvl_seq0[lx_depth] = tok_seq;
    ro_file = ro_file & ~(1 << lx_depth);
    cur_base = lx_depth * 524288;
    str_copy(lvl_name + lx_depth * 128, path, 128);
    i64 n = read_file(path, src_bufs + cur_base, 524288);
    if n < 0 { die_file(path); }
    alias_i64(src_bufs + cur_base, n);
    cur_len = lcl_rewrite(n);
    cur_pos = 0;
    cur_line = 1;
    cur_line_start = 0;
    set_err_file(lx_depth);
}

// the text of a #define becomes a new "file" that ends where the text ends
void push_macro(char^ text) {
    if lx_depth >= 15 { die("#define nested too deeply"); }
    stk_pos[lx_depth] = cur_pos;
    stk_line[lx_depth] = cur_line;
    stk_ls[lx_depth] = cur_line_start;
    stk_len[lx_depth] = cur_len;
    str_copy(lvl_name + (lx_depth + 1) * 128, lvl_name + lx_depth * 128, 128);
    lx_depth += 1;
    lvl_lib[lx_depth] = lvl_lib[lx_depth - 1];
    cur_base = lx_depth * 524288;
    str_copy(src_bufs + cur_base, text, 1000);
    cur_len = str_len(text);
    cur_pos = 0;
    cur_line = stk_line[lx_depth - 1];
    cur_line_start = 0;
}

// the text of a generic instance becomes a new level; at its end next() gives T_EOF
// and the caller pops it (pop_file)
void push_text(char^ text, i64 n, char^ file, i64 line) {
    if lx_depth >= 15 { die("generic instances nested too deeply"); }
    stk_pos[lx_depth] = cur_pos;
    stk_line[lx_depth] = cur_line;
    stk_ls[lx_depth] = cur_line_start;
    stk_len[lx_depth] = cur_len;
    lx_depth += 1;
    lvl_lib[lx_depth] = 0;
    cur_base = lx_depth * 524288;
    str_copy(lvl_name + lx_depth * 128, file, 128);
    i64 i = 0;
    while i < n {
        src_bufs[cur_base + i] = text[i];
        i += 1;
    }
    src_bufs[cur_base + n] = 0;
    cur_len = n;
    cur_pos = 0;
    cur_line = line;
    cur_line_start = 0;
    lvl_inst[lx_depth] = 1;
    set_err_file(lx_depth);
}

void pop_file() {
    lvl_inst[lx_depth] = 0;
    lx_depth -= 1;
    cur_base = lx_depth * 524288;
    cur_pos = stk_pos[lx_depth];
    cur_line = stk_line[lx_depth];
    cur_line_start = stk_ls[lx_depth];
    cur_len = stk_len[lx_depth];
    set_err_file(lx_depth);
}

void lex_init(char^ path) {
    def_count = 0;
    for fci = 0 < 256; fci++ { def_fc[fci] = 0; }
    predefine_constants();
    gen_reset();
    lx_depth = 0;
    lvl_inst[0] = 0;
    std_loaded = 0;
    std_units = 0;
    vector_loaded = 0;
    matrix_loaded = 0;
    quat_loaded = 0;
    cplx_loaded = 0;
    stats_loaded = 0;
    math_loaded = 0;
    gfx_loaded = 0;
    canvas_loaded = 0;
    screen_loaded = 0;
    mt_pending = 0;
    cpu_loaded = 0;
    tasks_loaded = 0;
    simd_loaded = 0;
    lx_depth = 0;
    cur_base = 0;
    ro_block = 0;
    ro_next = 0;
    ro_file = 0;
    lvl_seq0[0] = 0;
    str_copy(lvl_name, path, 128);
    i64 n = read_file(path, src_bufs, 524288);
    if n > 0 { alias_i64(src_bufs, n); }
    if n < 0 { die_file(path); }
    cur_len = n;
    cur_pos = 0;
    cur_line = 1;
    cur_line_start = 0;
    inc_count = 0;
    set_err_file(0);
    nostd_marker();
    if x_nostd == 1 {
        // no runtime: the program is the language only (core); features that need the standard library are errors where they are written.
        // The words of the machine (Cpu Atomic Cache Bit, Mem::barrier) are single instructions and stay: an OS is compiled with -nostd
        push_prelude_core();
    } else if x_target == 64 && x_rv == 0 { push_prelude_x64(); } else { push_prelude(); }          // RISC-V: the table of the generic Linux ABI (the words of ARM64: stat, open flags, errors ...)          // Mem and the dynamic array routines come first
}


// the first lines of the file say `#!nostd` or `#target bare`: the runtime is not read (this has to be known before the first token)
void nostd_marker() {
    i64 at = 0;
    i64 lines = 0;
    while at < cur_len && lines < 6 {
        i64 e = at;
        while e < cur_len && src_bufs[e] != 10 { e += 1; }
        if e - at >= 7 && src_bufs[at] == '#' && src_bufs[at + 1] == '!' && src_bufs[at + 2] == 'n' && src_bufs[at + 3] == 'o' && src_bufs[at + 4] == 's' && src_bufs[at + 5] == 't' && src_bufs[at + 6] == 'd' { x_nostd = 1; }
        if e - at >= 12 && src_bufs[at] == '#' && src_bufs[at + 1] == 't' && src_bufs[at + 2] == 'a' && src_bufs[at + 3] == 'r' && src_bufs[at + 4] == 'g' && src_bufs[at + 5] == 'e' && src_bufs[at + 6] == 't' && src_bufs[at + 7] == ' '
           && src_bufs[at + 8] == 'b' && src_bufs[at + 9] == 'a' && src_bufs[at + 10] == 'r' && src_bufs[at + 11] == 'e' { x_nostd = 1; }
        at = e + 1;
        lines += 1;
    }
}

// ---------------------------------------------------------------- import std
// append one line of text to the current level's buffer
// ---------------------------------------------------------------- the standard library: inside the compiler, or in files
// The compiler and its library are one pair (docs/roadmap-1.0.md): the files of the library are the text that is inside the compiler,
// and a folder `Library` with the file VERSION is used when it is found (JCMP_LIB, Library next to the compiler, ../Library/jexcmp next to it).
// The version in lib/VERSION must be the version of the compiler; if not, the compiler stops and says what to do.
i64 lib_external;                // 1: read the library from files in lib_dir, 0: from the text inside the compiler
char^ lib_dir;

bool lib_has_version(char^ dir) {
    char vp[300];
    str_copy(@vp, dir, 250);
    append_text(@vp, "/VERSION");
    char vb[64];
    return read_file(@vp, @vb, 60) > 0;
}

// the folder of the library (lib_dir), or false
bool lib_find_dir() {
    char^ envd = env_get("JCMP_LIB");
    if envd != null && envd[0] != 0 {
        str_copy(lib_dir, envd, 250);
        return true;
    }
    char exe[256];
    i64 en = cos_self_exe(@exe, 200);
    if en <= 0 { return false; }
    exe[en] = 0;
    i64 cut = en;
    while cut > 0 && exe[cut - 1] != '/' { cut -= 1; }
    if cut <= 0 { return false; }
    exe[cut - 1] = 0;
    str_copy(lib_dir, @exe, 200);
    append_text(lib_dir, "/Library");
    if lib_has_version(lib_dir) { return true; }
    str_copy(lib_dir, @exe, 200);
    append_text(lib_dir, "/../Library/jexcmp");
    if lib_has_version(lib_dir) { return true; }
    str_copy(lib_dir, @exe, 200);
    append_text(lib_dir, "/../Library/jcmp");             // where installs of the old name put it
    if lib_has_version(lib_dir) { return true; }
    str_copy(lib_dir, @exe, 200);
    append_text(lib_dir, "/../Library");
    if lib_has_version(lib_dir) { return true; }
    lib_dir[0] = 0;
    return false;
}

// at the start of the compiler: choose the source of the library and check that it is the library of this compiler
void lib_init(char^ ver) {
    lib_external = 0;
    if !lib_find_dir() { return; }       // not found: the first program that needs the library says so (ext_put)
    char vp[300];
    str_copy(@vp, lib_dir, 250);
    append_text(@vp, "/VERSION");
    char vb[64];
    i64 vn = read_file(@vp, @vb, 60);
    if vn <= 0 {
        begin_msg("error");
        write_err("the folder of the library has no VERSION file: ");
        write_err(lib_dir);
        end_msg();
        write_err("  help: the folder named in JCMP_LIB (or Library next to the compiler) must be the lib folder of a release of jexcmp\n");
        err_count += 1;
        err_summary();
        cos_exit(1);
    }
    while vn > 0 && (vb[vn - 1] == 10 || vb[vn - 1] == 13 || vb[vn - 1] == ' ') { vn -= 1; }
    vb[vn] = 0;
    // the number of compatibility (ABI): when the folder has a file ABI, the library is used if its number is the number of this compiler, whatever the
    // version says (a small release does not change what the compiler and the library agree on); a folder with no ABI file must have the same version
    char ap[300];
    str_copy(@ap, lib_dir, 250);
    append_text(@ap, "/ABI");
    char ab[16];
    i64 an = read_file(@ap, @ab, 12);
    if an > 0 {
        while an > 0 && (ab[an - 1] == 10 || ab[an - 1] == 13 || ab[an - 1] == ' ') { an -= 1; }
        ab[an] = 0;
        char mine[16];
        mine[0] = 0;
        append_int(@mine, JCMP_ABI);
        if str_eq(@ab, @mine) { lib_external = 1; return; }
        begin_msg("error");
        write_err("the library in '");
        write_err(lib_dir);
        write_err("' has ABI ");
        write_err(@ab);
        write_err(", but this compiler (jexcmp ");
        write_err(ver);
        write_err(") needs ABI ");
        write_err(@mine);
        end_msg();
        write_err("  help: the ABI is the number that the compiler and its library must agree on; install the library of this compiler (jexcmp -update, or the install script)\n");
        err_count += 1;
        err_summary();
        cos_exit(1);
    }
    if !str_eq(@vb, ver) {
        begin_msg("error");
        write_err("the library in '");
        write_err(lib_dir);
        write_err("' is for jexcmp ");
        write_err(@vb);
        write_err(", but this compiler is jexcmp ");
        write_err(ver);
        end_msg();
        write_err("  help: a compiler and its library must be the same version; install them again together (jexcmp -update, or the install script)\n");
        err_count += 1;
        err_summary();
        cos_exit(1);
    }
    lib_external = 1;
}

// jexcmp -update [VERSION]: run the install script, which replaces the compiler and the library together (a pair).
// The script comes from JCMP_INSTALL_URL (a mirror, or a file: address for tests) or from the public repository.
void self_update(char^ version) {
    char exe[256];
    i64 en = cos_self_exe(@exe, 250);
    if en <= 0 { write_err("jexcmp: -update cannot find where the compiler is\n"); cos_exit(1); }
    exe[en] = 0;
    i64 cut = en;
    while cut > 0 && exe[cut - 1] != '/' { cut -= 1; }
    if cut <= 1 { write_err("jexcmp: -update cannot find the folder of the compiler\n"); cos_exit(1); }
    exe[cut - 1] = 0;
    char^ url = env_get("JCMP_INSTALL_URL");
    if url == null || url[0] == 0 { url = "https://raw.githubusercontent.com/C2k-studio/Jexcmp/main/install.sh"; }
    char script[2000];
    script[0] = 0;
    append_text(@script, "U='");
    append_text(@script, url);
    // a downloader: curl, wget, or jurl (the one of exshell); a script that could not be fetched must not look like success
    append_text(@script, "'; if command -v curl >/dev/null 2>&1; then F='curl -fsSL'; elif command -v wget >/dev/null 2>&1; then F='wget -qO-'; elif command -v jurl >/dev/null 2>&1; then F='jurl -fsSL'; else echo 'jexcmp: -update needs curl, wget or jurl (in exshell:  ex update)'; exit 1; fi; ");
    append_text(@script, "T=\"$(mktemp)\" && $F \"$U\" > \"$T\" && [ -s \"$T\" ] || { rm -f \"$T\"; echo \"jexcmp: cannot fetch $U\"; exit 1; }; sh \"$T\" --dir '");
    append_text(@script, @exe);
    append_text(@script, "'");
    if lib_find_dir() {
        append_text(@script, " --libdir '");
        append_text(@script, lib_dir);
        append_text(@script, "'");
    } else {
        append_text(@script, " --with-lib");
    }
    if version != null {
        append_text(@script, " --version '");
        append_text(@script, version);
        append_text(@script, "'");
    }
    append_text(@script, "; r=$?; rm -f \"$T\"; exit $r");
    i64 k = 0;
    while script[k] != 0 {
        if script[k] == 10 { write_err("jexcmp: -update: a name has a line break in it\n"); cos_exit(1); }
        k += 1;
    }
    write_err("jexcmp: updating the compiler and its library together ...\n");
    char^ prefix = env_get("PREFIX");
    char shp[200];
    shp[0] = 0;
    i64 ne = 0;
    while arg(argc() + 1 + ne) != null { ne += 1; }
    i64 envp[200];
    if ne > 190 { ne = 190; }
    i64 ei = 0;
    while ei < ne { envp[ei] = (i64)arg(argc() + 1 + ei); ei += 1; }
    envp[ne] = 0;
    i64 av[6];
    av[0] = (i64)"sh";
    av[1] = (i64)"-c";
    av[2] = (i64)@script;
    av[3] = 0;
    i64 pid = cos_fork();
    if pid == 0 {
        if prefix != null && str_len(prefix) < 150 {
            str_copy(@shp, prefix, 150);
            append_text(@shp, "/bin/sh");
            cos_exec(@shp, @av, @envp);
        }
        cos_exec("/bin/sh", @av, @envp);
        cos_exec("/system/bin/sh", @av, @envp);
        cos_exec("/usr/bin/sh", @av, @envp);
        cos_exit(127);
    }
    i64 status = 0;
    cos_wait(pid, @status, 0, 0);
    if status != 0 { write_err("jexcmp: -update failed; nothing was changed unless the lines above say so\n"); cos_exit(1); }
    cos_exit(0);
}

// the text of the library file name.j is added to the library "file" that is being made (see the push_ functions)
void lib_missing() {
    // no place in the source belongs to this: no file, line or text of the program is shown
    write_err("jexcmp: error: the library of jexcmp (the folder Library) was not found\n");
    write_err("  help: the compiler and its library are installed together; the library is the folder Library next to the compiler (or the folder named in JCMP_LIB)\n");
    write_err("  help: in exshell:  ex install jexcmp   elsewhere:  jexcmp -update  or the install script\n");
    err_count += 1;
    err_summary();
    cos_exit(1);
}

void ext_put(char^ name) {
    if lib_external == 0 { lib_missing(); }
    char fp[300];
    str_copy(@fp, lib_dir, 250);
    append_text(@fp, "/");
    append_text(@fp, name);
    append_text(@fp, ".j");
    i64 room = 524288 - cur_len - 4;
    i64 n = read_file(@fp, src_bufs + cur_base + cur_len, room);
    if n < 0 {
        begin_msg("error");
        write_err("a file of the library cannot be read: ");
        write_err(@fp);
        end_msg();
        write_err("  help: the library folder is damaged or incomplete; install the compiler and its library again (jexcmp -update)\n");
        err_count += 1;
        err_summary();
        cos_exit(1);
    }
    alias_i64(src_bufs + cur_base + cur_len, n);
    cur_len += n;
}

// the file of the library NAME: NAME.j in the folder Library (the libraries that come with the compiler), else in the places of the libraries that
// are installed later (-I, J2K_PATH, ~/.j2k/Library: jc puts them there). false when there is none.
bool lib_resolve(char^ name, char^ out) {
    if lib_external == 1 {
        str_copy(out, lib_dir, 250);
        append_text(out, "/");
        append_text(out, name);
        append_text(out, ".j");
        if file_exists(out) { return true; }
    }
    char rel[80];
    str_copy(@rel, name, 70);
    return find_library(@rel, out);
}

// the library NAME becomes a new level that is read next (as the units of the standard library do)
void push_lib(char^ name) {
    char path[300];
    if !lib_resolve(name, @path) {
        char m[160];
        str_copy(@m, "the library '", 20);
        append_text(@m, name);
        append_text(@m, "' is not installed");
        die_help(@m, "install it with  jex install NAME  (jex list shows them; the tool jex: https://github.com/C2k-studio/cnf-pkg); the libraries that come with jexcmp are in its folder Library");
    }
    if lx_depth >= 15 { die("imports nested too deeply"); }
    stk_pos[lx_depth] = cur_pos;
    stk_line[lx_depth] = cur_line;
    stk_ls[lx_depth] = cur_line_start;
    stk_len[lx_depth] = cur_len;
    str_copy(lvl_name + (lx_depth + 1) * 128, @path, 128);
    lx_depth += 1;
    lvl_lib[lx_depth] = 1;
    cur_base = lx_depth * 524288;
    cur_len = 0;
    i64 n = read_file(@path, src_bufs + cur_base, 524000);
    if n < 0 { die_file(@path); }
    alias_i64(src_bufs + cur_base, n);
    cur_len = n;
    src_bufs[cur_base + cur_len] = 0;
    cur_pos = 0;
    cur_line = 1;
    cur_line_start = 0;
}

void put(char^ text) {
    i64 i = 0;
    while text[i] != 0 {
        src_bufs[cur_base + cur_len] = text[i];
        cur_len += 1;
        i += 1;
    }
    src_bufs[cur_base + cur_len] = 10;
    cur_len += 1;
}

// p[0..n) is a path without its extension: try ".j", then ".jex", then the old ".jk"; the one that
// exists is left in p (if none exists p ends in ".j")
bool try_ext(char^ p, i64 n) {
    p[n] = '.';
    p[n + 1] = 'j';
    p[n + 2] = 0;
    if file_exists(p) { return true; }
    p[n + 2] = 'e';
    p[n + 3] = 'x';
    p[n + 4] = 0;
    if file_exists(p) { return true; }
    p[n + 2] = 'k';                 // the ending of old programs
    p[n + 3] = 0;
    if file_exists(p) { return true; }
    p[n + 2] = 0;
    return false;
}

// the length of the ending of a source file name b[0..n): .jex 4, .jk 3, .j 2, else 0 (docs/syntax-design.md 112)
i64 source_ext_len(char^ b, i64 n) {
    if n > 4 && b[n - 4] == '.' && b[n - 3] == 'j' && b[n - 2] == 'e' && b[n - 1] == 'x' { return 4; }
    if n > 3 && b[n - 3] == '.' && b[n - 2] == 'j' && b[n - 1] == 'k' { return 3; }
    if n > 2 && b[n - 2] == '.' && b[n - 1] == 'j' { return 2; }
    return 0;
}

bool file_exists(char^ p) {
    i64 fd = cos_open(p, 0, 0);
    if fd < 0 { return false; }
    cos_close(fd);
    return true;
}

// the value of an environment variable (the strings after the arguments of the program), or null
char^ env_get(char^ name) {
    i64 i = argc() + 1;
    i64 nl = str_len(name);
    while arg(i) != null {
        char^ e = arg(i);
        i64 k = 0;
        while k < nl && e[k] == name[k] { k += 1; }
        if k == nl && e[k] == '=' { return e + nl + 1; }
        i += 1;
    }
    return null;
}

// dir/rel.j or dir/rel.jex (.jk), or dir/rel/last.j(ex) where last is the last part of rel (a package folder);
// the path that exists is left in out
bool try_lib_dir(char^ dir, char^ rel, char^ out) {
    i64 n = str_len(dir);
    if n == 0 || n > 150 { return false; }
    str_copy(out, dir, 256);
    out[n] = '/';
    n += 1;
    i64 r = str_len(rel);
    if n + r > 240 { return false; }
    i64 k = 0;
    while k < r {
        out[n + k] = rel[k];
        k += 1;
    }
    n += r;
    out[n] = 0;
    if try_ext(out, n) { return true; }
    i64 last = 0;
    k = 0;
    while k < r {
        if rel[k] == '/' { last = k + 1; }
        k += 1;
    }
    out[n] = '/';
    n += 1;
    k = last;
    while k < r && n < 245 {
        out[n] = rel[k];
        n += 1;
        k += 1;
    }
    out[n] = 0;
    return try_ext(out, n);
}

// import <name> : look for a library, in order: -I dir, the folders of J2K_PATH (separated by :), ~/.j2k/lib,
// the lib folder next to the compiler. rel is the name with / for the dots.
bool find_library(char^ rel, char^ out) {
    if inc_dir[0] != 0 && try_lib_dir(inc_dir, rel, out) { return true; }
    char^ jp = env_get("J2K_PATH");
    if jp != null {
        char one[256];
        i64 p = 0;
        while true {
            i64 n = 0;
            while jp[p] != 0 && jp[p] != cos_path_sep() && n < 250 {
                one[n] = jp[p];
                n += 1;
                p += 1;
            }
            one[n] = 0;
            if n > 0 && try_lib_dir(@one, rel, out) { return true; }
            if jp[p] == 0 { break; }
            p += 1;
        }
    }
    char^ home = env_get("HOME");
    if home != null {
        char hd[256];
        str_copy(@hd, home, 200);
        append_text(@hd, "/.j2k/Library");
        if try_lib_dir(@hd, rel, out) { return true; }
    }
    char exe[256];
    i64 en = cos_self_exe(@exe, 200);
    if en > 0 {
        exe[en] = 0;
        i64 cut = en;
        while cut > 0 && exe[cut - 1] != '/' { cut -= 1; }
        if cut > 0 {
            exe[cut - 1] = 0;
            char ld[256];
            str_copy(@ld, @exe, 200);
            append_text(@ld, "/Library");
            if try_lib_dir(@ld, rel, out) { return true; }
        }
    }
    return false;
}

i64 import_bare_warned;
i64 import_hash;             // 1 if the last word import was written with its # (#import)
i64 import_warned;           // 1 after the warning about a library written without < >

// switch to the file at path (once)
void import_file(char^ path) {
    i64 j = 0;
    while j < inc_count {
        if str_eq(inc_names + j * 128, path) {
            next();                      // already imported: skip it
            return;
        }
        j += 1;
    }
    if inc_count >= 512 * tbl_mult { die("too many imported files"); }
    str_copy(inc_names + inc_count * 128, path, 128);
    inc_count += 1;
    push_file(path);
    next();
}

// using math::vector / matrix / (nothing: all): the current token is `math`, nothing after it is read yet.
// The text of the parts is pushed so that it is read before whatever follows the using.
void using_math() {
    if math_loaded == 0 { die("using math needs  #import <math>  first"); }
    skip_blanks();
    i64 want = 31;                                   // all the parts: 1 vector, 2 matrix, 4 quat, 8 complex, 16 stats
    if lc(0) == ':' && lc(1) == ':' {
        adv();
        adv();
        skip_blanks();
        char part[32];
        i64 n = 0;
        while is_letter(lc(0)) && n < 30 {
            part[n] = lc(0);
            n += 1;
            adv();
        }
        part[n] = 0;
        if str_eq(@part, "vector") { want = 1; }
        else if str_eq(@part, "matrix") { want = 3; }          // matrix needs vector
        else if str_eq(@part, "quat") { want = 5; }            // quat needs vector
        else if str_eq(@part, "complex") { want = 8; }
        else if str_eq(@part, "stats") { want = 16; }
        else { die_name("unknown part of math (vector, matrix, quat, complex or stats)", @part); }
    }
    skip_blanks();
    if lc(0) == ';' { adv(); }
    // the last one pushed is read first: vector comes first, then matrix and quat, and the others
    if (want & 16) != 0 && stats_loaded == 0 {
        stats_loaded = 1;
        push_lib("stats");
    }
    if (want & 8) != 0 && cplx_loaded == 0 {
        cplx_loaded = 1;
        push_lib("complex");
    }
    if (want & 4) != 0 && quat_loaded == 0 {
        quat_loaded = 1;
        push_lib("quat");
    }
    if (want & 2) != 0 && matrix_loaded == 0 {
        matrix_loaded = 1;
        push_lib("matrix");
    }
    if (want & 1) != 0 && vector_loaded == 0 {
        vector_loaded = 1;
        push_lib("vector");
    }
    next();
}

// using gfx::canvas : like using_math (the current token is `gfx`)
void using_gfx() {
    if gfx_loaded == 0 { die("using gfx needs  #import <gfx>  first"); }
    i64 want = 3;                                    // 1 canvas, 2 screen, 3 both
    skip_blanks();
    if lc(0) == ':' && lc(1) == ':' {
        adv();
        adv();
        skip_blanks();
        char part[32];
        i64 n = 0;
        while is_letter(lc(0)) && n < 30 {
            part[n] = lc(0);
            n += 1;
            adv();
        }
        part[n] = 0;
        if str_eq(@part, "canvas") { want = 1; }
        else if str_eq(@part, "screen") { want = 2; }
        else { die_name("unknown part of gfx (canvas or screen)", @part); }
    }
    skip_blanks();
    if lc(0) == ';' { adv(); }
    // read first: vector, then canvas / screen
    if (want == 1 || want == 3) && canvas_loaded == 0 {
        canvas_loaded = 1;
        push_lib("canvas");
    }
    if (want == 2 || want == 3) && screen_loaded == 0 {
        screen_loaded = 1;
        push_lib("screen");
    }
    if vector_loaded == 0 {
        vector_loaded = 1;
        push_lib("vector");
    }
    next();
}

// the units of the mask that are not read yet become a new "file" (read next)
void std_load(i64 mask) {
    i64 need = mask - (mask & std_units);
    if need == 0 { return; }
    std_units = std_units | need;
    std_loaded = 1;
    push_std_units(need);
}

// the mask of a category of the standard library (0: it is not one): the units it needs are in it
i64 std_category(char^ name) {
    if str_eq(name, "core") { return 1; }
    if str_eq(name, "number") { return 3; }
    if str_eq(name, "text") { return 5; }
    if str_eq(name, "files") { return 13; }
    if str_eq(name, "system") { return 21; }
    if str_eq(name, "time") { return 33; }
    if str_eq(name, "data") { return 71; }
    if str_eq(name, "crypto") { return 141; }
    if str_eq(name, "net") { return 397; }
    return 0;
}

// the library `name` (with / for the dots) is loaded: the built-in ones (stdlib, cpu), else a file found by find_library
// jcmp -showlib NAME: the source of a library that is inside the compiler, written to the standard output (1: shown, 0: no such library)
bool show_library(char^ name) {
    alias_on = 0;
    i64 mask = std_category(name);
    if str_eq(name, "stdlib") || str_eq(name, "std") || str_eq(name, "math") || str_eq(name, "gfx") { mask = 511; }
    if mask != 0 {
        push_std_units(mask);
    } else if str_eq(name, "simd") || str_eq(name, "cpu") || str_eq(name, "vector") || str_eq(name, "matrix") || str_eq(name, "quat") || str_eq(name, "complex") || str_eq(name, "stats") || str_eq(name, "canvas") || str_eq(name, "screen") {
        push_lib(name);
    }
    else { return false; }
    cos_write(1, src_bufs + cur_base, cur_len);
    return true;
}

// with -nostd (or #!nostd, #target bare) nothing of the standard library is read: what needs it is an error where it is written
void need_std(char^ what) {
    if x_nostd == 1 { die_help("this needs the standard library, which this file leaves out (-nostd / #!nostd / #target bare)", what); }
}

void import_library(char^ name, char^ rel) {
    if x_nostd == 1 { die_name("a library cannot be imported with -nostd (the language only; no standard library)", name); }
    if str_eq(name, "stdlib") || str_eq(name, "std") {
        if str_eq(name, "std") && import_warned == 0 {
            import_warned = 1;
            warn("the library 'std' is now called 'stdlib': write import <stdlib>", "deprecated");
        }
        std_load(511);
        next();
        return;
    }
    if str_eq(name, "gfx") {
        // the graphics library: its parts (canvas) are chosen with  using gfx::canvas;  (needs stdlib and math::vector)
        gfx_loaded = 1;
        std_load(511);
        next();
        return;
    }
    if str_eq(name, "math") {
        // the math library: its parts (vector, matrix) are chosen with  using math::vector;
        math_loaded = 1;
        std_load(511);
        next();
        return;
    }
    if std_category(name) != 0 {
        std_load(std_category(name));
        next();
        return;
    }
    if str_eq(name, "simd") {
        if simd_loaded == 0 {
            simd_loaded = 1;
            push_lib("simd");
        }
        next();
        return;
    }
    if str_eq(name, "tasks") {
        if tasks_loaded == 0 {
            tasks_loaded = 1;
            push_lib("tasks");
        }
        next();
        return;
    }
    if str_eq(name, "cpu") {
        if cpu_loaded == 0 {
            cpu_loaded = 1;
            push_lib("cpu");
        }
        next();
        return;
    }
    char found[256];
    if !find_library(rel, @found) { die_name("library not found", name); }
    import_file(@found);
}

// the token is the word "import": switch to the named file (once)
//   import <stdlib>   a library       import "file"   a file next to this one (or in the -I folder)
void lex_import() {
    next();
    if import_hash == 0 {
        die_help("import must be written with a # at the start", "write  #import <stdlib>  or  #import \"file\"");
    }
    if tok_is("<") {
        next();
        char libnm[200];
        char lrel[200];
        i64 ln = 0;
        while true {
            if tok_kind != T_IDENT { die("a library name was expected after import <"); }
            i64 w = 0;
            while tok_text[w] != 0 && ln < 190 {
                libnm[ln] = tok_text[w];
                lrel[ln] = tok_text[w];
                ln += 1;
                w += 1;
            }
            next();
            if tok_is(".") {
                libnm[ln] = '.';
                lrel[ln] = '/';
                ln += 1;
                next();
            } else {
                break;
            }
        }
        libnm[ln] = 0;
        lrel[ln] = 0;
        if !tok_is(">") { die("> expected to end import <name>"); }
        // a program that uses the libraries of the system (<native>, and so <opengl3> and <vulkan>) is made a dynamic executable by itself: no -dyn needed
        if str_eq(@libnm, "native") && x_lib == 0 && x_target != 32 { x_lib = 1; x_dyn = 1; }
        // the library is loaded from here on: import_library calls next() for the token after >
        import_library(@libnm, @lrel);
        return;
    }
    if tok_kind == T_IDENT && (str_eq(tok_text, "cpu") || str_eq(tok_text, "std") || str_eq(tok_text, "stdlib")) {
        char bn[64];
        str_copy(@bn, tok_text, 64);
        import_library(@bn, @bn);
        return;
    }
    if tok_kind != T_STR { die("import needs a library in < > or a file name in quotes"); }
    char path[256];
    i64 n = 0;
    i64 i = 0;
    if tok_str[0] == '.' && tok_str[1] == '/' {
        path[0] = '/';
        n = 1;
        i = 2;
    } else {
        // the folder of the importing file
        i64 last = -1;
        i64 k = 0;
        while lvl_name[lx_depth * 128 + k] != 0 {
            if lvl_name[lx_depth * 128 + k] == '/' { last = k; }
            k += 1;
        }
        k = 0;
        while k <= last {
            path[n] = lvl_name[lx_depth * 128 + k];
            n += 1;
            k += 1;
        }
    }
    i64 name_n = n;                      // where the imported name starts in path
    while tok_str[i] != 0 {
        if n >= 250 { die("import path too long"); }
        if tok_str[i] == '.' {
            path[n] = '/';
        } else {
            path[n] = tok_str[i];
        }
        n += 1;
        i += 1;
    }
    // name.j (a component file) first, then name.jex (the old .jk last)
    bool found = try_ext(@path, n);
    if !found && inc_dir[0] != 0 && tok_str[0] != '.' {
        // not next to the importing file: look in the -I directory
        char alt[256];
        i64 an = 0;
        while inc_dir[an] != 0 && an < 200 {
            alt[an] = inc_dir[an];
            an += 1;
        }
        alt[an] = '/';
        an += 1;
        i64 ak = name_n;
        while ak < n && an < 250 {
            alt[an] = path[ak];
            an += 1;
            ak += 1;
        }
        if try_ext(@alt, an) { str_copy(@path, @alt, 256); }
    }
    if !file_exists(@path) {
        char nm[200];
        str_copy(@nm, "cannot find the file to import: '", 200);
        append_text(@nm, tok_str);
        append_text(@nm, "' (looked for ");
        append_text(@nm, @path + name_n);
        append_text(@nm, " and the same with .jex, next to this file and in the -I folder)");
        i64 sl = str_len(tok_str);
        if source_ext_len(tok_str, sl) > 0 {
            die_help(@nm, "a name in quotes has no extension: write  #import \"name\"  (a dot in it means a folder)");
        }
        die_help(@nm, "for a library of the standard set write  #import <name>;  for your own file  #import \"name\"  with name.j or name.jex next to this file");
    }
    import_file(@path);
}

// ----------------------------------------------------------------- tokens

// one escape sequence after a backslash (the backslash is already consumed)
i64 read_escape() {
    i64 c = lc(0);
    adv();
    if c == 'n' { return 10; }
    if c == 't' { return 9; }
    if c == 'r' { return 13; }
    if c == '0' { return 0; }
    if c == 92 { return 92; }
    if c == 39 { return 39; }
    if c == '"' { return 34; }
    if c == 'e' { return 27; }                       // the ESC character of the terminal: "\e[0m"
    if c == 'a' { return 7; }
    if c == 'b' { return 8; }
    if c == 'x' {
        // \xHH: a byte by two hexadecimal digits
        i64 hv = 0;
        i64 hn = 0;
        while hn < 2 {
            i64 hc = lc(0);
            i64 hd = 0 - 1;
            if hc >= '0' && hc <= '9' { hd = hc - '0'; }
            else if hc >= 'a' && hc <= 'f' { hd = hc - 'a' + 10; }
            else if hc >= 'A' && hc <= 'F' { hd = hc - 'A' + 10; }
            if hd < 0 { die("\\x needs two hexadecimal digits (for example \\x1b)"); return 0; }
            hv = hv * 16 + hd;
            adv();
            hn += 1;
        }
        return hv;
    }
    char em[80];
    str_copy(@em, "unknown escape sequence: a backslash followed by '", 80);
    i64 el = str_len(@em);
    em[el] = c;
    em[el + 1] = 0;
    append_text(@em, "' (the known ones are \\n \\t \\r \\0 \\e \\a \\b \\xHH \\\\ \\' \\\")");
    die(@em);
    return 0;
}


i64 prev_tok_line;           // the line of the token before the current one
i64 prev_end_line;           // where that token ended
i64 prev_end_col;
i64 prev_end_base;
i64 prev_end_ls;

// ---------------------------------------------------------------------------------------------- array and struct literals
// (docs/syntax-design.md 109, 112.3) The text is written out in the file as the lines that a person would write, and read again:
//   int[] a = [x, y];            ->   int[] a = arr(2); a.push(x); a.push(y);
//   a = [x];                     ->   a = arr(1); a.push(x);
//   Point p = {x: 1, y: 2};      ->   Point p; p.x = 1; p.y = 2;
//   int v[3] = [1, 2, 3];        ->   int v[3] = {1, 2, 3};
//   double m[2][2] = {{1, 2}, {3, 4}};   ->   double m[2][2]; m[0][0] = 1; m[0][1] = 2; ...
// The new lines of the literal stay, so the line numbers of the messages stay right.
char^ arl_out;
i64 arl_n;
i64^ arl_comma;                  // the places of the commas of the last list that was looked through
i64 arl_ncomma;
i64 arl_start;                        // where the text that was changed begins (read again from here)

i64 arl_at(i64 p) {
    if p < 0 || p >= cur_len { return 0; }
    return src_bufs[cur_base + p];
}

// the place of the next character from p on that is not a blank, a new line or a comment
i64 arl_skip(i64 p) {
    while p < cur_len {
        i64 c = arl_at(p);
        if c == ' ' || c == 9 || c == 10 || c == 13 { p += 1; }
        else if c == '/' && arl_at(p + 1) == '/' { while p < cur_len && arl_at(p) != 10 { p += 1; } }
        else if c == '/' && arl_at(p + 1) == '*' { p += 2; while p < cur_len && !(arl_at(p) == '*' && arl_at(p + 1) == '/') { p += 1; } p += 2; }
        else { return p; }
    }
    return p;
}

// open is the place of a [ or {: the place of the bracket that closes it (-1: none); the commas of the list go to arl_comma
i64 arl_close(i64 open) {
    i64 p = open + 1;
    i64 depth = 0;
    arl_ncomma = 0;
    while p < cur_len {
        i64 c = arl_at(p);
        if c == '"' || c == 39 {
            p += 1;
            while p < cur_len && arl_at(p) != c {
                if arl_at(p) == 92 { p += 1; }
                if arl_at(p) == 10 { return 0 - 1; }
                p += 1;
            }
        } else if c == '/' && (arl_at(p + 1) == '/' || arl_at(p + 1) == '*') {
            p = arl_skip(p);
            continue;
        } else if c == '(' || c == '[' || c == '{' { depth += 1; }
        else if c == ')' || c == ']' || c == '}' {
            if depth == 0 { if c == ')' { return 0 - 1; } return p; }
            depth -= 1;
        } else if c == ';' && depth == 0 { return 0 - 1; }
        else if c == ',' && depth == 0 { if arl_ncomma >= 1024 * tbl_mult { die("a literal has at most 1024 values: fill a longer list with a loop"); } arl_comma[arl_ncomma] = p; arl_ncomma += 1; }
        p += 1;
    }
    return 0 - 1;
}

void arl_put(i64 c) {
    if arl_n >= 32700 { die("this literal is too long: fill the list with a loop"); }
    arl_out[arl_n] = c;
    arl_n += 1;
}
void arl_str(char^ t) { i64 k = 0; while t[k] != 0 { arl_put(t[k]); k += 1; } }
void arl_num(i64 v) { if v >= 10 { arl_num(v / 10); } arl_put('0' + v % 10); }
// copy the source from a up to (not including) b; the comments become blanks (a // comment would swallow what is written after it)
void arl_copy(i64 a, i64 b) {
    i64 p = a;
    while p < b {
        i64 c = arl_at(p);
        if c == '"' || c == 39 {
            arl_put(c);
            p += 1;
            while p < b && arl_at(p) != c {
                if arl_at(p) == 92 { arl_put(arl_at(p)); p += 1; }
                arl_put(arl_at(p));
                p += 1;
            }
            arl_put(c);
            p += 1;
        } else if c == '/' && (arl_at(p + 1) == '/' || arl_at(p + 1) == '*') {
            i64 e = arl_skip(p);
            if e > b { e = b; }
            while p < e { if arl_at(p) == 10 { arl_put(10); } p += 1; }
            arl_put(' ');
        } else {
            arl_put(c);
            p += 1;
        }
    }
}

// the new lines between a and b (outside what is copied) are written so that the lines keep their numbers
void arl_lines(i64 a, i64 b) {
    for p = a < b; p++ { if arl_at(p) == 10 { arl_put(10); } }
}

// put arl_out in the place of the source from a up to (not including) b
bool arl_replace(i64 a, i64 b) {
    i64 delta = arl_n - (b - a);
    if cur_len + delta + 2 >= 524288 { die("this literal makes the file too long"); }
    i64 tail = cur_len - b + 1;
    if delta > 0 {
        i64 m = tail - 1;
        while m >= 0 { src_bufs[cur_base + b + delta + m] = src_bufs[cur_base + b + m]; m -= 1; }
    } else if delta < 0 {
        i64 m2 = 0;
        while m2 < tail { src_bufs[cur_base + b + delta + m2] = src_bufs[cur_base + b + m2]; m2 += 1; }
    }
    for k = 0 < arl_n; k++ { src_bufs[cur_base + a + k] = arl_out[k]; }
    cur_len += delta;
    grow_count[lx_depth] += 1;
    grow_len[lx_depth] = cur_len;
    return true;
}

// the character in front of the name (blanks, new lines and // comments are passed over); 0: the start of the file
i64 arl_before(i64 p) {
    p -= 1;
    while p >= 0 {
        i64 c = arl_at(p);
        if c == ' ' || c == 9 || c == 13 { p -= 1; continue; }
        if c == 10 {
            // the line above may end with a // comment: it is passed over
            i64 q = p - 1;
            while q >= 0 && arl_at(q) != 10 { q -= 1; }
            i64 r = q + 1;
            bool text = false;
            while r < p {
                if arl_at(r) == '"' { text = !text; }
                if !text && arl_at(r) == '/' && arl_at(r + 1) == '/' { break; }
                r += 1;
            }
            p = r - 1;
            continue;
        }
        if c == '/' && arl_at(p - 1) == '*' {
            p -= 2;
            while p > 0 && !(arl_at(p - 1) == '/' && arl_at(p) == '*') { p -= 1; }
            p -= 2;
            continue;
        }
        return c;
    }
    return 0;
}

// one element, as `name.push(element); ` or `name.field = value; `; false: it names the array that is being made
bool arl_names(i64 a, i64 b, i64 nstart, i64 wn) {
    i64 p = a;
    while p < b {
        i64 c = arl_at(p);
        if c == '"' || c == 39 { p += 1; while p < b && arl_at(p) != c { if arl_at(p) == 92 { p += 1; } p += 1; } p += 1; continue; }
        if is_alnum(c) || c == '_' {
            i64 e = p;
            while e < b && (is_alnum(arl_at(e)) || arl_at(e) == '_') { e += 1; }
            if e - p == wn && arl_at(p - 1) != '.' {
                bool same = true;
                for k = 0 < wn; k++ { if arl_at(p + k) != arl_at(nstart + k) { same = false; } }
                if same { return true; }
            }
            p = e;
            continue;
        }
        p += 1;
    }
    return false;
}

// is the name at nstart the name of a register (x0 .. x30, w0, d0, v0, r0, sp, fp, lr, xzr)?
bool arl_is_register(i64 nstart, i64 wn) {
    i64 a = arl_at(nstart);
    i64 b = arl_at(nstart + 1);
    if wn == 2 && ((a == 's' && b == 'p') || (a == 'f' && b == 'p') || (a == 'l' && b == 'r')) { return true; }
    if wn == 3 && a == 'x' && b == 'z' && arl_at(nstart + 2) == 'r' { return true; }
    if wn < 2 || wn > 3 || !(a == 'x' || a == 'w' || a == 'd' || a == 'v' || a == 'r' || a == 'q' || a == 's') { return false; }
    for k = 1 < wn; k++ { if !is_digit(arl_at(nstart + k)) { return false; } }
    return true;
}

// the name just read (wn letters, cur_pos is behind it) is followed by a literal: write it out. true: read again from arl_start
bool literal_rewrite(i64 wn) {
    i64 nstart = cur_pos - wn;
    i64 p = arl_skip(cur_pos);
    i64 c0 = arl_at(p);
    if c0 != '=' && c0 != '[' { return false; }
    // name[N] = [..]   or   name[N][M] = {{..}, ..}
    i64 dims[2];
    i64 dim_open[2];
    i64 nd = 0;
    while arl_at(p) == '[' && nd < 2 {
        i64 e = arl_close(p);
        if e < 0 { return false; }
        dim_open[nd] = p;
        dims[nd] = e;
        nd += 1;
        p = arl_skip(e + 1);
    }
    if arl_at(p) != '=' || arl_at(p + 1) == '=' { return false; }
    i64 eq = p;
    i64 open = arl_skip(p + 1);
    i64 o = arl_at(open);
    if o != '[' && o != '{' { return false; }
    i64 before = arl_before(nstart);
    bool typed = is_alnum(before) || before == '_' || before == ']' || before == '>' || before == '^';
    if nd > 0 {
        if !typed { return false; }
        if nd == 1 && o == '[' {
            // int v[3] = [1, 2, 3]: the brace list of the language
            i64 e = arl_close(open);
            if e < 0 { return false; }
            src_bufs[cur_base + open] = '{';
            src_bufs[cur_base + e] = '}';
            arl_start = nstart;
            return true;
        }
        if nd == 2 && o == '{' && arl_at(arl_skip(open + 1)) == '{' {
            // two dimensions: the declaration, then one line for every value
            i64 e = arl_close(open);
            if e < 0 { return false; }
            arl_n = 0;
            arl_copy(nstart, eq);
            arl_str("; ");
            i64 at = arl_skip(open + 1);
            i64 row = 0;
            arl_lines(eq, at);
            while at < e {
                if arl_at(at) != '{' { die_help("a row of a two dimensional list is written in braces", "double m[2][3] = {{1, 2, 3}, {4, 5, 6}};"); }
                i64 re = arl_close(at);
                if re < 0 { return false; }
                i64 n = arl_ncomma;
                i64 from = at + 1;
                i64 col = 0;
                for k = 0 < n + 1; k++ {
                    i64 to = re;
                    if k < n { to = arl_comma[k]; }
                    if arl_skip(from) < to {
                        for z = 0 < wn; z++ { arl_put(arl_at(nstart + z)); }
                        arl_put('['); arl_num(row); arl_str("]["); arl_num(col); arl_str("] = ");
                        arl_copy(from, to);
                        arl_str("; ");
                        col += 1;
                    } else { arl_lines(from, to); }
                    from = to + 1;
                }
                row += 1;
                i64 nx = arl_skip(re + 1);
                if arl_at(nx) == ',' { nx = arl_skip(nx + 1); }
                arl_lines(re + 1, nx);
                at = nx;
            }
            // the ; of the statement stays behind: take away the one that was written last
            while arl_n > 0 && (arl_out[arl_n - 1] == ' ' || arl_out[arl_n - 1] == ';') { arl_n -= 1; }
            arl_start = nstart;
            return arl_replace(nstart, e + 1);
        }
        return false;
    }
    bool stmt = before == ';' || before == '{' || before == '}' || before == 0;
    // x0 = [x9 + 8]; in a naked function or a register block reads memory: a register name at the start of a statement is not a list
    if stmt && arl_is_register(nstart, wn) { return false; }
    if o == '[' {
        if !(before == ']' || before == '>' || stmt) { return false; }
        i64 e = arl_close(open);
        if e < 0 { return false; }
        i64 n = arl_ncomma;
        i64 count = 0;
        i64 from = open + 1;
        for k = 0 < n + 1; k++ {
            i64 to = e;
            if k < n { to = arl_comma[k]; }
            if arl_skip(from) < to {
                count += 1;
                if arl_names(from, to, nstart, wn) { die_help("a list cannot use the array that it is making", "make the value first:  int x = a[0];  then write the list"); }
            } else if k < n { die_help("a value is missing between two commas of this list", "write  [1, 2, 3]"); }
            from = to + 1;
        }
        arl_n = 0;
        for z = 0 < wn; z++ { arl_put(arl_at(nstart + z)); }
        arl_str(" = arr(");
        if count < 1 { arl_num(1); } else { arl_num(count); }
        arl_put(')');
        from = open + 1;
        arl_lines(eq, from);
        for k = 0 < n + 1; k++ {
            i64 to = e;
            if k < n { to = arl_comma[k]; }
            if arl_skip(from) < to {
                arl_str("; ");
                for z = 0 < wn; z++ { arl_put(arl_at(nstart + z)); }
                arl_str(".push(");
                arl_copy(from, to);
                arl_put(')');
            } else { arl_lines(from, to); }
            from = to + 1;
        }
        arl_start = nstart;
        return arl_replace(nstart, e + 1);
    }
    // {x: 1, y: 2} after a type and a name
    if !(is_alnum(before) || before == '_' || before == '>') { return false; }
    i64 f = arl_skip(open + 1);
    if !(is_letter(arl_at(f)) || arl_at(f) == '_') { return false; }
    while is_alnum(arl_at(f)) || arl_at(f) == '_' { f += 1; }
    f = arl_skip(f);
    if arl_at(f) != ':' || arl_at(f + 1) == ':' { return false; }
    i64 e = arl_close(open);
    if e < 0 { return false; }
    i64 n = arl_ncomma;
    arl_n = 0;
    for z = 0 < wn; z++ { arl_put(arl_at(nstart + z)); }
    i64 from = open + 1;
    arl_lines(eq, from);
    for k = 0 < n + 1; k++ {
        i64 to = e;
        if k < n { to = arl_comma[k]; }
        i64 a = arl_skip(from);
        if a < to {
            i64 b = a;
            while is_alnum(arl_at(b)) || arl_at(b) == '_' { b += 1; }
            i64 colon = arl_skip(b);
            if b == a || arl_at(colon) != ':' { die_help("a struct is written with the names of its fields", "Point p = {{x: 1, y: 2}};"); }
            arl_lines(from, a);
            arl_str("; ");
            for z = 0 < wn; z++ { arl_put(arl_at(nstart + z)); }
            arl_put('.');
            arl_copy(a, b);
            arl_str(" = ");
            arl_copy(colon + 1, to);
        } else { arl_lines(from, to); }
        from = to + 1;
    }
    arl_start = nstart;
    return arl_replace(nstart, e + 1);
}

// a[lo..hi] (a name directly followed by brackets with .. at the top level of them, on one line) is written span(a, lo, hi) in the text
// (a view of a part of an array: Span<T> of the standard library). The name is the one just read (wn characters before cur_pos).
i64 slice_start;
bool slice_rewrite(i64 wn) {
    if str_eq(tok_text, "alloc") || str_eq(tok_text, "alloc0") || str_eq(tok_text, "free") || str_eq(tok_text, "grow") || str_eq(tok_text, "arr") { return false; }
    i64 p = cur_pos + 1;
    i64 depth = 0;
    i64 dots = 0 - 1;
    i64 close = 0 - 1;
    while p < cur_len && close < 0 {
        i64 c = src_bufs[cur_base + p];
        if c == 10 || c == ';' || c == '{' || c == '}' || c == '"' || c == 39 { return false; }
        if c == '(' || c == '[' { depth += 1; }
        else if c == ')' { depth -= 1; if depth < 0 { return false; } }
        else if c == ']' {
            if depth == 0 { close = p; } else { depth -= 1; }
        } else if c == '.' && depth == 0 && dots < 0 && src_bufs[cur_base + p + 1] == '.' && src_bufs[cur_base + p - 1] != '.' && src_bufs[cur_base + p + 2] != '.' {
            dots = p;
        }
        p += 1;
    }
    if close < 0 || dots < 0 { return false; }
    i64 nstart = cur_pos - wn;
    i64 lo_a = cur_pos + 1;
    i64 lo_n = dots - lo_a;
    i64 hi_a = dots + 2;
    i64 hi_n = close - hi_a;
    if lo_n <= 0 || hi_n <= 0 { return false; }
    i64 newlen = 5 + wn + 1 + lo_n + 1 + hi_n + 1;          // span( name , lo , hi )
    i64 oldlen = close + 1 - nstart;
    i64 delta = newlen - oldlen;
    if cur_len + delta + 2 >= 524288 { return false; }
    // the new text in a temporary place, then the rest of the file is moved
    char tmp[1100];
    if newlen >= 1090 { return false; }
    i64 q = 0;
    tmp[q] = 's'; tmp[q + 1] = 'p'; tmp[q + 2] = 'a'; tmp[q + 3] = 'n'; tmp[q + 4] = '('; q += 5;
    i64 k = 0;
    while k < wn { tmp[q] = tok_text[k]; q += 1; k += 1; }
    tmp[q] = ','; q += 1;
    k = 0;
    while k < lo_n { tmp[q] = src_bufs[cur_base + lo_a + k]; q += 1; k += 1; }
    tmp[q] = ','; q += 1;
    k = 0;
    while k < hi_n { tmp[q] = src_bufs[cur_base + hi_a + k]; q += 1; k += 1; }
    tmp[q] = ')'; q += 1;
    i64 tail = cur_len - (close + 1) + 1;                    // with the byte after the end of the file
    if delta > 0 {
        i64 m = tail - 1;
        while m >= 0 {
            src_bufs[cur_base + close + 1 + delta + m] = src_bufs[cur_base + close + 1 + m];
            m -= 1;
        }
    } else if delta < 0 {
        i64 m2 = 0;
        while m2 < tail {
            src_bufs[cur_base + close + 1 + delta + m2] = src_bufs[cur_base + close + 1 + m2];
            m2 += 1;
        }
    }
    k = 0;
    while k < q { src_bufs[cur_base + nstart + k] = tmp[k]; k += 1; }
    cur_len += delta;
    grow_count[lx_depth] += 1;
    grow_len[lx_depth] = cur_len;
    slice_start = nstart;
    return true;
}

// the next token
// "x = {x}, y = {y + 1}": a text with {expression} inside is written as ("x = " + str(x) + ", y = " + str(y + 1)) in the text of the file,
// and read again (a {{ is a { and a }} is a }). Only a text that has a {name or {( ... } or a {{ / }} is changed. cur_pos is at the opening quote.
char^ interp_tmp;
bool interp_rewrite() {
    i64 base = cur_base;
    i64 p = cur_pos + 1;
    i64 found = 0;
    // 1. find the end of the text on this line and see whether there is anything to do
    while true {
        if p >= cur_len { return false; }
        i64 c = src_bufs[base + p];
        if c == 10 { return false; }
        if c == '"' { break; }
        if c == 92 { p += 2; continue; }
        if c == '{' {
            i64 n1 = src_bufs[base + p + 1];
            if n1 == '{' { found = 1; p += 2; continue; }
            if is_letter(n1) || n1 == '(' {
                i64 d = 1;
                i64 e = p + 1;
                while e < cur_len && d > 0 {
                    i64 ec = src_bufs[base + e];
                    if ec == 10 || ec == '"' { return false; }
                    if ec == '{' { d += 1; }
                    if ec == '}' { d -= 1; }
                    e += 1;
                }
                if d != 0 { return false; }
                found = 1;
                p = e;
                continue;
            }
        }
        if c == '}' && src_bufs[base + p + 1] == '}' { found = 1; p += 2; continue; }
        p += 1;
    }
    if found == 0 { return false; }
    i64 close = p;
    // 2. build the new text
    i64 q = 0;
    i64 parts = 0;
    i64 lit_open = 0;              // 1 while a "..." piece is being written
    interp_tmp[q] = '('; q += 1;
    p = cur_pos + 1;
    while p < close {
        if q > 4000 { return false; }
        i64 c2 = src_bufs[base + p];
        if c2 == 92 {
            if lit_open == 0 { if parts > 0 { interp_tmp[q] = ' '; interp_tmp[q + 1] = '+'; interp_tmp[q + 2] = ' '; q += 3; } interp_tmp[q] = '"'; q += 1; lit_open = 1; parts += 1; }
            interp_tmp[q] = c2; interp_tmp[q + 1] = src_bufs[base + p + 1]; q += 2; p += 2;
            continue;
        }
        // the same rule as above: a value begins with a letter or ( after the brace; any other { is a brace
        if c2 == '{' && (is_letter(src_bufs[base + p + 1]) || src_bufs[base + p + 1] == '(') {
            i64 d2 = 1;
            i64 e2 = p + 1;
            while d2 > 0 {
                i64 ec2 = src_bufs[base + e2];
                if ec2 == '{' { d2 += 1; }
                if ec2 == '}' { d2 -= 1; }
                e2 += 1;
            }
            if lit_open == 1 { interp_tmp[q] = '"'; q += 1; lit_open = 0; }
            if parts > 0 { interp_tmp[q] = ' '; interp_tmp[q + 1] = '+'; interp_tmp[q + 2] = ' '; q += 3; }
            interp_tmp[q] = 's'; interp_tmp[q + 1] = 't'; interp_tmp[q + 2] = 'g'; interp_tmp[q + 3] = '('; q += 4;
            i64 k = p + 1;
            while k < e2 - 1 { interp_tmp[q] = src_bufs[base + k]; q += 1; k += 1; if q > 4000 { return false; } }
            interp_tmp[q] = ')'; q += 1;
            parts += 1;
            p = e2;
            continue;
        }
        if lit_open == 0 {
            if parts > 0 { interp_tmp[q] = ' '; interp_tmp[q + 1] = '+'; interp_tmp[q + 2] = ' '; q += 3; }
            interp_tmp[q] = '"'; q += 1; lit_open = 1; parts += 1;
        }
        if (c2 == '{' || c2 == '}') && src_bufs[base + p + 1] == c2 { p += 1; }       // {{ and }} are one brace
        i64 lc2 = src_bufs[base + p];
        if lc2 == '{' || lc2 == '}' {                       // a brace in the new text is written \x7b / \x7d, so that the text is not read as an interpolation again
            interp_tmp[q] = 92; interp_tmp[q + 1] = 'x'; interp_tmp[q + 2] = '7'; q += 3;
            if lc2 == '{' { interp_tmp[q] = 'b'; } else { interp_tmp[q] = 'd'; }
            q += 1; p += 1;
            continue;
        }
        interp_tmp[q] = lc2; q += 1; p += 1;
    }
    if lit_open == 1 { interp_tmp[q] = '"'; q += 1; }
    if parts == 0 { interp_tmp[q] = '"'; interp_tmp[q + 1] = '"'; q += 2; }
    interp_tmp[q] = ')'; q += 1;
    // 3. put it in the place of the text and move the rest of the file
    i64 oldlen = close + 1 - cur_pos;
    i64 delta = q - oldlen;
    if cur_len + delta + 2 >= 524288 { return false; }
    i64 tail = cur_len - (close + 1) + 1;
    if delta > 0 {
        i64 m = tail - 1;
        while m >= 0 { src_bufs[base + close + 1 + delta + m] = src_bufs[base + close + 1 + m]; m -= 1; }
    } else if delta < 0 {
        i64 m2 = 0;
        while m2 < tail { src_bufs[base + close + 1 + delta + m2] = src_bufs[base + close + 1 + m2]; m2 += 1; }
    }
    i64 w = 0;
    while w < q { src_bufs[base + cur_pos + w] = interp_tmp[w]; w += 1; }
    cur_len += delta;
    grow_count[lx_depth] += 1;
    grow_len[lx_depth] = cur_len;
    return true;
}

// is the word `str` that was just read in the place of a call (not a definition `String str(self)`, not `x.str()` or `A::str()`)?
bool str_call_context(i64 wn) {
    i64 p = cur_pos - wn - 1;
    while p >= 0 && is_space(src_bufs[cur_base + p]) { p -= 1; }
    if p < 0 { return true; }
    i64 c = src_bufs[cur_base + p];
    if c == '.' || c == ':' { return false; }
    if is_alnum(c) || c == '^' || c == ']' || c == '>' {
        // `return str(x)` is a call
        if p >= 5 && src_bufs[cur_base + p] == 'n' && src_bufs[cur_base + p - 1] == 'r' && src_bufs[cur_base + p - 2] == 'u' && src_bufs[cur_base + p - 3] == 't' && src_bufs[cur_base + p - 4] == 'e' && src_bufs[cur_base + p - 5] == 'r' { return true; }
        return false;
    }
    return true;
}

// the word `str` was just read: is it the type (a name or [] follows) and not a call or a variable?
i64 lc_after_space_lex() {
    i64 o = 0;
    while is_space(lc(o)) { o += 1; }
    return lc(o);
}

bool str_is_type_here() {
    i64 o = 0;
    while is_space(lc(o)) { o += 1; }
    i64 c = lc(o);
    if c == '[' {
        o += 1;
        while is_space(lc(o)) { o += 1; }
        return lc(o) == ']';
    }
    if !is_letter(c) { return false; }
    // a word that is an operator keyword after a variable named str (str xor 1, str and x)
    char w[8];
    i64 k = 0;
    while is_alnum(lc(o + k)) && k < 6 { w[k] = lc(o + k); k += 1; }
    w[k] = 0;
    if is_alnum(lc(o + k)) { return true; }
    if str_eq(@w, "xor") || str_eq(@w, "and") || str_eq(@w, "or") || str_eq(@w, "mod") || str_eq(@w, "is") { return false; }
    return true;
}

// flt is the short name of float (the owner's decision 2026-12-01, spec 122) where a type stands: before a name, [] or ^ (as for str), in
// (flt)x and sizeof(flt), and between < > as a type given to a generic; a variable that is called flt stays a variable
bool flt_is_type_here() {
    if str_is_type_here() { return true; }
    i64 o = 0;
    while is_space(lc(o)) { o += 1; }
    i64 after = lc(o);
    if after == '^' { return true; }
    if after != ')' && after != '>' && after != ',' { return false; }
    // the character before the word (the word is the three letters in front of cur_pos)
    i64 b = 0 - 4;
    while cur_pos + b >= 0 && is_space(lc(b)) { b -= 1; }
    if cur_pos + b < 0 { return false; }
    i64 before = lc(b);
    if after == ')' {
        if before != '(' { return false; }
        // (flt) x is a cast: after it comes a value; (flt) + 1 uses the variable
        if cur_pos + b - 1 >= 0 && is_alnum(lc(b - 1)) {
            // sizeof(flt) is the type; f(flt) passes the variable
            return b - 6 + cur_pos >= 0 && lc(b - 6) == 's' && lc(b - 5) == 'i' && lc(b - 4) == 'z' && lc(b - 3) == 'e' && lc(b - 2) == 'o' && lc(b - 1) == 'f';
        }
        i64 n = o + 1;
        while is_space(lc(n)) { n += 1; }
        i64 c = lc(n);
        return is_alnum(c) || c == '_' || c == '(' || c == '@';
    }
    if after == '>' { return before == '<' || before == ','; }
    return before == '<';
}

void next() {
    tok_seq += 1;
    prev_tok_line = err_line;
    prev_end_line = cur_line;
    prev_end_col = cur_pos - cur_line_start + 1;
    prev_end_base = cur_base;
    prev_end_ls = cur_line_start;
    while true {
        skip_blanks();
        if cur_pos < cur_len { break; }
        if lvl_inst[lx_depth] == 1 {
            tok_kind = T_EOF;
            tok_text[0] = 0;
            mark_pos();
            return;
        }
        if lx_depth == 0 {
            tok_kind = T_EOF;
            tok_text[0] = 0;
            mark_pos();
            return;
        }
        pop_file();
    }
    mark_pos();
    i64 c = lc(0);
    if c == 'f' && lc(1) == 'n' && lc(2) == 'o' && lc(3) == 's' && (lc(4) == 32 || lc(4) == 9) && fnos_at_line_start() {
        // fnos NAME { ... } : the block of an operating system (the same words as #target; owner 2026-12-13: "use fnos, no need to remember #target")
        adv(); adv(); adv(); adv();
        tg_read_block();
        next();
        return;
    }
    if c == '#' {
        adv();
        char dw[16];
        i64 dn = 0;
        while is_letter(lc(0)) && dn < 15 {
            dw[dn] = lc(0);
            dn += 1;
            adv();
        }
        dw[dn] = 0;
        if dn == 0 && lc(0) == '!' {
            // #!library : a marker of the whole file (the raw mode); the rest of the line is ignored
            adv();
            char mk[16];
            i64 mn = 0;
            while is_letter(lc(0)) && mn < 15 {
                mk[mn] = lc(0);
                mn += 1;
                adv();
            }
            mk[mn] = 0;
            if str_eq(@mk, "using") {
                // #!using asm : the file uses the low-level words (Reg::, Cpu::, raw, naked ...). They are open in every file today, so this only records the
                // wish of the file (docs/syntax-design.md 111); a later release will close them in a file that does not say it
                while lc(0) == 32 || lc(0) == 9 { adv(); }
                char uw[16];
                i64 un = 0;
                while is_letter(lc(0)) && un < 15 {
                    uw[un] = lc(0);
                    un += 1;
                    adv();
                }
                uw[un] = 0;
                if !str_eq(@uw, "asm") { die("unknown word after '#!using' (the known one is  #!using asm )"); }
                asm_marked = 1;
                while lc(0) != 10 && lc(0) != 0 { adv(); }
                next();
                return;
            }
            if str_eq(@mk, "nostd") {                        // #!nostd : no runtime and no library (already known: see nostd_marker)
                x_nostd = 1;
                while lc(0) != 10 && lc(0) != 0 { adv(); }
                next();
                return;
            }
            if !str_eq(@mk, "library") { die("unknown marker after '#!' (the known ones are  #!library, #!nostd  and  #!using asm )"); }
            bare_mode = 1;
            while lc(0) != 10 && lc(0) != 0 { adv(); }
            next();
            return;
        }
        if str_eq(@dw, "import") {
            // #import <lib> / #import "file" : the token is the word import, written with its #
            tok_kind = T_IDENT;
            str_copy(tok_text, "import", 8);
            import_hash = 1;
            return;
        }
        if str_eq(@dw, "pragma") {
            // #pragma read | readonly [begin | end]: data that must not change (docs/syntax-design.md 70)
            while lc(0) == 32 || lc(0) == 9 { adv(); }
            char pw[16];
            i64 pn = 0;
            while is_letter(lc(0)) && pn < 15 { pw[pn] = lc(0); pn += 1; adv(); }
            pw[pn] = 0;
            if !(str_eq(@pw, "read") || str_eq(@pw, "readonly")) { die("unknown #pragma (the known one is  #pragma read , also  #pragma readonly )"); }
            while lc(0) == 32 || lc(0) == 9 { adv(); }
            char pm[16];
            i64 pk = 0;
            while is_letter(lc(0)) && pk < 15 { pm[pk] = lc(0); pk += 1; adv(); }
            pm[pk] = 0;
            if str_eq(@pm, "begin") { ro_block = 1; }
            else if str_eq(@pm, "end") { ro_block = 0; }
            else if pk != 0 { die("after #pragma read only begin or end can follow"); }
            else if tok_seq <= lvl_seq0[lx_depth] + 1 { ro_file = ro_file | (1 << lx_depth); }     // the first thing of the file: all of its globals
            else { ro_next = 1; }                                                                   // the next global variable
            while lc(0) != 10 && lc(0) != 0 { adv(); }
            next();
            return;
        }
        if str_eq(@dw, "multitask") || str_eq(@dw, "multithread") {   // #multithread is the old name of #multitask (owner 2026-12-12), still accepted
            mt_pending = 1;              // the next statement must be a for loop: its iterations run on several threads
            next();
            return;
        }
        if str_eq(@dw, "require") {
            // #require cpu "crc32" : the program needs this extension of the CPU (Cpu::crc32 ... work only then)
            while lc(0) == 32 || lc(0) == 9 { adv(); }
            char rw[32];
            i64 rk = 0;
            while is_letter(lc(0)) && rk < 30 { rw[rk] = lc(0); rk += 1; adv(); }
            rw[rk] = 0;
            if !str_eq(@rw, "cpu") { die("after #require can follow:  cpu \"name\"  (the known name is crc32)"); }
            while lc(0) == 32 || lc(0) == 9 { adv(); }
            if lc(0) != '"' { die("write  #require cpu \"crc32\"  (the name of the extension in quotes)"); }
            adv();
            char rn[32];
            i64 rl = 0;
            while lc(0) != '"' && lc(0) != 10 && lc(0) != 0 && rl < 30 { rn[rl] = lc(0); rl += 1; adv(); }
            rn[rl] = 0;
            if lc(0) != '"' { die("the name of the extension needs a closing quote"); }
            adv();
            if !str_eq(@rn, "crc32") { die_name("this CPU extension is not known (the known name is crc32)", @rn); }
            if x_target == 32 { die("the ARM32 target does not have the extension crc32 (it is in ARMv8; this target is ARMv7)"); }
            if req_cpu % 2 == 0 { req_cpu += 1; }
            while lc(0) != 10 && lc(0) != 0 { adv(); }
            next();
            return;
        }
        if str_eq(@dw, "expect") {
            // #expect instructions <= N : the next function must be made of N instructions or fewer (the compiler stops when it is not)
            while lc(0) == 32 || lc(0) == 9 { adv(); }
            char ew[32];
            i64 ek = 0;
            while is_letter(lc(0)) && ek < 30 {
                ew[ek] = lc(0);
                ek += 1;
                adv();
            }
            ew[ek] = 0;
            if !str_eq(@ew, "instructions") { die("after #expect can follow:  instructions <= N"); }
            while lc(0) == 32 || lc(0) == 9 { adv(); }
            if lc(0) != '<' { die("write  #expect instructions <= N  (a number after <=)"); }
            adv();
            if lc(0) != '=' { die("write  #expect instructions <= N  (a number after <=)"); }
            adv();
            while lc(0) == 32 || lc(0) == 9 { adv(); }
            i64 en = 0;
            i64 ed = 0;
            while is_digit(lc(0)) {
                en = en * 10 + (lc(0) - '0');
                ed += 1;
                adv();
            }
            if ed == 0 || en < 1 { die("write  #expect instructions <= N  (a number of 1 or more after <=)"); }
            expect_pending = en;
            expect_line = err_line;
            str_copy(expect_file, err_file, 128);
            while lc(0) != 10 && lc(0) != 0 { adv(); }
            next();
            return;
        }
        if str_eq(@dw, "allow") {
            // #allow syscall : this program calls the system by number on purpose (no warning about syscall(...))
            while lc(0) == 32 || lc(0) == 9 { adv(); }
            char aw[32];
            i64 ak = 0;
            while is_letter(lc(0)) && ak < 30 {
                aw[ak] = lc(0);
                ak += 1;
                adv();
            }
            aw[ak] = 0;
            if str_eq(@aw, "syscall") { allow_syscall = 1; }
            else { die("after #allow can follow: syscall"); }
            while lc(0) != 10 && lc(0) != 0 { adv(); }
            next();
            return;
        }
        if str_eq(@dw, "start") {
            // #start NAME : the program starts in this function (a #target program: the start code calls it; a raw file: the first instruction jumps to it)
            while lc(0) == 32 || lc(0) == 9 { adv(); }
            if !is_letter(lc(0)) { die_help("#start needs the name of a function", "write  #start kernel_main"); }
            i64 sk = 0;
            while is_alnum(lc(0)) || lc(0) == '_' {
                if sk < 62 { tg_start[sk] = lc(0); sk += 1; }
                adv();
            }
            tg_start[sk] = 0;
            tg_start_set = 1;
            while lc(0) != 10 && lc(0) != 0 { adv(); }
            next();
            return;
        }
        if str_eq(@dw, "target") {
            tg_read_block();
            next();
            return;
        }
        if str_eq(@dw, "reserve") {
            // #reserve x19, x20 : the compiler never uses these registers; the program does (Reg::x19, register { })
            while true {
                while lc(0) == 32 || lc(0) == 9 { adv(); }
                if lc(0) != 'x' { die("#reserve takes registers: #reserve x18, x19"); }
                adv();
                i64 rn = 0;
                i64 rd = 0;
                while is_digit(lc(0)) {
                    rn = rn * 10 + (lc(0) - '0');
                    rd += 1;
                    adv();
                }
                if rd == 0 || !(rn == 18 || (rn >= 19 && rn <= 25)) { die("only x18 and x19 .. x25 can be reserved (x0 .. x17 are used by every expression, x26 .. x30 by the runtime)"); }
                reserve_mask = reserve_mask | (1 << rn);
                while lc(0) == 32 || lc(0) == 9 { adv(); }
                if lc(0) == ',' { adv(); } else { break; }
            }
            next();
            return;
        }
        if str_eq(@dw, "if") {
            if !cond_true() { cond_skip(true); }                  // false: the lines are not read up to the #else (the else part is read) or the #end
            next();
            return;
        }
        if str_eq(@dw, "else") {
            while cur_pos < cur_len && lc(0) != 10 { adv(); }
            cond_skip(false);                                     // the part before was read: the lines of the else are not
            next();
            return;
        }
        if str_eq(@dw, "end") {
            while cur_pos < cur_len && lc(0) != 10 { adv(); }       // the end of a part that was read
            next();
            return;
        }
        if !str_eq(@dw, "define") { die("unknown directive after #"); }
        while lc(0) == 32 || lc(0) == 9 { adv(); }
        if !is_letter(lc(0)) { die_help("#define needs a name", "write #define NAME value"); }
        if def_count >= 2048 * tbl_mult { die("too many #define names"); }
        i64 di = def_count;
        i64 dk = 0;
        while is_alnum(lc(0)) {
            if dk < 62 {
                def_name[di * 64 + dk] = lc(0);
                dk += 1;
            }
            adv();
        }
        def_name[di * 64 + dk] = 0;
        def_fc[def_name[di * 64] & 255] = 1;
        while lc(0) == 32 || lc(0) == 9 { adv(); }
        i64 dv = 0;
        while cur_pos < cur_len && lc(0) != 10 && !(lc(0) == '/' && lc(1) == '/') {
            if dv < 250 {
                def_val[di * 256 + dv] = lc(0);
                dv += 1;
            }
            adv();
        }
        while dv > 0 && (def_val[di * 256 + dv - 1] == 32 || def_val[di * 256 + dv - 1] == 9) { dv -= 1; }
        def_val[di * 256 + dv] = 0;
        if dv < 248 && define_is_expr(def_val + di * 256, dv) {
            i64 mv = dv;
            while mv > 0 {
                def_val[di * 256 + mv] = def_val[di * 256 + mv - 1];
                mv -= 1;
            }
            def_val[di * 256] = '(';
            def_val[di * 256 + dv + 1] = ')';
            def_val[di * 256 + dv + 2] = 0;
        }
        def_count += 1;
        next();
        return;
    }
    if c == 'r' && lc(1) == '"' {
        // raw string r"...": no escapes, ends at the next double quote
        adv();
        adv();
        tok_kind = T_STR;
        i64 rn = 0;
        while lc(0) != '"' {
            if cur_pos >= cur_len { die_help("unterminated string", "add the closing \" before the end of the line (a text cannot continue on the next line)"); }
            if rn >= 8000 { die_help("string literal too long", "split the text in two with +, or put it in a file and read it"); }
            tok_str[rn] = lc(0);
            rn += 1;
            adv();
        }
        adv();
        tok_str[rn] = 0;
        tok_str_len = rn;
        return;
    }
    if is_letter(c) {
        i64 wn = 0;
        while is_alnum(lc(0)) {
            if wn >= 63 { die("name too long (63 characters at most)"); }
            tok_text[wn] = lc(0);
            wn += 1;
            adv();
        }
        tok_text[wn] = 0;
        tok_kind = T_IDENT;
        // jout and jin are the names of cout and cin (the owner's decision 2026-11-03, docs/syntax-design.md 105): the same words to the compiler
        if wn == 4 && str_eq(tok_text, "jout") { str_copy(tok_text, "cout", 8); }
        else if wn == 3 && str_eq(tok_text, "jin") { str_copy(tok_text, "cin", 8); }
        // a #target machine has no process to end: `main` is an ordinary function there (named j2k_kernel inside), the start code calls it and writes its result to the exit device
        else if tg_on == 1 && !str_eq(@tg_start, "main") && str_eq(tok_text, @tg_start) { str_copy(tok_text, "j2k_kernel", 16); }
        else if wn == 4 && str_eq(tok_text, "jerr") { str_copy(tok_text, "cerr", 8); }
        // i64 is another name of int while int is 64 bits (owner's decision 2026-11-06, docs/syntax-design.md 110): the same word to the compiler
        else if wn == 3 && str_eq(tok_text, "i64") { str_copy(tok_text, "int", 8); }
        // stg(x) makes text from a value (the call; `str` is the name of the type only: the owner removed the call str(x) on 2026-11-27, spec 117)
        // str is the short name of String when it is followed by a name (str s) or by [] (str[] v); str(x) and a variable called str stay as they are
        if wn == 3 && str_eq(tok_text, "str") && str_is_type_here() { str_copy(tok_text, "String", 8); }
        else if wn == 3 && str_eq(tok_text, "flt") && flt_is_type_here() { str_copy(tok_text, "float", 8); }
        // str(x) (the old call) was removed in 1.2.42.0 (the owner cut it on 2026-11-27, spec 117; two releases warned): stg(x) makes the text
        else if wn == 3 && str_eq(tok_text, "str") && lc_after_space_lex() == '(' && str_call_context(wn) {
            die_help("str(x) was removed in 1.2.42.0", "write stg(x): it makes text from a value (str is the name of the type String only)");
        }
        if lc(0) == '[' && slice_rewrite(wn) {
            // a[lo..hi] became span(a, lo, hi): read it again from the start of the name
            cur_pos = slice_start;
            next();
            return;
        }
        if (lc(0) == ' ' || lc(0) == '=' || lc(0) == '[' || lc(0) == 9 || lc(0) == 10 || lc(0) == '/') && literal_rewrite(wn) {
            // a literal was written out: read it again from the start of the name
            cur_pos = arl_start;
            next();
            return;
        }
        if wn == 6 && str_eq(tok_text, "import") { import_hash = 0; }
        i64 dfound = find_define(tok_text);
        if dfound >= 0 {
            push_macro(def_val + dfound * 256);
            next();
            return;
        }
        gen_use();
        // own(p) is the call form of move(p) for a parameter that takes ownership (docs/syntax-design.md 135.2): the same token
        if wn == 3 && str_eq(tok_text, "own") && lc_after_space_lex() == '(' && find_func("own") < 0 { str_copy(tok_text, "move", 256); }
        // xor= shl= shr= are operators (the words themselves are operators too)
        if lc(0) == '=' && lc(1) != '=' {
            if str_eq(tok_text, "xor") || str_eq(tok_text, "shl") || str_eq(tok_text, "shr") {
                tok_text[wn] = '=';
                tok_text[wn + 1] = 0;
                tok_kind = T_OP;
                adv();
            }
        }
        return;
    }
    if is_digit(c) {
        tok_kind = T_NUM;
        tok_char = 0;
        tok_float = 0;
        tok_num = 0;
        if c == '0' && (lc(1) == 'x' || lc(1) == 'X') {
            adv();
            adv();
            if hex_value(lc(0)) < 0 { die_help("bad hex number", "a hex number is 0x followed by digits 0-9 and a-f"); }
            while hex_value(lc(0)) >= 0 || (lc(0) == '_' && hex_value(lc(1)) >= 0) {
                if lc(0) == '_' {
                    adv();                                   // 0x0900_0000 : a _ between digits is ignored
                    continue;
                }
                tok_num = tok_num * 16 + hex_value(lc(0));
                adv();
            }
        } else if c == '0' && (lc(1) == 'b' || lc(1) == 'B') {
            adv();
            adv();
            if lc(0) != '0' && lc(0) != '1' { die_help("bad binary number", "a binary number is 0b followed by 0 and 1"); }
            while lc(0) == '0' || lc(0) == '1' || (lc(0) == '_' && (lc(1) == '0' || lc(1) == '1')) {
                if lc(0) == '_' {
                    adv();
                    continue;
                }
                tok_num = tok_num * 2 + (lc(0) - '0');
                adv();
            }
        } else {
            i64 fm = 0;                                      // the first 18 digits, for a decimal number with a long whole part
            i64 fextra = 0;                                  // the digits after those
            i64 fdd = 0;
            while is_digit(lc(0)) || (lc(0) == '_' && is_digit(lc(1))) {
                if lc(0) == '_' {
                    adv();                                   // 1_000_000
                    continue;
                }
                tok_num = tok_num * 10 + (lc(0) - '0');
                if fm > 0 || lc(0) != '0' { fdd += 1; }
                if fdd <= 18 { fm = fm * 10 + (lc(0) - '0'); } else { fextra += 1; }
                adv();
            }
            // 1.5   2.5e10   1e-3   (a "." must be followed by a digit: 0..10 is a range)
            bool has_frac = lc(0) == '.' && is_digit(lc(1));
            bool has_exp = (lc(0) == 'e' || lc(0) == 'E') && (is_digit(lc(1)) || ((lc(1) == '+' || lc(1) == '-') && is_digit(lc(2))));
            if has_frac || has_exp {
                tok_float = 1;
                tok_mant = tok_num;
                tok_exp = 0;
                if fextra > 0 {
                    tok_mant = fm;                           // 12345678901234567890.0 : the first 18 digits and a power of ten
                    tok_exp = fextra;
                }
                if has_frac {
                    adv();
                    while is_digit(lc(0)) {
                        if tok_mant <= 99999999999999999 {          // more than 18 digits are not kept (a double has about 16)
                            tok_mant = tok_mant * 10 + (lc(0) - '0');
                            tok_exp -= 1;
                        }
                        adv();
                    }
                }
                if lc(0) == 'e' || lc(0) == 'E' {
                    adv();
                    i64 exp_sign = 1;
                    if lc(0) == '-' {
                        exp_sign = 0 - 1;
                        adv();
                    } else if lc(0) == '+' {
                        adv();
                    }
                    i64 exp_val = 0;
                    while is_digit(lc(0)) {
                        if exp_val < 1000 { exp_val = exp_val * 10 + (lc(0) - '0'); }
                        adv();
                    }
                    tok_exp += exp_sign * exp_val;
                }
                if tok_exp > 330 || tok_exp < 0 - 360 { die("float literal exponent out of range (-360..330 after the digits are counted)"); }
            }
        }
        return;
    }
    if c == '"' {
        if interp_rewrite() { next(); return; }
        adv();
        tok_kind = T_STR;
        i64 sn = 0;
        while lc(0) != '"' {
            if cur_pos >= cur_len { die_help("unterminated string", "add the closing \" before the end of the line (a text cannot continue on the next line)"); }
            i64 sch = lc(0);
            adv();
            bool sesc = sch == 92;
            if sch == 92 { sch = read_escape(); }
            if sesc && sch == 0 { die_help("a text cannot hold a zero byte (\\0 or \\x00): a text ends at the first zero, so the rest would be lost", "make the String and add the byte: String s = \"ab\"; s.push(0); s += \"cd\";"); }
            if sn >= 8000 { die_help("string literal too long", "split the text in two with +, or put it in a file and read it"); }
            tok_str[sn] = sch;
            sn += 1;
        }
        adv();
        tok_str[sn] = 0;
        tok_str_len = sn;
        if sn >= 2 && tok_str[sn - 2] == '/' && tok_str[sn - 1] == 'n' {
            // "/n" or "text/n": a slash and the letter n (not a new line) unless the text is a path with more slashes
            i64 sl = 0;
            i64 sli = 0;
            while sli < sn { if tok_str[sli] == '/' { sl += 1; } sli += 1; }
            if sl == 1 { warn("this text ends with /n (a slash and the letter n): a new line is written \\n, with a backslash", "slash-n"); }
        }
        return;
    }
    if c == 39 {
        adv();
        tok_kind = T_NUM;
        tok_char = 1;
        tok_float = 0;
        i64 cch = lc(0);
        adv();
        if cch == 92 { cch = read_escape(); }
        if lc(0) != 39 { die_help("unterminated character literal", "a character is written between single quotes: 'a'"); }
        adv();
        tok_num = cch;
        return;
    }
    if c == '=' && lc(1) == '>' && fat_arrow() { return; }
    // operators: longest match
    tok_kind = T_OP;
    i64 c1 = lc(1);
    i64 c2 = lc(2);
    i64 len = 1;
    if (c == '<' && c1 == '<' && c2 == '=') || (c == '>' && c1 == '>' && c2 == '=') {
        len = 3;
    } else if (c == '&' && c1 == '&') || (c == '|' && c1 == '|') || (c == '=' && c1 == '=') {
        len = 2;
    } else if (c == '!' && c1 == '=') || (c == '<' && c1 == '=') || (c == '>' && c1 == '=') {
        len = 2;
    } else if (c == '<' && c1 == '<') || (c == '>' && c1 == '>') || (c == ':' && c1 == ':') {
        len = 2;
    } else if (c == '+' && c1 == '=') || (c == '-' && c1 == '=') || (c == '*' && c1 == '=') {
        len = 2;
    } else if (c == '/' && c1 == '=') || (c == '%' && c1 == '=') || (c == '&' && c1 == '=') {
        len = 2;
    } else if (c == '|' && c1 == '=') || (c == '+' && c1 == '+') || (c == '-' && c1 == '-') {
        len = 2;
    } else if c == '-' && c1 == '>' {
        len = 2;                         // ->  (a lambda)
    }
    i64 k = 0;
    while k < len {
        tok_text[k] = lc(0);
        adv();
        k += 1;
    }
    tok_text[len] = 0;
}


// `=> expression` after the head of a function or a lambda is `{ return expression; }` (spec 115, owner 2026-11-27): int sq(int a) => a * a;
// The expression ends at the first ; at depth 0 (the ; is part of the form), or at a , or an unmatched ) (a lambda inside a call: f(fn(int a) => a + 1, 2)).
char^ fa_out;
bool fat_arrow_is_lambda() {
    // look back from the `=` : `)` then its `(` then the word before it (the name of a function, or fn / fnv / a type word of a lambda), then what is before that word
    i64 p = cur_pos - 1;
    while p >= 0 && is_space(src_bufs[cur_base + p]) { p -= 1; }
    if p < 0 || src_bufs[cur_base + p] != ')' { return false; }
    i64 depth = 0;
    while p >= 0 {
        i64 ch = src_bufs[cur_base + p];
        if ch == ')' { depth += 1; }
        if ch == '(' { depth -= 1; if depth == 0 { break; } }
        p -= 1;
    }
    p -= 1;
    while p >= 0 && is_space(src_bufs[cur_base + p]) { p -= 1; }
    i64 xe = p;
    while p >= 0 && is_alnum(src_bufs[cur_base + p]) { p -= 1; }
    i64 xs = p + 1;
    if xe < xs { return false; }
    if xe - xs + 1 <= 3 && src_bufs[cur_base + xs] == 'f' && src_bufs[cur_base + xs + 1] == 'n' { return true; }       // fn( and fnv(
    while p >= 0 && is_space(src_bufs[cur_base + p]) { p -= 1; }
    if p < 0 { return false; }
    i64 y = src_bufs[cur_base + p];
    if y == '=' || y == '(' || y == ',' || y == '{' { return true; }
    if is_alnum(y) {
        i64 ye = p;
        while p >= 0 && is_alnum(src_bufs[cur_base + p]) { p -= 1; }
        if ye - p == 6 && src_bufs[cur_base + p + 1] == 'r' && src_bufs[cur_base + p + 2] == 'e' && src_bufs[cur_base + p + 3] == 't' { return true; }    // return
    }
    return false;
}

bool fat_arrow() {
    if fat_arrow_is_lambda() { die_help("=> is for a function with a name (int f(int a) => a * 2;); a lambda keeps its braces", "write  fn(int a) { return a * 2; }"); }
    i64 n = 0;
    fa_out[0] = 0;
    append_text(fa_out, "{ return ");
    n = str_len(fa_out);
    i64 k = 2;
    i64 depth = 0;
    i64 used = 0;
    while true {
        i64 c = lc(k);
        if c == 0 || n >= 880 { die_help("=> needs an expression that ends with ;", "write  int f(int a) => a * 2;   (one expression; use { } for more lines)"); }
        if c == '"' || c == 39 {
            i64 q = c;
            fa_out[n] = c;
            n += 1;
            k += 1;
            while lc(k) != 0 && lc(k) != q && n < 880 {
                if lc(k) == 92 { fa_out[n] = lc(k); n += 1; k += 1; }
                fa_out[n] = lc(k);
                n += 1;
                k += 1;
            }
            fa_out[n] = lc(k);
            n += 1;
            k += 1;
            continue;
        }
        if c == '(' || c == '[' || c == '{' { depth += 1; }
        if c == ')' || c == ']' || c == '}' {
            if depth == 0 { used = k; break; }
            depth -= 1;
        }
        if depth == 0 && c == ',' { used = k; break; }
        if depth == 0 && c == ';' { used = k + 1; break; }
        if c == 10 { c = ' '; }
        fa_out[n] = c;
        n += 1;
        k += 1;
    }
    fa_out[n] = 0;
    append_text(fa_out, "; }");
    i64 e = 2;
    while e < n && is_space(fa_out[9 + (e - 2)]) { e += 1; }
    if str_len(fa_out) <= 12 { die_help("=> needs an expression", "write  int f(int a) => a * 2;"); }
    i64 u = 0;
    while u < used { adv(); u += 1; }
    push_macro(fa_out);
    next();
    return true;
}

// ------------------------------------------------------------ parser helpers

// is the current token this operator or word?
bool tok_is(char^ s) {
    if tok_kind != T_OP && tok_kind != T_IDENT { return false; }
    return str_eq(tok_text, s);
}

bool accept(char^ s) {
    if tok_is(s) {
        next();
        return true;
    }
    return false;
}

i64 soft_paren_line;         // the line where a missing ')' or ']' was reported: the ';' that follows is not reported again

void missing_semicolon(i64 soft) {
    if soft == 1 && soft_paren_line == prev_tok_line { return; }
    char m[100];
    err_line = prev_end_line;            // the message points just after the last token of the line above
    err_col = prev_end_col;
    err_base = prev_end_base;
    err_ls = prev_end_ls;
    str_copy(@m, "expected ';' at the end of line ", 100);
    append_int(@m, prev_tok_line);
    append_text(@m, ": the statement is not finished");
    if soft == 1 { soft_error(@m); } else { die(@m); }
}

void expect(char^ s) {
    if !tok_is(s) {
        if str_eq(s, ";") && err_line > prev_tok_line && prev_tok_line > 0 {
            // the ';' is missing at the end of a line: say so, go on as if it was written (the next token is not used up)
            missing_semicolon(1);
            return;
        }
        if (str_eq(s, ")") || str_eq(s, "]")) && err_line > prev_tok_line && prev_tok_line > 0 && pass_no == 1 {
            // a ')' or ']' missing at the end of a line: the same way
            char m2[100];
            i64 sv_line = err_line;
            i64 sv_col = err_col;
            i64 sv_base = err_base;
            i64 sv_ls = err_ls;
            err_line = prev_end_line;
            err_col = prev_end_col;
            err_base = prev_end_base;
            err_ls = prev_end_ls;
            str_copy(@m2, "expected '", 100);
            append_text(@m2, s);
            append_text(@m2, "' at the end of line ");
            append_int(@m2, prev_tok_line);
            append_text(@m2, ": it is not closed");
            soft_error(@m2);
            err_line = sv_line;
            err_col = sv_col;
            err_base = sv_base;
            err_ls = sv_ls;
            soft_paren_line = prev_tok_line;
            return;
        }
        begin_msg("error");
        write_err("expected '");
        write_err(s);
        write_err("', but found ");
        if tok_kind == T_EOF {
            write_err("the end of the file");
        } else if tok_kind == T_STR {
            write_err("a text");
        } else {
            write_err("'");
            write_err(tok_text);
            write_err("'");
        }
        end_msg();
        die_end();
    }
    next();
}

// -xlines: the file number * 1048576 + the line of the token that is read now
i64 ln_mark() {
    if lvl_lib[lx_depth] == 1 { return 0; }          // a built-in library has no lines of the user
    char^ fnm = lvl_name + lx_depth * 128;
    i64 fid = 0;
    while fid < ln_nfiles && !str_eq(ln_names + fid * 128, fnm) { fid += 1; }
    if fid == ln_nfiles {
        if fid >= 64 { fid = 63; } else { str_copy(ln_names + fid * 128, fnm, 128); ln_nfiles += 1; }
    }
    return fid * 1048576 + cur_line;
}

// the tables of this file (made by tools/tables_to_reserve.py; a program that imports only this file calls it itself)
void tables_init_jc_lex() {
    src_bufs = (char^)tbl_get((8388608) * 1);
    stk_pos = (i64^)tbl_get((16) * 8);
    stk_line = (i64^)tbl_get((16) * 8);
    stk_ls = (i64^)tbl_get((16) * 8);
    stk_len = (i64^)tbl_get((16) * 8);
    lvl_name = (char^)tbl_get((2048) * 1);
    inc_names = (char^)tbl_get((65536) * 1);
    lvl_inst = (i64^)tbl_get((16) * 8);
    lvl_lib = (i64^)tbl_get((16) * 8);
    def_name = (char^)tbl_get((131072) * 1);
    def_val = (char^)tbl_get((524288) * 1);
    def_fc = (char^)tbl_get((256) * 1);
    tg_name = (char^)tbl_get((64) * 1);
    ce_line = (char^)tbl_get((512) * 1);
    ce_txt = (char^)tbl_get((256) * 1);
    tok_text = (char^)tbl_get((256) * 1);
    tok_str = (char^)tbl_get((8192) * 1);
    sug_buf = (char^)tbl_get((64) * 1);
    sug_row = (i64^)tbl_get((130) * 8);
    lvl_seq0 = (i64^)tbl_get((16) * 8);
    lcl_names = (char^)tbl_get((16384) * 1);
    lcl_files = (char^)tbl_get((32768) * 1);
    lcl_all = (char^)tbl_get((65536) * 1);
    lcl_all_fn = (i64^)tbl_get((1024) * 8);
    lcl_out = (char^)tbl_get((524288) * 1);
    grow_count = (i64^)tbl_get((17) * 8);
    grow_len = (i64^)tbl_get((17) * 8);
    lib_dir = (char^)tbl_get((256) * 1);
    arl_out = (char^)tbl_get((32768) * 1);
    arl_comma = (i64^)tbl_get((1024) * 8);
    interp_tmp = (char^)tbl_get((4096) * 1);
    fa_out = (char^)tbl_get((900) * 1);
}
