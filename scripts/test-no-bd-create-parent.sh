#!/usr/bin/env bash
# Tests for the no-bd-create-parent PreToolUse hook (kxa-13c): it denies a
# `bd create` with --parent anywhere in a Bash command, and stays silent on
# everything else.
set -uo pipefail

HOOK=${HOOK:-"$(cd "$(dirname "$0")/.." && pwd)/claude-code/hooks/no-bd-create-parent.sh"}
failures=0

run() {
  jq -n --arg c "$1" '{hook_event_name:"PreToolUse",tool_name:"Bash",tool_input:{command:$c}}' |
    bash "$HOOK"
}

blocks() {
  local out rc
  out=$(run "$1")
  rc=$?
  if [ "$rc" = 0 ] &&
    [ "$(jq -r .hookSpecificOutput.permissionDecision <<<"$out" 2>/dev/null)" = "deny" ] &&
    jq -r .hookSpecificOutput.permissionDecisionReason <<<"$out" | grep -q 'bd dep add .* -t parent-child'; then
    echo "  ok: blocks: $1"
  else
    echo "  FAIL: should block: $1 — got rc=$rc [$out]"
    failures=$((failures + 1))
  fi
}

allows() {
  local out rc
  out=$(run "$1")
  rc=$?
  if [ "$rc" = 0 ] && [ -z "$out" ]; then
    echo "  ok: allows: $1"
  else
    echo "  FAIL: should allow: $1 — got rc=$rc [$out]"
    failures=$((failures + 1))
  fi
}

echo "blocks bd create with --parent"
blocks 'bd create --title=x --parent kxa-1'
blocks 'bd create --title=x --parent=kxa-1'
blocks 'bd new --title=x --parent=kxa-1'
blocks 'bd --db /tmp/x create --title=x --parent=kxa-1'
blocks '/usr/local/bin/bd create --parent=kxa-1 --title=x'
blocks 'cd repo && bd create --title=x --parent=kxa-1'
blocks 'bd show kxa-1; bd create --title=x --parent=kxa-1'
blocks 'bd show kxa-1 || bd create --title=x --parent kxa-1 | cat'
blocks 't=$(bd create --type=task --silent --title="x" --parent=kxa-1) && echo "$t"'
blocks 'echo "$(bd create --title=x --parent=kxa-1)"'
blocks 'echo `bd create --title=x --parent=kxa-1`'
blocks 'FOO=1 bd create --title=x \
  --parent=kxa-1'
blocks 'echo start
bd create --title=x --parent=kxa-1'
blocks 'bd create --title="a; b" --description="see --parent docs" --parent=kxa-1'
blocks 'bd create --title=issue#1 --parent=kxa-1'
blocks 'bd create --title="fix #12" --parent=kxa-1'
blocks 'bd --db /x --actor y create --parent=k'
blocks 'bd create --title=x # note
bd create --title=y --parent=kxa-1'

echo "allows everything else"
allows 'bd create --title=x'
allows 'bd create --id kxa-abc --title=x && bd dep add kxa-abc kxa-1 -t parent-child'
allows 'bd update kxa-1 --parent=kxa-2'
allows 'bd update kxa-1 --parent=""'
allows 'bd list --parent kxa-1'
allows 'bd children kxa-1 && bd list --parent=kxa-1 --all'
allows 'bd create --title="x" --description="never use --parent here"'
allows "bd create --title='do not pass --parent=kxa-1'"
allows 'bd create --title=x # --parent=kxa-1'
allows '# bd create --title=x --parent=kxa-1'
allows 'bd update kxa-1 --title new --parent=kxa-2'
allows 'bd --db /x update kxa-1 --parent=kxa-2'
allows 'bd create --title=x
bd update kxa-1 --parent=kxa-2'
allows 'bd create --title=x --parent='
allows 'git commit -m "bd create --parent=kxa-1 is blocked now"'
allows 'grep -rn -- "--parent" claude-code/skills'
allows 'echo "unbalanced'
allows ''

echo "silent on bad input"
out=$(printf 'not json' | bash "$HOOK")
if [ $? = 0 ] && [ -z "$out" ]; then echo "  ok: bad json"; else
  echo "  FAIL: bad json — [$out]"
  failures=$((failures + 1))
fi

if [ "$failures" -eq 0 ]; then
  echo "all passed"
else
  echo "$failures check(s) failed"
fi
exit $((failures > 0))
