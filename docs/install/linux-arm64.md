# Install on Linux ARM64 (a phone with Termux works too)
For: a person who has a Linux ARM64 machine and wants the compiler `jexcmp` and its library. Assumes: `curl` or `wget` and `tar`. Other platforms: [the index](README.md).

You need a Linux **ARM64** machine (a phone with Termux works) or a Linux **x86-64** machine (a PC, also WSL: see [INSTALL-x86_64](linux-x86_64.md)), and `curl` or `wget`
(Termux: `pkg install curl wget`). The compiler `jexcmp` and its library (the folder `Library`) are a pair and are published together as a
[release](https://github.com/C2k-studio/Jexcmp/releases).

## 1. `install.sh` (recommended)

It downloads the latest release, checks its SHA-256 and puts `jexcmp` and the library (`Library`, next to the program folder) in place.

```
curl -fsSL https://raw.githubusercontent.com/C2k-studio/Jexcmp/main/install.sh | sh
```

Or, with wget:

```
wget -qO- https://raw.githubusercontent.com/C2k-studio/Jexcmp/main/install.sh | sh
```

The default folder is `$PREFIX/bin` on Termux and `~/.local/bin` elsewhere. To choose the folder, for example a
`bin` folder next to your project (`../bin`):

```
curl -fsSL https://raw.githubusercontent.com/C2k-studio/Jexcmp/main/install.sh | sh -s -- --dir ../bin
```

```
wget -qO- https://raw.githubusercontent.com/C2k-studio/Jexcmp/main/install.sh | sh -s -- --dir ../bin
```

| Option | Meaning |
|--------|---------|
| `--dir DIR`        | install into `DIR` (created if needed) |
| `--version 0.9.158`  | a specific release instead of the latest |
| `--with-assembler` | also install `j2k_asm`, the stand-alone assembler |

Run it again to update (or run `jexcmp -update`; it uses `curl`, `wget` or `cgate`). In exshell use `cnf install jexcmp` and `cnf update`. To uninstall, delete the files.

## 2. One command with `tar` (keeps the executable bit)

A plain file downloaded from a release is **not executable** (GitHub does not keep the permission bit; that is why a
plain download needs `chmod +x`). The file `jexcmp.tar.gz` of every release holds the program `jexcmp`, already executable, and the folder `Library` that belongs to it (keep them side by side):

```
mkdir -p ../bin
```

```
curl -fL https://github.com/C2k-studio/Jexcmp/releases/latest/download/jexcmp.tar.gz | tar xz -C ../bin
```

Or with wget:

```
wget -qO- https://github.com/C2k-studio/Jexcmp/releases/latest/download/jexcmp.tar.gz | tar xz -C ../bin
```

```
../bin/jexcmp -version
```

## 3. By hand, into `../bin`

The same thing step by step with the plain file (the folder `../bin` is only an example; use any folder):

```
mkdir -p ../bin && cd ../bin
```

With curl:

```
curl -fLO https://github.com/C2k-studio/Jexcmp/releases/latest/download/jexcmp
```

```
curl -fLO https://github.com/C2k-studio/Jexcmp/releases/latest/download/SHA256SUMS
```

Or with wget:

```
wget https://github.com/C2k-studio/Jexcmp/releases/latest/download/jexcmp
```

```
wget https://github.com/C2k-studio/Jexcmp/releases/latest/download/SHA256SUMS
```

```
sha256sum -c --ignore-missing SHA256SUMS      # must print:  jexcmp: OK
```

```
chmod +x jexcmp && rm SHA256SUMS
```

A specific version: replace `latest/download` with `download/v0.9.158` (also a good idea right after a new release, when the `latest` links can lag behind for a minute). The bundle
`jcmp-<version>-linux-arm64.tar.gz` of the same release holds the compiler, the assembler, the examples and the docs.

## Use it

Put the folder on your `PATH` (once per shell, or add the line to `~/.bashrc`), then check:

```bash
export PATH="$PWD:$PATH"            # inside the folder; or the full path of your folder
jexcmp -version                      # jexcmp 1.2.41.14 (Jex compiler, Linux ARM64)

printf 'fnv main() { jout << "hi\\n"; }\n' > hi.jex
jexcmp hi.jex -o hi && ./hi            # hi
```

Without `PATH` you can call it by its path: `../bin/jexcmp hi.jex -o hi`.

