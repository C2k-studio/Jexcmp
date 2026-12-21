#!/bin/sh
# bootstrap.sh -- the bootstrap of the compiler on THIS machine from the compiler of the package, with no other file and no other machine.
# It is in every Linux package of a release (jexcmp-VERSION-linux-arm64, -linux-arm32, -linux-x86_64): the compiler  ./jexcmp , the sources  jcmp/ , the library  Library/ .
#   stage 1  ./jexcmp builds the compiler from jcmp/jcmp.jex          (it writes a compiler for this machine: the default target of the compiler)
#   stage 2  stage 1 builds it again
# success = stage 1 and stage 2 are the same bytes (and, for the sources of this release, the same as ./jexcmp).
# Run it in the folder of the package:   sh bootstrap.sh        (about a minute on a phone, a few seconds on a PC)
set -eu
cd "$(dirname "$0")"
C=${1:-./jexcmp}
[ -x "$C" ] || { echo "bootstrap: the compiler '$C' is not there (run this in the folder of the package, or give the path: sh bootstrap.sh PATH)"; exit 2; }
[ -f jcmp/jcmp.jex ] || { echo "bootstrap: the sources are not here (the folder jcmp/ of the package, or of a clone of https://github.com/C2k-studio/Jexcmp)"; exit 2; }
O=${TMPDIR:-/tmp}/jexcmp-bootstrap.$$; mkdir -p "$O"; trap 'rm -rf "$O"' EXIT
export J2K_CACHE=                      # no cache: the stages are built from the text
echo "machine: $(uname -sm)   compiler: $("$C" --version)"
JCMP_LIB= "$C" jcmp/jcmp.jex -j 4 -o "$O/stage1" || { echo "stage 1 FAILED"; exit 1; }
chmod +x "$O/stage1"
JCMP_LIB="$PWD/Library" "$O/stage1" jcmp/jcmp.jex -j 4 -o "$O/stage2" || { echo "stage 2 FAILED"; exit 1; }
if cmp -s "$O/stage1" "$O/stage2"; then
    echo "BOOTSTRAP OK: stage 1 and stage 2 are the same $(wc -c < "$O/stage2") bytes"
    if cmp -s "$O/stage2" "$C"; then echo "and the same as $C (this compiler is what its sources build)"; else echo "(not the same as $C: normal when the sources are newer than that compiler)"; fi
else
    echo "BOOTSTRAP FAILED: stage 1 and stage 2 differ"; exit 1
fi
