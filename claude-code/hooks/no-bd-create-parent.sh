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


def tokens(text):
    lex = shlex.shlex(text.replace("\\\n", " "), posix=True,
                      punctuation_chars="();<>|&\n`")
    lex.whitespace = " \t\r"
    lex.whitespace_split = True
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
        # the subcommand is the first word after bd that is not a flag, or
        # the second when a global flag (--db <path>) took the first
        words = [k for k, t in enumerate(rest) if not t.startswith("-")][:2]
        sub = next((k for k in words if rest[k] in ("create", "new")), None)
        if sub is None:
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
