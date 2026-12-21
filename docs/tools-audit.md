# Audit of the tools (2026-12-15)

Made by a script that runs each tool that has a built program (--version, --help, a wrong flag, --words) and looks for test.sh, README, CHANGELOG. 'NO' is a gap; '-' was not asked. Private document (not published).

```
tool            ver      bin test readme chg  --version --help USAGE badflag=2 --words
_out                     n    n    n      n    -         -      -     -          -
airc            0.3.2    y    y    y      y    ok        ok     NO    ok         NO
airn            0.1.4    y    y    y      y    ok        ok     NO    ok         NO
alarm           0.1.2    y    y    y      y    ok        ok     NO    ok         NO
apkj            0.2.0    y    y    y      y    ok        NO     NO    ok         NO
ascode          0.7.5    y    y    y      y    ok        ok     NO    ok         NO
ask             0.1.1    y    y    y      y    ok        ok     ok    ok         NO
at              0.1.2    y    y    y      y    ok        ok     NO    ok         NO
authj           0.4.2    y    y    y      y    ok        ok     NO    ok         NO
bc              0.1.1    y    y    y      y    ok        ok     NO    ok         NO
cal             0.1.0    y    y    y      y    ok        ok     NO    ok         NO
calc            0.3.1    y    y    y      y    ok        ok     NO    NO         NO
cam             0.4.3    y    y    y      y    ok        ok     NO    NO         NO
cgate           0.6.1    y    y    y      y    ok        ok     NO    ok         ok
cmsh            0.2.2    y    y    y      y    ok        ok     NO    ok         ok
cmsize          0.1.0    y    y    y      y    ok        ok     NO    ok         NO
cnf             0.25.1   y    y    y      y    ok        ok     NO    ok         ok
cnflink         0.4.1    y    y    y      y    ok        ok     ok    ok         NO
column          0.1.1    y    y    y      y    ok        ok     NO    ok         NO
denoise         0.1.1    y    y    y      y    ok        ok     NO    ok         NO
dig             0.1.3    y    y    y      y    ok        ok     NO    ok         NO
discli          0.2.0    y    y    y      y    ok        ok     ok    ok         NO
drago           0.3.1    y    y    y      y    ok        ok     NO    ok         NO
drive           0.4.2    y    y    y      y    ok        ok     NO    ok         NO
du              0.1.2    y    y    y      y    ok        ok     NO    ok         NO
exai            0.4.4    y    y    y      y    ok        ok     NO    ok         NO
fcode           0.9.12   y    y    y      y    ok        ok     NO    ok         NO
fd              0.1.2    y    y    y      y    ok        ok     NO    ok         NO
fedcpk          0.1.0    y    y    y      y    ok        ok     NO    ok         ok
files           0.1.1    y    y    y      y    ok        ok     NO    ok         NO
hash            0.1.1    y    y    y      y    ok        ok     NO    ok         NO
image           0.3.3    y    y    y      y    ok        ok     NO    ok         NO
imgj            0.2.2    y    y    y      y    ok        ok     NO    NO         NO
jash            0.1.2    y    y    y      y    ok        ok     NO    ok         NO
jbox            0.17.6   y    y    y      y    ok        ok     NO    NO         NO
jene            0.2.3    y    y    y      y    ok        ok     NO    ok         NO
jex             0.2.7    y    y    y      y    ok        ok     NO    ok         NO
jexcmp          1.2.49.5 y    y    y      y    NO        ok     NO    NO         NO
jgit            0.5.4    y    y    y      y    ok        ok     NO    ok         NO
jpty            0.1.5    y    y    y      y    ok        ok     NO    ok         NO
jrawser         0.1.0    y    y    y      y    ok        ok     NO    NO         NO
jsh             0.16.13  y    y    y      y    ok        ok     NO    ok         NO
jvp4            0.3.2    y    y    y      y    ok        ok     NO    ok         NO
jx86            0.7.3    y    y    y      y    ok        ok     NO    ok         NO
less            0.1.1    y    y    y      y    ok        ok     NO    ok         NO
makej           0.12.7   y    y    y      y    ok        ok     ok    ok         NO
mipo            0.4.3    y    y    y      y    ok        ok     NO    ok         NO
mixsf           0.1.1    y    y    y      y    ok        ok     NO    ok         NO
mujic           0.15.2   y    y    y      y    ok        ok     NO    NO         NO
multi           0.1.4    y    y    y      y    ok        ok     NO    ok         NO
nano                     y    n    n      n    NO        ok     NO    ok         NO
nc              0.1.3    y    y    y      y    ok        ok     NO    ok         NO
netscan         0.5.2    y    y    y      y    ok        ok     NO    ok         NO
note            0.1.1    y    y    y      y    ok        ok     NO    ok         NO
python          3.14.0.3 y    y    y      y    NO        NO     NO    NO         NO
qrcode          0.1.0    y    y    y      y    ok        ok     NO    NO         NO
redev           0.1.2    y    y    y      y    ok        ok     NO    ok         NO
rg              0.1.2    y    y    y      y    ok        ok     NO    ok         NO
root                     y    n    n      n    NO        ok     NO    NO         NO
simucli         0.4.1    n    n    y      y    -         -      -     -          -
simucli         0.6.7    n    n    y      y    -         -      -     -          -
split           0.1.1    y    y    y      y    ok        ok     NO    ok         NO
tar             0.1.0    y    y    y      y    NO        ok     NO    ok         NO
tarj            0.1.3    y    y    y      y    ok        ok     NO    ok         NO
task            0.6.0    y    y    y      y    ok        ok     NO    ok         ok
todo            0.1.1    y    y    y      y    ok        ok     NO    ok         NO
unzip           0.1.0    y    y    y      y    NO        ok     NO    NO         NO
vaken           0.2.3    y    y    y      y    ok        ok     NO    ok         NO
view            0.1.1    y    y    y      y    ok        ok     NO    ok         NO
watch           0.1.1    y    y    y      y    ok        ok     NO    ok         NO
wget            0.1.1    y    y    y      y    NO        ok     NO    NO         NO
xtorch          0.6.2    y    y    y      y    ok        ok     NO    ok         NO
xxd             0.1.1    y    y    y      y    ok        ok     NO    ok         NO
yt-dlp          2026.10.21 y    n    y      y    NO        NO     NO    NO         NO
zipj            0.1.4    y    y    y      y    ok        ok     NO    ok         NO
```

## What the table says
* **All 70 tools have README, CHANGELOG and test.sh** except `nano`, `root`, `yt-dlp` (programs of other people or stubs: no test of ours) and the two that are built elsewhere (`simucli`, `simucli`: tested in their own repository).
* **`--words` (design 46): only 5 tools** have it: cnf, cgate, cmsh, fedcpk, task. The other ~60 do not. The shell cannot guess their words until they do.
* **The page of help is called USAGE** (section 4 of the standard) in only 5: ask, cnflink, discli, makej (and cnf per command). The others print a help text of another shape.
* **A wrong flag must exit 2**: not so in calc, cam, imgj, jbox, jexcmp, jrawser, mujic, qrcode, unzip, wget, python, yt-dlp, root.
* **`--help` fails** in apkj (and in python, yt-dlp that are not ours).
* **`--version`**: the check fails for jexcmp (its line has more words after the version: by the parse of the audit), tar, unzip, wget, python, yt-dlp, root, nano (the same: other people's or forwarders). To look at by hand: tar, unzip, wget (ours).
* The ones for which a menu when the operand is missing (section 12) and the animation (section 13) are asked: not measured here (nobody has them yet except cnf, airc, task, dig, airn, nc, ascode).

## mipo (the owner asked, 2026-12-15): it is not yet a browser
* Today `mipo open ADDRESS` only opens a **web window of cmf** (`WebHost.java`: a WebView in a floating window) and gives the console and the requests to the terminal. The window has **no address bar, no search, no back / forward / reload buttons, no field to type a link or to copy from** (one button copies the address of the page). `cnf`'s search of the net is not there at all.
* To be a browser: (1) an address field at the top of the window: type a link or words (words go to a search engine, chosen in Settings; `mipo set search ...`); (2) buttons back, forward, reload, stop, copy the address, open in the system browser; (3) the page can take the keyboard (check the focus of the floating window: the keys of the terminal must not eat them) and the selection and copy of the text of the page; (4) a list of tabs or at least a history (`mipo history`); (5) downloads go to `cnf`/`cgate` (a file link asks where to save). It is the app that must do it (Java), so it is a release of the app: **proposal, not started** (owner's word needed on the search engine and on tabs).

## Audit 2 (2026-12-15, later): the gh standard (core / command / flag), tool by tool, strict

Run by `audit2.py` on the built program of every tool of ours (55; the old names and the programs of other people left out). Checks: `--version` says `NAME VERSION`; `--help` exits 0; the top page says USAGE; `--words` lists cmd / arg / flag lines; a wrong command exits 2 and names the word.

```
tool       ver  help   USAGE  words  wrongcmd=2
airc       ok   ok     NO     ok     ok     
airn       ok   ok     NO     ok     ok     
alarm      ok   ok     NO     NO     ok     
apkj       ok   ok     NO     NO     ok     
ascode     ok   ok     NO     NO     NO     
ask        ok   ok     ok     ok     NO     
at         ok   ok     NO     NO     NO     
authj      ok   ok     NO     ok     ok     
bc         ok   ok     NO     NO     NO     
cal        ok   ok     NO     NO     NO     
calc       ok   ok     NO     NO     NO     
cam        ok   ok     NO     NO     NO     
cgate      ok   ok     NO     ok     ok     
cmsh       ok   ok     NO     ok     NO     
cmsize     ok   ok     NO     ok     ok     
cnf        ok   ok     NO     ok     ok     
cnflink    ok   ok     ok     NO     ok     
column     ok   ok     NO     NO     NO     
denoise    ok   ok     NO     NO     NO     
dig        ok   ok     NO     NO     NO     
discli     ok   ok     ok     ok     ok     
drago      ok   ok     NO     NO     ok     
drive      ok   ok     NO     ok     NO     
du         ok   ok     NO     NO     NO     
exai       ok   ok     NO     NO     ok     
fcode      ok   ok     NO     NO     NO     
fd         ok   ok     NO     NO     NO     
fedcpk     ok   ok     NO     ok     ok     
files      ok   ok     NO     NO     ok     
hash       ok   ok     NO     NO     NO     
image      ok   ok     NO     NO     NO     
jash       ok   ok     NO     NO     ok     
jene       ok   ok     NO     NO     ok     
jex        ok   ok     NO     ok     ok     
jgit       ok   ok     NO     ok     ok     
jvp4       ok   ok     NO     NO     NO     
less       ok   ok     NO     NO     NO     
makej      ok   ok     ok     ok     NO     
mipo       ok   ok     NO     NO     ok     
mixsf      ok   ok     NO     NO     NO     
mujic      ok   ok     NO     NO     NO     
multi      ok   ok     NO     NO     ok     
nc         ok   ok     NO     NO     NO     
note       ok   ok     NO     NO     NO     
qrcode     ok   ok     NO     NO     NO     
redev      ok   ok     NO     NO     ok     
rg         ok   ok     NO     NO     NO     
split      ok   ok     NO     NO     NO     
task       ok   ok     NO     ok     ok     
todo       ok   ok     NO     NO     ok     
vaken      ok   ok     NO     NO     NO     
view       ok   ok     NO     NO     NO     
watch      ok   ok     NO     NO     NO     
xtorch     ok   ok     NO     NO     ok     
xxd        ok   ok     NO     NO     NO     
--- tools of ours checked: 55  fully on the gh standard: 1
{'version': 55, 'help': 55, 'usage': 4, 'words': 15, 'wrong': 24}
```

**Reading of the numbers** (55 tools): `--version` 55, `--help` 55 (all); `--words` **15**; a wrong command exits 2 and names the word **24**; the top page begins with `USAGE` 4 (the other tools have their own shape of page and USAGE appears on the page of each command: cnf, cgate, task, airc ...). Only **discli** passes every check as it stands. Most of the tools that fail the check "wrong command" are tools where a word is an argument (a file, a number, a text): `cal`, `hash`, `xxd`, `rg`, `fd`, `du`, `less`, `split`, `view`, `watch`, `column`, `bc`, `calc`, `note`, `qrcode`: for them a wrong command does not exist and the check does not apply; they are fine with `--help`, `--version` and a right exit code. The tools that have commands and do not yet follow the standard fully: ascode, at, alarm, apkj, cam, dig, drive (wrong word), exai, fcode, image, jvp4, makej (wrong word), mipo, mujic, nc, vaken, xtorch, files, jash, jene, multi, redev, todo, cmsh (wrong word), denoise, mixsf.
**The next steps (R3-9), in order of use:** (1) the wrong-word message and exit 2 in the tools that have commands (the list above), (2) `--words` in them, (3) the page of each command (`COMMAND --help` = `help COMMAND`) in them. Each is a patch release of its tool; no new feature.
