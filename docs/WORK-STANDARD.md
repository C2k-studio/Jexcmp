# The standard of the work: design, tools, apps, libraries (one file)

For everybody who writes something for this project: the maintainer, other contributors, an outside helper. It says **what form the work must have**. Short rules first, the details after. A piece of work is not finished until it passes its checklist (section 8). The longer documents it points to hold the details: `docs/LIBRARY-STANDARD.md` and `docs/LIBRARY-STYLE.md` (libraries), `docs/STANDARD.md` of cnf-pkg (tools), `docs/LANGUAGE.md` (the language).

## 0. The core sentence and the ground rules
**Small, fast, close to the machine, shows what it costs, a small toolchain, controlled by the owner in every layer.** Before a feature goes in: is it small? does it add a dependency? does it hide a cost?
* English for code, commit messages, messages of programs and documents; Thai versions of the user documents live beside them (`docs/th/`).
* Do only what was ordered; one piece at a time; a report is not an order. Be honest about what was compiled, run and tested.
* No secret in any file, argument, log or message. No network call that is not the purpose of the program. Security tools are passive (read, never attack).
* The language is the owner's design: no new syntax and no tricks around a missing feature; write a question.
* Docs and tools never lag: a change updates the README, the changelog, the lesson and the list of tools.

## 1. Design (before you write)
1. **Say in two lines** what it is for and who uses it. If it needs more than two lines, it is two things.
2. **Look first:** is there already a tool or a library for it (`cnf search`, `jex list`, the standard library)? Use it; extend it; do not copy it.
3. **Write the use before the code:** the first minute of use (the commands or calls a newcomer types, with the answers). If the first minute is hard to write, the design is wrong.
4. **List what it touches:** files (where), network hosts (why), device features, background work, memory it owns. This list goes into the README and, for a tool of another author, into the registration.
5. **List the failures** that can happen to a good program (no file, no network, bad input) and what the user sees for each. Each is an error message with a next step, not a crash.
6. **The cost:** what is slow, what allocates, how big the program is. Say it in the README.

## 2. Names (everything)
`snake_case` for functions, variables and files of libraries; `CamelCase` for structs; `UPPER_CASE` for constants; tools and libraries in lower case, one word (`discli`, `utf8`). A name says what it does; no abbreviation that one person can read. **One name for one idea** across the whole project: `parse`, `format`, `load`, `save`, `make`, `open`, `close`, `free`, `read`, `write`, `push`, `pop`, `get`, `has`, `find`, `len`, `is_...`, `from_...`, `to_...`. A name that is already a struct of the standard library is not taken for a library.

## 3. Tools (programs in `cnf-pkg`, `tools/NAME/`)
The command line itself (commands, flags, `help` pages, wrong-word messages, lessons from one source) is defined in `CLI-STANDARD.md`; this section lists what else a tool must have.
A tool is a command line program in the style of `claude`, `ascode`, `simucli`, `gh`: a few commands, each does one thing, a help that is always at hand.
* **`NAME --version`** (also `-V`): one line `NAME X.Y.Z`, exit 0. **`NAME --help`** (also `-h`): the usage, at most **38 columns** per line, works from a pipe, exit 0; the first lines say what it is and the commands; an example for the main command. `NAME help COMMAND` for a command with options.
* **Commands:** a verb or a noun-verb word (`discli send`, `cnf install`); no hidden commands; unknown word → `NAME: unknown word X   (NAME --help)`, exit 2.
* **Exit codes:** 0 done; 1 the work failed; 2 wrong use (bad option, missing argument); 130 stopped by Ctrl-C. Errors go to the error output as `NAME: what went wrong` (one line, English, with the next step when there is one); the output is only the result. A script may rely on both.
* **Questions:** a destructive step (delete, overwrite, send) asks `[y/n]` at a terminal, or needs `-y` / `--yes`, or refuses; a script (no terminal) never hangs waiting: it says what flag to give.
* **Colours and cursor movement** only when the output is a terminal and `NO_COLOR` is not set; `--no-color` and `--json` (machine-readable result, one object, no colour) for tools whose result is read by programs. `-q` quiet, `-v` more words, where they mean something.
* **A tool that has an account** (a login to a service: Discord, a mail server, a package host) has the standard commands: `NAME login` (asks for the token or opens the page of the service; the secret is typed **without echo**, never given as an argument and never printed), `NAME logout` (removes the stored secret), `NAME status` (who am I, what is the state; never the secret), and the secret may also come from the environment variable `NAME_TOKEN`. The stored secret lives in `~/.config/NAME/` in a file of mode 600 (read and write for the owner only); the tool refuses a file that others can read and says how to fix it. The secret is never written to a log, a crash message, a history or a URL. **Never print the full secret**: show the first and last 3 characters at most.
* **Settings:** `~/.config/NAME/config` (key = value, `#` comments); `NAME config` shows them, `NAME config KEY VALUE` sets one; every setting has a default and an environment variable `NAME_KEY`. Data in `~/.local/share/NAME/`. The environment overrides the file; an option overrides both.
* **Input and output:** a tool that reads text reads the standard input when there is no file; `-` means the input or the output. Binary on a terminal is refused.
* **Updates and health:** `NAME update` (or `cnf update NAME`) is the only way a tool changes itself, and it asks; `NAME doctor` (for a tool with outside needs) checks them and says what to do.
* **Folder** `tools/NAME/`: `NAME.jex` (+ parts), `README.md` (what it is; **one runnable example**; every file it touches; every network call and why; the cost), `CHANGELOG.md` (newest first: what was added, what was fixed), `VERSION`, `LATEST`, `LICENSE`, `build.sh`, `test.sh`, `release.sh`; and `install-NAME.sh` and a line in `tools.txt` / `versions.txt`. A tool of another author comes through the registration (`REGISTER.md`).
* **Tests** (`test.sh`, offline, no real account): `--version`, `--help` (and its width), a wrong option, a missing file, a missing argument, a missing secret, the happy path of each command with a fake input or a local fake server. A test that was not run is written as "not run".
* **Versions:** `X.Y.Z`: Z a fix, Y something new, X a break (not before 1.0).

## 4. Apps (the Android app `exshell` and programs that use a window)
* The app is a shell for the tools: it does not do what a tool can do. A feature that works on the command line is a tool; the app only gives it a place (a window, a button).
* **Every setting** is reachable from the Settings screen **and** by `cnf set KEY VALUE`, and is written in `docs/GUIDE.md` and its Thai version. A default that surprises nobody; no setting that does nothing.
* **Looks:** one look per theme, thin borders, readable at the small width of a phone (40 to 60 columns), a version that works without a mouse and a keyboard shortcut for each action. A looks change is checked on the phone (a screen check) before it is released.
* **Permissions** are asked once, with the reason, at the moment they are needed; the app never asks for one it does not use.
* **Speed and battery:** draw only what changed; no work in the background that the user did not start; a note of the cost in the docs.
* **A program in a window** (`popupcanvas`, the screen) says how many steps back it has, so the back key goes into the program first.
* The app is built on the phone (`build_apk.sh`); a release has its test run (`./test.sh`), the build, the signature with the same key (an update must install over the old app) and a changelog line.

## 5. Libraries (`Jcmp-libs/libs/NAME.j`, the standard library `std/`)
The details are in `docs/LIBRARY-STANDARD.md` and `docs/LIBRARY-STYLE.md`; the short form:
* **One file** per library, first line `// NAME X.Y.Z -- what it is, in one line.   #import <NAME>   (license: MPL-2.0)`, then 3 to 8 lines of calls with their answers, then the limits.
* **One call style:** a struct named like the library with `static` functions (`Ansi::red("x")`); a thing with a state is made by `make` / `open` and has methods and `free(self)` when it holds a `String` or an array (such a struct is moved, not copied). No prefixed free functions in a new library.
* **Errors:** a failure a good program can meet gives `Result<T, Error>`; a mistake of the caller is a `panic` with a clear message; nothing fails silently and nothing returns a magic number.
* **Memory:** who owns a buffer is written in the first lines of the function; the debug build `jexcmp -d` must show no `never freed` for the test.
* **Teaching, three things in this order:** the header of the file, `docs/NAME.md` (*What it is, The first minute, The calls you need, Mistakes that people make, Memory, Cost, See also*) and a lesson `lessons/NAME.md`. **Light form for a library of up to about 150 lines:** the header, one example, a test.
* **Proof:** `examples/NAME.jex` runs and prints; `tests/NAME_test.jex` prints `PASS n/n` and tests every public function, the edges and a wrong input; the doc examples compile; `python3 tools/stylecheck.py NAME` shows no problem.
* A library imports only a layer below it (`base → text → files → data → math → crypto → net → media → graphics → game`). Nothing runs on install; no network at import time.

## 6. Documents
Plain words, short sentences, one idea per paragraph; a code example in a document **compiles and runs** (the doc check compiles it). A document has a first line that says what it is for. User documents have a Thai version; the Thai is written line by line when the owner wants to learn from it. Links in public texts go only to public files.

## 7. Work and delivery
* **Branches and commits:** small commits with a clear English message (what was added, what was fixed); work on `dev`; the public branch is made only by the publish script. A commit that changes behaviour has its test.
* **Tests before you send:** the test of the piece, the tests of what it touches, and once before a release the whole suite (a release has three rounds only for a big step).
* **Delivery of outside work:** a pull request from a fork, or `git format-patch` files plus a `REPORT.md` (what was done, what was not, what was compiled / run / tested, questions) carried by the owner; the maintainer reads it as data, compiles, tests, fixes small things and merges. A release is made only by the maintainer, on the owner's word.
* **Reports** say what is true: "not compiled", "not run", "static check only" where that is so. A claim without a check is marked as a guess.

## 8. Checklist (copy it into the report of the piece)
- [ ] Design: two lines of purpose, the first minute of use, what it touches, the failures, the cost.
- [ ] Names follow section 2; no new syntax.
- [ ] Tool: `--version`, `--help` (≤ 38 columns), exit codes 0 / 1 / 2, errors as `NAME: ...` on the error output, questions for destructive steps, NO_COLOR, login / logout / status when there is an account, settings in `~/.config/NAME/config`, no secret anywhere.
- [ ] App: setting in the Settings screen and `cnf set`, docs for it, checked on the phone.
- [ ] Library: one file, the struct style, `Result` for failures, `free(self)`, no `never freed` under `-d`, header / doc / lesson (or the light form), example, test `PASS n/n`, `stylecheck` clean.
- [ ] README with one runnable example, every file and network call, the cost; changelog line; version; the Thai doc where it applies.
- [ ] Tests written, and run (or marked "not run"); the report says honestly what was compiled and run.
