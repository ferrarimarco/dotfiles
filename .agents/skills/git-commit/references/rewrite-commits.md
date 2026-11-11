# Amend or Reword an Unpushed Commit

Read before changing the content or the message of an older unpushed commit.
Before a rebase, save the working tree diff outside the repository, and
afterward verify that the uncommitted changes survived. When the branch holds
commits this session did not make above the target, or the rewrite was prepared
in a worktree, follow the guidance for coordinating sessions in a shared
checkout before rewriting.

An interactive rebase needs a terminal only for its editors. To change an older
unpushed commit without one, record the change as a fixup commit and let a
non-interactive rebase fold it in:

```bash
# Content change: stage it, then
git commit --fixup=<commit>

# Message change: the fixup takes its message from the editor only (-m and -F
# are refused), on a template whose first line is "amend! <old subject>"; the
# editor script keeps that line and replaces the rest with the new message
NEW_MESSAGE=<clean message> GIT_EDITOR='sh -c "{ head -1 \"$1\"; echo; cat \"$NEW_MESSAGE\"; } > \"$1.tmp\" && mv \"$1.tmp\" \"$1\"" sh' \
  git commit --fixup=reword:<commit>

# --autosquash is a no-op without -i in git 2.39; a sequence editor that
# accepts the generated plan as is makes the interactive rebase run without a
# terminal. --autostash carries an uncommitted working tree across (its pop
# can conflict: save the diff first);
# --root replaces <commit>^ when the target is the root commit
GIT_SEQUENCE_EDITOR=true git rebase -i --autosquash --autostash <commit>^
```

The hooks run when the fixup commit is created (pre-commit on the content,
commit-msg on the `fixup!` or `amend!` subject), not during the rebase, so a
reworded subject still goes through the message validation of the Best Practices
in `SKILL.md` on its own. Verify afterward that `git rev-parse HEAD^{tree}`
equals the tree of the tip immediately before the rebase, fixup commits included
(always true when nothing conflicted), and that
`git range-diff <base>..<old tip> <base>..HEAD` marks only the targeted commit
as changed, with `=` on every other row. A `!` row passes only when its diff of
diffs touches nothing but context lines or generated files; any changed `+` or
`-` source line fails the check. The plumbing route (`git commit-tree` on the
same trees plus `git update-ref` guarded by the old tip) also works on a dirty
tree, but it runs no hook, so reserve it for a repository without them.
