# Install on Android (Termux)
For: a person with an Android phone and the Termux app. Assumes: Termux from F-Droid or GitHub (a recent one), a few hundred megabytes of space. The machine is Linux ARM64, so the steps are those of [linux-arm64](linux-arm64.md); this page only says what is different.

```
pkg install curl tar
curl -fsSL https://raw.githubusercontent.com/C2k-studio/Jexcmp/main/install.sh | sh
jexcmp --version
```

* The compiler goes to `$PREFIX/bin` (on the path of Termux already), the library `Library` next to it.
* To update: `jexcmp -update`, or run `install.sh` again. To remove: delete `$PREFIX/bin/jexcmp` and the `Library` folder next to it.
* A program that needs the screen, the camera or a file outside Termux needs the app **cmf** (see the repository CMF-repo); a plain program needs nothing else.
* Common mistakes: `pkg install` before `pkg update` fails on an old Termux (run `pkg update` first); the apk of Termux from the Play Store is outdated and cannot install packages.
