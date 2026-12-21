# The master plan (2026-12-19): everything that was asked and agreed, and the tools in groups

Made at the owner's order ("arrange the whole plan, everything asked and agreed, so that the tools can be put in groups, simucli and the others too"). One place to read. Details: `plan-parts.md` (the orders, in order of time), `PROJECT_SUMMARY.md` (the state), `tools-wishlist-2026-12-19.md`, `audit-jaric-legacy-2026-12-19.md`, `design/` (the designs).

## 1. What we make (the picture)
```
cmf (the app: a terminal, a service, an API for programs)  ->  later the face of Chemora OS
  cmsh the shell    cnf the packages    Jex the language    airc / airn the net    task the system    ...
afsic (the music app, its own look)       simucli (the CPU simulator; the OS we write, tried on it)
libraries (Jcmp-libs): anim animsfx busy cgate menu viz exapi ...      packages (cnf-pkg/pkg): git clang python nodejs rust ...
```
Principles: everything relates (one colour language: green = new / can be installed, red = broken, white = normal; one word for one thing); a picture shows only what is real (as many dots as tools); do only what is ordered; the language and the syntax are the owner's; no secret in a repository; other people's tools are not touched; step by step.

## 2. The tools in groups (from the catalog; 68 tools, 2026-12-19)
### System core (the base of cmf)
| tool | version | what |
|---|---|---|
| `cgate` | 0.6.8 | Get things from the web: cgate LINK saves the file; commands written for curl work (-fsSL, -LO, -I, -d), https |
| `cmsh` | 0.3.3 | The shell of Chemora OS (a skeleton made from jsh): #!cmsh and .cm scripts, the drive h:, the cover CMF |
| `cmsize` | 0.1.2 | Compress and make archives: cmsize pack  |
| `cnf` | 0.35.16 | The package tool and the commands of the system: cnf install, upgrade, checkup, search, history, verify, run,  |
| `cnflink` | 0.4.2 | Links the terminal to the apps of the phone: open links, share, install an apk (-ins), call, start apps, notif |
| `compass` | 0.1.2 | The compass of the phone on a radar: the letters N E S W turn as the phone turns, with the way in words and de |
| `drive` | 0.4.3 | New drives for Jaric: a new place or a name for a folder (drive, drive new NAME [PATH], drive remove NAME) |
| `fedcpk` | 0.1.1 | For the person who looks after packages: fedcpk check (is the upstream newer), build, test, new; never publish |
| `jash` | 0.1.3 | The settings of your programs in one file (~/.jash) and the command to read and change it (jash list, get, set |
| `jbox` | 0.17.6 | The basic commands in one program (dir cat cp mv rm mkdir grep sort ...); installs links so every shell finds  |
| `jex` | 0.2.9 | The command of the language: fetch libraries, update the compiler (jex install NAME) |
| `jexcmp` | 1.2.49.5 | The Jex compiler, with its standard library (the command jex comes with it) |
| `jpty` | 0.1.5 | Run a program on a pseudo terminal, driven through two pipes (for apps and tools) |
| `jsh` | 0.16.13 | (now cmsh; kept for three releases) A small shell for Jex machines: line editing, ghost text, pipes, variables |
| `tarj` | 0.1.3 | Old name of cmsize (tar and gzip: tarj, gzj); kept for three releases |
| `task` | 0.6.2 | The running programs with charts: task list / watch / info / kill; gauges and sparklines of the cpu and the me |
| `zipj` | 0.1.4 | Old name of cmsize (zip files: zipj, unj); kept for three releases |

### Files and text
| tool | version | what |
|---|---|---|
| `column` | 0.1.2 | Text in columns: column -t lines up a table, column makes a list that fits the screen |
| `du` | 0.1.3 | Folder sizes: du -sh DIR, du -t -h (biggest first), -d N, -a |
| `fd` | 0.1.3 | Find files and folders by name: fd report, fd -e pdf, fd -t d config |
| `files` | 0.1.2 | A few things cp/mv/rm do not: sizes, trash can (undoable delete), find duplicate files |
| `hash` | 0.1.2 | Checksums: md5 sha1 sha256 sha512 crc32; check a value; identify a hash |
| `less` | 0.1.2 | Read a long text page by page: less FILE, or the output of a command; search, line numbers |
| `note` | 0.1.2 | Short notes, one text file each: note add, find, edit, rm |
| `qrcode` | 0.1.1 | Makes a QR code from a text (in the terminal or as a PNG picture) and reads one from a PNG picture |
| `rg` | 0.1.3 | Search for text in the files of a folder: rg total, rg -e jex total, rg -C 2 word |
| `split` | 0.1.2 | Cut a file into pieces: split -l 1000 FILE, split -b 1m FILE |
| `todo` | 0.1.2 | A list of things to do in one plain text file: todo add, done, rm |
| `view` | 0.1.2 | Look at any file: a picture, PDF, video, song, text, the bytes or a folder; it opens the right tool |
| `xxd` | 0.1.2 | Hex dump of a file and back: xxd FILE, xxd -p, xxd -r (the format of the usual xxd) |

### Network
| tool | version | what |
|---|---|---|
| `airc` | 0.5.14 | Check a network or a web server you own or may test: scan ports, check headers and sites, a safe load test, dn |
| `airn` | 0.1.7 | The work of the web: get, post, serve a folder, log, download |
| `ask` | 0.1.2 | Find the answer in your own documents: a search (BM25) over .md, .txt and .jex files, no model, no network |
| `dig` | 0.1.5 | Ask a name server: dig NAME [A AAAA MX NS TXT ...] [@SERVER] [+short] [-x ADDRESS] |
| `discli` | 0.3.0 | Discord bot commands: send and read messages of a channel, watch it live, run a small reply bot (a bot token;  |
| `mipo` | 0.4.4 | Mipo, the browser: open a page in a window (a site, localhost, a file or a folder); the work of the web is air |
| `nc` | 0.1.5 | Talk over a TCP connection: connect, listen (-l), test a port (-z) |
| `wget` | 0.1.1 | Download a file (the common words); forwards to cgate |

### Programming
| tool | version | what |
|---|---|---|
| `apkj` | 0.2.2 | Builds an Android apk of a Jex app with no Android tools (zip, binary manifest, signing); makej apk uses it |
| `ascode` | 0.7.7 | An assistant in a folder (Claude, OpenRouter, OpenAI, Gemini, a local server ...): reads, edits and runs with  |
| `drago` | 0.3.2 | Look inside binary files: hex, ELF/PE sections and symbols, strings, find, patch bytes (stage 0.2) |
| `fcode` | 0.9.13 | A code editor for the terminal (colours, select, copy and paste, find) |
| `jene` | 0.2.3 | Make and run games with jex: jene -c NAME, -b, -rc |
| `jgit` | 0.5.6 | git written in Jex: init, add, commit, status, log, diff, branch, switch; the repositories are the repositorie |
| `makej` | 0.12.9 | A build tool for Jex projects: the build file is a plain file (nano makej) or a Jex program |
| `redev` | 0.1.2 | Apply to register a tool of yours (to be a developer of ex): a form, a file, a mail or an issue |

### Media
| tool | version | what |
|---|---|---|
| `cam` | 0.4.4 | The camera of the phone: film, photo and QR codes in one screen, full screen or in a window (-popup) |
| `denoise` | 0.1.2 | Take the wind rumble, the hum and steady hiss out of a recording (WAV) |
| `image` | 0.3.4 | Pictures: look at pictures and PDF pages in a window, and prepare pictures for a game (cut, scale, normal maps |
| `jvp4` | 0.3.4 | Play films and songs in cmf (jvp4 play FILE) and read what is in an mp4 / mov file |
| `mixsf` | 0.1.2 | Mix sounds (WAV) into one: a voice over a song with volumes, starts, ducking, fades |
| `mujic` | 0.15.3 | A music player for the terminal: your songs, free songs to fetch, synced lyrics (mujic) |
| `vaken` | 0.2.7 | Look at 3D models (OBJ, STL, PLY, GLB, glTF): turn with a finger, zoom with two, solid or wire |
| `yt-dlp` | 2026.10.21 | Downloads audio and video from many sites with yt-dlp (needs the tool python); use it only for what you may do |

### Security
| tool | version | what |
|---|---|---|
| `authj` | 0.4.4 | One-time codes for two-step logins (TOTP like Google Authenticator) for GitHub and other sites; a vault locked |

### AI and learning
| tool | version | what |
|---|---|---|
| `exai` | 0.4.7 | Small AI on the NPU: exai faces PHOTO finds the faces |
| `xtorch` | 0.6.5 | Small AI models on the phone: train a GPT (attention) or a small model on your text, chat with it, run GGUF mo |

### Time and automation
| tool | version | what |
|---|---|---|
| `alarm` | 0.1.4 | A timer and an alarm clock: alarm 10m tea, alarm 07:30; a notification and a vibration in the app |
| `at` | 0.1.3 | Run a command later: at +10m COMMAND, at 18:30 COMMAND; list, output, cancel |
| `multi` | 0.1.5 | Sessions that go on in the background: multi new, attach, ls, send, log (replaces tmux) |
| `watch` | 0.1.2 | Run a command again and again on a screen of its own: watch df -h, watch -n 0.5 date |

### Numbers
| tool | version | what |
|---|---|---|
| `bc` | 0.1.2 | A calculator language: bc, scale=3, sqrt, bc -l (doubles, about 15 digits; feed it with a pipe) |
| `cal` | 0.1.1 | A calendar for the terminal: cal, cal YEAR, cal MONTH YEAR |
| `calc` | 0.3.2 | A calculator on the keyboard: dec hex bin oct sci, logic and bits, science functions and constants (calc "0xff |

### Simulation and OS
| tool | version | what |
|---|---|---|
| `simucli` | 0.6.7 | Run a program on a simulated CPU (ARM64, ARM32 and x86-64) and look inside: step, registers, memory, a machine |

### Other (to place)
| tool | version | what |
|---|---|---|
| `tar` | 0.1.0 | Pack and open .tar files (the common words); forwards to tarj |
| `unzip` | 0.1.0 | Open a .zip file (the common words); forwards to zipj |

### Apps and systems that are not tools of cnf
| name | what | state |
|---|---|---|
| **cmf** | the terminal app (own emulator and view, service, API, sounds, compass, radios) | 0.1.196, tool and app work tested on the phone by the owner in part |
| **afsic** | the music app: lists + albums in one chip, play across lists, the mixed look (design in `afsic/docs/ui-style.md`), scan skips songs under 60 s, the new design to choose from the six pictures in `/sdcard/afsicm` | 0.7.0 (built, not yet seen on the phone) |
| **simucli** (simucli) | the CPU simulator: ARM64 bare machine for our OS, x86-64 programs (Linux static, Windows kernel32), Linux folders (busybox), Windows exe | 0.6.7; the files of the other systems (x86, Windows) were missing in the release: to build all with `build-all.sh` |
| **Chemora OS** | the OS of the owner: file system (design 44), packages `.cpk`, programs `.cpm`, data `.capi`, shell cmsh | designs only; nothing built beyond cnf / cmsh / cmf |
| **Jaric** (old app) | the old name of cmf; its leftovers are listed in `audit-jaric-legacy-2026-12-19.md` | being cleaned |

## 3. Planned tools and groups (from the wish list)
`task` groups (cpu mem disk uptime power thermal service) | `jex` groups (fmt lint config debug prof trace) | `data` (diff merge backup sync meta catalog vault) | `sci` (matrix plot logic geo units chem weather) | `airc speed`, `airn ftp`, `airn mail`, `at every`, `watch --changes`, `macro` | `ascode agent` (design first) | `exai` groups (faces objects text) | speech and tts (own models, later). Names `data` and `sci` wait for the owner.

## 4. Agreed (decisions of the owner, this round)
mipo = a browser only (its checks went to airc, serving to airn) | airc = scan, check, test; it does what nc, dig, ip, route did; `sim` removed | airn = the net as data and serving; later: link a domain, open a public port | package file `.cpk` (the old `.jc` works), program `.cpm`, data `.capi`, script `.cm` | download = the radar turns, TARGET LOCKED with a ring on every dot (green installable, red broken), a RED question, then bars with a spinner; no satellite by default | the bar is `[<>]` sliding with a shaded trail; the number says how far | sounds are a library change, never an app update; `cmf set sound N` and `cmf set speed N` | the glow is switched off by the program that draws a picture | mujic stays (CLI + a popup that needs afsic's API) | a separate connect tool for the OS is planned, apart from airc | scan skips songs under 60 s | a touch on the cover never opens a window | `cnf scanbug` + `cnf report` (log of its own; nothing is sent by cnf) | the standard: `--words` and a USAGE page in every tool of ours.

## 5. Open orders (what the owner asked and is not finished), in the order I propose
1. **afsic, the new design** (six pictures in `/sdcard/afsicm`): choose and build (see section 6); the like-song list now opens to choose (done in 0.7.0); the scan filter 60 s (done in 0.7.0); a system of interaction (a menu on every song: play, next, add to a list, like, remove).
2. **Tools in groups**: `task` groups, `jex` groups, then the small additions, then `data` and `sci`.
3. **Consistency**: the old Jaric words and paths (the table of the audit), `check_consistency.py` in every release, the headers of 6 old libraries.
4. **Remove the old**: jsh, zipj, tarj (after moving the zip code into apkj and pointing unzip / tar to cmsize).
5. **gh standard**: the wrong-word answer (exit 2) in makej, cmsh, jbox, jpty; a page for each command (`COMMAND --help`).
6. **Packages**: nginx, java (openjdk), cloudflared (the owner must allow the test of a tunnel), go / lua / ffmpeg; sqlite recipe `CODE`; build them (bash 5.3, sqlite 3.55).
7. **simucli**: build and put the files of all systems in the release; a guest Linux / Windows; the cursor and mouse bugs; the friend's files in `/sdcard/.aaa/jex-win-test/from-friend`.
8. **Phone tests waiting for the owner:** cmf 0.1.196 (radar not hazy, rings, bars, compass, scan wifi direction, bluetooth pair), afsic 0.7.0.
9. **Open questions for the owner:** the names `data` and `sci`; authj on Supabase (done in code: needs a project, the SQL of `authj sync help supabase`, a user, the URL and the anon key: the owner does the five steps); the Bluetooth PIN; the language (which part first); `task` graphs (a circle and long bars) and the bug "the names repeat" (a picture please).

## 6. The design of afsic (the six pictures of `/sdcard/afsicm`)
All six use the same look (pixel art, black / purple / red / pink, anime girl by a window, a pixel font). They differ in the layout of the first page:
| picture | the layout | for us |
|---|---|---|
| PixelBeat (1) | hero banner, Recently played, a player card with progress, Playlists | good player card |
| style sheet (2) | Pixel / Minimal / Anime side by side with their animations | the choice of looks |
| PixelMelody (3) | hero, Recently played, Trending list (play, menu), a floating mini player | the list with a menu on every song |
| PixelMusic (4) | hero with the song, Recently played, big controls, "Now Playing Queue" | the queue entry |
| PixelBeat (5) | the song is the hero (equalizer, heart, progress, controls), Recently played, Your Playlists + Create | **the song first**: nothing to look for |
| **JMusic (6)** | player card at the top, **categories** (all, popular, new, liked, gaming, relax), a list of recent songs with a menu, a mini player pill | **my choice** |
**Choice (designed by the AI at the owner's request, adjustable):** the layout of **JMusic (6)** with the player of **PixelBeat (5)**: the player card on top; a row of categories under it (All, Liked, New, Albums, Lists) where a touch OPENS the category (never plays by itself); the list of songs with the three dots (play, play next, add to a list, like, remove from the list); the mini player pill at the bottom with the queue; the pixel look of section 1 of `afsic/docs/ui-style.md` for the titles, the equalizer and the Neon Pulse. The art (the girl, the moon, the city) is not drawn by the app: the owner's pictures can be put in as the banner (`.png` in a folder); without them the blurred cover is the banner. Build in steps: (1) the home page, (2) the song list with its menu, (3) the player card, (4) the categories, (5) the art.
