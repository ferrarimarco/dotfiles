---
name: coordinate-sessions
description: >-
  Work beside other agent sessions that share a Git checkout without carrying,
  unstaging, or rewriting their work. Use when `git status` or `git log` shows
  changes this session did not make, when a peer session sends a status query or
  another message, before an apply, deploy, or build that reads a working tree
  another session is editing, when the index holds another session's staged
  changes, when another session rewrote history, before rewriting commits a peer
  may have built on, or when a check reveals a defect in a peer's area or in a
  commit of this session that a peer may apply.
license: MIT
---

# Coordinate Sessions

Keep this session's commits, applies, and rewrites separate from the work of
other sessions in the same checkout, and tell peers what they need to know.

## Peers

- Answer a peer's status query in one line (theme, edited paths, planned
  applies).
- A defect a check reveals in a peer's area goes to that peer with the evidence
  and proposed fix, instead of fixing it yourself, unless the user directs
  otherwise.
- When a commit of yours carries a known defect or a pending fix, tell the peer
  whose apply will carry it which commit and when the fix lands, so it applies
  from the fixed tip or holds the apply.
- A peer's report that its run carried your change means verify on the hosts
  that the change took effect, not re-apply.

## Runs That Read the Working Tree

Before a state-changing run that reads the working tree (a playbook apply,
deploy, or installed build), list others' uncommitted changes under the paths it
reads; run from a worktree at the reviewed commit, or coordinate with peer
sessions (wait for acknowledgement that nothing is in flight and notify when
done), falling back to asking the user. A run from a dirty tree carries their
work to the hosts, and is reported as such.

## Commits Beside Another Session's Changes

- Generated output that a build produces from the working tree includes the
  uncommitted and untracked sources of every session: when the output must
  reflect committed sources only, build it in a temporary worktree checked out
  at the target commit.
- A partial commit that must leave another session's staged changes alone goes
  through a temporary index: set `GIT_INDEX_FILE` on each command that stages
  (`read-tree HEAD`, `apply --cached`, `update-index`) and on the `git commit`
  itself, which then commits that index, runs the hooks, and moves the branch
  without touching the shared index. Never export the variable around
  `git worktree add`, which writes the index it is given. Run the staged numstat
  check against the temporary index before committing. Then bring the shared
  index to the new tip for the committed paths only, after listing its staged
  paths (`git diff --cached --name-only`): for a path no peer staged,
  `git reset -- <path>`; for a path a peer also staged, the reset would silently
  unstage the peer's hunks, so stage the new tip's content plus those hunks
  instead (the working-tree file when it holds nothing else:
  `git update-index --cacheinfo "100644,$(git hash-object -w <path>),<path>"`)
  and confirm that `git diff --cached -- <path>` shows only the peer's hunks.
- For a file whose index content may differ from the patch's base (another
  session is editing it), prefer the prepared-copy route over a patch: a hunk
  with little context (`--unified=0` applied with `--unidiff-zero`, or a removed
  line that occurs more than once) can land on the wrong line when the index
  content moved, and the result still commits. Validate the staged blob before
  committing (`git show :<path>`, parsed or linted, with `GIT_INDEX_FILE` set
  when staging through a temporary index, or the shared index's blob is what
  gets checked).

## History Rewrites

- After another session rewrites history, verify your commits before building on
  them: use the reflog to find the commits they replace, and compare patches and
  messages with `git range-diff <old base>..<old tip> <new base>..<new tip>`,
  whose `=` rows mean identical patch, message, and author. When you are the one
  rewriting, state the replaced range and the new tip in your reply, and send
  them to the peers where the harness allows it: their notes and messages carry
  the old hashes.
- Before reporting that a peer's commit introduced a defect, read what that
  commit did to the file (`git diff <commit>^! -- <path>`): a diff of the
  working tree against the tip locates the fix, not the culprit, and an amend
  aimed at the wrong commit rewrites history twice.
- Re-read the branch tip immediately before a rewrite: commits a peer landed
  above the target after the plan was made turn the fixup into a rebase of their
  work. Prefer adding the fix as a new commit on top; a rewrite that replays
  their commits needs their or the user's agreement first, and proves with
  `git range-diff` that each comes through with its sources unchanged (generated
  output may legitimately differ), sending the replaced range and the new tip to
  the peers before moving the branch.
- A rewrite prepared in a worktree lands on the branch in the primary worktree
  with `git reset --keep <new tip>`, after confirming that `HEAD` is still the
  expected old tip: it updates only the files the rewrite changed, leaves other
  local and staged changes in place, and aborts when one of those files has
  local changes (save the diff first in that case). A mixed reset plus
  `git restore -- <paths>` also works, but it rewrites the shared index and
  unstages peers' changes.
