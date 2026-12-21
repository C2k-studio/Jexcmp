#!/bin/sh
# build.sh: build the seed kernel (ARM64, machine virt) and the tests.   JCMP=path  the compiler (default jexcmp)   SIMU=path  simucli (default simucli)
set -eu
cd "$(dirname "$0")"
JCMP=${JCMP:-jexcmp}
[ -n "${J2K_PATH:-}" ] || { [ -d "$HOME/Jcmp-libs/libs" ] && export J2K_PATH="$HOME/Jcmp-libs/libs"; } || true   # the library <os> (jex install os)
mkdir -p _out
"$JCMP" kernel.jex -o _out/kernel.elf
"$JCMP" test_ksh.jex -o _out/test_ksh
echo "built _out/kernel.elf and _out/test_ksh"
