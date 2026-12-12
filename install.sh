#!/bin/sh
# install.sh -- download the Jex compiler (the program jexcmp) from the latest GitHub release, check it and put it in a folder.
#
#   curl -fsSL https://raw.githubusercontent.com/C2k-studio/Jexcmp/main/install.sh | sh
#   wget -qO- https://raw.githubusercontent.com/C2k-studio/Jexcmp/main/install.sh | sh
#   jurl -fsSL https://raw.githubusercontent.com/C2k-studio/Jexcmp/main/install.sh | sh      (exshell)
#
# Options (after `sh -s --` when the script comes through a pipe):
#   --dir DIR          the folder for the program (default: $PREFIX/bin on Termux, else ~/.local/bin).
#                      Example: ... | sh -s -- --dir ../bin
#   --version X.Y.Z    a specific release (default: the latest)
#   --with-assembler   also install j2k_asm, the stand-alone assembler
#   --libdir DIR       the folder for the library files (implies --with-lib; default ../Library/jexcmp next to the program)
#   --with-lib         also install the library as files (../Library/jexcmp next to the program); the compiler has it inside anyway
# Environment: JCMP_VERSION (same as --version), JCMP_BASE=URL to download from another place (a mirror,
# or file:///folder for a local copy).
set -eu
REPO="C2k-studio/Jexcmp"
BINDIR=""
VERSION="${JCMP_VERSION:-}"
WITH_ASM=0
WITH_LIB=1       # the library is installed with the compiler: they are a pair (0.9.181)
LIBDIR=""
usage() { sed -n '2,13p' "$0" 2>/dev/null | sed 's/^# \{0,1\}//' || true; }
while [ $# -gt 0 ]; do
    case "$1" in
        --dir) [ $# -ge 2 ] || { echo "install: --dir needs a folder"; exit 1; }; BINDIR="$2"; shift 2 ;;
        --version) [ $# -ge 2 ] || { echo "install: --version needs a number"; exit 1; }; VERSION="$2"; shift 2 ;;
        --with-assembler) WITH_ASM=1; shift ;;
        --with-lib) WITH_LIB=1; shift ;;
        --libdir) [ $# -ge 2 ] || { echo "install: --libdir needs a folder"; exit 1; }; LIBDIR="$2"; WITH_LIB=1; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "install: unknown option '$1' (try --help)"; exit 1 ;;
    esac
done
# exshell: the folder of the commands belongs to the system there (a plain cp or mv into it asks for root): ex is the one that writes in it
if [ -n "${EXSHELL:-}" ] && [ -z "$BINDIR" ] && command -v ex >/dev/null 2>&1; then
    echo "install: this is exshell: ex installs the compiler ( ex install jexcmp )"
    [ -z "$VERSION" ] || echo "install: ex takes the newest version (--version is ignored here)"
    exec ex install -y jexcmp
fi
# the file of the release for this machine: the ARM64 compiler is called jcmp (as always), the x86-64 compiler jcmp-linux-x86_64
case "$(uname -s)-$(uname -m)" in
    Linux-aarch64|Linux-arm64) ASSET="jcmp"; OLDASSET="jcmp-linux-arm64" ;;
    Linux-x86_64|Linux-amd64) ASSET="jcmp-linux-x86_64"; OLDASSET="" ;;
    *) echo "install: Jexcmp runs on Linux ARM64 and Linux x86-64 (this machine is $(uname -s) $(uname -m)); ask at https://github.com/C2k-studio/Jexcmp/issues"; exit 1 ;;
esac
fetch() {   # fetch URL FILE
    if command -v curl >/dev/null 2>&1; then curl -fsSL -o "$2" "$1"
    elif command -v wget >/dev/null 2>&1; then wget -q -O "$2" "$1"
    elif command -v jurl >/dev/null 2>&1; then jurl -fsSL -o "$2" "$1"     # exshell
    else echo "install: curl, wget or jurl is needed (in exshell:  ex install jexcmp)"; exit 1; fi
}
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
if [ -z "${JCMP_BASE:-}" ] && [ -z "$VERSION" ]; then
    # find the number of the latest release first, so that all files come from the same release
    if fetch "https://api.github.com/repos/$REPO/releases/latest" "$TMP/latest.json" 2>/dev/null; then
        VERSION="$(sed -n 's/.*"tag_name": *"v\{0,1\}\([^"]*\)".*/\1/p' "$TMP/latest.json" | head -1)"
    fi
fi
if [ -n "${JCMP_BASE:-}" ]; then
    BASE="$JCMP_BASE"
elif [ -n "$VERSION" ]; then
    BASE="https://github.com/$REPO/releases/download/v$VERSION"
else
    BASE="https://github.com/$REPO/releases/latest/download"
fi
if [ -z "$BINDIR" ]; then
    if [ -n "${PREFIX:-}" ]; then BINDIR="$PREFIX/bin"; else BINDIR="$HOME/.local/bin"; fi
fi
mkdir -p "$BINDIR"
BINDIR="$(cd "$BINDIR" && pwd)"
echo "downloading from $BASE ..."
fetch "$BASE/SHA256SUMS" "$TMP/SHA256SUMS"
install_one() {   # install_one NAME OLD-NAME [INSTALLED-AS] : releases before 0.2.2 called the files NAME-linux-arm64
    GOT="$1"
    AS="${3:-$1}"
    if ! fetch "$BASE/$1" "$TMP/$1" 2>/dev/null; then
        [ -n "$2" ] || { echo "install: $BASE/$1 is not there (is there a release for this machine?)"; exit 1; }
        GOT="$2"
        fetch "$BASE/$2" "$TMP/$2"
    fi
    WANT="$(grep " $GOT\$" "$TMP/SHA256SUMS" | cut -d' ' -f1)"
    HAVE="$(sha256sum "$TMP/$GOT" | cut -d' ' -f1)"
    [ -n "$WANT" ] && [ "$WANT" = "$HAVE" ] || { echo "install: the checksum of $GOT does not match, nothing installed"; exit 1; }
    cp "$TMP/$GOT" "$BINDIR/.$AS.new"
    chmod +x "$BINDIR/.$AS.new"
    mv -f "$BINDIR/.$AS.new" "$BINDIR/$AS"    # a rename also works while the old program is running (jexcmp -update)
}
install_one "$ASSET" "$OLDASSET" jexcmp                   # the file of the release is called jcmp (jcmp-linux-x86_64); the program is jexcmp
# an install of the old name: the old program becomes a link, so that nothing runs an old compiler by accident
if [ -e "$BINDIR/jcmp" ] || [ -L "$BINDIR/jcmp" ]; then rm -f "$BINDIR/jcmp" && ln -s jexcmp "$BINDIR/jcmp"; echo "the old name jcmp in $BINDIR now runs jexcmp (delete the link when nothing uses it)"; fi
[ "$WITH_ASM" = 1 ] && { [ "$(uname -m)" = "x86_64" ] && { echo "install: the assembler j2k_asm is for ARM64 only; it is not needed on x86-64"; exit 1; }; install_one j2k_asm j2k_asm-linux-arm64; }
if [ "$WITH_LIB" = 1 ]; then
    fetch "$BASE/jcmp-library.tar.gz" "$TMP/jcmp-library.tar.gz"
    WANT="$(grep " jcmp-library.tar.gz\$" "$TMP/SHA256SUMS" | cut -d' ' -f1)"
    HAVE="$(sha256sum "$TMP/jcmp-library.tar.gz" | cut -d' ' -f1)"
    [ -n "$WANT" ] && [ "$WANT" = "$HAVE" ] || { echo "install: the checksum of jcmp-library.tar.gz does not match, the library was not installed"; exit 1; }
    [ -n "$LIBDIR" ] || LIBDIR="$BINDIR/../Library/jexcmp"
    mkdir -p "$LIBDIR"
    tar -xzf "$TMP/jcmp-library.tar.gz" -C "$TMP"
    cp "$TMP"/Library/* "$LIBDIR/"
    echo "installed: $(cd "$LIBDIR" && pwd)  (the library of jexcmp $(cat "$LIBDIR/VERSION"))"
fi
echo "installed: $BINDIR/jexcmp  ($("$BINDIR/jexcmp" --version))"
[ "$WITH_ASM" = 1 ] && echo "installed: $BINDIR/j2k_asm"
case ":$PATH:" in *":$BINDIR:"*) ;; *) echo "add the folder to your PATH:  export PATH=\"$BINDIR:\$PATH\"" ;; esac
