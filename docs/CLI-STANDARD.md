# The command line standard (every tool works like `gh`)

Status: plan of 2026-12-12 (owner's order). Designed by AI at the owner's request, adjustable. It extends section 3 of
`WORK-STANDARD.md`; where they differ, this file wins for the command line.

## 1. The grammar

```
tool [GROUP] COMMAND [ARGUMENTS] [FLAGS]
tool simucli distro add NAME --from tar      (a group, a command, a name, a flag)
```

* A **command** is one lower-case word (`list`, `add`, `login`); a **group** holds commands (`distro list`). Two levels at most.
* **Flags:** long `--name`, short `-n` (one letter, the common ones only), `--name VALUE` or `--name=VALUE`. A flag of yes/no needs no value.
  `--` ends the flags. The same flag means the same everywhere: `-h --help`, `-V --version`, `-y --yes`, `-q --quiet`, `-v --verbose`,
  `-o --output FILE`, `--json`, `--no-color`.
* **Arguments** come before or after the flags (gh style). `-` means standard input / output.
* A tool with one job and no commands (`cat`, `cgate URL`) still has `--help`, `--version` and the error rules below.

## 2. Help: the pages (all the same on every tool)

| You type | You get |
|---|---|
| `tool` (no words, and the tool needs some) | a short page: what it is, the commands in groups, 3 examples, `Learn more: tool help` |
| `tool help` | the list of all commands with one line each, the flags that every command has, the topics |
| `tool help COMMAND` (also `tool COMMAND --help`) | the page of one command: usage line, what it does, arguments, flags, **examples**, exit codes, see also |
| `tool help TOPIC` | a lesson (a topic is a short text, e.g. `tool help login`, `tool help formats`, `tool help exit-codes`) |
| `tool help -a` | every page one after the other (what the manual is made from) |

* **One source for the words.** The page text lives in one file per tool: `tools/NAME/help/COMMAND.txt`, `help/topic-TOPIC.txt` (plain text,
  at most 78 columns). The program prints these files (they are put into the program when it is built), `docs/tools/NAME.md` and its Thai
  version are made from the same files by `tools/mkhelp.sh`, and a test fails when the pages and the document differ. So the lesson, the
  `help` and the web page never disagree.
* A page has the fixed parts, in this order: `USAGE`, one line of text, `ARGUMENTS`, `FLAGS`, `EXAMPLES` (at least two, they run), `EXIT CODES`
  (when not the usual), `SEE ALSO`.
* Thai: `help` follows `LANG`/the setting `lang = th` of the tool when a Thai page exists (`help/th/`), else English.

### 2.1 The page of `tool help` (the model is `gh help`; owner, 2026-12-14: "make the standard of the tools like this")
The parts, in this order, each with a heading in capital letters:
```
USAGE            tool GROUP COMMAND [ARGUMENTS] [FLAGS]
CORE COMMANDS    the commands that people use every day, in groups, one line each, the names in one column
ADDITIONAL COMMANDS   the rest
HELP TOPICS      the topics of `tool help TOPIC` (accessibility, exit-codes, environment, formats ...)
FLAGS            the flags that every command has (--help, --version)
EXAMPLES         three lines that run
LEARN MORE       `tool GROUP COMMAND --help`, the manual, `tool help exit-codes`
```
* **A command and its group are two words** (`cnf history undo`, `gh pr checkout`), never a flag.
* **The width follows the terminal.** gh cuts its lines at about 50 columns whatever the screen is (words are broken in the middle on a phone); a tool of ours reads the width of the terminal (`Sys` window size; `COLUMNS` when there is none), wraps at the end of a word, keeps the column of the descriptions, and uses 78 when the output is not a terminal. The text files stay at 78 columns; the wrap is done when the page is printed.
* **The topics are commands**: `tool help exit-codes`, `tool help environment`, `tool help formats`.
* **A tool with a prompt** (section 9) prints the same page for `/help`.
* The same page is shown in the box of commands (the list that opens when `/` is typed) as one line per command.

## 3. A wrong word

Every unknown command, group or flag stops with exit code 2 and says three things: **what is wrong, which word was meant, what exists.**

```
simucli: unknown command "lsit"

  simucli distro lsit
                ^^^^

did you mean:  simucli distro list

commands: list add login remove
see: simucli help distro
```

* The near word is found with the edit distance (the library `cli`: `cli_nearest`); at most 2 letters away (1 for words of up to 3 letters).
* When no word is near, the list of the valid ones is still printed. A missing argument says which one (`needs NAME`) and prints the usage line.
* A wrong value of a flag says the values that exist (`--format: "xml" is not one of: text json csv`).
* The same engine checks flags (`--verbos` → `did you mean --verbose`).

### 3.1 Which part is wrong (command / sub / flag, each level on its own)

The checker walks the words from the left and stops at the first wrong one, so the message always points at **that** level and names what is
valid **there**. A right command with a wrong subcommand does not blame the command:

```
$ simucli distro lsit
simucli: "lsit" is not a subcommand of "distro"

  simucli distro lsit
                 ^^^^

did you mean:  simucli distro list
subcommands of distro: list add login remove
see: simucli help distro
```

```
$ simucli distro add --frm tar
simucli: "--frm" is not a flag of "distro add"
did you mean:  --from
flags of distro add: --from --yes --help
```

Order of the checks: command (or group) → subcommand → flags → arguments (count, then values). Each level has its own list; the message
says the level (`command`, `subcommand`, `flag`, `argument`) and the path before it (`simucli distro`).

## 4. Tools in the app (cmf): the rules that make a tool work there

A tool that is installed from `cnf-pkg` runs inside cmf (the app's own terminal, user without root, `CMF=1`). To work there:
* **No root, no writes to the system:** the folder of the commands (`$PREFIX/bin` in the app) is written by `cnf install` only. A tool never
  copies itself there. Its `--install` / `--update` / install script ask `ex` when `CMF=1` (`cnf install -y NAME`, `cnf update NAME`).
  It keeps its own files under `~/.config/NAME/` and `~/.local/share/NAME/` (or `$XDG_*`), and in the folders the app gives (`:/`, `f:/`).
* **Paths:** use the paths the user types (`f:/`, `:/` are understood by the shell, the tool gets normal paths); never assume `/usr`, `/tmp`
  (use `$TMPDIR`), `/home`, or `sudo`. A message that tells the user to run `root` or `sudo` is a bug.
* **Screen:** the usage and help lines are at most 38 columns; colours only on a terminal; no full-screen programs without `--help` saying so;
  Thai text must not be cut in the middle of a character.
* **Name and listing:** the tool is in `tools.txt` (one line), `versions.txt`, has `tools/NAME/{README.md,CHANGELOG.md,VERSION,LATEST,test.sh}`
  and the help pages of section 2; `cnf install NAME` then `NAME help` works at once, with no other step.
* **Checks before it goes into the app** (the list of section 6 plus): runs with `CMF=1` and a home folder that is not writable
  outside `~`; does not call `root`, `sudo`, `su`; `--install` / `--update` go through `ex`; the first command of the README works on a
  clean phone.

## 5. Output and errors

* Result on the standard output, messages and errors on the standard error, `tool: what happened` (one line, no stack, no colours when piped).
* Exit codes: `0` done, `1` the work failed, `2` wrong use, `130` Ctrl-C. A tool with other meanings lists them in `EXIT CODES`.
* `--json` prints one JSON value (an array for lists) and nothing else; the names of the fields are in the page of the command.
* A list is a table with a header at a terminal and tab-separated lines when piped. Colours only at a terminal and without `NO_COLOR`.
* A destructive command asks `[y/n]` at a terminal, needs `--yes` in a script, or refuses.

## 6. Shell completion and the engine

* `tool completion jsh|bash|zsh` prints the completion of commands and flags (made from the same command list, never written twice).
* A tool describes itself once: a table of groups, commands, flags (name, short, takes a value, default, one line). The library `cli`
  reads the table and does the parsing, the help pages, the wrong-word message and the completion. A tool that is written by hand
  must pass the same tests.

## 7. The tests (every tool, `test.sh`)

1. `tool help` lists every command; every command has a page `tool help CMD` that exits 0.
2. `tool CMD --help` equals `tool help CMD`.
3. A wrong command, a wrong flag and a wrong value give exit 2, the marks (`^`), `did you mean` when a near word exists, and the list.
4. A missing argument gives exit 2 and the usage line.
5. `docs/tools/NAME.md` equals the pages (the build script `mkhelp.sh --check`).
6. The examples of the pages run (the same check as `doccheck`).

## 8. The migration (tool by tool, each is one piece with its tests)

Order: the library `cli` (flags, groups, help pages, tables; from the friend's `cli.j`) → `simucli` (the friend's help and wrong-word patches
are the model) → `ex` → `jsh` builtins and `help` → `cgate`, `jgit`, `makej` → `jbox` applets (each applet: `--help`, wrong flag) → `discli`,
`redev`, `authj`, `drive`, `cnflink` → the rest of `tools.txt`. A tool that is not migrated is listed in `docs/tools/TODO.md` with its missing
points. The mandatory points of section 3 of `WORK-STANDARD.md` stay (login / logout / status, config, update, doctor).

## 9. A tool with a prompt (commands that begin with `/`): the central rules (owner's decision, 2026-12-13)
For a tool that runs a prompt of its own (simucli, the shell of a game, a debugger): the commands are words with a `/`, and these rules are the same in every such tool.
1. **`/` alone opens the list of commands**: typing the slash shows every command with one line of text, so nobody needs the manual to find a word (the list narrows as you type: `/ta` shows `/target`, `/tasks`).
2. **A command that has a choice of values opens a picker when it is typed alone.** `/target` with nothing after it shows the values as a list to choose from (`arm64`, `arm32`, `x86-64`, `windows` ...) with the arrows and Enter (Esc leaves; a letter jumps to the value that begins with it); it does not answer with an error and it does not print the usage. The same command with a value (`/target arm64`) works at once, for scripts and for people who know it.
3. **The picker says what is chosen now** (a mark on the present value) and what each value means in one short line.
4. **Without a terminal (a pipe, a script) there is no picker**: the command that needs a value says the choices in one line and ends with exit code 2, as section 3 does for a wrong word.
5. **The same words work in `-c` and in a script**: `simucli -c "/target arm64"`.
Tools that must follow this: simucli first (`/target`, `/ram`, `/set`, `/load` with a file picker), then the others when they get a prompt.

## 10. Drives, paths and devices in a tool (owner, 2026-12-14; with `docs/design/44-chemora-filesystem.md`; a draft, adjustable)
* **A path** may start with a drive: `h:/docs`, `0:/Download`, `p:/top/current`. `:/` with no letter is home. A tool reads such a path through the library `drive` (`Drive::real`; the library `os` is the one of the kernels) (it turns a drive into the real place); a tool never writes a rule of its own for drives. A URL (`https://`) is never a drive.
* **Devices are the digits.** `0` is the phone, `1`..`9` (and `10` ...) are the USB sticks, disks and cards that are plugged in. A tool **never makes or removes** a digit drive: it asks the system. A tool shows a device by its label when it has one (`backup:/`) and by its number always.
* **The names of the system are reserved:** `h s r c t l p d` (and `n v` for later). A command that makes a drive refuses them with the message `NAME is a drive of the system`.
* **The commands every tool with devices has:** `tool device list` (number, label, kind, size, free, where it is mounted), `tool device info N`, `tool device mount N` / `unmount N` (only for a device that is not in use), `tool device label N NAME`. The same words in `drive` (`drive list`, `drive new NAME PATH`, `drive remove NAME`).
* **Safe by default:** a command that writes to a device (`format`, `wipe`, `image write`) asks the two questions of `cnf unstall` style (what, and are you sure), shows the number, the label and the size, and needs `--yes` in a script. Nothing writes to a device whose label or size does not match what was typed.
* **Output:** a table with the columns number, label, kind (`phone` `usb` `disk` `card`), size, free, mount; `--json` gives the same fields. The exit code is 2 for a name or number that does not exist.
* **Paths in the messages:** a message names the drive path (`1:/photos`), not the path of the host (`/storage/...`), except in `--verbose`.

## 11. The words of a tool for the guess, and the shape core / command / sub / flag (owner, 2026-12-14; a proposal, nothing of the export is built yet)
Every tool will export its words (`TOOL --words`) so that the shell and `cnf` guess a wrong word, a flag or a folder from one source; the tools take the shape of `gh`. The proposal, the format and the order of work: `docs/design/46-command-words.md`.

## 12. Menus in a tool (owner, 2026-12-14: "an interactive menu for all CLIs, a selection list for settings, a command palette"; designed by AI at user request, adjustable)
* A tool that asks the person to choose uses the library `menu` (`#import <menu>`), not its own loop: **`Menu::choose`** (a short list: Up/Down, Enter, a number 1-9, `q` or Esc leaves), **`Menu::palette`** (a long list or the commands: type to find, the letters in order, the best first), **`Menu::settings`** (many settings in one list: Space turns a mark, Enter keeps all, Esc keeps none).
* A menu is **never the only way**: every choice also exists as a word of the command line (`cnf install NAME`), so a script and the guess (`--words`) work. The menu opens when the person types the command without what it needs and the terminal is a terminal; on a pipe it prints the page of help (section 4) and exits 2.
* A menu draws under the cursor, over itself, and removes its picture when it ends; Esc always leaves and the answer is "nothing chosen" (exit 1), never a default choice.
* The last line of a menu says the keys (`Up/Down  Enter choose  Esc leave`). Colours follow `NO_COLOR` and the theme like the rest.
* Tested without a screen: the score, the filter and the lines are pure functions (`Menu::score`, `Menu::filter`, `Menu::render`); the keys by a pty (see `examples/menu_demo.jex`).

## 13. Animation in a tool (owner, 2026-12-15: "put animations in every tool of ours; it gives it play"; designed by AI at user request, adjustable)
* **A wait of more than about half a second shows that the tool is alive**, on a terminal only (error output is a terminal, `NO_COLOR` is not set; never in a pipe or a file):
  * a wait the tool cannot draw itself (it is blocked in a call): `Busy::start("what it waits for")` ... `Busy::done()` (library `busy`: a spinner and a label; the result is written after `done`);
  * a download or a list with a size: a bar (`Cgate`, `Anim::bar`), a count (`3/12`) and the name that is next;
  * a scan or a search: the radar (`Anim::radar_color`), a green dot for each thing found (yellow older, grey absent);
  * a number over time: a sparkline or a gauge (`Viz`).
* **Nothing is drawn when it would be in the way**: the output of the tool is written on a clean line after the animation is taken away (`Busy::done`, `pic_erase`); the lines a person needs to keep (`installed X`) are never erased; a tool called by a script (no terminal) behaves as before.
* **The four names of the animations** (owner's set B, 2026-12-15): **radar** (look before doing: the radar and the log), **bars** (many files), **spin** (a wait), **combo** (the radar over the bars: an update). Say these words in the docs and the code (`docs/anim.md` of Jcmp-libs has the table).
* The names of the styles are the ones of the library `anim` (12 spinners); the colours are green (done, found), yellow (older, to do), grey (absent). One look in all the tools: the same spinner (`braille`) and the same radar.
* Tested without a screen: the frames are pure functions (`Anim::*`, `Viz::*`); the drawing is checked by a pty test (`tests/busy_test.py` of Jcmp-libs).
