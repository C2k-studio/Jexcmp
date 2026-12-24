// Str: functions on 0-terminated text (a char array, a string literal or a char^)
struct Str {
    static i64 len(char^ s) {
        i64 n = 0;
        while s[n] != 0 { n += 1; }
        return n;
    }
    static bool eq(char^ a, char^ b) {
        i64 i = 0;
        while a[i] != 0 && b[i] != 0 {
            if a[i] != b[i] { return false; }
            i += 1;
        }
        return a[i] == b[i];
    }
    // < 0, 0 or > 0 like strcmp
    static i64 cmp(char^ a, char^ b) {
        i64 i = 0;
        while a[i] != 0 && a[i] == b[i] { i += 1; }
        return a[i] - b[i];
    }
    // copy src into dst (room for cap characters including the 0); returns the length
    static i64 copy(char^ dst, i64 cap, char^ src) {
        i64 i = 0;
        while src[i] != 0 && i < cap - 1 {
            dst[i] = src[i];
            i += 1;
        }
        if cap > 0 { dst[i] = 0; }
        return i;
    }
    // add src to the end of dst; returns the new length
    static i64 append(char^ dst, i64 cap, char^ src) {
        i64 n = Str::len(dst);
        i64 i = 0;
        while src[i] != 0 && n + i < cap - 1 {
            dst[n + i] = src[i];
            i += 1;
        }
        dst[n + i] = 0;
        return n + i;
    }
    // index of the first t in s, or -1
    static i64 find(char^ s, char^ t) {
        i64 n = Str::len(s);
        i64 m = Str::len(t);
        i64 i = 0;
        while i + m <= n {
            i64 j = 0;
            while j < m && s[i + j] == t[j] { j += 1; }
            if j == m { return i; }
            i += 1;
        }
        return -1;
    }
    static bool starts_with(char^ s, char^ prefix) {
        i64 i = 0;
        while prefix[i] != 0 {
            if s[i] != prefix[i] { return false; }
            i += 1;
        }
        return true;
    }
    // leading spaces, an optional sign, then digits (stops at the first other character)
    static i64 to_int(char^ s) {
        i64 i = 0;
        while s[i] == 32 || s[i] == 9 { i += 1; }
        i64 neg = 0;
        if s[i] == '-' {
            neg = 1;
            i += 1;
        } else if s[i] == '+' {
            i += 1;
        }
        i64 v = 0;
        while s[i] >= '0' && s[i] <= '9' {
            v = v * 10 + (s[i] - '0');
            i += 1;
        }
        if neg == 1 { return 0 - v; }
        return v;
    }
    // write v as text into dst (room for cap characters); returns the length
    static i64 from_int(char^ dst, i64 cap, i64 v) {
        char tmp[24];
        i64 n = 0;
        i64 neg = 0;
        if v < 0 {
            neg = 1;
            v = 0 - v;
        }
        if v == 0 {
            tmp[0] = '0';
            n = 1;
        }
        while v > 0 {
            tmp[n] = '0' + v % 10;
            v = v / 10;
            n += 1;
        }
        i64 total = n + neg;
        if total + 1 > cap { return -1; }
        i64 k = 0;
        if neg == 1 {
            dst[0] = '-';
            k = 1;
        }
        while n > 0 {
            n -= 1;
            dst[k] = tmp[n];
            k += 1;
        }
        dst[k] = 0;
        return total;
    }
}


// Hex: bytes as two hex digits each
//   Hex::encode("Hi") -> "4869"      Hex::decode("4869")? -> "Hi"
struct Hex {
    static String encode(String s) {
        String digits = "0123456789abcdef";
        String r = "";
        for i = 0 < s.len; i++ {
            i64 b = s[i] & 255;
            r.push(digits[b / 16]);
            r.push(digits[b % 16]);
        }
        return r;
    }
    static i64 nibble(char c) {
        if c >= '0' && c <= '9' { return c - '0'; }
        if c >= 'a' && c <= 'f' { return c - 'a' + 10; }
        if c >= 'A' && c <= 'F' { return c - 'A' + 10; }
        return -1;
    }
    static Result<String, Error> decode(String h) {
        if h.len % 2 != 0 { return Result<String, Error>::Err(Error::make(ErrorKind::Parse, "a hex text has an even number of digits")); }
        String r = "";
        i64 i = 0;
        while i < h.len {
            i64 a = Hex::nibble(h[i]);
            i64 b = Hex::nibble(h[i + 1]);
            if a < 0 || b < 0 { return Result<String, Error>::Err(Error::make(ErrorKind::Parse, "not a hex digit")); }
            r.push((char)(a * 16 + b));
            i += 2;
        }
        return Result<String, Error>::Ok(r);
    }
}

// Base64 (RFC 4648, with = at the end)
//   Base64::encode("Man") -> "TWFu"      Base64::decode("TWFu")? -> "Man"
struct Base64 {
    static String encode(String s) {
        String t = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
        String r = "";
        i64 i = 0;
        while i + 2 < s.len {
            i64 v = ((s[i] & 255) << 16) | ((s[i + 1] & 255) << 8) | (s[i + 2] & 255);
            r.push(t[(v >> 18) & 63]);
            r.push(t[(v >> 12) & 63]);
            r.push(t[(v >> 6) & 63]);
            r.push(t[v & 63]);
            i += 3;
        }
        if s.len - i == 1 {
            i64 v = (s[i] & 255) << 16;
            r.push(t[(v >> 18) & 63]);
            r.push(t[(v >> 12) & 63]);
            r.push('=');
            r.push('=');
        } else if s.len - i == 2 {
            i64 v = ((s[i] & 255) << 16) | ((s[i + 1] & 255) << 8);
            r.push(t[(v >> 18) & 63]);
            r.push(t[(v >> 12) & 63]);
            r.push(t[(v >> 6) & 63]);
            r.push('=');
        }
        return r;
    }
    static i64 value(char c) {
        if c >= 'A' && c <= 'Z' { return c - 'A'; }
        if c >= 'a' && c <= 'z' { return c - 'a' + 26; }
        if c >= '0' && c <= '9' { return c - '0' + 52; }
        if c == '+' { return 62; }
        if c == '/' { return 63; }
        return -1;
    }
    static Result<String, Error> decode(String b) {
        String r = "";
        i64 acc = 0;
        i64 bits = 0;
        for i = 0 < b.len; i++ {
            char c = b[i];
            if c == '=' { break; }
            if c == 10 || c == 13 || c == 32 { continue; }
            i64 v = Base64::value(c);
            if v < 0 { return Result<String, Error>::Err(Error::make(ErrorKind::Parse, "not a base64 character")); }
            acc = (acc << 6) | v;
            bits += 6;
            if bits >= 8 {
                bits -= 8;
                r.push((char)((acc >> bits) & 255));
            }
        }
        return Result<String, Error>::Ok(r);
    }
}

// hex, base64: the short names (Hex::hex.encode(s), with  using Hex;  hex.encode(s));  decode throws on a text that is not valid

// Fmt: numbers and text laid out for people.
//   Fmt::fixed(3.14159, 2) -> "3.14"      Fmt::pad_left("7", 3, '0') -> "007"      Fmt::thousands(1234567) -> "1,234,567"
//   Fmt::hex(255) -> "ff"      Fmt::bin(5) -> "101"      Fmt::percent(0.256, 1) -> "25.6%"      Fmt::bytes(1536) -> "1.5 KB"
struct Fmt {
    // s with c added on the left until it has `width` characters (a longer text stays as it is)
    static String pad_left(String s, i64 width, char c) {
        String r = "";
        i64 n = width - s.len;
        for i = 0 < n; i++ { r.push(c); }
        r += s;
        return r;
    }
    // s with c added on the right
    static String pad_right(String s, i64 width, char c) {
        String r = s;
        i64 n = width - s.len;
        for i = 0 < n; i++ { r.push(c); }
        return r;
    }
    // the number x with exactly `digits` digits after the point (0 .. 15), rounded half away from zero
    static String fixed(double x, i64 digits) {
        if digits < 0 { digits = 0; }
        if digits > 15 { digits = 15; }
        bool neg = x < 0.0;
        double v = x;
        if neg { v = 0.0 - v; }
        double scale = 1.0;
        for i = 0 < digits; i++ { scale = scale * 10.0; }
        double r = v * scale + 0.5;
        if r >= 9.0e18 { return stg(x); }
        i64 n = (i64)r;
        i64 sc = (i64)scale;
        String s = stg(n / sc);
        if digits > 0 {
            String f = stg(n % sc);
            s += ".";
            s += Fmt::pad_left(f, digits, '0');
        }
        if neg && n != 0 { return "-" + s; }
        return s;
    }
    // the digits of n (n >= 0) in the base b (2 .. 16)
    static String base(i64 n, i64 b) {
        if n == 0 { return "0"; }
        String digits = "0123456789abcdef";
        String r = "";
        i64 v = n;
        while v > 0 {
            r.push(digits[v % b]);
            v = v / b;
        }
        String out = "";
        i64 i = r.len - 1;
        while i >= 0 {
            out.push(r[i]);
            i -= 1;
        }
        return out;
    }
    static String hex(i64 n) {
        if n < 0 { return "-" + Fmt::base(0 - n, 16); }
        return Fmt::base(n, 16);
    }
    static String bin(i64 n) {
        if n < 0 { return "-" + Fmt::base(0 - n, 2); }
        return Fmt::base(n, 2);
    }
    // 1234567 -> "1,234,567"
    static String thousands(i64 n) {
        String s = stg(n);
        bool neg = false;
        i64 start = 0;
        if s.len > 0 && s[0] == '-' {
            neg = true;
            start = 1;
        }
        String r = "";
        i64 count = 0;
        i64 i = s.len - 1;
        while i >= start {
            if count > 0 && count % 3 == 0 { r.push(','); }
            r.push(s[i]);
            count += 1;
            i -= 1;
        }
        String out = "";
        if neg { out.push('-'); }
        i64 j = r.len - 1;
        while j >= 0 {
            out.push(r[j]);
            j -= 1;
        }
        return out;
    }
    // 0.256 -> "25.6%"
    static String percent(double ratio, i64 digits) {
        return Fmt::fixed(ratio * 100.0, digits) + "%";
    }
    // a size in bytes: 1536 -> "1.5 KB"
    static String bytes(i64 n) {
        if n < 1024 { return stg(n) + " B"; }
        double v = (double)n;
        String unit = "KB";
        v = v / 1024.0;
        if v >= 1024.0 {
            v = v / 1024.0;
            unit = "MB";
        }
        if v >= 1024.0 {
            v = v / 1024.0;
            unit = "GB";
        }
        return Fmt::fixed(v, 1) + " " + unit;
    }
}

// The short names for  jout << ...  (owner's decision 2026-11-03, syntax-design 107): no new syntax, only functions.
//   jout << fmt(3.14159, 2) << " " << tohex(255) << " [" << pad("ab", 5) << "] [" << padl("7", 3) << "]\n";     -> 3.14 ff [ab   ] [  7]
String fmt(double x, i64 digits) { return Fmt::fixed(x, digits); }
String tohex(i64 n) { return Fmt::hex(n); }
String tobin(i64 n) { return Fmt::bin(n); }
String pad(String s, i64 width) { return Fmt::pad_right(s, width, ' '); }
String padl(String s, i64 width) { return Fmt::pad_left(s, width, ' '); }

// Regex: a small pattern matcher for the common cases. The pattern is made into a small program that follows every possibility at once
// (a "Pike machine"), so no pattern can make it run for ever or run out of stack: the time is at most pattern length times text length.
//   Regex::matches("[a-z]+@[a-z]+\\.com", "ann@mail.com") -> true     (the whole text)
//   Regex::find("[0-9]+", "room 42, floor 7") -> 5                    (where the first match starts, or -1)
//   Regex::find_text("[0-9]+", "room 42, floor 7") -> "42"
//   Regex::find_all("[0-9]+", "room 42, floor 7") -> ["42", "7"]      Regex::replace(p, t, "#"), Regex::split(p, t), Regex::count(p, t)
// Pattern: a character, . (any), \d \w \s (and \D \W \S), [abc] [a-z] [^0-9], \. (a character that has a meaning), ^ (the start of the text),
// $ (its end), x* x+ x? and x{n} x{n,} x{n,m} on one thing (greedy; a ? after them makes them lazy: x*?), ( ... ) a group (also with | inside,
// and with a quantifier after it; (?: ... ) is the same), and | between whole alternatives. There are no captures yet.
// A group that can fit nothing and is repeated may stop at another place than in Python.
// A pattern that is not complete (a "(" without ")") or too large (more than 20000 steps after the counts are written out) matches nothing.
i64 rx_qmin;                        // the last quantifier read by quant(): its least and its most (-1: no limit), its length, and lazy
i64 rx_qmax;
i64 rx_qlen;
i64 rx_lazy;
i64 rx_from;                        // where the last match that search() found starts

// the program of the last pattern: one step per place. op 0: take a character that the item at p[a .. a+b) fits; 1: go on at a, or else at b;
// 2: go to a; 3: only at the start of the text; 4: only at its end; 5: the pattern is matched
i64[] rx_op;
i64[] rx_a;
i64[] rx_b;
bool rx_bad;                        // the pattern is not complete, or too large

struct Regex {
    static i64 add(i64 op, i64 a, i64 b) {
        if rx_op.len >= 20000 { rx_bad = true; return 0; }
        rx_op.push(op);
        rx_a.push(a);
        rx_b.push(b);
        return rx_op.len - 1;
    }
    // does the character c belong to the class at p[i] (a \d, \w, \s, a [..] set, a . or a literal)? the length of the item in rl
    static i64 item_len(String p, i64 i) {
        char c = p[i];
        if c == '\\' { return 2; }
        if c == '[' {
            i64 j = i + 1;
            if j < p.len && p[j] == '^' { j += 1; }
            if j < p.len && p[j] == ']' { j += 1; }
            while j < p.len && p[j] != ']' { j += 1; }
            return j + 1 - i;
        }
        return 1;
    }
    static bool class_has(char e, char c) {
        if e == 'd' { return c >= '0' && c <= '9'; }
        if e == 'w' { return (c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'; }
        if e == 's' { return c == ' ' || c == 9 || c == 10 || c == 13; }
        return false;
    }
    // does the single item p[i .. i + n) match the character c?
    static bool item_matches(String p, i64 i, i64 n, char c) {
        char e = p[i];
        if e == '.' { return c != 10; }
        if e == '\\' {
            char k = p[i + 1];
            if k == 'd' || k == 'w' || k == 's' { return Regex::class_has(k, c); }
            if k == 'D' { return !Regex::class_has('d', c); }
            if k == 'W' { return !Regex::class_has('w', c); }
            if k == 'S' { return !Regex::class_has('s', c); }
            if k == 'n' { return c == 10; }
            if k == 't' { return c == 9; }
            return c == k;
        }
        if e == '[' {
            i64 j = i + 1;
            bool neg = false;
            if p[j] == '^' {
                neg = true;
                j += 1;
            }
            bool hit = false;
            i64 end = i + n - 1;
            while j < end {
                char a = p[j];
                if a == '\\' && j + 1 < end {
                    char k = p[j + 1];
                    if k == 'd' || k == 'w' || k == 's' {
                        if Regex::class_has(k, c) { hit = true; }
                    } else if k == c {
                        hit = true;
                    }
                    j += 2;
                } else if j + 2 < end && p[j + 1] == '-' {
                    if c >= a && c <= p[j + 2] { hit = true; }
                    j += 3;
                } else {
                    if c == a { hit = true; }
                    j += 1;
                }
            }
            return hit != neg;
        }
        return c == e;
    }
    // the quantifier at p[i] (i < pe): rx_qmin, rx_qmax (-1: no limit), rx_qlen (0: none) and rx_lazy
    static void quant(String p, i64 i, i64 pe) {
        rx_qmin = 1;
        rx_qmax = 1;
        rx_qlen = 0;
        rx_lazy = 0;
        if i >= pe { return; }
        char q = p[i];
        if q == '*' { rx_qmin = 0; rx_qmax = -1; rx_qlen = 1; }
        else if q == '+' { rx_qmin = 1; rx_qmax = -1; rx_qlen = 1; }
        else if q == '?' { rx_qmin = 0; rx_qmax = 1; rx_qlen = 1; }
        else if q == '{' {
            i64 j = i + 1;
            i64 lo = 0;
            i64 hi = 0;
            bool digits = false;
            while j < pe && p[j] >= '0' && p[j] <= '9' { lo = lo * 10 + (p[j] - '0'); j += 1; digits = true; }
            if !digits { return; }
            hi = lo;
            if j < pe && p[j] == ',' {
                j += 1;
                if j < pe && p[j] == '}' { hi = -1; }
                else {
                    hi = 0;
                    while j < pe && p[j] >= '0' && p[j] <= '9' { hi = hi * 10 + (p[j] - '0'); j += 1; }
                }
            }
            if j >= pe || p[j] != '}' { return; }
            rx_qmin = lo;
            rx_qmax = hi;
            rx_qlen = j + 1 - i;
        } else { return; }
        if i + rx_qlen < pe && p[i + rx_qlen] == '?' { rx_lazy = 1; rx_qlen += 1; }
    }
    // the ")" that closes the "(" at p[i] (-1: none); p[i .. pe)
    static i64 group_end(String p, i64 i, i64 pe) {
        i64 depth = 0;
        i64 j = i;
        while j < pe {
            char c = p[j];
            if c == '\\' { j += 2; continue; }
            if c == '[' { j += Regex::item_len(p, j); continue; }
            if c == '(' { depth += 1; }
            if c == ')' {
                depth -= 1;
                if depth == 0 { return j; }
            }
            j += 1;
        }
        return -1;
    }
    // the alternatives of p[from .. to) (split at the | that is not inside a group), written into g
    static void code_alt(String p, i64 from, i64 to, i64 level) {
        if level > 60 { rx_bad = true; return; }
        i64[] bar = arr(4);
        i64 depth = 0;
        i64 i = from;
        while i < to {
            char c = p[i];
            if c == '\\' { i += 2; continue; }
            if c == '[' { i += Regex::item_len(p, i); continue; }
            if c == '(' { depth += 1; }
            if c == ')' { depth -= 1; }
            if c == '|' && depth == 0 { bar.push(i); }
            i += 1;
        }
        if bar.len == 0 { Regex::code_seq(p, from, to, level); return; }
        i64[] ends = arr(4);
        i64 start = from;
        for k = 0 < bar.len; k++ {
            i64 s = Regex::add(1, 0, 0);
            if rx_bad { return; }
            rx_a[s] = rx_op.len;
            Regex::code_seq(p, start, bar[k], level);
            i64 j = Regex::add(2, 0, 0);
            if rx_bad { return; }
            ends.push(j);
            rx_b[s] = rx_op.len;
            start = bar[k] + 1;
        }
        Regex::code_seq(p, start, to, level);
        if rx_bad { return; }
        for k = 0 < ends.len; k++ { rx_a[ends[k]] = rx_op.len; }
    }
    // one atom: the group p[from .. to) (level of groups) or the item
    static void code_atom(String p, i64 from, i64 to, i64 level) {
        if p[from] == '(' {
            i64 in = from + 1;
            if in + 1 < to - 1 && p[in] == '?' && p[in + 1] == ':' { in += 2; }
            Regex::code_alt(p, in, to - 1, level + 1);
            return;
        }
        Regex::add(0, from, to - from);
    }
    // the things of p[from .. to) one after the other, each with its count
    static void code_seq(String p, i64 from, i64 to, i64 level) {
        i64 i = from;
        while i < to && !rx_bad {
            char c = p[i];
            if c == '^' { Regex::add(3, 0, 0); i += 1; continue; }
            if c == '$' { Regex::add(4, 0, 0); i += 1; continue; }
            i64 end = 0;
            if c == '(' {
                i64 close = Regex::group_end(p, i, to);
                if close < 0 { rx_bad = true; return; }
                end = close + 1;
            } else {
                end = i + Regex::item_len(p, i);
                if end > to { rx_bad = true; return; }
            }
            Regex::quant(p, end, to);
            if rx_qlen == 0 { Regex::code_atom(p, i, end, level); i = end; continue; }
            i64 lo = rx_qmin;
            i64 hi = rx_qmax;
            i64 lazy = rx_lazy;
            i64 after = end + rx_qlen;
            if lo > 1000 || hi > 1000 { rx_bad = true; return; }
            for k = 0 < lo; k++ { if !rx_bad { Regex::code_atom(p, i, end, level); } }
            if hi < 0 {
                // L: take one more (or leave) ... go to L
                i64 s = Regex::add(1, 0, 0);
                if rx_bad { return; }
                i64 body = rx_op.len;
                Regex::code_atom(p, i, end, level);
                Regex::add(2, s, 0);
                if rx_bad { return; }
                if lazy == 1 { rx_a[s] = rx_op.len; rx_b[s] = body; } else { rx_a[s] = body; rx_b[s] = rx_op.len; }
            } else {
                i64[] opt = arr(4);
                i64 k = lo;
                while k < hi && !rx_bad {
                    i64 s = Regex::add(1, 0, 0);
                    if rx_bad { return; }
                    rx_a[s] = rx_op.len;
                    opt.push(s);
                    Regex::code_atom(p, i, end, level);
                    k += 1;
                }
                if rx_bad { return; }
                for n = 0 < opt.len; n++ {
                    i64 s = opt[n];
                    if lazy == 1 { rx_b[s] = rx_a[s]; rx_a[s] = rx_op.len; } else { rx_b[s] = rx_op.len; }
                }
            }
            i = after;
        }
    }
    // the program of the whole pattern; whole: a match must also be at the end of the text
    static void compile(String p, bool whole) {
        rx_op = arr(32);
        rx_a = arr(32);
        rx_b = arr(32);
        rx_bad = false;
        Regex::code_alt(p, 0, p.len, 0);
        if whole { Regex::add(4, 0, 0); }
        Regex::add(5, 0, 0);
    }
    // put the step pc (and what it leads to without a character) at the end of the list, the better way first
    static void follow(i64[] list, i64[] from, i64[] seen, i64[] stack, i64 pc, i64 start, i64 pos, i64 len) {
        stack.push(pc);
        while stack.len > 0 {
            i64 s = stack[stack.len - 1];
            stack.pop();
            if seen[s] == pos + 1 { continue; }
            seen[s] = pos + 1;
            i64 o = rx_op[s];
            if o == 1 { stack.push(rx_b[s]); stack.push(rx_a[s]); }
            else if o == 2 { stack.push(rx_a[s]); }
            else if o == 3 { if pos == 0 { stack.push(s + 1); } }
            else if o == 4 { if pos == len { stack.push(s + 1); } }
            else { list.push(s); from.push(start); }
        }
    }
    // the end of the best match that starts at ti (anywhere: at the first place from ti on that has one; rx_from says which), or -1
    static i64 search(String p, String t, i64 ti, bool anywhere) {
        if rx_bad || ti > t.len { return -1; }
        i64 n = rx_op.len;
        i64[] seen = arr(n);
        for k = 0 < n; k++ { seen.push(0); }
        i64[] stack = arr(16);
        i64[] now = arr(n);
        i64[] now_from = arr(n);
        i64[] nxt = arr(n);
        i64[] nxt_from = arr(n);
        i64 found = -1;
        i64 pos = ti;
        Regex::follow(now, now_from, seen, stack, 0, ti, ti, t.len);
        while true {
            i64 k = 0;
            while k < now.len {
                i64 s = now[k];
                if rx_op[s] == 5 {
                    found = pos;
                    rx_from = now_from[k];
                    break;                                  // the ways after this one are worse
                }
                if pos < t.len && Regex::item_matches(p, rx_a[s], rx_b[s], t[pos]) {
                    Regex::follow(nxt, nxt_from, seen, stack, s + 1, now_from[k], pos + 1, t.len);
                }
                k += 1;
            }
            if pos >= t.len { break; }
            pos += 1;
            // a new start is the worst way of all, and only while nothing has matched
            if anywhere && found < 0 { Regex::follow(nxt, nxt_from, seen, stack, 0, pos, pos, t.len); }
            if nxt.len == 0 { break; }
            i64[] swap = now;
            now = nxt;
            nxt = swap;
            i64[] swap2 = now_from;
            now_from = nxt_from;
            nxt_from = swap2;
            nxt.resize(0);
            nxt_from.resize(0);
        }
        return found;
    }
    // the end of the match that starts exactly at ti, or -1
    static i64 match_here(String p, String t, i64 ti) {
        Regex::compile(p, false);
        return Regex::search(p, t, ti, false);
    }
    // the position where the first match starts (-1: none)
    static i64 find(String p, String t) {
        Regex::compile(p, false);
        i64 e = Regex::search(p, t, 0, true);
        if e < 0 { return -1; }
        return rx_from;
    }
    // the text of the first match ("" when there is none: use find to tell the difference)
    static String find_text(String p, String t) {
        Regex::compile(p, false);
        i64 e = Regex::search(p, t, 0, true);
        if e < 0 { return ""; }
        return t.slice(rx_from, e);
    }
    // does the pattern match the whole text?
    static bool matches(String p, String t) {
        Regex::compile(p, true);
        return Regex::search(p, t, 0, false) >= 0;
    }
    // every match, from left to right, none overlapping (an empty match is skipped)
    static String[] find_all(String p, String t) {
        String[] r = arr(4);
        Regex::compile(p, false);
        i64 s = 0;
        while s <= t.len {
            i64 e = Regex::search(p, t, s, true);
            if e < 0 { break; }
            if e > rx_from {
                r.push(t.slice(rx_from, e));
                s = e;
            } else {
                s = rx_from + 1;
            }
        }
        return r;
    }
    static i64 count(String p, String t) {
        String[] all = Regex::find_all(p, t);
        return all.len;
    }
    // the text with every match replaced by `with`
    static String replace(String p, String t, String with) {
        String out = "";
        Regex::compile(p, false);
        i64 s = 0;
        while s <= t.len {
            i64 e = Regex::search(p, t, s, true);
            if e < 0 { break; }
            i64 at = rx_from;
            if e > at {
                out += t.slice(s, at);
                out += with;
                s = e;
            } else {
                out += t.slice(s, at);
                if at < t.len { out.push(t[at]); }
                s = at + 1;
            }
        }
        if s < t.len { out += t.slice(s, t.len); }
        return out;
    }
    // the pieces of the text between the matches
    static String[] split(String p, String t) {
        String[] r = arr(4);
        Regex::compile(p, false);
        i64 s = 0;
        i64 piece = 0;
        while s <= t.len {
            i64 e = Regex::search(p, t, s, true);
            if e < 0 { break; }
            if e > rx_from {
                r.push(t.slice(piece, rx_from));
                s = e;
                piece = e;
            } else {
                s = rx_from + 1;
            }
        }
        r.push(t.slice(piece, t.len));
        return r;
    }
}

// regex: the short names (Regex::regex.matches(p, t), with  using Regex;  regex.matches(p, t))

// the short names of the text unit (hex, base64, regex): <module>_<name>, the compiler adds the prefix
struct __Text {
    static String hex_encode(String s) { return Hex::encode(s); }
    static String hex_decode(String h) { return Hex::decode(h).take(); }
    static Result<String, Error> hex_try_decode(String h) { return Hex::decode(h); }
    static String base64_encode(String s) { return Base64::encode(s); }
    static String base64_decode(String b) { return Base64::decode(b).take(); }
    static Result<String, Error> base64_try_decode(String b) { return Base64::decode(b); }
    static i64 regex_find(String p, String t) { return Regex::find(p, t); }
    static String regex_text(String p, String t) { return Regex::find_text(p, t); }
    static bool regex_matches(String p, String t) { return Regex::matches(p, t); }
}

