# Install on Linux x86-64 (also WSL)
For: a person with a PC or a WSL on Windows. Other platforms: [the index](README.md).

```sh
curl -fL https://raw.githubusercontent.com/C2k-studio/Jexcmp/main/install.sh | sh
jexcmp --version        # jexcmp <version> (Jex compiler, Linux x86-64)
```

`install.sh` picks the file for the machine (`uname -m`): `jcmp-linux-x86_64` on x86-64, the ARM64 file on ARM64. It checks the SHA-256 in `SHA256SUMS` and puts the compiler and its `Library/` in `~/.local/bin` (no root; `--dir` chooses another folder).

Try it:

```sh
printf 'fn main() { jout << "hello\\n"; return 0; }\n' > hello.jex
jexcmp hello.jex -o hello && ./hello
```

On x86-64 the compiler makes x86-64 programs by default; `-target arm64` / `-target arm32` make programs for the phone. Limits: no `-d` leak check for `-target arm32`; threads and the tests that need qemu-user timing can differ on a busy machine.
