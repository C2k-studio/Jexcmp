#!/data/data/com.termux/files/usr/bin/bash
# ship_when_ready.sh NEW_VERSION "title" -- private: releases the language when it is safe, without anybody watching:
#  1. waits until no other batch of tools runs (a batch uses bin/jcmp and the CPU),
#  2. checks that dev is clean and that CHANGELOG.md / docs/RELEASE_NOTES.md have the section of NEW_VERSION,
#  3. bootstrap must print BOOTSTRAP OK,
#  4. the whole suite with the new compiler must be all PASS (no stamp shortcut: RELEASE_TRUST_SUITE is not set),
#  5. then ship.sh (bump, package, publish main, tag, push, GitHub release).
# Any failed step stops it and the reason is the last line of build/ship_when_ready.log. Run: nohup ./ship_when_ready.sh 1.2.49.16 "title" &
set -u
cd "$(dirname "$0")"
LOG=build/ship_when_ready.log; mkdir -p build; : > $LOG
say() { echo "$(date +%H:%M) $*" >> $LOG; }
NEW="${1:?version}"; TITLE="${2:-Release $1}"
while pgrep -f batch_release.sh > /dev/null; do say "waiting: a batch of tools is running"; sleep 60; done
[ -z "$(git status --porcelain)" ] || { say "STOP: dev is not clean (commit first)"; exit 1; }
grep -q "^## $NEW" CHANGELOG.md || { say "STOP: CHANGELOG.md has no section '## $NEW'"; exit 1; }
head -5 docs/RELEASE_NOTES.md | grep -q "$NEW" || { say "STOP: docs/RELEASE_NOTES.md has no line for $NEW"; exit 1; }
export J2K_PATH=${J2K_PATH:-$HOME/Jcmp-libs/libs}
say "bootstrap"; ./bootstrap.sh > build/swr_boot.log 2>&1 || { say "STOP: bootstrap failed (build/swr_boot.log)"; exit 1; }
grep -q "BOOTSTRAP OK" build/swr_boot.log || { say "STOP: no BOOTSTRAP OK"; exit 1; }
say "suite"; JCMP=_test_out/boot/jcmp3 ./run_all_tests.sh > build/swr_suite.log 2>&1
if grep -qiE "^FAIL|[1-9][0-9]* failed" build/swr_suite.log; then say "STOP: the suite has failures (build/swr_suite.log): $(grep -iE '^FAIL' build/swr_suite.log | head -3 | tr '\n' ' ')"; exit 1; fi
say "ship"; ./ship.sh "$NEW" "$TITLE" > build/swr_ship.log 2>&1 && say "DONE: v$NEW released" || { say "STOP: ship.sh failed (build/swr_ship.log)"; exit 1; }
