#!/usr/bin/env bash
# Tests for `preflight-checks` (kxa-cx0).
#
# Every case clones a throwaway bare origin under a temp dir, so nothing here
# reads or writes a real repo.
set -uo pipefail

# Run from the pre-commit hook, git exports GIT_DIR, GIT_INDEX_FILE and friends
# for the real repo, and every git call below would hit it instead of the
# throwaway repos (kxa-6df: it re-inited kix-agents as bare). Drop them.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_COMMON_DIR \
  GIT_PREFIX GIT_ALTERNATE_OBJECT_DIRECTORIES

# The real Chonk would add its review of the throwaway repos: keep it out.
export KIX_CHONK_CLI=/nonexistent/chonk KIX_CHONK_DB=/nonexistent/chonk.db

BIN=${PREFLIGHT_CHECKS_BIN:-"$(cd "$(dirname "$0")/.." && pwd)/claude-code/bin/preflight-checks"}
failures=0

git_q() { git -c user.name=t -c user.email=t@t "$@" >/dev/null 2>&1; }

# $work/origin.git (bare, branch main, one commit) cloned to $work/repo; cds
# into the clone.
setup() {
  work=$(mktemp -d)
  # Never read the real ~/.claude, whatever session runs this suite.
  export CLAUDE_CONFIG_DIR="$work/claude-config"
  export CLAUDE_CODE_SESSION_ID=s1
  git_q init -q --bare -b main "$work/origin.git"
  git_q clone -q "$work/origin.git" "$work/seed"
  git_q -C "$work/seed" commit -q --allow-empty -m init
  git_q -C "$work/seed" push -q origin HEAD:main
  git_q clone -q "$work/origin.git" "$work/repo"
  cd "$work/repo" || exit 1
}

teardown() {
  cd / || exit 1
  rm -rf "$work"
}

# A commit on origin/main the clone has not got yet.
advance_origin() {
  git_q -C "$work/seed" commit -q --allow-empty -m "upstream $1"
  git_q -C "$work/seed" push -q origin HEAD:main
}

commit() {
  git_q add -A
  git_q commit -q --allow-empty -m "$1"
}

run() { out=$("$BIN" --format tsv --no-fetch --session s1); }

# The status and detail columns of one line of $out.
field() { printf '%s\n' "$out" | awk -F'\t' -v n="$1" -v c="$2" '$1 == n { print $c }'; }
status() { field "$1" 2; }
detail() { field "$1" 3; }

check() {
  local what=$1 got=$2 want=$3
  if [ "$got" = "$want" ]; then
    echo "  ok: $what"
  else
    echo "  FAIL: $what — got [$got], want [$want]"
    failures=$((failures + 1))
  fi
}

echo "fresh clone: every checkpoint passes"
setup
run
check "exit status" "$?" "0"
check "default" "$(detail default)" "origin/main"
check "from" "$(detail from)" "-"
check "shortstat" "$(detail shortstat)" "no changes"
check "markdown" "$(detail markdown)" ""
check "fetch" "$(detail fetch)" "skipped"
for c in uncommitted-changes unlanded-commits behind-default-branch findings-leftovers; do
  check "$c" "$(status "$c")" "pass"
done
check "findings-leftovers detail" "$(detail findings-leftovers)" "none open"
check "open-checkboxes" "$(status open-checkboxes)" "skip"
check "unreviewed-bead-changes" "$(status unreviewed-bead-changes)" "skip"
check "chonk-review" "$(status chonk-review)" "skip"
check "line count" "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" "18"
teardown

echo "dirty tree"
setup
echo x >a.txt
run
check "uncommitted-changes" "$(status uncommitted-changes)" "finding"
check "uncommitted-changes detail" "$(detail uncommitted-changes)" "1 uncommitted path(s)"
teardown

echo "unlanded commits, still on origin/main"
setup
echo x >a.txt && commit one
echo y >b.txt && commit two
run
check "unlanded-commits" "$(status unlanded-commits)" "finding"
check "unlanded-commits detail" "$(detail unlanded-commits)" "2 commit(s) not on origin/main"
check "behind-default-branch" "$(status behind-default-branch)" "pass"
check "shortstat" "$(detail shortstat)" "2 files changed, 2 insertions(+)"
teardown

echo "origin/main moved: rebase needed"
setup
echo x >a.txt && commit one
advance_origin 1
advance_origin 2
git_q fetch -q origin
run
check "behind-default-branch" "$(status behind-default-branch)" "finding"
check "behind-default-branch detail" "$(detail behind-default-branch)" "origin/main has 2 commit(s) not in HEAD"
check "shortstat ignores upstream" "$(detail shortstat)" "1 file changed, 1 insertion(+)"
teardown

echo "open-checkboxes items in touched Markdown"
setup
printf '# Plan\n\n- [x] done\n- [ ] later\n  - [ ] nested\n' >plan.md
commit plan
printf -- '- [ ] draft\n' >draft.md
run
check "markdown" "$(detail markdown)" "draft.md, plan.md"
check "open-checkboxes" "$(status open-checkboxes)" "never"
check "items" "$(detail open-checkboxes)" "no marker — draft.md:1, plan.md:4, plan.md:5"
teardown

echo "non-ASCII Markdown paths are read, not skipped"
setup
mkdir -p Notas
printf -- '- [ ] pendente\n' >"Notas/Ação.md"
commit nota
printf -- '- [ ] rascunho\n' >"Rascunho é.md"
run
check "markdown" "$(detail markdown)" "Notas/Ação.md, Rascunho é.md"
check "items" "$(detail open-checkboxes)" "no marker — Notas/Ação.md:1, Rascunho é.md:1"
teardown

echo "items inside fenced code blocks are examples, not work"
setup
# Literal backticks, not command substitution.
# shellcheck disable=SC2016
printf '# Skill\n\n```markdown\n- [ ] template\n```\n\n  ~~~\n  - [ ] indented\n  ~~~\n\n- [ ] real\n' >skill.md
run
check "items" "$(detail open-checkboxes)" "no marker — skill.md:11"
teardown

echo "a fence closes only on its own kind and length"
setup
# Literal backticks, not command substitution.
# shellcheck disable=SC2016
printf '```\n~~~\n- [ ] a\n```\n- [ ] b\n````md\n```\n- [ ] c\n```\n````\n- [ ] d\n' >mixed.md
run
check "items" "$(detail open-checkboxes)" "no marker — mixed.md:5, mixed.md:11"
teardown

echo "untouched Markdown is not listed"
setup
printf -- '- [ ] old\n' >old.md
commit old
git_q push -q origin HEAD:main
git_q fetch -q origin
echo x >a.txt && commit code
run
check "markdown" "$(detail markdown)" ""
check "open-checkboxes" "$(status open-checkboxes)" "skip"
teardown

echo "no origin"
setup
git_q remote remove origin
run
check "exit status" "$?" "0"
check "default" "$(detail default)" "-"
check "unlanded-commits" "$(status unlanded-commits)" "skip"
check "behind-default-branch" "$(status behind-default-branch)" "skip"
check "fetch" "$("$BIN" --format tsv --session s1 | awk -F'\t' '$1 == "fetch" { print $3 }')" "skipped"
teardown

echo "fetch never touches refs/notes/checks"
setup
git_q -C "$work/seed" notes --ref=checks add -m "checked s1" HEAD
git_q -C "$work/seed" push -q origin refs/notes/checks
out=$(KIX_FETCH_TTL=0 "$BIN" --format tsv --session s1)
check "no notes ref" "$(git show-ref refs/notes/checks | wc -l | tr -d ' ')" "0"
teardown

echo "cached fetch"
setup
advance_origin 1
out=$(KIX_FETCH_TTL=0 "$BIN" --format tsv --session s1)
check "stale cache fetches" "$(detail fetch)" "fetched"
check "fetched commit seen" "$(status behind-default-branch)" "finding"
out=$(KIX_FETCH_TTL=60 "$BIN" --format tsv --session s1)
check "fresh cache skips" "$(detail fetch)" "fresh"
teardown

echo "an ssh origin never prompts: the fetch fails instead"
setup
git remote set-url origin "ssh://nobody@127.0.0.1:1/x.git"
# A fake ssh that records its arguments and fails like an unreachable host.
cat >"$work/ssh" <<'SH'
#!/bin/sh
echo "$@" >"$(dirname "$0")/ssh-args"
exit 255
SH
chmod +x "$work/ssh"
out=$(GIT_SSH_COMMAND="$work/ssh" KIX_FETCH_TTL=0 "$BIN" --format tsv --session s1 </dev/null)
check "fetch" "$(detail fetch)" "failed"
check "BatchMode passed" "$(grep -c 'BatchMode=yes' "$work/ssh-args")" "1"
rm -f "$work/ssh-args"
git config core.sshCommand "$work/ssh -i custom-key"
out=$(env -u GIT_SSH_COMMAND KIX_FETCH_TTL=0 "$BIN" --format tsv --session s1 </dev/null)
check "core.sshCommand kept" "$(grep -c -- '-i custom-key -o BatchMode=yes' "$work/ssh-args")" "1"
teardown

echo "--format pretty is an aligned Markdown table"
setup
printf -- '- [ ] a\n' >todo.md
out=$("$BIN" --format pretty --no-fetch --session s1)
check "header" "$(printf '%s\n' "$out" | sed -n 1p | tr -s ' ')" "| name | status | detail |"
check "rule" "$(printf '%s\n' "$out" | sed -n 2p | tr -d ' |-')" ""
check "rows" "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" "20"
check "every line one width" "$(printf '%s\n' "$out" | awk '{ print length }' | sort -u | wc -l | tr -d ' ')" "1"
check "row" "$(printf '%s\n' "$out" | grep '^| default ' | tr -s ' ')" "| default | fact | origin/main |"
check "finding row" "$(printf '%s\n' "$out" | grep '^| open-checkboxes ' | tr -s ' ')" "| open-checkboxes | never | no marker — todo.md:1 |"
check "pretty is the default" "$("$BIN" --no-fetch --session s1)" "$out"
check "--format=pretty" "$("$BIN" --format=pretty --no-fetch --session s1)" "$out"
check "tsv has no header" "$("$BIN" --format tsv --no-fetch | grep -c '^name')" "0"
check "--format=tsv" "$("$BIN" --format=tsv --no-fetch --session s1)" "$("$BIN" --format tsv --no-fetch --session s1)"
"$BIN" --format json --no-fetch >/dev/null 2>&1
check "unknown format exits 1" "$?" "1"
check "unknown format prints nothing" "$("$BIN" --format json --no-fetch 2>/dev/null)" ""
teardown

echo "outside a git repo"
work=$(mktemp -d)
cd "$work" || exit 1
"$BIN" --no-fetch >/dev/null 2>&1
check "exit status" "$?" "1"
teardown

if [ "$failures" -gt 0 ]; then
  echo "$failures failure(s)"
  exit 1
fi
echo "all passed"
