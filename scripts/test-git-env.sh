#!/usr/bin/env bash
# Runs every other scripts/test-*.sh the way the pre-commit hook does: with
# GIT_DIR, GIT_WORK_TREE and GIT_INDEX_FILE exported for a repo — here a
# sentinel repo instead of the real one. A suite that forgets to unset them
# sends its throwaway `git init/config/add` into that repo (kxa-6df: it re-inited
# kix-agents as bare with a fake user), so the sentinel must come out byte for
# byte as it went in, and each suite must still pass.
#
# Run: bash scripts/test-git-env.sh [suite...]   (or: make test)
# With no arguments it runs every scripts/test-*.sh except itself.
set -uo pipefail

# This script is itself run from the hook with those variables set for the real
# repo; building the sentinel under them re-inits the real repo. Drop them first.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_COMMON_DIR \
  GIT_PREFIX GIT_ALTERNATE_OBJECT_DIRECTORIES

cd "$(dirname "$0")/.."
self=scripts/test-git-env.sh

if [ $# -gt 0 ]; then
  suites=("$@")
else
  suites=()
  for s in scripts/test-*.sh; do
    [ "$s" = "$self" ] || suites+=("$s")
  done
fi

tmproot=$(mktemp -d)
trap 'rm -rf "$tmproot"' EXIT

# Every suite gets its own sentinel and runs at once with the others; the
# sentinels keep one suite's stray write from showing up as another's.
# No sentinel means empty snapshots that always match: fail instead.
make_sentinel() {
  git init -q -b main "$1" &&
    git -C "$1" config user.email sentinel@example.invalid &&
    git -C "$1" config user.name sentinel &&
    echo sentinel >"$1/file" &&
    git -C "$1" add file &&
    git -C "$1" -c commit.gpgsign=false commit -q -m sentinel
}

# Every file in a repo and its .git, with its content hash.
snapshot() { (cd "$1" && find . -type f -exec shasum {} + | sort -k2); }

for i in "${!suites[@]}"; do
  sentinel="$tmproot/$i/sentinel"
  make_sentinel "$sentinel" || {
    echo "FAIL: could not build the sentinel repo"
    exit 1
  }
  snapshot "$sentinel" >"$tmproot/$i/before"
done

run_suite() {
  local i=$1 s=${suites[$1]} sentinel="$tmproot/$1/sentinel" sh
  case $(head -n1 "$s") in *bash*) sh=bash ;; *) sh=sh ;; esac
  (
    GIT_DIR="$sentinel/.git" GIT_WORK_TREE="$sentinel" \
      GIT_INDEX_FILE="$sentinel/.git/index" "$sh" "$s" </dev/null
    echo $? >"$tmproot/$i/rc"
  ) >"$tmproot/$i/out" 2>&1
}

# A suite that times something runs alone, after the others: sharing the CPU
# with them stretches what it measures past its bounds.
timed() { case $1 in */test-rebase-timing.sh) return 0 ;; *) return 1 ;; esac; }

for i in "${!suites[@]}"; do
  if ! timed "${suites[$i]}"; then run_suite "$i" & fi
done
wait
for i in "${!suites[@]}"; do
  if timed "${suites[$i]}"; then run_suite "$i"; fi
done

# Reported in suite order, each suite's output in one piece.
failures=0
for i in "${!suites[@]}"; do
  s=${suites[$i]}
  sentinel="$tmproot/$i/sentinel"
  echo "== $s (GIT_DIR=sentinel)"
  cat "$tmproot/$i/out"
  if [ "$(cat "$tmproot/$i/rc" 2>/dev/null)" = 0 ]; then
    echo "  ok: $s passes"
  else
    echo "  FAIL: $s fails"
    failures=$((failures + 1))
  fi
  if snapshot "$sentinel" | cmp -s - "$tmproot/$i/before"; then
    echo "  ok: $s leaves the sentinel repo untouched"
  else
    echo "  FAIL: $s wrote to the repo in GIT_DIR:"
    diff "$tmproot/$i/before" <(snapshot "$sentinel") | sed 's/^/    /'
    failures=$((failures + 1))
  fi
done

if [ "$failures" -eq 0 ]; then
  echo "all passed"
else
  echo "$failures check(s) failed"
fi
exit $((failures > 0))
