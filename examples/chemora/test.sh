#!/bin/sh
# test.sh: the rule of every step: ONE small test on the phone and ONE on simucli.
#   phone:   test_ksh (the commands of the shell as a normal program) must print what expected_ksh.txt says
#   simucli: the kernel is booted on the machine virt with typed lines and must print what expected_boot.txt says
set -eu
cd "$(dirname "$0")"
sh build.sh >/dev/null
JCMP=${JCMP:-jexcmp}
SIMU=${SIMU:-simucli}
command -v "$SIMU" >/dev/null 2>&1 || SIMU=$(ls "$HOME"/simu*/_out/simucli 2>/dev/null | head -1)
[ -n "${SIMU:-}" ] || { echo "chemora test: no simucli (cnf install simucli)"; exit 2; }
_out/test_ksh > _out/got_ksh.txt
"$JCMP" test_kmem.jex -o _out/test_kmem && _out/test_kmem > _out/got_kmem.txt && tail -1 _out/got_kmem.txt | command grep -q "256 used, 0 free" || { echo "chemora test: kmem 10000 rounds failed"; exit 1; }
cmp -s _out/got_ksh.txt expected_ksh.txt || { echo "chemora test: the shell on the phone differs"; diff _out/got_ksh.txt expected_ksh.txt | head -5; exit 1; }
printf 'help\nver\necho hello chemora\nmem\npalloc\npalloc\npfree 0\nmem\nnope\nhalt\n' | timeout 60 "$SIMU" boot _out/kernel.elf > _out/got_boot.txt 2>&1 || true
cmp -s _out/got_boot.txt expected_boot.txt || { echo "chemora test: the kernel on simucli differs"; diff _out/got_boot.txt expected_boot.txt | head -5; exit 1; }
# 134.2: the same kernel with its main in the section .boot of kernel.layout boots and answers the same
sed 's/^int main() {/section(".boot") int main() {/' kernel.jex > _out/kernel_sec.jex
(cd _out && cp ../ksh.j ../kmem.j . 2>/dev/null; "$JCMP" kernel_sec.jex -layout ../kernel.layout -o kernel_sec.elf) || { echo "chemora test: the kernel with sections does not build"; exit 1; }
printf 'help\nver\necho hello chemora\nmem\npalloc\npalloc\npfree 0\nmem\nnope\nhalt\n' | timeout 60 "$SIMU" boot _out/kernel_sec.elf > _out/got_sec.txt 2>&1 || true
cmp -s _out/got_sec.txt expected_boot.txt || { echo "chemora test: the kernel with sections differs"; diff _out/got_sec.txt expected_boot.txt | head -5; exit 1; }
echo "chemora test: ok (phone: ksh; simucli: boot; simucli: boot with sections)"
