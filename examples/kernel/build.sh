#!/bin/sh
# build.sh [raw|target|all]: build the kernels of this folder and run them on the emulator of simucli (the machine `virt`).
#   JCMP=path   the compiler (default: jexcmp)       SIMU=path   the emulator (default: simucli)
set -eu
cd "$(dirname "$0")"
JCMP=${JCMP:-jexcmp}
SIMU=${SIMU:-simucli}
what=${1:-all}
for v in raw regs target; do
    [ "$what" = all ] || [ "$what" = "$v" ] || continue
    echo "== $v"
    flags=""; [ "$v" = target ] || flags="-nostd"        # an OS is compiled with -nostd: no runtime, the words of the machine stay
    ( cd "$v" && "$JCMP" $flags -I ../common kernel.jex -o kernel.elf && "$SIMU" boot kernel.elf )
done
