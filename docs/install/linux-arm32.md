# Install on Linux ARM32
For: a person with a 32-bit ARM Linux machine (an old phone, a Raspberry Pi in 32-bit mode). Assumes: `tar` and a way to get the file onto the machine. Other platforms: [the index](README.md).

The release has one package for it: `jexcmp-<version>-linux-arm32.tar.gz` with its `.sha256`, in the compiler `jexcmp`, the folder `Library`, examples and documents. Unpack it, keep `Library` next to the program, and check:

```
tar xzf jexcmp-<version>-linux-arm32.tar.gz
cd jexcmp-<version>-linux-arm32
./jexcmp --version
./jexcmp hello.jex -o hello && ./hello
```

* Download from the [releases](https://github.com/C2k-studio/Jexcmp/releases); check the file with `sha256sum -c jexcmp-<version>-linux-arm32.tar.gz.sha256`.
* This compiler runs on ARM32 and writes ARM32 programs by default. Limits: read [LIMITS](../LIMITS.md) (the speed of ARM32 code is still lower than on ARM64).
* `install.sh` picks the ARM64 or the x86-64 file by the name of the machine; for ARM32 use the package above.
