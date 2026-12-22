#!/bin/bash
# PreToolUse hook for Bash: deny `bd create --parent` (kxa-13c). bd 1.2.2
# gives such a child a dotted id (okd-0xn.10) that no config turns off, copies
# the parent's labels onto it (`epic` included), and keeps listing it under
# the old parent in `bd children` / `bd list --parent` even after
# `bd update <id> --parent=""`. Create with a plain id and link with a
# parent-child dep instead. `bd update --parent` and `bd list --parent` stay
# allowed, and so does `--parent` inside a quoted value (a title or a
# description). Anything that is not a match exits 0 with no output.

/usr/bin/python3 -c '
import json, os, shlex, sys

try:
    cmd = json.load(sys.stdin).get("tool_input", {}).get("command") or ""
except Exception:
    sys.exit(0)

SEPARATORS = set("();<>|&\n`")


SQ = "\x27"  # a single quote: this script sits inside single quotes
# bd subcommands, so global flag values (bd --db <path> create) are skipped
SUBCOMMANDS = set("""
admin ado assign audit backup batch blocked bootstrap branch children close
comment comments compact completion config context cook count create
create-form defer delete dep diff doctor dolt duplicate duplicates edit epic
export federation find-duplicates flatten forget formula gate gc github gitlab
graph help history hooks human import info init init-safety jira kv label
linear link lint list mail memories merge-slot metrics migrate mol new note
notion onboard orphans ping preflight prime priority promote prune purge query
quickstart ready recall recompute-blocked remember rename rename-prefix reopen
repo restore rules search set-state setup ship show sql stale state status
statuses supersede swarm tag todo types undefer update upgrade vc version
where worktree
""".split())


def strip_comments(text):
    """Drop shell comments: a # that starts a word, outside quotes, to the end
    of its line. shlex alone also cuts at a # inside a word (issue#1)."""
    out, quote, i = [], None, 0
    while i < len(text):
        c = text[i]
        if quote:
            if c == "\\" and quote == "\"" and i + 1 < len(text):
                out.append(text[i:i + 2])
                i += 2
                continue
            if c == quote:
                quote = None
        elif c == "\\" and i + 1 < len(text):
            out.append(text[i:i + 2])
            i += 2
            continue
        elif c in ("\"", SQ):
            quote = c
        elif c == "#" and (i == 0 or text[i - 1] in " \t\n;&|()"):
            while i < len(text) and text[i] != "\n":
                i += 1
            continue
        out.append(c)
        i += 1
    return "".join(out)


def tokens(text):
    lex = shlex.shlex(strip_comments(text.replace("\\\n", " ")), posix=True,
                      punctuation_chars="();<>|&\n`")
    lex.whitespace = " \t\r"
    lex.whitespace_split = True
    lex.commenters = ""
    return list(lex)


def segments(text, depth=0):
    """Each simple command of text, as its token list. A command substitution
    inside a quoted token is parsed again on its own."""
    if depth > 5:
        return
    seg = []
    for tok in tokens(text):
        if tok and set(tok) <= SEPARATORS:
            if seg:
                yield seg
            seg = []
            continue
        seg.append(tok)
        for mark in ("$(", "`"):
            if mark in tok:
                yield from segments(tok.split(mark, 1)[1], depth + 1)
    if seg:
        yield seg


def creates_child(seg):
    for i, tok in enumerate(seg):
        if os.path.basename(tok) != "bd":
            continue
        rest = seg[i + 1:]
        # the subcommand is the first word after bd that names one; words
        # before it are global flag values (bd --db /x --actor y create)
        sub = next((k for k, t in enumerate(rest) if t in SUBCOMMANDS), None)
        if sub is None or rest[sub] not in ("create", "new"):
            continue
        args = rest[sub + 1:]
        for j, a in enumerate(args):
            if a == "--parent" and j + 1 < len(args) and args[j + 1]:
                return True
            if a.startswith("--parent=") and a != "--parent=":
                return True
    return False


try:
    hit = any(creates_child(s) for s in segments(cmd))
except ValueError:
    sys.exit(0)

if hit:
    reason = (
        "bd create --parent is blocked: bd 1.2.2 gives the child a dotted id "
        "(<epic>.N), copies the parent labels onto it (epic included), and "
        "keeps listing it under that parent even after it is detached. "
        "Create it with a plain id instead, then link it: "
        "bd create --id <prefix>-<x> ... (no --parent), then "
        "bd dep add <prefix>-<x> <epic> -t parent-child. "
        "Pick <x> as a short random suffix that is not taken (bd show fails "
        "on it). Copy any of the parent labels you want with --labels."
    )
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": "deny",
        "permissionDecisionReason": reason,
    }}))
' 2>/dev/null

exit 0
