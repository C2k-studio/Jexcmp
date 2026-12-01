# The standard library in categories

`#import <stdlib>` reads everything below (unused functions are left out of the program). A category reads only its own part
and what that part needs, so a small program is compiled with less text:

```jex
#import <text>
#import <data>          // Map, Set, Queue ... (also reads core, number and text)
```

| category | what it holds | needs |
|---|---|---|
| `core` | `Sys` (system calls), `Option`, `Result`, `Error`, `ErrorKind`, `Arena` (memory handed out in a row, given back at once); the memory routines (`Mem`, dynamic arrays, `String`) are always there | - |
| `number` | `Math` (functions of numbers, constants), `Num` (numbers from text) | core |
| `text` | `Str` (0-terminated text), `Hex`, `Base64`, `Fmt` (fixed digits, padding, thousands, hex, percent, bytes), `Regex` (a small pattern matcher) | core |
| `files` | `File`, `Fs` (whole files, `Result`), `Dir` (folders), `Path` | core, text |
| `system` | `Env` (arguments, environment), `Proc` (run a program), `Term` (the terminal), `Log` (messages with a level, on standard error) | core, text |
| `time` | `Time` (clock, sleep), `Random`, `Date` (calendar date and time from and to seconds since 1970) | core |
| `data` | `Map`, `Set`, `Queue`, `Deque`, `Heap`, `Span`, `Json`, `JsonDoc`, `Csv` (one line of values), `Toml` (settings: `[section]`, `key = value`) | core, number, text |
| `crypto` | `Sha256` | core, text, files |
| `net` | `Net` (TCP sockets over IPv4: listen, accept, connect, send, recv; a socket pair inside the program; no name lookup) | core, text |

Other libraries are named as before: `#import <math>` (`vector`, `matrix`, `quat`, `complex`, `stats`: chosen with
`using math::vector;`), `<gfx>` (`canvas`, `screen`), `<cpu>` (threads), `<simd>`.

`Sys::name` is a system register when `Sys` has no function of that name; `Sys::write(...)` calls the function.

Every function of every library, with its comment, is in [API.md](API.md) (made from the libraries by `tools/make_api.sh`).

## Examples

```jex
#import <text>
jout << Fmt::fixed(3.14159, 2) << " " << Fmt::thousands(1234567) << " " << Fmt::percent(0.256, 1) << "\n";   // 3.14 1,234,567 25.6%
jout << Regex::find_text("[0-9]+", "room 42, floor 7") << "\n";                                           // 42
```

```jex
#import <time>
Date d;  d.set_unix(1709211909);  jout << d.text() << " " << d.weekday() << "\n";    // 2024-02-29 13:05:09 4  (4 = Thursday)
```

```jex
#import <data>
String cfg = "[server]\nport = 8080\n";
jout << Toml::get_int(cfg, "server.port").unwrap() << "\n";                 // 8080
```

## Short names: `module.function`

Every function can be written with the name of its module. The full name has three layers, `using` takes layers away:

```jex
#import <stdlib>
using stdlib;
using Fs;                                  // opens the modules of Fs: fs and dir

int main() {
    fs.write("notes.txt", "alpha\nbeta\n");     // the full name is Fs::fs.write(...)
    String[] lines = fs.lines("notes.txt");
    jout << lines.len << nl;                     // 2
    try {
        String t = fs.read("missing.txt");
    } catch (e) {
        jout << e << nl;                         // cannot open missing.txt: there is no file or folder with this name (error 2)
    }
    Result<String, Error> r = fs.try_read("missing.txt");   // the same, as a value
    return 0;
}
```
`using Fs::fs.read;` opens one function only. A module that is not open is an error that says how to open it. A failure is
**thrown** as a text (`try { } catch (e) { }`); `try_name` returns the `Result`. The long names (`Fs::read_text`) keep working.

| namespace | modules | functions |
|---|---|---|
| `Fs` | `fs` | `read` `lines` `write` `append` `exists` `size` `remove` `rename` (+ `try_`) |
| | `dir` | `make` `make_all` `remove` `list` `current` `exists` (+ `try_`) |
| `Path` | `path` | `join` `name` `parent` `ext` `stem` |
| `Json` | `json` | `parse` `quote` `num_text` (+ `try_parse`) |
| `Env` | `env` | `get` `get_or` `args` |
| `Proc` | `proc` | `run` `output` (+ `try_`) |
| `Term` | `term` | `cols` `rows` `key_pressed` |
| `Time` | `time`, `random` | `now_ms` `mono_ns` `sleep_ms` · `seed` `next` `range` `unit` |
| `Net` | `tcp` | `listen` `accept` `connect` `recv` `recv_max` `send` `close` `port_of` (+ `try_`) |
| (types) | `Listener`, `Connection` | `Listener::on(port)` `port` `accept` `close` · `Connection::to(ip, port)` `receive` `receive_max` `send` `close` (nothing closes by itself) |
| `Csv` | `csv` | `split` `quote` `join` |
| `Toml` | `toml` | `get` `get_or` `get_int` `get_bool` `get_double` |
| `Regex` | `regex` | `find` `text` `matches` |
| `Hash` | `hash` | `sha256` `sha256_file` (+ `try_`) |
| `Num` | `num` | `parse_int` `parse_double` (+ `try_`) |
| `Hex`, `Base64` | `hex`, `base64` | `encode` `decode` (+ `try_decode`) |

A new line can be written `nl` (no backslash): `jout << x << nl;`.
