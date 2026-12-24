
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
