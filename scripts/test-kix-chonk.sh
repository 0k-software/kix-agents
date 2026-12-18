#!/usr/bin/env bash
# Tests for claude-code/bin/kix-chonk (kxa-jhey): the kix-chonk:// URI it
# writes, what `open` accepts and runs, `ready`, and — on macOS — the handler
# app `install` builds. chonk-cli is a stub that logs its arguments; the app
# goes to a temp dir and is never registered with Launch Services.
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_COMMON_DIR \
  GIT_PREFIX GIT_ALTERNATE_OBJECT_DIRECTORIES

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$ROOT/claude-code/bin/kix-chonk"
failures=0

check() {
  local what=$1 got=$2 want=$3
  if [ "$got" = "$want" ]; then
    echo "  ok: $what"
  else
    echo "  FAIL: $what — got [$got], want [$want]"
    failures=$((failures + 1))
  fi
}

work=$(mktemp -d)
work=$(cd "$work" && pwd -P)
trap 'rm -rf "$work"' EXIT
export KIX_CHONK_CLI="$work/chonk-cli" KIX_CHONK_APP="$work/Kix Chonk.app" KIX_CHONK_NO_REGISTER=1
export KIX_CHONK_ROOTS="$work" XDG_CONFIG_HOME="$work/xdg"
printf '#!/bin/sh\necho "$@" >>"%s/cli.log"\n' "$work" >"$KIX_CHONK_CLI" && chmod +x "$KIX_CHONK_CLI"
repo="$work/my repo & 'q'"
git -c init.defaultBranch=main init -q "$repo"

echo "uri: every byte escaped"
uri=$("$BIN" uri "$repo")
check "scheme and query" "${uri%%=*}=" "kix-chonk://review?path="
check "only %XX pairs" "$(printf '%s' "${uri#*=}" | tr -d '%0-9A-F')" ""
check "uri without a path fails" "$("$BIN" uri >/dev/null 2>&1; echo $?)" "1"

echo "open: runs chonk-cli review on the work tree"
"$BIN" open "$uri"
check "exit 0" "$?" "0"
check "chonk-cli args" "$(cat "$work/cli.log")" "review $repo"

echo "open: refuses anything else"
: >"$work/cli.log"
mkdir -p "$repo/sub" "$work/plain"
for bad in "https://x.test/?path=$(printf '%s' "${uri#*=}")" \
  "kix-chonk://review?path=/etc" \
  "kix-chonk://review?path=%2" \
  "$("$BIN" uri "$work/missing")" \
  "$("$BIN" uri "$work/plain")" \
  "$("$BIN" uri "$repo/sub")"; do
  "$BIN" open "$bad" 2>/dev/null
  check "refused: $bad" "$?" "1"
done
check "chonk-cli never ran" "$(wc -c <"$work/cli.log" | tr -d ' ')" "0"

echo "open: outside the trusted roots, only with --confirmed"
mkdir -p "$work/elsewhere" && other="$work/elsewhere/repo"
git -c init.defaultBranch=main init -q "$other"
: >"$work/cli.log"
err=$(KIX_CHONK_ROOTS="$work/elsewhere/none:$repo" "$BIN" open "$("$BIN" uri "$other")" 2>&1 >/dev/null)
check "outside: exit 3" "$(KIX_CHONK_ROOTS="$repo" "$BIN" open "$("$BIN" uri "$other")" 2>/dev/null; echo $?)" "3"
check "outside: path on stderr" "$err" "$other"
check "outside: chonk-cli didn't run" "$(wc -c <"$work/cli.log" | tr -d ' ')" "0"
KIX_CHONK_ROOTS="$repo" "$BIN" open --confirmed "$("$BIN" uri "$other")"
check "--confirmed: runs" "$?/$(cat "$work/cli.log")" "0/review $other"
: >"$work/cli.log"
KIX_CHONK_ROOTS="$work/nope:$work/elsewhere" "$BIN" open "$("$BIN" uri "$other")"
check "second root: runs" "$?/$(cat "$work/cli.log")" "0/review $other"
: >"$work/cli.log"
KIX_CHONK_ROOTS="$work/else" "$BIN" open "$("$BIN" uri "$other")" 2>/dev/null
check "a prefix that isn't a folder of it: asks" "$?" "3"
mkdir -p "$work/xdg/kix" && printf 'KIX_CHONK_ROOTS=%s' "$work/elsewhere" >"$work/xdg/kix/config"
env -u KIX_CHONK_ROOTS "$BIN" open "$("$BIN" uri "$other")"
check "roots from kix's config" "$?/$(cat "$work/cli.log")" "0/review $other"
: >"$work/cli.log"
rm -f "$work/xdg/kix/config"
env -u KIX_CHONK_ROOTS HOME="$work/home" "$BIN" open "$("$BIN" uri "$other")" 2>/dev/null
check "default root ~/Developer: asks" "$?" "3"
mkdir -p "$work/home" && ln -s "$work/elsewhere" "$work/home/Developer"
env -u KIX_CHONK_ROOTS HOME="$work/home" "$BIN" open "$("$BIN" uri "$other")"
check "default root through a symlink: runs" "$?/$(cat "$work/cli.log")" "0/review $other"

echo "ready: chonk-cli and the app"
check "no app" "$("$BIN" ready; echo $?)" "1"
mkdir -p "$KIX_CHONK_APP/Contents/Resources" && : >"$KIX_CHONK_APP/Contents/Resources/kix-chonk"
check "app and cli" "$("$BIN" ready; echo $?)" "0"
KIX_CHONK_CLI="$work/none" "$BIN" ready
check "no cli" "$?" "1"
rm -rf "$KIX_CHONK_APP"

echo "install/uninstall: only an .app bundle is ever removed"
mkdir -p "$work/keep" && : >"$work/keep/precious"
for bad in "$work/keep" "$work/keep/" "$work/keep/.app"; do
  KIX_CHONK_APP="$bad" "$BIN" uninstall 2>/dev/null
  check "uninstall refused: ${bad#"$work"/}" "$?" "1"
  KIX_CHONK_APP="$bad" "$BIN" install 2>/dev/null
  check "install refused: ${bad#"$work"/}" "$?" "1"
done
check "nothing removed" "$([ -f "$work/keep/precious" ] && echo kept)" "kept"

echo "install: the handler app (macOS only)"
if command -v osacompile >/dev/null 2>&1; then
  "$BIN" install >/dev/null
  check "exit 0" "$?" "0"
  plist="$KIX_CHONK_APP/Contents/Info.plist"
  check "scheme" "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleURLTypes:0:CFBundleURLSchemes:0' "$plist")" "kix-chonk"
  check "no Dock icon" "$(/usr/libexec/PlistBuddy -c 'Print :LSUIElement' "$plist")" "true"
  check "its own copy of the script" "$(cmp -s "$BIN" "$KIX_CHONK_APP/Contents/Resources/kix-chonk" && echo same)" "same"
  check "signature valid" "$(codesign --verify "$KIX_CHONK_APP" 2>&1 && echo valid)" "valid"
  check "ready after install" "$("$BIN" ready; echo $?)" "0"
  : >"$work/cli.log"
  "$KIX_CHONK_APP/Contents/Resources/kix-chonk" open "$uri"
  check "the app's copy opens too" "$(cat "$work/cli.log")" "review $repo"
  "$BIN" uninstall >/dev/null
  check "uninstall removes it" "$([ -e "$KIX_CHONK_APP" ] && echo yes || echo no)" "no"
else
  echo "  skip: install (no osacompile)"
fi

if [ "$failures" -gt 0 ]; then
  echo "$failures failure(s)"
  exit 1
fi
echo "all passed"
