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
