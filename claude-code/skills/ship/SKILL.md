---
name: ship
description:
  Use when the user types /kix:ship, or asks to put the current branch's work on
  the default branch ("manda pra main", "mergear na main", "sobe pra main",
  "ship"), or when another skill needs the branch's commits in the default
  branch.
---

# Ship to the default branch

"Merge into main" means GitHub's **rebase and merge**, done in two parts: the
`kix:preflight` skill rebases the branch onto the default branch and reviews
it, and ship only fast-forwards the default branch to the checked branch — no
merge commit, flat history. Ship never reviews on its own; it runs
`kix:preflight` for that. The one rebase it does itself is when `<default>`
moves after the preflight (steps 3 and 4).

**Language.** Reply in the language the user is speaking.

**No progress lines.**

**Default branch.** Never assume `main`:

```bash
git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null \
  || { git remote set-head origin --auto >/dev/null && git symbolic-ref --short refs/remotes/origin/HEAD; }
```

Below, `<base>` is that ref (e.g. `origin/main`) and `<default>` is the branch
name without `origin/`.

## Steps

1. **Preflight.** Run the `kix:preflight` skill, every time — even when every
   check is fresh (preflight skips them then, but still rebases and checks the
   branch again). Its verdict decides:

   - **Changed** or **Open** → stop here. Preflight already told the user what
     to do; add nothing, ship nothing.
   - **Clear** → go on.

   A clear branch with no commits past `<base>` (`git rev-list --count
   <base>..HEAD` prints `0` — e.g. a session that only wrote bd issues) has
   nothing to ship: say `0 commits — <default> unchanged` and stop. Never ask
   to ship an empty range.

2. **Confirm.** Show the branch diff from `<base>` the way `kix:preflight`'s
   _Showing the diff_ says — with Chonk (`chonk-review` is not `skip`), first
   run `chonk review` and listen as its _Chonk_ says, even when preflight just
   opened it, since nothing shows the user looked; then the compare link, in
   the reply, never in the question. When `chonk-review` reads `finding`, add
   its detail on a line of its own ("Chonk: <detail>"), so the user knows what
   to finish there before answering. Then ask in plain text at the end of the
   reply, never AskUserQuestion, the recommended answer first and marked
   `(recommended)` after its word, and end the turn:

   ```
   **Reviewed — can I ship?**

   - **ship** (recommended) — not a merge: no merge commit. The branch was already rebased onto `<default>`, so its commits land on top of it as they are — flat history.
   - **not yet** — you still have other things to do in this session.
   ```

   Anything but a clear yes to ship → stop.

3. **Gate.** Right before pushing, recheck — the user may have taken a while:

   ```bash
   KIX_FETCH_TTL=0 preflight-checks --format tsv
   ```

   When `behind-default-branch` reads `finding`, `<default>` moved since the
   preflight: the user doesn't review `<default>`'s commits, so don't ask.
   Rebase with `kix:rebase ? <default>` (the way `kix:preflight`'s step 1 does,
   conflicts included: the user answers each one, and stopping at one ends the
   ship), push the branch the way `kix:preflight`'s step 1 does (a force only
   when origin already has the branch), say nothing about it when it went
   through, and run the recheck again. A clean rebase keeps every check fresh
   (kxa-xsh); a commit a conflict rewrote stales `diff-review`, and the gate
   below stops on it. One rebase per ship: when `<default>` moved again by the
   second recheck (another session shipping), the gate below stops on
   `behind-default-branch` instead of rebasing again.

   Stop unless `uncommitted-changes` is `pass`, `behind-default-branch` is
   `pass`, `diff-review` is `fresh` or `skip`, `findings-leftovers` is `pass`,
   `unreviewed-bead-changes` is `pass` or `skip`, and `chonk-review` is not
   `finding` — the user's "ship" answer doesn't prove they reviewed in Chonk;
   Chonk's saved review does. `unknown` (Chonk's database can't be read) goes
   by that answer: say in one line that Chonk's review couldn't be read. The
   stop message lists which of them failed. After the ⚠️ block, say in the
   reply what changed since the preflight (uncommitted changes / diff not
   reviewed / open findings / bead changes not reviewed / not reviewed in
   Chonk: its detail) with the branch diff from `<base>` as its link — and on
   `chonk-review`, run `chonk review` again as `kix:preflight`'s _Chonk_ says —
   then ask "Run `<command>` again?" with `kix:preflight`'s _Verdict_
   **changed** rerun options (**reviewed** · **skip review** · **not now**) —
   this stop opens no diff page; on **skip review**, the ⚠️ item names the
   branch range `<base>..HEAD`, and the rerun's gate lets a `chonk-review`
   `finding` through. `<command>` as _Verdict_ defines it (`/kix:close` when
   close called ship). Never review here to fix it.

4. **Push and check**, in one call:

   ```bash
   old=$(git rev-parse <base>) \
     && git push origin HEAD:<default> && git push -u origin HEAD \
     && git fetch origin && git merge-base --is-ancestor HEAD <base> && echo IN_DEFAULT \
     && git log --oneline "$old..HEAD"
   ```

   The push to `<default>` is a fast-forward. If it is rejected, `<default>`
   moved: back to step 3, which rebases and rechecks without asking unless this
   ship already rebased once. On `<default>` itself (no branch), the push is
   just `git push`. Report the commits that landed.

## Common mistakes

- Skipping preflight because every check is already fresh.
- Going past a **changed** or **open** verdict.
- Reviewing from ship itself instead of through preflight, or merging the
  default branch.
- Asking the user to review `<default>`'s new commits instead of rebasing onto
  them.
- Pushing without the "Ship" answer.
- Shipping with a stale `diff-review` or open findings.
- Shipping on a "ship" answer while `chonk-review` reads `finding`.
- Showing a link to Chonk instead of running `chonk review`.
- Hardcoding `main` instead of the detected default branch.
- Force-pushing the default branch — never.
