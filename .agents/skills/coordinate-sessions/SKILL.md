---
name: coordinate-sessions
description: >-
  Work beside other agent sessions that share a Git checkout, or that each work
  in a Git worktree of one repository, without carrying, unstaging, or rewriting
  their work. Use when `git status` or `git log` shows changes this session did
  not make, when a peer session sends a status query or another message, before
  an apply, deploy, or build that reads a working tree another session is
  editing, when the index holds another session's staged changes, when another
  session rewrote history, before rewriting commits a peer may have built on,
  when a check reveals a defect in a peer's area or in a commit of this session
  that a peer may apply, or when this session runs in its own worktree: at its
  start, when its branch has to land on the default branch (a merge or a
  checkout refused because another worktree holds that branch), before it
  applies or deploys, and when it ends.
license: MIT
---

# Coordinate Sessions

Keep this session's commits, applies, and rewrites separate from the work of
other sessions in the same repository, and tell peers what they need to know.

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
- Set finished work aside on a branch, not in a stash: every session and
  worktree of the repository shares the one stash list, and a dropped entry
  survives only as an unreachable commit. Before deleting set-aside work, move
  the facts only it holds to the page that owns them.

## Runs That Read the Working Tree

Before a state-changing run that reads the working tree (a playbook apply,
deploy, or installed build), list others' uncommitted changes under the paths it
reads; run from a worktree at the reviewed commit, or coordinate with peer
sessions (wait for acknowledgement that nothing is in flight and notify when
done), falling back to asking the user. A run from a dirty tree carries their
work to the hosts, and is reported as such.

A run from a worktree (the session's own, or a temporary one at the reviewed
commit) does not carry a peer's uncommitted work, but it can still revert a
peer's change on the hosts: one a peer landed and applied after the worktree's
commit was created, or one a peer applied and has not landed. Before such a run:

- commit, after the usual proposal, so the run reads a clean tree;
- confirm that the commit contains the tip of the local default branch
  (`git merge-base --is-ancestor <default branch> HEAD`); when it does not,
  rebase and report the peers' commits that the run then carries to the hosts;
- send the peers a status query naming the run and its targets, and wait for
  each to answer that it has no run in flight there and no applied change that
  has not landed; notify them when done, and ask the user when a peer does not
  answer.

## A Session in Its Own Worktree

A harness can start a session in a Git worktree on a branch of its own, which
keeps its changes apart from the peers' by construction and leaves coordination
to the points where its work meets theirs. A worktree is an option, not a
requirement: sessions that share the main checkout follow the other sections.

- At the start, compare the branch with the local default branch
  (`git rev-list --left-right --count <default branch>...HEAD`): a harness may
  base the worktree on the remote default branch, which lacks the commits that
  wait unpushed on the local one. Fast-forward or rebase onto the local default
  branch before editing.
- To land, rebase onto the local default branch (with `--fork-point` when a
  rewrite replaced the commit the branch forks from, as the section on history
  rewrites describes), rerun the checks the rebase invalidated (rebuild
  generated output instead of merging it by hand), and hand over
  `git merge --ff-only <branch>`, to run in the checkout that holds the default
  branch, by the user or by a session started there, which includes a session
  that started in that checkout and created the worktree itself. A session that
  the harness started in the worktree does not move the default branch itself,
  by any command: Git's branch commands refuse a branch that another worktree
  holds, a harness may confine the session's Git to its worktree, and a direct
  ref update (`git update-ref`) leaves that checkout's index and files behind
  the branch.
- Before handing over the fast-forward merge, read the working tree of the
  checkout that holds the default branch: Git stops a merge when uncommitted
  changes there overlap the files it updates (`git-merge(1)`, pre-merge checks).
  Compare them (`git -C <checkout> status --short`) with the branch's paths
  (`git diff --name-only <default branch> HEAD`), and settle with the session
  that holds the overlap which lands first, since the later one rebases and
  rebuilds generated output; never stash or move its changes.
- Never complete a refused local operation another way, whether by a direct ref
  update or through the remote: a push to the remote default branch from the
  worktree bypasses the local default branch and the user's approval of the
  push. Push only the session's own branch, and only when asked.
- When the session ends, the harness may remove the worktree, and the removal
  deletes the branch with its commits (Claude Code asks whether to keep or
  remove a worktree that holds work, and leaves the worktree of a
  non-interactive run in place). Before the session ends, report whether the
  default branch contains its commits
  (`git merge-base --is-ancestor HEAD <default branch>`) and name those that
  have not landed, so the user can answer; leave the removal to the harness or
  the user. A temporary worktree the session created with `git worktree add`
  stays the session's to remove.

## Commits Beside Another Session's Changes

- A partial commit that must leave another session's staged changes alone goes
  through a temporary index: set `GIT_INDEX_FILE` on each command that stages
  (`read-tree HEAD`, `apply --cached`, `update-index`) and on the `git commit`
  itself, which then commits that index, runs the hooks, and moves the branch
  without touching the shared index. Never export the variable around
  `git worktree add`, which writes the index it is given. Before committing,
  list the shared index's staged paths (`git diff --cached --name-only`): they
  are the paths a peer staged. Run the staged numstat check against the
  temporary index, and commit. Then bring the shared index to the new tip for
  the committed paths only: for a path no peer staged, `git reset -- <path>`;
  for a path a peer also staged, the reset would silently unstage the peer's
  hunks, so stage the new tip's content plus those hunks instead:
  `git add -- <path>` when `git diff -- <path>`, run before the sync, shows only
  the hunks just committed, and a prepared copy staged with the path's own mode
  otherwise. Confirm that `git diff --cached -- <path>` shows only the peer's
  hunks.
- For a file whose index content may differ from the patch's base (another
  session is editing it), prefer the prepared-copy route over a patch: a hunk
  with little context (`--unified=0` applied with `--unidiff-zero`, or a removed
  line that occurs more than once) can land on the wrong line when the index
  content moved, and the result still commits. Validate the staged blob before
  committing (`git show :<path>`, parsed or linted, with `GIT_INDEX_FILE` set
  when staging through a temporary index, or the shared index's blob is what
  gets checked).
- A push of the shared branch publishes every unpushed commit up to its tip, a
  peer's included. Before handing a push over, fetch, list them
  (`git log origin/<branch>..<branch>`), and ask the peers whether theirs are
  ready. When a peer's commit above yours is not, the push of yours alone is
  `git push origin <commit>:refs/heads/<branch>`, which publishes that commit
  and its ancestors only (with the commit in a Zsh variable, brace it,
  `${commit}:refs/...`, since `$commit:r` applies a modifier); a peer's unready
  commit below yours has no such push, so wait for it or ask the user.

## History Rewrites

- When `git status` reports a rebase in progress (a detached `HEAD`, unmerged
  paths) that this session did not start, a peer is rewriting in the shared
  checkout: the working tree holds an intermediate state of the replay, so two
  reads of one file can disagree. Run no command that writes to the checkout,
  read `git reflog` for the range being rewritten, and ask the peer for the
  replaced range and the new tip.
- A peer that announces a rewrite below a commit you have not created yet goes
  first: an uncreated commit needs no replay, and a build made on the old tip
  stays valid when the trees are equal
  (`git rev-parse <old tip>^{tree} <new tip>^{tree}`).
- After another session rewrites history, verify your commits before building on
  them: use the reflog to find the commits they replace, and compare patches and
  messages with `git range-diff <old base>..<old tip> <new base>..<new tip>`,
  whose `=` rows mean identical patch, message, and author. When you are the one
  rewriting, state the replaced range, the new tip, and each branch that forks
  from the replaced range in your reply, and send them to the peers where the
  harness allows it: their notes and messages carry the old hashes.
- A branch that forks from a replaced commit is rebased with
  `git rebase --fork-point <default branch>`, in the worktree that holds it: Git
  looks for the fork point among the default branch's past tips in its reflog
  and replays only the commits after it. Without the option, the rebase replays
  the replaced commits too: those the rewrite changed conflict, and those it
  dropped come back (`git-rebase(1)`, on recovering from an upstream rebase).
  First run `git merge-base --fork-point <default branch>` and list
  `git log --oneline <fork point>..HEAD`. When the list lacks a commit of the
  branch (one that was once a tip of the default branch, which the rebase would
  drop without a message), or the command prints nothing (the fork commit was
  never a tip, or its reflog entry expired) and the option would silently act as
  a plain rebase, name the parent of the branch's first own commit instead:
  `git rebase --onto <default branch> <parent>`.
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
- A mixed reset that takes a peer's commit off the branch (so the peer can amend
  it) leaves that commit's changes in the shared checkout as modified and
  untracked files, and Git refuses the later fast-forward over them. Compare
  each leftover with the commit (`git diff <commit> -- <path>` for a tracked
  file; for an untracked one, `git hash-object <path>` against
  `git rev-parse <commit>:<path>`), restore the tracked ones that match, and
  delete an untracked one only on the user's word.
- A rewrite prepared in a worktree lands on the branch in the primary worktree
  with `git reset --keep <new tip>`, after confirming that `HEAD` is still the
  expected old tip: it updates only the files the rewrite changed, leaves other
  local and staged changes in place, and aborts when one of those files has
  local changes (save the diff first in that case; when the local changes are
  the new tip's own content, so that `git diff <new tip> -- <paths>` prints
  nothing, restore those paths first). A mixed reset plus
  `git restore -- <paths>` also works, but it rewrites the shared index and
  unstages peers' changes.
