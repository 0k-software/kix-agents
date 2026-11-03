# Changelog

All notable changes to this project will be documented in this file.

The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- `kix:preflight` and `kix:ship` offer an **Open in Chonk** link for the review
  when Chonk is set up (kxa-jhey): Chonk.app's `chonk-cli`, `katapult` on PATH
  and the small URL handler app `kix-chonk install` builds in `~/Applications`
  (it owns `kix-chonk://` and runs `chonk-cli review`; no Hammerspoon needed).
  A repo outside your trusted folders (`KIX_CHONK_ROOTS`, default
  `~/Developer`) asks before it opens, since any web page can fire the link.
  `preflight-checks --diff-html` then prints a `chonk-url` row, and the diff
  page leaves the commits to Chonk: it shows only the bead changes, and isn't
  written when there are none.
- `/kix:update` brings a repo that already has Kix up to the current tooling:
  it reruns `setup.sh`'s idempotent steps (`setup.sh --update`) — Prettier
  gate, pre-commit hook, `.kix/hooks/` scripts, Codex block,
  `.claude/settings.json` hook entries — on a `kix/update` branch and offers
  `/kix:ship`. First install (`bd init`, the `CLAUDE.md` section, the PR) stays
  with `/kix:setup`, and `--update` refuses a repo without Kix.

### Changed

- The `KIX_SHARE_*` lines of `~/.config/kix/config` are read even when the last
  one has no trailing newline.
- The kix skills ask in plain text instead of AskUserQuestion cards (kxa-ay4):
  a bold question at the end of the reply, each answer a bold word, the
  recommended one first and marked `(recommended)`. Answer in your own words,
  several questions in one message, with comments; an answer that is just one
  of the offered words doesn't make preflight's conversation checks rerun.
  `kix:preflight` prints each finding once, as its Problem / If left / Fix
  block with every fix (recommended first), then asks you to review them all
  and say what to do with each — postponing or discarding is fine, a discard
  needs a reason. The diff link gate now holds only the turn's end. The
  outdated `scripts/bench-preflight.py` is gone.
- `kix:preflight` and `kix:ship` force-push a branch only right after a rebase,
  and only when origin already has it; every other push is a plain
  `git push -u origin HEAD`.

### Added

- A PreToolUse hook blocks `bd create --parent` (kxa-13c): bd 1.2.2 gives such
  a child a dotted id, copies the parent's labels (`epic` included) and keeps
  listing it under that parent after it is detached. The deny tells the agent
  to create with `--id <prefix>-<x>` and link with
  `bd dep add <prefix>-<x> <epic> -t parent-child`. `kix:preflight`'s Create
  task and the shipped `PRIME.md` now use that form.
- `kix:preflight` is faster (kxa-4z5): `preflight-checks start` prints a brief
  — the rows, then each stale check's instructions and the data it needs
  (range, bead criteria, checkbox candidates, bd updates, prompts since its
  marker, its open findings) — and `mark --batch` marks every check in one
  call. Each check stales only on its own inputs: a Fix commit
  (`resolve <id> fixed <commit>`) reruns just `diff-review`. The script reads
  the transcript, the store and bd once per call (~3 s → ~0.8 s on a 9 MB
  transcript). No more progress lines in preflight, ship and close; a rerun
  after approved fixes goes without asking.
- `kix:preflight`'s Decide asks in batches: every finding of a batch printed as
  its block, then one card of up to four questions — one per finding — so the
  blocks keep their shape on mobile and the answers go quicker. Discard reasons
  follow each batch in one card.
- A shared folder for preflight's diff page: set `KIX_SHARE_DIR` (a folder
  served to your own devices, e.g. by Tailscale Serve) and `KIX_SHARE_URL`
  (where it is served), in the environment or in `~/.config/kix/config`, and a
  **changed** verdict writes the page there and links its url instead of
  publishing an Artifact. The url goes in the reply and in the rerun question's
  text; the diff link gate holds the question until it carries the url. With
  the built-in browser, the page also opens in a background tab, which shows a
  preview card of it in the desktop app's transcript.
- A **changed** verdict in `kix:preflight` links a diff page: this run's
  commits in full and every bead change since the user's last review — fields,
  deps, labels and comments, read from the beads DB's `dolt_diff()` — with the
  changed words inside each changed line highlighted, like GitHub's diff, and a
  warning when other sessions of the repo ran in that window. The Verdict's own
  `preflight-checks --diff-html <file>` call writes it, only when something is
  unreviewed, and preflight publishes it as a private claude.ai Artifact and
  links it, saying what it is, so it opens on the phone too (a hook holds back
  the rerun question, and the turn's end, until it does, at most twice);
  `preflight-checks diff [--html]` prints or writes the same on demand. Any
  unreviewed bead change, not only a Fix job's, now makes the verdict
  **changed** (the new `unreviewed-bead-changes` row) — the beads this session
  wrote with bd, read from its transcript, and the ones a dependency links to
  them; other sessions' changes only count as "not shown". A SessionStart hook
  records the session's start mark; `bd-mark review` moves it on "I reviewed"
  and on a clear verdict.
- Preflight checks `acceptance-criteria` (the branch's bead criteria against
  the diff) and `findings-leftovers` (open findings block shipping), and
  `preflight-checks start|mark|resolve|findings`: per-session check markers and
  findings kept under `<git-common-dir>/kix/checks/<session>/`.
- `/kix:close`, `/kix:ship`, `/kix:preflight`, `/kix:title` and `/kix:next-up`
  — the session lifecycle skills, moved unchanged from kelvinst's dotfiles.
  `kix:preflight` rebases, runs seven checks (diff review, acceptance criteria,
  conversation leftovers, open checkboxes, related tracker items, unraised
  follow-ups, post-landing steps) and turns every finding into a fix, a
  deferred task or a reasoned dismissal; `kix:ship` fast-forwards the default
  branch to a checked branch; `kix:close` ships, marks the task done and
  archives the session; `kix:title` names the session
  `<emoji> <code>-<id> │ <description>`; `kix:next-up` walks a repo's beads
  fixes with the user and hands off what to work on next.
- `project-code` on the Bash PATH (plugin `bin/`): the repo's 3-letter code for
  session titles, saved in `.claude/settings.json` as `env.PROJECT_CODE`.
- `preflight-checks` on the Bash PATH: every deterministic checkpoint of the
  branch in one call — uncommitted changes, unlanded commits, behind the
  default branch, open checkboxes (unchecked `- [ ]` items in touched Markdown)
  and the freshness of each check's marker — plus the facts `kix:preflight`
  reads (default branch, `diff-review`'s marker HEAD (when an ancestor of
  HEAD), diff shortstat, touched Markdown), one table row each (`--format tsv`
  for scripts). No LLM; the fetch is cached for a later Stop hook.
  `kix:preflight` now reads it instead of running about six git commands
  itself.
- Plugin hooks: a SessionStart hook that asks for `kix:title` after the first
  message, and a PreToolUse hook that lets `kix:close` turn Remote Control off
  without a prompt.

### Changed

- The pre-commit hook shipped by `kix:setup` stops the commit when
  `make autofix` fails (kxa-jit), say on a file Prettier cannot parse; it used
  to go on to `make check`. kix-agents' own hook also drops that second
  Prettier pass, about 1.5 s off every commit here.
- `preflight-checks` spawns fewer processes per call (kxa-hmo6): the status
  table runs about a third faster and `start` about twice as fast, from one git
  call where three ran, cached reads that use no `cat`, one jq pass for every
  check's marker, and range lines and git results shared between checks instead
  of read again.
- Main moving on no longer asks for a review (kxa-xsh). A rebase that carries
  every commit over with its patch unchanged keeps preflight's checks fresh;
  only a commit a conflict resolution rewrote stales them. Ship's gate and a
  rejected push rebase with `kix:rebase ?` and recheck instead of stopping, and
  preflight's rebase asks about each conflict instead of aborting.
- `kix:close` offers `/kix:next-up` inside the archive question — "Next-up,
  then archive" · "Archive" · "Leave it open" — instead of asking about next-up
  first and the archive after it; next-up then leads straight to the archive.

- `kix:preflight`'s Decide and `kix:next-up`'s Step 3 no longer ask "Apply all"
  first: they always walk the findings (fixes) one by one, starting with the
  first one's question.

- `kix:preflight`'s compare link is a labeled Markdown link with a literal `^`
  instead of a bare URL with `%5E`.

- `kix:preflight` runs its checks from a check library
  (`claude-code/skills/preflight/checks/`, one instruction file per check) with
  a marker per check, so a rerun reviews only what changed since each marker.
  `kix:ship` gates on those markers instead of a check note on HEAD.
- `preflight-checks` rows renamed: `dirty-tree` → `uncommitted-changes`,
  `unlanded` → `unlanded-commits`, `rebase` → `behind-default-branch`,
  `before-shipping` → `open-checkboxes`.
- `kix:next-up` walks instead of briefing: it gathers silently, prints a short
  fix list, asks each tracker fix in its own question, runs the approved
  commands itself after the last answer, then names the next five pieces of
  work and starts the first in a new session (own worktree, Remote Control on)
  with a ready prompt — or prints that prompt in a plain CLI. No `gh` calls in
  PR-less repos; every bead named by id and title.
- `kix:close` offers `/kix:next-up` before the archive question, and detaches
  the sessions it started before archiving, so they are not archived with it.
- `kix:next-up` no longer expects an `epic` label on epics nor flags its
  absence as drift: the issue type alone marks an epic.
- `kix:title` states follow the item's work, not code: 🏭 covers notes,
  research and documents in a notes repo (a Kingdone vault), and 📥 means only
  filing or triaging items without working on them.
- `kix:next-up` can start the pick here: "Start here" moves the current session
  to a fresh branch at the just-fetched tip of the default branch (only once
  this session's work has landed), retitles it and starts the work with the
  conversation kept — recommended where there is no start-session tool (plain
  CLI, the phone). From `kix:close` it replaces the archive.
- `kix:next-up` takes #1 from the session first: a bead the session named as
  next, else the next ready child of the session's epic, else the tracker
  ranking as before. It asks when an urgent bead competes with that pick, and
  #1's line says which rule picked it.
- `kix:preflight` skips the rebase and the force-push when the branch already
  sits on the default branch (the `behind-default-branch` row of
  `preflight-checks` reads `pass`), so the pre-commit hook no longer reruns on
  every commit for nothing. A dirty tree is still committed first.
- `kix:close` step 2a no longer lists a no-tracker source of leftover items:
  with no tracker there is no task to mark done, so the bullet could never
  apply.

### Removed

- The `refs/notes/checks` check marks (and the push and fetch of them) and the
  `notes-guard` row of `preflight-checks`: checks keep their markers in the git
  common dir instead.
- The caveman plugin from the repo dev setup: `.claude/settings.json` no longer
  enables `caveman@caveman` or registers the `caveman` marketplace.
- `kix:preflight`'s own ReportFindings cards (the report and the after-queue
  outcomes): the chat list, read from `preflight-checks findings`, is the only
  view. `diff-review` still takes the code-review skill's findings from its
  ReportFindings call.

## [0.4.1] — 2026-10-02

### Added

- `/kix:commit` and `/kix:rebase` now have a configurable mode (`interactive`
  or `auto`), so a user who always wants the autonomous path no longer has to
  type `!` on every run. Without a marker the mode is the session mode (set by
  `--mode <mode>`), else the `KIX_COMMIT_MODE` / `KIX_REBASE_MODE` environment
  variable — which Claude Code builds from the `env` blocks of
  `.claude/settings.local.json`, `.claude/settings.json` and
  `~/.claude/settings.json`, in that precedence — else `interactive`, today's
  behavior. `!` still forces auto for one run, and a new `?` marker forces
  interactive. `/kix:commit` saves the resolved mode in its resume state, so a
  resumed commit keeps the mode it started with.
- `--mode` on both skills: bare `--mode` shows the mode and where it comes
  from, `--mode <mode>` sets it for the rest of the session, and
  `--save local|project|user` writes it (or the current mode, when no value is
  given) into that scope's settings file, keeping `.claude/settings.local.json`
  out of commits. See the README's Configuration section.

### Changed

- `/kix:rebase`'s autonomous mode is now called **auto mode** (was "force
  mode"), matching the config value.

## [0.4.0] — 2026-09-29

### Upgrading

- **Migrate the Dolt remote before bd 1.2.2 reaches a repo.** A database
  created under bd 1.0.3 is on schema v32; 1.2.2 wants v53 and will not migrate
  a remote-backed database on its own. In each beads repo, on exactly one
  clone: `BD_ALLOW_REMOTE_MIGRATE=1 bd migrate && bd dolt push`. Every other
  clone then re-runs `bd bootstrap`. Do this before re-running `/kix:setup` —
  the `install-bd.sh` it installs upgrades `bd` to 1.2.2 on the next session
  start, and that `bd` refuses an unmigrated remote.
- **Then re-run `/kix:setup`** in every repo that installed an earlier version.
  That is what brings in `PRIME.md`, `prime.sh`, `check-prime.sh`, the
  upgrading `install-bd.sh` and the hardened `bootstrap-bd.sh`, and drops the
  stale bare `bd prime` hook entries from `.claude/settings.json`. An existing
  `.beads/PRIME.md` is left untouched — diff it against the shipped copy by
  hand.
- **Bumping the `bd` pin now needs a `PRIME.md` refresh.** `make check` fails
  until the `<!-- kix-prime: bd X.Y.Z -->` stamp matches the pin in
  `install-bd.sh`: re-export with `bd prime --export`, merge by hand, bump the
  stamp.
- **Parking notes use `--append-notes`.** Agents following the new protocol
  append the PR URL instead of replacing an issue's notes.

### Added

- **`.beads/PRIME.md` close protocol.** `bd prime`'s stock protocol tells
  agents to `bd close` before saying "done", which on branch work closes the
  issue while the PR is still under review — hiding work that can still be
  reworked or rejected. `/kix:setup` now installs a `PRIME.md` override (only
  when the repo has a `.beads/`, and never overwriting an existing one) whose
  protocol parks a finished branch on its PR (`in_progress` + the PR URL) and
  closes only once that PR merges.
- **`.kix/hooks/prime.sh`.** A `PRIME.md` override replaces the _entire_
  `bd prime` output, persistent memories included — and `--memories-only` alone
  doesn't help, since as of bd 1.2.2 it honours the override and just reprints
  the file. This hook runs `bd prime` and then, when the override is present,
  `bd prime --export --memories-only` (`--export` is what bypasses it). Both
  the SessionStart and PreCompact wiring now call it.
- **`.kix/hooks/check-prime.sh`.** `PRIME.md` is a hand-edited snapshot of one
  bd version's output, so it goes stale silently. This compares its
  `<!-- kix-prime: bd X.Y.Z -->` stamp against the pin in `install-bd.sh` —
  deliberately the pin and not the locally installed bd, since `install-bd.sh`
  installs "pin or newer" and a newer local bd must not fail a gate nobody can
  fix in the repo. Wired into `make check`, so a pin bump blocks commits until
  someone refreshes the file by hand; the session-start hook reports the same
  drift as a warning.
- A **Known non-issues** section in the README covering the behaviour the above
  makes intentional: the overridden `bd prime` output, `no-git-ops` becoming a
  no-op, Codex having no `PreCompact` hook to re-inject memories mid-session,
  and the stamp gate firing on a pin bump.
- `/kix:rebase` now estimates its own hook time while it runs. The rebase runs
  the pre-commit hook once per commit, so a slow hook on a long branch is
  expensive in a way nothing surfaced until it was already running. The
  estimate comes from the rebase's **first** `--exec` hook run — the one it was
  going to pay anyway — multiplied by the commits still to apply, so it costs
  no extra hook run, nothing to cap or kill, and nothing to restore. The rebase
  runs in the background and is polled, which is what lets a first run that is
  still going after 60 seconds be reported while it runs, rather than after the
  whole branch has paid for it. Past two minutes the skill warns, names both
  numbers (hook seconds and commits left) and suggests squashing; past five
  minutes interactive mode asks — let it run, abort and squash, or abort and
  leave it — while `/kix:rebase!` shows a prominent red warning and runs on. No
  threshold ever pauses the rebase: asking happens while it runs, since the
  only way to stop it is `git rebase --abort`, which would throw away the
  commits already applied on the chance the answer is "stop". There is no
  commit-count gate: a 1-commit branch has nothing left to apply so nothing
  trips, and a 2-commit branch with a six-minute hook is exactly the warning a
  gate would have silenced.

- `bootstrap-bd.sh` registers the Dolt remote from `sync.remote` in
  `.beads/config.yaml` and defaults `beads.role` to `maintainer`. Neither lives
  in git — the remote is in the Dolt database and the role in `.git/config` —
  so a fresh clone had no remote (making `bd dolt push` a silent no-op) and
  warned on every `bd` command. `/kix:setup` now documents recording
  `sync.remote` when the repo has a DoltHub remote.
- `claude-code/skills/rebase/time-hook.sh` — the hook-time recorder the rebase
  skill's `--exec` now points at, shipped as a file next to the skill (the
  pattern `skills/setup/setup.sh` already uses) rather than pasted into the
  prose as a heredoc. It runs `git hook run --ignore-missing pre-commit` and
  appends `<sha> <start> <end> <status>` to `.git/kix-hook-times`. Timestamps
  come from `date +%s.%N`, which covers GNU coreutils and modern BSD date —
  macOS 26's `/bin/date` does support `%N`, contrary to the older wisdom an
  earlier draft of this repeated — falling back to perl (ships with macOS) and
  then to whole seconds. No python3 in the path of a rebase.
- `scripts/test-rebase-timing.sh` (`make test`) — runs that same file, the one
  the plugin ships, against throwaway repos: a repo with no hook must still
  rebase to completion, a passing hook must record one line per commit, a 0.4s
  hook must not read as zero, a failing hook must propagate its status and stop
  the rebase, `msgnum`/`end` must be `2N`, and `git rebase --continue` must not
  re-run a failed `exec`. One file, executed by skill and tests alike, so there
  is no copy to fall out of step. Three bugs in the feature came out of writing
  it.
- The pre-commit hook now runs `make test` when `time-hook.sh`, the test script
  or the `Makefile` is staged, so a change that breaks the recorder is rejected
  at commit time rather than found later. Conditional on purpose: the suite
  runs real rebases and this hook runs once per commit during a rebase, so
  gating every commit would slow every rebase in this repo. CI runs `make test`
  unconditionally, which catches both an unrelated commit that breaks it and a
  `--no-verify` bypass.

### Changed

- `kix:commit-message` (and `kix:commit`, which delegates to it) no longer
  forbids a `Co-Authored-By` footer. The harness's own attribution guidance now
  decides whether one is added.
- `/kix:setup` now drops bare `bd prime` hook entries from
  `.claude/settings.json` when it merges. They predate `prime.sh`: the
  SessionStart one duplicated what `session-start.sh` already printed, and both
  lose the memories once a `PRIME.md` override is in place. Repos installed
  earlier pick up the fix on their next `/kix:setup`.
- The `CLAUDE.md` template's session-completion step now says to park branch
  work on its PR and close only what has merged, matching the new protocol.
- `install-bd.sh` (both the copy this repo runs and the one `/kix:setup`
  installs) now downloads from `gastownhall/beads` — the repo's current home —
  rather than relying on GitHub's redirect from `steveyegge/beads`. The release
  asset naming is unchanged.
- The `bd` pin moves from 1.0.3 to **1.2.2**. This was not a drop-in: a
  database created by 1.0.3 is on schema v32 and 1.2.2 wants v53, and bd
  refuses to migrate a remote-backed database on its own, so the remote was
  migrated first — one designated clone runs
  `BD_ALLOW_REMOTE_MIGRATE=1 bd migrate && bd dolt push`, every other clone
  re-runs `bd bootstrap` — and the pin moved afterwards. Verified against the
  migrated remote: a fresh clone bootstraps cleanly under 1.2.2, and under
  1.0.3 as well, so a machine that has not upgraded yet still works.
- `install-bd.sh` now upgrades an existing `bd` instead of only installing a
  missing one. A bare `command -v bd` check left every machine that already had
  an older `bd` on that version forever, so a fleet sharing one Dolt remote
  ended up split across versions — and the split only surfaces when one side
  migrates the schema and the other can no longer read the remote. The script
  compares the installed version against the pin: same or newer is left alone,
  older is replaced, an unreadable version line is reported and left alone, and
  a `bd` that still shadows `~/.local/bin` on `PATH` after the install is
  called out rather than silently winning. The decision to download reads the
  binary the script owns, not the one `PATH` resolves — otherwise a shadowing
  older `bd` would make every session start re-download the release.
- `bootstrap-bd.sh` now cleans up after a failed `bd bootstrap`. `bd` clones
  the Dolt data before it can refuse to continue — 1.2.2 aborts there when the
  remote needs schema migrations — leaving a partial `.beads/embeddeddolt/`
  that made the "is there a database yet" guard skip bootstrap on every later
  session start. The half-built clone was never repaired, not even after the
  designated migrator pushed, which is precisely when re-running bootstrap is
  the documented recovery. The bootstrap block now holds a `mkdir` lock, so
  concurrent sessions — every worktree shares the primary checkout's `.beads/`
  — cannot both enter it and have the loser's cleanup delete the database the
  winner just cloned; a lock left behind by a killed session is reclaimed after
  an hour.
- `bootstrap-bd.sh` no longer discards `bd bootstrap`'s output on failure. Its
  message is the recovery procedure — a schema-migration refusal names the
  commands to run and warns that only one machine may migrate — and swallowing
  it left nothing to act on but "failed (continuing)". A successful bootstrap
  stays silent.
- The `.beads/dolt -> embeddeddolt` symlink in `bootstrap-bd.sh` is kept, and
  its comment now records what is known about it on 1.2.2: the quirk it works
  around could not be re-tested end to end, because a 1.2.2 bootstrap against
  an unmigrated remote aborts before the Dolt server starts, and the symlink is
  harmless when present — so the code stays. `install-dolt.sh` stays pinned at
  Dolt 2.0.0; bd 1.2.2 requires Dolt v1.43.14 or later, so that pin needs no
  change when the bd default moves.

### Fixed

- `/kix:rebase` now states as a hard rule that the rebase base is
  `refs/remotes/origin/{target}`, never the local branch, and aborts — rather
  than falling back to the local ref — both when `git fetch` itself fails and
  when `refs/remotes/origin/{target}` does not exist after it. The commands
  already used `origin/`, but the rule was implicit, so runs occasionally
  rebased onto a stale local `main` and produced a branch that looked rebased
  while still missing commits already on origin. The full `refs/remotes/` path
  is spelled out everywhere because the `origin/{target}` shorthand resolves to
  a local branch of that literal name first.
- `bootstrap-bd.sh` (both the copy this repo runs and the one `/kix:setup`
  installs) is now worktree-aware and no longer noisy on repeat runs: it
  anchors on the primary checkout's `.beads/` the way `bd` itself does, falls
  back to `git rev-parse` when `CLAUDE_PROJECT_DIR` is unset so a hand-run
  works, tolerates a `dolt` symlink left dangling by a failed bootstrap instead
  of aborting on it so the bootstrap retry can run, and only runs
  `bd bootstrap` when there is no database yet.
- `.kix/hooks/install-dolt.sh` and `install-bd.sh` are now tracked executable.
  `session-start.sh` runs them directly, and in a fresh clone both failed with
  permission denied, so any machine that did not already have them — a cloud
  session, a new laptop — got neither CLI, and the bootstrap above had nothing
  to run.

## [0.3.0] — 2026-09-01

### Removed

- The `kix:save-session` skill is gone — archiving Claude sessions into the
  repo is no longer something we do. `/kix:save-session` no longer exists, and
  `/kix:commit` no longer writes or stages a session log as part of the commit
  it makes. The `docs/sessions/` logs already committed here stay as a record
  of past work; nothing writes new ones. This supersedes the unreleased
  log-only rework of the skill, which never shipped.

- Prune the saved session transcripts from this repo: delete
  `docs/sessions/2026-05-13-…-01qz8bym/transcript.jsonl.gz` (1.3 MB), drop the
  now-dangling `transcript:` frontmatter from its log, and delete
  `.gitattributes`, whose only rule marked those blobs binary. This only stops
  the working tree from growing — the blob stays in git history, since
  rewriting published history is not worth it.

## [0.2.4] — 2026-08-29

### Fixed

- Fix the repo-slug extraction in `make release`. The `(\.git)?` group never
  matched, because the greedy `[^/]+` before it already consumed `.git`, so an
  SSH remote yielded `owner/repo.git` and every GitHub API call 404'd — the
  target aborted with "HEAD is not on origin" on a commit that was on origin.
  Strip the suffix in a second `sed` expression instead.

- Pin Prettier to `3.9.6` in the `Makefile` (and in the `Makefile` that
  `kix:setup` installs into other repos). `npx prettier` with no version
  resolves to whatever the local npx cache happens to hold, so a stale cache
  passed the pre-commit gate on a tree that CI — which always installs the
  latest — rejected. `CLAUDE.md` had drifted this way and only surfaced in CI.

### Added

- `kix:commit-message` skill (`claude-code/skills/commit-message/SKILL.md`) —
  invoked as `/kix:commit-message [reason for the change]`; generates a commit
  message for the current uncommitted changes and prints it, with nothing else
  in the response. It is read-only: it never stages, commits, or otherwise
  touches the repo. If anything is staged it describes the staged diff only;
  otherwise it describes every uncommitted change, untracked files included.
  Style resolution is unchanged from `kix:commit` — a `Commit message` section
  in `AGENTS.md`/`CLAUDE.md` wins, else the repo's own history, else imperative
  subject ≤ 72 chars plus a 72-wrapped body — and no `Co-Authored-By` footer is
  ever added. The strict output contract makes it usable headlessly
  (`claude -p "/kix:commit-message"`) so shell scripts, git hooks, and editors
  such as Obsidian Git can consume the raw message from stdout. When invoked
  from inside a live session (typed directly, or reached via `kix:commit`), it
  mines that conversation for the reasoning behind the change — the approaches
  dropped, the constraints found mid-way, the trade-offs the user chose between
  — and puts it in the body, since that context is otherwise lost when the
  session ends. It explains only what the diff in front of it contains and
  never invents a rationale, so the headless case (no prior conversation)
  degrades to a plain diff-derived message. When the reasoning is already
  written down in a committed file (a spec, ADR, design doc, or plan — in this
  repo `docs/kix/<bd-id>/spec.md`), the body states what was decided and points
  at it — `More information in <file>` — rather than restating a document that
  will keep being updated.

- `commit-message.sh` wrapper bundled with the skill
  (`${CLAUDE_PLUGIN_ROOT}/skills/commit-message/commit-message.sh`) — runs
  `claude -p` with a read-only tool allowlist, trims stray fencing and blank
  padding, and exits `2` when there is nothing to commit so callers can skip
  cleanly. Takes `-C <repo-dir>` and free-text context, and honours
  `KIX_CLAUDE_BIN` / `KIX_COMMIT_MESSAGE_MODEL`.

### Changed

- `kix:commit` no longer spells out its own message-writing rules — Step 3 now
  delegates to `kix:commit-message`, so message style lives in exactly one
  place. Behaviour is unchanged: the message is still generated from the staged
  diff and displayed for review before committing.

## [0.2.3] — 2026-05-18

### Added

- Codex SessionStart bootstrap parity — repo-local `.codex/config.toml` now
  wires startup/resume/clear into the same `.kix/hooks/session-start.sh` script
  that Claude Code uses, avoiding duplicated bootstrap logic while still
  installing `dolt` + `bd`, wiring git hooks, bootstrapping beads, and running
  `bd prime`. `kix:setup` now installs the Codex config block into target repos
  and reminds users to trust repo-local hooks via `/hooks`.

- `kix:save-session` skill (`claude-code/skills/save-session/SKILL.md`) —
  invoked as `/kix:save-session [--no-commit]`; archives the current session
  into a per-session folder `docs/sessions/<stem>/` in the surrounding repo
  (target = `git remote get-url origin` of the current checkout — no repo
  argument). When run from Claude Code on a feature branch (the branch that
  holds this session's work) the archive is committed straight onto that branch
  so it rides along with that branch's PR; on the default branch (no work
  branch to attach to) it gets its own `claude/save-session-<stem>` branch +
  PR. The folder holds a `log.md` — an append-only running history (first save
  creates it; each re-save appends a `## <timestamp> — update` section rather
  than rewriting it, built from context, via `caveman` if available) — plus the
  verbatim conversation: the Claude Code transcript `.jsonl`, gzipped and
  committed as `transcript.jsonl.gz` (~4–5× smaller, keeps the repo from
  ballooning — no Git LFS needed) — in a hosted/cloud sandbox
  (`CLAUDE_CODE_REMOTE`) where each turn is a fresh `claude --resume`, the
  largest file in the project dir (the complete cumulative transcript,
  append-only across compactions); or, when there's no transcript file (a chat
  session), a verbatim `transcript.md` render from the conversation in context.
  Archives are keyed by the session id (`CLAUDE_CODE_REMOTE_SESSION_ID` in a
  hosted sandbox — the only id stable across turns), so re-saving the same
  session updates that folder in place instead of duplicating. A `--no-commit`
  flag stages the archive into the current checkout without committing (used by
  `kix:commit`). Repo writes go through the available GitHub tools, falling
  back to GitHub REST API + `GITHUB_TOKEN`/`GH_TOKEN` when MCP can't reach the
  repo; if neither is available (e.g. a Claude chat session with no GitHub
  connector), the skill switches to **handoff mode** — emits `transcript.md` +
  `log.md` + a Claude-Code paste prompt in chat instead of pushing. Tracked in
  `kxa-bpt`.
- Caveman plugin wired into the repo dev setup — `.claude/settings.json` now
  registers the `caveman` marketplace (`JuliusBrussee/caveman`) via
  `extraKnownMarketplaces` and enables `caveman@caveman`, so cloud and local
  Claude Code sessions pick up caveman's `full` mode (agent-output token
  compression) automatically. Code blocks, commits, and PR descriptions are
  still written normally.
- `kix:setup` skill (`claude-code/skills/setup/SKILL.md`) — installs the
  baseline Kix repo tooling into the current repository (Prettier formatting
  gate + `make` targets + a `.github/workflows/check.yml` CI workflow, a merged
  beads-sync + Prettier `pre-commit` hook, `.claude` SessionStart/PreCompact
  hooks that install `dolt` + `bd` and bootstrap beads, an `AGENTS.md` →
  `CLAUDE.md` symlink so the two agent-instructions files don't drift, plus
  optional `bd init` and a `CLAUDE.md` Beads section), then opens a PR. Ships a
  bundled `setup.sh` that does the idempotent file changes and an `assets/`
  directory holding the canonical hook scripts, Makefile, CI workflow, and
  Prettier config it deploys.
- `docs/kix/kxa-8g7/spec.md` and `docs/kix/kxa-8g7/plan.md` — spec (target
  outcome) + step-by-step local execution plan for moving beads issue state off
  branch-committed `.beads/issues.jsonl` onto a shared Dolt remote (tracked in
  beads as `kxa-8g7`).

### Changed

- Pre-commit hook consolidated — the beads DB→JSONL sync hook
  (`.beads/hooks/pre-commit`) and the Prettier gate (`.git-hooks/pre-commit`)
  are now one file at `.beads/hooks/pre-commit` (beads' managed section
  followed by the Prettier gate), and `make setup` points `core.hooksPath` at
  `.beads/hooks/` instead of copying into `.git/hooks/`. The `.git-hooks/`
  directory is removed. Fixes the bug where the beads pre-commit hook never ran
  because the Prettier hook owned `.git/hooks/pre-commit`.
- `kix:commit` now bundles the current Claude Code session's archive into every
  commit it makes — it invokes `/kix:save-session --no-commit` (a new
  stage-only mode that writes
  `docs/sessions/<stem>/{transcript.jsonl.gz,log.md}` and `git add`s them
  without committing), then commits the lot together with the rest of the
  staged changes (the session is the work behind the commit). No-op for plain
  chat sessions (no transcript). `docs/sessions/**/transcript.jsonl.gz` is
  marked `binary` in `.gitattributes` so diffs stay clean.

## [0.2.2] — 2026-05-11

### Added

- `kix:fix-pr` skill (`claude-code/skills/fix-pr/SKILL.md`) — ported from kata;
  addresses unresolved review comments on a PR, verifying each suggestion
  before implementing and routing commits through `kix:commit`.
- `kix:fix`, `kix:address`, and `kix:address-pr` aliases — short verb-form
  aliases for `kix:fix-pr`.
- `kix:triage` skill (`claude-code/skills/triage/SKILL.md`) — walks every open
  `bd todo` (untyped `task` issue) and routes each to a real type+priority, an
  `epic` promotion, a new grouped epic, slotting under an existing epic, or
  closure, then applies the plan via `bd update` / `bd create` / `bd close` /
  `bd dep add`.
- Beads (`bd`) issue tracker integration — `.beads/` directory with config,
  hooks, and seed issues, plus `.kix/hooks/install-bd.sh`, `install-dolt.sh`,
  and `bootstrap-bd.sh` invoked from the `SessionStart` hook so remote/cloud
  Claude Code sessions can run beads commands without manual setup.

### Changed

- Skill layout: capabilities now live as folders under
  `claude-code/skills/<name>/SKILL.md` (frontmatter + body) instead of single
  `claude-code/commands/<name>.md` files. `commit` and `rebase` were ported to
  the new format.
- `AGENTS.md` is now a symlink to `CLAUDE.md` so agent instructions don't drift
  between the two files.
- Documented the full release process (CHANGELOG update → `make bump` → commit
  → push → `make release`) in `CLAUDE.md`.

### Removed

- `kix:create-request`, `kix:create-pitch`, and their `kix:capture`,
  `kix:request`, `kix:pitch` aliases — Request and Pitch capture is now handled
  directly by beads (`bd create`, `bd ready`, etc.).
- `kix:implement` skill — its `.kix/requests/`-driven flow no longer matches
  the beads-based workflow; a beads-aware replacement will land separately.
- `.kix/` directory and all references to it from active docs (`CLAUDE.md`,
  `docs/kix-agents.md`). The `docs/roadmap.md` file was removed entirely — the
  roadmap now lives in beads (`bd ready` / `bd list`).

## [0.2.0] — 2026-05-06

### Added

- `kix:implement` skill (`claude-code/commands/implement.md`) — automates the
  full implementation workflow for a plain Request: creates a scoped
  `kix/<id>-<slug>` branch, implements the request across logical commits,
  updates the changelog if present, closes the Request by moving it to
  `closed/`, and opens a PR linked back to the Request file.
- `kix:rebase` skill (`claude-code/commands/rebase.md`) — ported from kata;
  rebases the current branch onto its base, resolving conflicts.
- `kix:create-request` skill (`claude-code/commands/create-request.md`) —
  canonical name for capturing a new Request, consistent with the
  `kix:create-pitch` naming pattern.
- `kix:capture` alias (`claude-code/commands/capture.md`) — short verb-form
  alias for `kix:create-request` ("capture a request").
- `kix:request` alias (`claude-code/commands/request.md`) — short verb-form
  alias for `kix:create-request` ("request something").
- `kix:pitch` alias (`claude-code/commands/pitch.md`) — short verb-form alias
  for `kix:create-pitch` ("pitch an idea").
- Prettier check GitHub workflow (`.github/workflows/check.yml`) and
  session-start hook setup (`make setup`) so format checks run in CI and hooks
  install on session start.

## [0.1.0] — 2026-05-05

### Added

- `kix:request` skill (`claude-code/commands/request.md`) — captures a new Kix
  Request friction-free into `.kix/requests/inbox/`.
- `kix:commit` skill (`claude-code/commands/commit.md`) — generates and creates
  a commit from staged or all changes, with auto-fix mode for pre-commit hook
  failures and resume support across sessions.
- `kix:create-pitch` skill (`claude-code/commands/create-pitch.md`) — promotes
  one or more Requests (or a standalone idea) into a Kix Pitch and moves source
  Requests to `linked/`.
- Pitch template at `claude-code/templates/pitch.md`.
- Claude Code marketplace declaration (`.claude-plugin/marketplace.json`) so
  the plugin can be installed with
  `/plugin marketplace add 0k-software/kix-agents`.
- `docs/kix-agents.md` — full reference for the Kix Agents layer: skills,
  invocation, orchestration, sessions, repo layout, and versioning roadmap.
- `docs/roadmap.md` — project roadmap.
