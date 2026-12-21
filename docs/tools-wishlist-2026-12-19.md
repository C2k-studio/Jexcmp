# The wish list of tools (owner, 2026-12-19): what exists, what is missing, where it should live

The owner sent a long list of names. Rules used to place them: a name that exists is cut out; a command goes INTO the tool it belongs to (`tool GROUP COMMAND`, the gh way) before a new program is made; plain names (no `j` in front); other people's tools are not touched. Proposal, adjustable.

## 1. System information -> `task` gets groups (owner: "make task have categories")
| wish | now | proposal |
|---|---|---|
| proc (details of a process) | `task info PID` | stays (`task proc` as another name) |
| kill | `task kill PID` | stays |
| cpu | the head of `task` (cores are not shown) | `task cpu`: load, cores as a heat row, the top programs |
| mem | the head of `task` | `task mem`: used / cache / free as a stack, swap, the biggest programs |
| disk | `du` for folders | `task disk`: the places (internal, SD, app folders) with a gauge |
| uptime | in the head | `task uptime` |
| power | the app has `battery` | `task power`: level, charging, temperature (from the app) |
| thermal | none | `task thermal`: the temperatures that Android allows (the app reads the battery's) |
| service | `at`, `alarm`, `airn serve` jobs exist | `task service`: the jobs and servers that run in the background (ours), start / stop |
A group word is a command of `task`; the live screen gets the same views on a key. One tool, no `sysinfo` program.

## 2. Tools for programmers (the `j...` names; owner: "rename them all")
Existing: `makej run | test | doc | doctor | clean`, `jexcmp fmt`, `jexcmp -d` (checks), `-st` (warnings are errors), `jex doctor | install | update`.
| wish (old name) | now | new name (proposal) |
|---|---|---|
| jrun | `makej run` | stays `makej run` |
| jtest | `makej test` | stays `makej test` |
| jdoc | `makej doc` | stays `makej doc` |
| jfmt | `jexcmp fmt` | `jex fmt` (calls the compiler) |
| jlint | warnings of the compiler (`-W...`, `-st`) | `jex lint` (the warnings, a short list, a count) |
| jconfig | the build file `makej`, `jex setting` | `jex config` (show / set the options of a project) |
| jdebug | `jexcmp -d` only | `jex debug` (a step debugger: break, step, print) |
| jprof | none | `jex prof` (time of the functions: sampling) |
| jtrace | none | `jex trace` (the calls of a run, with time) |
So the nine `j` programs become **`jex GROUP`** commands (`jex debug`, `jex prof`, `jex trace`, `jex lint`, `jex fmt`, `jex config`) and three stay in `makej`. No nine new programs, no `j` names.

## 3. Files and data (owner: "a new tool will manage them")
backup, sync, diff, merge, metadata, mount, recover, vault, catalog. Exist: `files` (trash, duplicates), `hash`, `cmsize` (archives), `authj` (vault of codes), `drive`, `du`, `fd`. Missing: diff (the compare of two files / folders), merge, backup + sync (a folder to another place, with a plan and the undo), recover (the trash of `files` already restores), metadata (of a picture / song / file: size, time, tags), catalog (sort by kind), mount (Android has no mount for an app: the drives of `drive` are the way), vault (files locked with a passphrase: `authj` has the lock code to reuse).
Proposal: ONE new tool **`data`** with the commands `data diff | merge | backup | sync | meta | catalog | vault` (and `files` keeps the trash and duplicates); the owner names it.

## 4. Network (owner: "cut out what is there")
| wish | now | state |
|---|---|---|
| ping | `airc ping` (and `scan ping`) | **there** |
| speed | none | missing: `airc speed` (a download of a known size, the MB/s) |
| http | `airn get | post`, `cgate request` | **there** |
| ssh, scp | `airc ssh | scp` (hands over to dropbear) | **there** (the package dropbear) |
| sftp | none | missing (needs ssh's protocol; `dropbear` has no sftp server: scp is the way) |
| ftp | none | missing: small client `airn ftp` |
| smb | none | missing, big: later (a package: samba client) |
| bluetooth, wifi | `airc scan bluetooth | wifi`, `airc bt | wifi on|off`, `btpair`, `wifijoin` | **there** |
| mail | none | missing: a small mail sender and reader (`airn mail`), needs the login of a mail account |
Cut out: ping, http, ssh, bluetooth, wifi. To make: speed, ftp (small), mail (later), sftp / smb (big, later).

## 5. Science (owner: physics, chem, math, plot, matrix, logic, circuit, cad, geo, weather)
Exist: `calc` (numbers, logic bits, bases), `bc`, `viz` (charts as text). Missing: matrix, plot (the graph of a function / data in the terminal and as PNG), logic tables (truth table, simplify), geo (distance between two places, bearings: the compass can feed it), weather (a web service: needs a source without a key, e.g. open-meteo), physics / chem (a table of constants, units, the periodic table): proposal: ONE tool **`sci`** with `sci matrix | plot | logic | geo | units | chem | weather`; circuit and cad are big programs of their own: later, not now.

## 6. AI and automation
| wish | now | proposal |
|---|---|---|
| ascode agent ("make ascode support an AI agent") | `ascode` is a harness: the model asks for tools (read, list, search, write, edit, run), modes ask / read / auto | add `ascode agent TASK`: plan, run steps with the tools, report; one more mode; needs the owner's design: which model, which limits |
| vision | `exai` (faces) | `exai` groups: faces, objects, text (OCR) as models are added |
| speech, tts | none (the owner chose own STT / TTS, no Google speech) | later, with the own models of `xtorch` |
| workflow, pipeline | the pipe `|` of cmsh, `makej` | `cmsh` scripts are the pipeline: nothing new |
| macro | none | `macro record | play` in the shell (a list of commands with a name) |
| schedule | `at` (once), `alarm` | `at` gets `every` (repeat) — `schedule` is the same tool |
| automate | `at`, `watch`, scripts | the same |
| watcher | `watch` (a command again and again) | `watch --changes PATH` (when a file changes) |

## 7. Order (proposal, the owner decides)
1. `task` groups (cpu, mem, disk, uptime, power, thermal, service): ours, small, safe.
2. `jex` groups (fmt, lint, config first: they call what is there; debug, prof, trace later).
3. `airc speed`, `airn ftp`, `at every`, `watch --changes`: small additions.
4. `data` (diff, merge, backup, sync, meta, catalog, vault) and `sci`: new tools: names and commands to be agreed.
5. `ascode agent`: the design first.
