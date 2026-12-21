# Where we are, what is not done, and what still comes from Jaric / mujic (2026-12-19)

The owner asked (2026-12-19): "in the future the app has an OS that takes commands; what have we done so far; what do we not do; find the programs that came from Jaric / mujic and were not adjusted."

## 1. The picture
```
Phone (Android)  ->  the app cmf  ->  (later) Chemora OS
  cmf today:  a terminal (own emulator, own native view) + a service + an API for programs (CMF_API socket and OSC 7777)
  the shell:  cmsh (= jsh renamed)      the packages: cnf (cnf-pkg: tools, packages, libraries)      the language: Jex (jexcmp)
  later:      the app becomes the face of an OS: the OS gets its commands from the shell/programs the same way (the same API words),
              the files .cpm (program) .cpk (package) .capi (data about packages) .cm (script) of design 44 / 45.
```
Not built yet: the OS itself, `.cpm`/binary `.cpk`/`.capi` (cnf still uses zip and plain files), the Chemora file system (design 44), drivers (`.csc`).

## 2. Done so far (the large lines)
* **App cmf** 0.1.196: terminal, zoom, sound and speed settings, compass (`heading`), `wifi`/`bluetooth`/`wifijoin`/`btpair`/`wifiset`/`btset`, no-glow request (OSC `glow`), tool sounds without audio focus.
* **cnf:** install / upgrade / update with a radar that locks on (ring: green installable, red broken), red question, bars with a spinner, `.cpk` names, `scanbug` + `report` (log of its own), sounds in any terminal.
* **airc:** scan (ports, wifi with direction by compass, bluetooth with pair / unpair, lan, ping), tcp / dns / ip / route made inside (no nc, dig, ifconfig needed), dnssec, ipv6, wifi / bt on-off. `sim` removed.
* **The command-line standard (gh):** `--words` + USAGE pages in every tool of ours; `tools/check_gh.py`, `tools/check_consistency.py`.
* **Libraries:** anim (scenes fit the screen, speed setting, glow), animsfx (sounds), busy, cgate (sliding bar), menu, viz, exapi, index fixes.
* **afsic:** lists and albums in one chip, play goes on across them.

## 3. Not done (the open list) and what we do NOT do
Open: wrong-word answer (exit 2) for makej / cmsh / jbox / jpty; `task` circle graph and long bars and the repeated-names bug; remove jsh, zipj, tarj; afsic pop at the change of song; Bluetooth pairing needs the PIN window of Android; simu (Linux / Windows guests, mouse and cursor bugs, the friend's files); less +f / tail and other data tools; a tool that makes apps on the OS; start-up time of J2K programs vs C; authj to Supabase (needs URL + key from the owner); mipo (to be decided); the language itself (the owner chooses the part).
**We do not:** crack passwords or guess WiFi / Bluetooth codes; send a bug report by ourselves (a person sends it); put a secret into a repository; touch the tools of other people (python, yt-dlp, nano, root, tar / unzip / wget as forwarders); lock syntax without the owner.

## 4. What still comes from Jaric or mujic and was not adjusted
Found by searching the tools for `Jaric`, `jsh`, `~/.jash`, `/sdcard/jsong`, `exshell`, `jemu`:

| tool | what is old | what to do |
|---|---|---|
| **mujic** (from Jaric) | the text says "the Jaric app plays by itself"; backend names "the Jaric app"; the song folder `/sdcard/jsong`; plays through the old OSC `audio` words, not `Ex::play`; the same job as **afsic** (afsic is mujic + mulap merged, out of Jaric) | decide: keep mujic as the terminal player or fold it into afsic; if kept: say "cmf", play through `Ex::play`, one music folder (the one of afsic), `--json` list |
| **cnflink** | README and help: "the terminal of the Jaric app"; the name is old (`-aps`, `-ap` flags of Jaric style) | say cmf; the commands of the standard (`cnflink apps`, `open`, `share`); words for `--words` |
| **cam** | "the terminal of the Jaric app"; the history in `~/.cache/jaric/cam-history.txt` | say cmf; the data folder `~/.local/share/cam/` (WORK-STANDARD); keep reading the old file for three releases |
| **jash** (from Jaric) | the settings file `~/.jash`, "the settings of the programs of Jaric"; sections named `jsh` | the standard is `~/.config/NAME/config` + `NAME config`; make jash read both; xtorch and others use `~/.jash` |
| **xtorch** | settings in `~/.jash [xr]`; answer text "the tools of Jaric"; "learn from what the shell saw (the setting in jaric setting)" | the settings in its own config; the texts say cmf / cnf |
| **drive** | "the drives of Jaric", the file `~/.jsh_drives` (cmsh reads `~/.cmsh_drives`) | one file (`~/.cmsh_drives`), the old one read for three releases; texts say cmf |
| **jvp4** | the plan file of "the Jaric documents"; `jsh` in the README; the old OSC `audio;` player words | README for cmf + cnf; check that `audio;` is still understood by the app (else use `Ex::play`) |
| **fcode** | "for the Jaric app"; `.jsh` ending and `jsh` words in help; its own copy of the app words (`fc_exapi.j`) | say cmf; `.cm` endings; use the library `exapi` instead of the copy |
| **makej** | README: "In jsh: cnf install makej"; `jemu` mentions | say cmsh; check the simu names |
| **cnf** | a comment "another program of Jaric"; a list that still names `jsh` / `jcmp` / `cgate` | the names; remove jsh from the list when jsh goes |
| **cgate** | `-jsh` flag and help "a script of Jaric, first line #jsh" | keep the flag three releases, help says cmsh `#!cmsh` |
| **cmsh** | the first comment still says "jsh: the shell of Jaric"; `jemu / Jaric OS` | the comment says what cmsh is |
| **jbox** | "man: the manuals of Jaric", `~/.jaric/man` | `~/.local/share/man` / the README of the tool; the name |
| **jsh, jpty** | jsh is the old name of cmsh (still in the catalog and the app installer); jpty speaks of jsh | remove jsh (app installer, cnf base list, catalog); jpty says cmsh |
| **zipj, tarj** | old names; cmsize replaces them; apkj, unzip, tar still lean on them | move the zip code into apkj, point unzip / tar to cmsize, remove |

Order of work (proposal): (1) the texts and the paths (cheap, safe: cam, cnflink, drive, xtorch, cmsh, jbox, cgate, fcode, makej, jvp4), with the old files still read for three releases; (2) jash -> config standard; (3) the decision on mujic vs afsic; (4) remove jsh / zipj / tarj.
