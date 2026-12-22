#!/usr/bin/env bash
# setup.sh — drop the Kix repo tooling into the current git repository.
#
# Installs (idempotently):
#   - Prettier config         .prettierrc.json, .prettierignore
#   - Prettier CI workflow     .github/workflows/check.yml (only if absent)
#   - Prettier Makefile        Makefile (only if absent — otherwise reports the
#                              targets it needs so a human can merge them)
#   - pre-commit hook          merged beads-sync + Prettier gate — in
#                              .beads/hooks/ + core.hooksPath if the repo has a
#                              beads tracker, else .git-hooks/ + copied into the
#                              repo's real hooks dir (the `make setup` way)
#   - Shared agent hooks       .kix/hooks/session-start.sh plus
#                              .kix/hooks/{install-dolt,install-bd,
#                              bootstrap-bd}.sh, Claude Code
#                              SessionStart / PreCompact entries in
#                              .claude/settings.json, and a Codex
#                              .codex/config.toml entry that reuses the same
#                              session-start.sh
#   - AGENTS.md alias          AGENTS.md → CLAUDE.md symlink (so the two don't
#                              drift); creates an empty CLAUDE.md if neither
#                              file exists yet
#
# It does NOT: run `bd init`, edit CLAUDE.md/AGENTS.md, commit, push, or open a
# PR. The /kix:setup skill drives those steps and handles merges this script
# can't do safely.
#
# Re-running is safe: existing non-managed files are kept; the shared hook
# scripts and Claude/Codex hook config entries are upserted.
#
# --update is the mode /kix:update runs on a repo that already has Kix: it
# refuses a repo without .kix/hooks/session-start.sh, runs the same steps, and
# skips the first-install-only one (step 8, the CLAUDE.md / AGENTS.md layout).
#
# Bundled assets are looked up next to this script (./assets); override with
# KIX_SETUP_ASSETS=/path/to/assets.
set -euo pipefail

note() { printf 'kix-setup: %s\n' "$*"; }
warn() { printf 'kix-setup: WARNING: %s\n' "$*" >&2; }
die()  { printf 'kix-setup: error: %s\n' "$*" >&2; exit 1; }

MODE=setup
case "${1:-}" in
  "") ;;
  --update) MODE=update ;;
  *) die "unknown argument: $1 (usage: setup.sh [--update])" ;;
esac
[ $# -le 1 ] || die "too many arguments (usage: setup.sh [--update])"

# --- banner ------------------------------------------------------------------
# Surface what this script does NOT do, so users running it directly know what
# /kix:setup adds on top. The skill sets KIX_SETUP_QUIET=1 to suppress.
if [ -z "${KIX_SETUP_QUIET:-}" ]; then
  if [ "$MODE" = update ]; then
    cat >&2 <<'BANNER'
kix-setup: running setup.sh --update directly — mechanical file ops only.
kix-setup: full workflow (branch + commit, then /kix:ship) lives in the
kix-setup: /kix:update skill. Set KIX_SETUP_QUIET=1 to hide this.
BANNER
  else
    cat >&2 <<'BANNER'
kix-setup: running setup.sh directly — mechanical file ops only.
kix-setup: full workflow (branch + `bd init` + CLAUDE.md content + commit + PR)
kix-setup: lives in the /kix:setup skill. Set KIX_SETUP_QUIET=1 to hide this.
BANNER
  fi
fi

# --- locate bundled assets ---------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ASSETS_DIR="${KIX_SETUP_ASSETS:-$SCRIPT_DIR/assets}"
[ -d "$ASSETS_DIR" ] || die "assets dir not found: $ASSETS_DIR"

# --- must run inside a git repo; operate from its root -----------------------
git rev-parse --git-dir >/dev/null 2>&1 || die "not inside a git repository"
REPO_ROOT="$(git rev-parse --show-toplevel)"
cd "$REPO_ROOT"
note "target repository: $REPO_ROOT"
if [ "$MODE" = update ] && [ ! -e .kix/hooks/session-start.sh ]; then
  die "Kix is not installed here (no .kix/hooks/session-start.sh). Run /kix:setup for a first install."
fi

needs_attention=()

# --- helpers -----------------------------------------------------------------
copy_if_absent() {  # <asset-relpath> <dest>
  local src="$ASSETS_DIR/$1" dst="$2"
  [ -e "$src" ] || die "missing asset: $src"
  if [ -e "$dst" ]; then
    note "kept existing $dst"
    return 1
  fi
  mkdir -p "$(dirname "$dst")"
  cp -f "$src" "$dst"
  note "created $dst"
  return 0
}

copy_force() {  # <asset-relpath> <dest>  (kix-managed; always overwrite)
  local src="$ASSETS_DIR/$1" dst="$2"
  [ -e "$src" ] || die "missing asset: $src"
  mkdir -p "$(dirname "$dst")"
  cp -f "$src" "$dst"
  chmod +x "$dst" 2>/dev/null || true
  note "wrote $dst"
}

# --- 1. Prettier config ------------------------------------------------------
copy_if_absent prettierrc.json .prettierrc.json || true

if [ ! -e .prettierignore ]; then
  cp -f "$ASSETS_DIR/prettierignore" .prettierignore
  note "created .prettierignore"
else
  while IFS= read -r entry; do
    [ -n "$entry" ] || continue
    if ! grep -qxF "$entry" .prettierignore; then
      printf '%s\n' "$entry" >> .prettierignore
      note "appended '$entry' to .prettierignore"
    fi
  done < "$ASSETS_DIR/prettierignore"
fi

# Prettier CI workflow (mirrors the local `make check` gate). --update leaves a
# missing one out: a Kix repo without it dropped it on purpose (no GitHub CI).
if [ "$MODE" = update ] && [ ! -e .github/workflows/check.yml ]; then
  note "update: no .github/workflows/check.yml — left out"
else
  copy_if_absent check.yml .github/workflows/check.yml || true
fi

# --- 2. pre-commit hook (beads sync + Prettier gate) -------------------------
# One merged hook: beads' DB→JSONL sync section (managed by beads, between the
# BEGIN/END markers) followed by the Prettier gate. The beads section is a
# no-op when `bd` isn't installed, so the same file works either way.
#
#   - repo has a beads tracker (.beads/hooks/ exists): the hook lives in
#     .beads/hooks/ and git is routed there via core.hooksPath, so beads' other
#     hooks (post-merge, pre-push, …) run too.
#   - otherwise: the hook lives in .git-hooks/ and is copied into the repo's
#     real hooks dir (the classic `make setup` mechanism).
#
# --update keeps a .beads/hooks/pre-commit that differs from the shipped one:
# a repo may add to it (kix-agents' own test gate), so the merge is a human's.
if [ -d .beads/hooks ]; then
  if [ "$MODE" = update ] && [ -e .beads/hooks/pre-commit ] \
    && ! cmp -s "$ASSETS_DIR/pre-commit" .beads/hooks/pre-commit; then
    warn "kept .beads/hooks/pre-commit — it differs from the kix one"
    needs_attention+=("merge $ASSETS_DIR/pre-commit into .beads/hooks/pre-commit by hand — the repo's hook differs (an older kix hook, or the repo's own additions)")
  else
    cp -f "$ASSETS_DIR/pre-commit" .beads/hooks/pre-commit
    note "wrote .beads/hooks/pre-commit (beads sync + Prettier gate)"
  fi
  chmod +x .beads/hooks/* 2>/dev/null || true
  current_hp="$(git config --local --get core.hooksPath 2>/dev/null || true)"
  if [ -z "$current_hp" ]; then
    git config core.hooksPath .beads/hooks
    note "set core.hooksPath = .beads/hooks"
  elif [ "$current_hp" != ".beads/hooks" ]; then
    warn "core.hooksPath is '$current_hp' — not changing it; wire the merged pre-commit (from $ASSETS_DIR/pre-commit) into that dir yourself"
    needs_attention+=("core.hooksPath points at '$current_hp', not .beads/hooks — install the merged pre-commit ($ASSETS_DIR/pre-commit) into that path")
  fi
  if [ -e .git-hooks/pre-commit ]; then
    needs_attention+=("a stale .git-hooks/pre-commit exists but is now bypassed by core.hooksPath — delete .git-hooks/ if it isn't used for anything else")
  fi
else
  if copy_if_absent pre-commit .git-hooks/pre-commit; then
    chmod +x .git-hooks/pre-commit
  elif ! cmp -s "$ASSETS_DIR/pre-commit" .git-hooks/pre-commit; then
    warn "an existing .git-hooks/pre-commit was left in place and differs from the kix one — make sure it runs the Prettier gate (or merge it with $ASSETS_DIR/pre-commit)"
    needs_attention+=("review .git-hooks/pre-commit — kept the repo's existing hook; confirm it still enforces 'make check'")
  fi
  # Install repo hooks into the real hooks dir (equivalent to `make setup`).
  HOOKS_DIR="$(git rev-parse --git-path hooks)"
  mkdir -p "$HOOKS_DIR"
  for h in .git-hooks/*; do
    [ -e "$h" ] || continue
    name="$(basename "$h")"
    if [ -e "$HOOKS_DIR/$name" ] && ! cmp -s "$h" "$HOOKS_DIR/$name"; then
      warn "existing $HOOKS_DIR/$name differs from .git-hooks/$name — overwriting (the repo's source of truth is .git-hooks/)"
    fi
    cp -f "$h" "$HOOKS_DIR/$name"
    chmod +x "$HOOKS_DIR/$name" 2>/dev/null || true
    note "installed git hook: $name"
  done
fi

# --- 3. Makefile (Prettier targets) -----------------------------------------
if [ ! -e Makefile ]; then
  cp -f "$ASSETS_DIR/Makefile" Makefile
  note "created Makefile"
else
  have_all=1; have_setup=1; have_autofix=1; have_check=1
  grep -qE '^all:'     Makefile || have_all=0
  grep -qE '^setup:'   Makefile || have_setup=0
  grep -qE '^autofix:' Makefile || have_autofix=0
  grep -qE '^check:'   Makefile || have_check=0
  if [ "$have_setup$have_autofix$have_check" != "111" ]; then
    warn "Makefile exists but is missing kix targets (setup=$have_setup autofix=$have_autofix check=$have_check) — not edited; merge these in:"
    sed 's/^/    /' "$ASSETS_DIR/Makefile" >&2
    needs_attention+=("merge the 'setup' / 'autofix' / 'check' targets into the existing Makefile (template: $ASSETS_DIR/Makefile)")
  else
    note "Makefile already has setup/autofix/check"
  fi
fi

# --- 4. Shared agent hook scripts -------------------------------------------
# Claude Code calls .kix/hooks/session-start.sh via .claude/settings.json.
# Codex calls that same script via .codex/config.toml so the bootstrap logic
# stays in one place.
copy_force kix/hooks/session-start.sh .kix/hooks/session-start.sh
copy_force kix/hooks/install-dolt.sh  .kix/hooks/install-dolt.sh
copy_force kix/hooks/install-bd.sh    .kix/hooks/install-bd.sh
copy_force kix/hooks/bootstrap-bd.sh  .kix/hooks/bootstrap-bd.sh
copy_force kix/hooks/prime.sh         .kix/hooks/prime.sh
copy_force kix/hooks/check-prime.sh   .kix/hooks/check-prime.sh

# --- 4b. .beads/PRIME.md override -------------------------------------------
# PRIME.md replaces the whole `bd prime` output, so its close protocol is the
# one agents follow: close an issue only once its PR merges. Never overwrite an
# existing one — repos edit this file, and it carries a bd version stamp that
# `make check` gates on (see .kix/hooks/check-prime.sh).
# Only for repos that actually have a beads tracker: elsewhere the file is
# inert, and it would still arm check-prime.sh against a repo that never reads
# it (a later pin bump would then fail `make check` over an unused file).
# --update flags a PRIME.md that differs from the shipped one: a change that
# keeps the bd pin (kxa-13c's) never trips the stamp check.
if [ -d .beads ]; then
  if ! copy_if_absent beads/PRIME.md .beads/PRIME.md \
    && [ "$MODE" = update ] && ! cmp -s "$ASSETS_DIR/beads/PRIME.md" .beads/PRIME.md; then
    needs_attention+=("merge $ASSETS_DIR/beads/PRIME.md into .beads/PRIME.md by hand — the repo's copy differs (an older kix one, or the repo's own edits)")
  fi
else
  note "no .beads tracker — skipped .beads/PRIME.md"
fi

# --- 5. Codex .codex/config.toml entry ---------------------------------------
CODEX_CONFIG=.codex/config.toml
CODEX_START='# BEGIN KIX CODEX HOOKS'
CODEX_END='# END KIX CODEX HOOKS'
mkdir -p .codex
[ -e "$CODEX_CONFIG" ] || { printf '' > "$CODEX_CONFIG"; note "created $CODEX_CONFIG"; }
tmp="$(mktemp)"
awk -v start="$CODEX_START" -v end="$CODEX_END" '
  $0 == start { skip = 1; next }
  $0 == end { skip = 0; next }
  !skip { print }
' "$CODEX_CONFIG" > "$tmp" || { rm -f "$tmp"; die "failed to merge $CODEX_CONFIG"; }
{
  cat "$tmp"
  if [ -s "$tmp" ]; then printf '\n'; fi
  cat <<'CODEX_HOOKS'
# BEGIN KIX CODEX HOOKS
# Codex loads repo-local hooks when the project .codex/ layer is trusted;
# use /hooks in Codex to review/trust them. Codex reuses the same Kix
# SessionStart script as Claude Code so bootstrap behavior cannot drift.
[[hooks.SessionStart]]
matcher = "startup|resume|clear"

[[hooks.SessionStart.hooks]]
type = "command"
command = 'bash "$(git rev-parse --show-toplevel)/.kix/hooks/session-start.sh"'
timeout = 600
statusMessage = "Bootstrapping Kix session"
# END KIX CODEX HOOKS
CODEX_HOOKS
} > "$tmp.merged"
if cmp -s "$tmp.merged" "$CODEX_CONFIG"; then
  rm -f "$tmp" "$tmp.merged"
  note "$CODEX_CONFIG already has the Kix SessionStart hook"
else
  mv -f "$tmp.merged" "$CODEX_CONFIG"
  rm -f "$tmp"
  note "merged Kix SessionStart hook into $CODEX_CONFIG"
fi

# --- 6. .claude/settings.json hook entries ----------------------------------
command -v jq >/dev/null 2>&1 || die "jq is required to merge .claude/settings.json"
SETTINGS=".claude/settings.json"
mkdir -p .claude
[ -e "$SETTINGS" ] || { printf '{}\n' > "$SETTINGS"; note "created $SETTINGS"; }

SS_HOOK='$CLAUDE_PROJECT_DIR/.kix/hooks/session-start.sh'
PRIME_HOOK='$CLAUDE_PROJECT_DIR/.kix/hooks/prime.sh'
# A bare `bd prime` is the pre-PRIME.md wiring: it duplicates what
# session-start.sh already prints, and with a .beads/PRIME.md override in place
# it drops the persistent memories. prime.sh handles both. Drop the old entries
# wherever they appear so repos installed earlier get the fix too.
tmp="$(mktemp)"
jq --arg ss "$SS_HOOK" --arg prime "$PRIME_HOOK" '
  def cmds($arr): [ ($arr // [])[]?.hooks[]?.command // empty ];
  def add_if_missing($arr; $entry; $cmd):
    if (cmds($arr) | any(. == $cmd)) then $arr else ($arr + [$entry]) end;
  def drop_bd_prime($arr):
    [ ($arr // [])[]
      | .hooks = [ (.hooks // [])[]
          | select((.command // "")
              | gsub("^\\s+|\\s+$"; "")
              | startswith("bd prime") | not) ]
    ] | map(select((.hooks | length) > 0));
  .hooks = (.hooks // {})
  | .hooks.PreCompact = add_if_missing(drop_bd_prime(.hooks.PreCompact // []);
      {"hooks":[{"type":"command","command":$prime}],"matcher":""}; $prime)
  | .hooks.SessionStart = add_if_missing(drop_bd_prime(.hooks.SessionStart // []);
      {"hooks":[{"type":"command","command":$ss}]}; $ss)
' "$SETTINGS" > "$tmp" || { rm -f "$tmp"; die "failed to merge $SETTINGS (invalid JSON?)"; }
if cmp -s "$tmp" "$SETTINGS"; then
  rm -f "$tmp"
  note "$SETTINGS already has the SessionStart/PreCompact hooks"
else
  mv -f "$tmp" "$SETTINGS"
  note "merged SessionStart + PreCompact hooks into $SETTINGS"
fi

# --- 7. .beads permissions ---------------------------------------------------
# bd warns when .beads is group/other-readable; tighten it if the repo already
# has a beads tracker (this script does not run `bd init` — the skill does).
if [ -d .beads ]; then
  chmod 700 .beads 2>/dev/null && note "set .beads to 0700" || true
fi

# --- 8. AGENTS.md ↔ CLAUDE.md alias -----------------------------------------
# Mirror kix-agents convention: AGENTS.md is a symlink to CLAUDE.md so agent
# instructions don't drift between the two files. The skill's Step 6 fills the
# CLAUDE.md content; this section just enforces the symlink. First install
# only: a Kix repo's agent files are its own by now.
if [ "$MODE" = update ]; then
  note "update: left CLAUDE.md / AGENTS.md alone"
elif [ -L AGENTS.md ] && [ "$(readlink AGENTS.md)" = "CLAUDE.md" ]; then
  note "AGENTS.md already symlinked to CLAUDE.md"
elif [ -f AGENTS.md ] && [ ! -e CLAUDE.md ]; then
  mv -f AGENTS.md CLAUDE.md
  ln -s CLAUDE.md AGENTS.md
  note "renamed AGENTS.md → CLAUDE.md and symlinked AGENTS.md → CLAUDE.md"
elif [ -f AGENTS.md ] && [ -e CLAUDE.md ]; then
  warn "both CLAUDE.md and AGENTS.md exist as regular files — merge by hand"
  needs_attention+=("merge AGENTS.md into CLAUDE.md, then: rm AGENTS.md && ln -s CLAUDE.md AGENTS.md")
else
  if [ ! -e CLAUDE.md ]; then
    : > CLAUDE.md
    note "created empty CLAUDE.md (skill fills it in Step 6)"
  fi
  if [ ! -e AGENTS.md ]; then
    ln -s CLAUDE.md AGENTS.md
    note "symlinked AGENTS.md → CLAUDE.md"
  fi
fi

# --- summary -----------------------------------------------------------------
echo
note "done. Review the changes with: git status && git diff"
if [ "${#needs_attention[@]}" -gt 0 ]; then
  echo
  note "needs manual attention:"
  for item in "${needs_attention[@]}"; do printf 'kix-setup:   - %s\n' "$item"; done
fi
echo
if [ "$MODE" = update ]; then
  note "not done by this script (the /kix:update skill handles these):"
  note "  - commit on the update branch, then land it with /kix:ship"
else
  note "not done by this script (the /kix:setup skill handles these):"
  note "  - bd init   (give this repo a beads issue tracker, if it doesn't have one)"
  note "  - add a Beads section to CLAUDE.md (AGENTS.md is now a symlink to it)"
  note "  - enable the kix plugin for the repo ('kix@kix-agents': true under enabledPlugins)"
  note "  - review/trust the repo-local Codex hooks via /hooks on first Codex run"
  note "  - commit, push, open the PR"
fi
