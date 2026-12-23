# Install from the source repository
For: a person who wants to read the compiler or rebuild it. Assumes: `git` and a machine that already runs a compiler of this project (the repository contains a ready `bin/jcmp` for Linux ARM64). Other ways: [the index](README.md).

## Clone and build

To read the compiler or rebuild it (the repository contains a ready `bin/jcmp`):

```bash
git clone https://github.com/C2k-studio/Jexcmp.git
cd Jexcmp
bin/jcmp examples/fib.jex -o fib && ./fib
./bootstrap.sh                       # rebuild the compiler with itself
```

If the repository or its releases are private, `curl`/`wget` need a token
(`curl -fL -H "Authorization: Bearer $TOKEN" ...`) or use `gh release download`.
