# Project Instructions for AI Agents

This file provides instructions and context for AI coding agents working on
this project.

<!-- BEGIN BEADS INTEGRATION v:1 profile:minimal hash:ca08a54f -->

## Beads Issue Tracker

This project uses **bd (beads)** for issue tracking. Run `bd prime` to see full
workflow context and commands.

### Quick Reference

```bash
bd ready                # Find available work
bd show <id>            # View issue details
bd update <id> --claim  # Claim work
bd close <id>           # Complete work (only once the PR has merged)
```

### Rules

- Use `bd` for ALL task tracking — do NOT use TodoWrite, TaskCreate, or
  markdown TODO lists
- Run `bd prime` for detailed command reference and session close protocol
- Use `bd remember` for persistent knowledge — do NOT use MEMORY.md files

## Session Completion

**When ending a work session**, you MUST complete ALL steps below. Work is NOT
complete until `git push` succeeds.

**MANDATORY WORKFLOW:**

1. **File issues for remaining work** - Create issues for anything that needs
   follow-up
2. **Run quality gates** (if code changed) - Tests, linters, builds
3. **Update issue status** - Park branch work on its PR
   (`bd update <id> --status=in_progress --append-notes="PR: <url>"`); close
   only what has already merged to main
4. **PUSH TO REMOTE** - This is MANDATORY:
   ```bash
   git pull --rebase
   bd dolt push
   git push
   git status  # MUST show "up to date with origin"
   ```
5. **Clean up** - Clear stashes, prune remote branches
6. **Verify** - All changes committed AND pushed
7. **Hand off** - Provide context for next session

**CRITICAL RULES:**

- Work is NOT complete until `git push` succeeds
- NEVER stop before pushing - that leaves work stranded locally
- NEVER say "ready to push when you are" - YOU must push
- If push fails, resolve and retry until it succeeds

<!-- END BEADS INTEGRATION -->

## Non-Interactive Shell Commands

**ALWAYS use non-interactive flags** with file operations to avoid hanging on
confirmation prompts.

Shell commands like `cp`, `mv`, and `rm` may be aliased to include `-i`
(interactive) mode on some systems, causing the agent to hang indefinitely
waiting for y/n input.

**Use these forms instead:**

```bash
# Force overwrite without prompting
cp -f source dest           # NOT: cp source dest
mv -f source dest           # NOT: mv source dest
rm -f file                  # NOT: rm file

# For recursive operations
rm -rf directory            # NOT: rm -r directory
cp -rf source dest          # NOT: cp -r source dest
```

**Other commands that may prompt:**

- `scp` - use `-o BatchMode=yes` for non-interactive
- `ssh` - use `-o BatchMode=yes` to fail instead of prompting
- `apt-get` - use `-y` flag
- `brew` - use `HOMEBREW_NO_AUTO_UPDATE=1` env var

## Build & Test

This repo is Markdown content (slash commands, templates, docs) — there is no
runtime. The toolchain is Prettier + a small release pipeline, plus test suites
for the shell the skills ship:

```bash
make setup     # point core.hooksPath at .beads/hooks/ (beads + Prettier gate)
make autofix   # prettier --write .
make check     # prettier --check .  (the formatting gate)
make test      # scripts/test-*.sh — rebase hook recorder, project-code,
               # preflight-checks, bead diff + session mark hook,
               # title hook, autocommit hook guards, kix-chonk,
               # no-bd-create-parent hook matcher, setup.sh --update,
               # all at once, each under its own sentinel GIT_DIR, by
               # scripts/test-git-env.sh
make all       # autofix && check
make bump PART=patch|minor|major   # bump claude-code/.claude-plugin/plugin.json
make release   # cut a GitHub release at the current plugin.json version
                # (requires clean tree, HEAD pushed, no existing tag)
```

`make release` reads the version from `claude-code/.claude-plugin/plugin.json`,
so bump first, commit, push, then release.

### Release Process

Releases follow [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) — the
`[Unreleased]` section in `CHANGELOG.md` accumulates entries as work lands.
Cutting a release is the act of stamping that section with a version + date.

Versioning convention: while the plugin is in `0.x`, treat a `patch` bump as a
user-facing minor and a `minor` bump as a user-facing major. Use `PART=patch`
for normal additions and fixes; reserve `PART=minor` for breaking changes.

Full flow:

1. **Update `CHANGELOG.md`** — rename the `[Unreleased]` heading to
   `[X.Y.Z] — YYYY-MM-DD` and add a fresh empty `[Unreleased]` section above
   it. Today's date in ISO format.
2. **Bump the plugin version** — `make bump PART=patch` (or `minor` / `major`).
   Confirm `claude-code/.claude-plugin/plugin.json` shows the expected version.
3. **Commit** — one `release: vX.Y.Z` commit containing both the CHANGELOG
   update and the `plugin.json` bump.
4. **Push** the branch.
5. **Cut the release** — `make release`. This validates a clean tree, that HEAD
   is on origin, and that the tag doesn't already exist, then POSTs to the
   GitHub releases API tagging the current HEAD as `vX.Y.Z`.

Released tags must not be force-moved or rewritten — the marketplace install
path resolves through them.

## Architecture Overview

kix-agents ships a Claude Code marketplace + plugin — no application code:

- `.claude-plugin/marketplace.json` — marketplace declaration (root)
- `claude-code/.claude-plugin/plugin.json` — plugin manifest
- `claude-code/skills/<name>/SKILL.md` — skill definitions (one folder per
  skill, frontmatter + Markdown body). Each also surfaces as a `/kix:<name>`
  slash command. A skill folder may also bundle scripts/assets it needs at
  runtime (e.g. `claude-code/skills/setup/setup.sh` and
  `claude-code/skills/setup/assets/`), referenced via
  `${CLAUDE_PLUGIN_ROOT}/skills/<name>/…`. `preflight/` bundles
  `claude-code/skills/preflight/checks/`, one instruction file per check, which
  `preflight-checks start` prints into its brief.
- `claude-code/bin/` — executables Claude Code puts on the Bash tool's PATH
  while the plugin is enabled (`project-code`, which `kix:title` calls bare;
  `preflight-checks`, which `kix:preflight` calls for its deterministic
  checkpoints — a table row per fact and per checkpoint, `--format tsv` for
  scripts; `start` is the brief — the rows plus each stale check's instructions
  and data — and `mark --batch` marks them all in one call; it also keeps each
  check's per-session markers and findings, the bead review marks (`bd-mark`),
  and prints `diff` — the commits and the `dolt diff` of the beads DB since the
  last review, git-style — the beads this session wrote with bd, from its
  transcript, and their deps; `--html` also writes them as a page with the
  changed words highlighted, and the status call's `--diff-html` writes that
  page when anything is unreviewed, plus a `chonk-url` Katapult link when Chonk
  is set up; `kix-chonk`, which builds the `kix-chonk://` URL handler app
  (`install`) that opens a work tree in Chonk, and which `preflight-checks`
  asks whether it is `ready` and for the `uri`).
- `claude-code/hooks/hooks.json` — plugin hooks, active in every session with
  the plugin enabled: `title-first-prompt.sh` (SessionStart, asks for
  `kix:title` after the first message), `bead-session-mark.sh` (SessionStart,
  records the beads DB's start mark for `preflight-checks diff`),
  `diff-link-gate.sh` (Stop, holds back the turn's end — a question included,
  since the skills ask in plain text — until a changed verdict's diff page is
  linked (its shared-folder url, else an Artifact), at most twice),
  `allow-remote-control-off.sh` (PreToolUse, lets `kix:close` turn Remote
  Control off without a prompt) and `no-bd-create-parent.sh` (PreToolUse on
  Bash, denies `bd create --parent`: children get a plain `--id` and a
  `bd dep add <id> <epic> -t parent-child`). `autocommit.sh` sits beside them
  but is not in `hooks.json`: a per-project Stop hook that blocks the turn's
  end until the agent commits its work in one Bash call
  (`git add -A && git commit`), wired per repo (kxa-6ei.4).
- `claude-code/templates/*.md` — orphaned body templates from removed creation
  skills; not consumed by anything today
- `docs/kix/<bd-id>/spec.md` — long-form specs for non-trivial epics tracked in
  beads
- `docs/kix-agents.md` — what the repo is and how it fits into Kix (the roadmap
  lives in beads — `bd ready` / `bd list`)
- `scripts/bump-plugin.js` — plugin version bumper invoked by `make bump`

## Conventions & Patterns

- **Skill aliases.** Some skills are thin aliases for canonical ones (`fix/` /
  `address/` / `address-pr/` → `fix-pr/`). Edit the canonical `SKILL.md`;
  aliases just point at it.
- **Skill format.** Each capability is a folder under
  `claude-code/skills/<name>/` with a `SKILL.md` (frontmatter + body). Files
  under `commands/` are deprecated upstream — use the skill format for anything
  new.
- **Markdown formatting.** Prettier is the formatter; `make check` blocks
  merges on drift. Run `make autofix` before committing.
- **The rebase skill's recorder is a real file.** `time-hook.sh` in
  `claude-code/skills/rebase/` is what the skill's `--exec` points at (via
  `${CLAUDE_PLUGIN_ROOT}`), and `scripts/test-rebase-timing.sh` (`make test`)
  runs that same file against throwaway repos — missing hook, passing hook,
  failing hook, sub-second timing, and what `git rebase --continue` does after
  a failed `exec`. One copy, executed by both, so it cannot drift from its
  tests; earlier revisions pasted the script into the skill as a heredoc and
  into the suite as a copy, and both go stale silently. It is `make test`, not
  `make check`: it runs real rebases and the pre-commit hook runs `check` on
  every commit.
- **Releases are tag-driven.** `make release` POSTs to GitHub's releases API;
  the plugin marketplace install path resolves via tags. Never force-tag or
  rewrite published tags.
- **`.beads/PRIME.md`.** Overrides the whole `bd prime` output — including the
  persistent memories, which `.kix/hooks/prime.sh` re-injects with
  `bd prime --export --memories-only`, and the `no-git-ops` config, which stops
  having any effect. Its `<!-- kix-prime: bd X.Y.Z -->` stamp must match the
  pin in `.kix/hooks/install-bd.sh`; `make check` fails on drift and the
  refresh is manual. The shipped copy lives at
  `claude-code/skills/setup/assets/beads/PRIME.md` — edit both.
- **Pre-commit hook.** `.beads/hooks/pre-commit` is the single hook — beads' DB
  → JSONL sync (managed section, between the `BEGIN/END BEADS INTEGRATION`
  markers), then the Prettier gate (reject-if-dirty → `make autofix`, which
  stops the commit when it fails → re-stage → `make check-prime`; a second
  Prettier pass after autofix would add nothing), then `make test` **only
  when** `claude-code/skills/rebase/time-hook.sh`,
  `claude-code/bin/project-code`, `claude-code/bin/preflight-checks`,
  `claude-code/bin/kix-chonk`, `claude-code/hooks/title-first-prompt.sh`,
  `claude-code/hooks/bead-session-mark.sh`, `claude-code/hooks/autocommit.sh`,
  `claude-code/hooks/diff-link-gate.sh`,
  `claude-code/hooks/no-bd-create-parent.sh`,
  `claude-code/skills/setup/setup.sh`, a `scripts/test-*.sh` or the `Makefile`
  is staged. The condition matters: the suite runs real rebases, and this hook
  runs once per commit during a rebase, so gating every commit on it would slow
  every rebase in this repo. CI runs `make test` unconditionally, which covers
  both an unrelated commit that breaks it and a `--no-verify` bypass. This gate
  is local to kix-agents and deliberately absent from
  `claude-code/skills/setup/assets/pre-commit`, the hook shipped to other repos
  — they have no such tests. Git exports `GIT_DIR`/`GIT_INDEX_FILE` to the
  hook, so a suite's throwaway `git init` would hit the real repo (kxa-6df: it
  re-inited kix-agents as bare); the hook unsets them before `make test`, each
  suite that runs git unsets them too, and `scripts/test-git-env.sh` (what
  `make test` runs) runs every other `scripts/test-*.sh` with them pointed at a
  sentinel repo and fails if that repo changes — a new suite is picked up by
  its name alone. `make setup` wires it up by pointing `core.hooksPath` at
  `.beads/hooks/`; run setup once after cloning. Don't add a `.git-hooks/` dir
  — it's gone.
