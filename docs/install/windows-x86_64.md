# Install on Windows x86-64 (Windows 10 or 11)
For: a person on Windows who wants to build programs that run on Windows. Assumes: no administrator rights; a terminal (PowerShell or `cmd`). Other platforms: [the index](README.md).

1. Download `jexcmp-<version>-windows-x86_64.zip` and its `.sha256` from the [releases](https://github.com/C2k-studio/Jexcmp/releases). Check: `Get-FileHash jexcmp-<version>-windows-x86_64.zip -Algorithm SHA256` must print the number in the `.sha256` file.
2. Unpack the folder, for example to `C:\jexcmp`. The folder `Library\` must stay next to `jexcmp.exe`.
3. Add the folder to `PATH` (Settings > System > About > Advanced system settings > Environment Variables) or run from that folder.
4. Open a terminal there:

```
jexcmp --version
jexcmp hello.jex -o hello.exe
hello.exe
```

* The package also holds `hello.jex`, examples, documents, `INSTALL.txt` and `bootstrap.ps1` (rebuilds the compiler with itself on your machine: the result must be the same bytes as the shipped `jexcmp.exe`).
* The compiler writes programs for the system it runs on (`-target arm64`, `-target arm32`, `-target x64`, `-target win64` choose another). The programs are PE files (`.exe`) with no installer and no runtime files.
* What is checked: the project tests run on a real Windows machine in GitHub Actions (about 397 of 400 pass; the three that do not need `fork` or the path form `./name`). What is not there: `fork` (a task that needs it is made with threads), the screen libraries that need a window of the system, and the Windows version of the tools of `cnf-pkg` (they are made for Linux and Android).
* Remove: delete the folder and the line in `PATH`. Update: unpack the new zip over the folder.
