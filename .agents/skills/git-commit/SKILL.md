---
name: git-commit
description: >-
  Execute Git commit with conventional commit message analysis, intelligent
  staging, and message generation. Use when user asks to commit, amend, fix up,
  or reword a commit, rebase a branch, commit changes, create a Git commit, or
  mentions /commit.
license: MIT
metadata:
  source: https://github.com/github/awesome-copilot/blob/main/skills/git-commit/SKILL.md
---

# Git Commit with Conventional Commits

Create Conventional Commits (`<type>[optional scope]: <description>`, an
optional body, optional footers) from the actual diff. A breaking change carries
`!` after the type or scope (`feat!: remove deprecated endpoint`) or a
`BREAKING CHANGE:` footer.

## Workflow

### 1. Analyze Diff

Read the staged diff when files are staged, the working tree diff otherwise, and
check `git status --porcelain` for untracked files and changes you did not make.

### 2. Stage Files (if needed)

Stage the exact paths of each commit. Interactive staging (`git add -p`) needs a
terminal. To stage part of a file without one, write the intended content to the
index, or apply a partial patch to it:

```bash
# Stage the content of a prepared copy of the file, with the mode the path
# has in `git ls-files -s <path>` (100644 for a new regular file)
git update-index --cacheinfo "<mode>,$(git hash-object -w <copy>),<path>"

# Stage a patch that contains only the hunks to commit
git apply --cached <patch>
```

A path whose deletion is already staged matches no pathspec for `git add`: leave
it out of the path list, since the deletion is already in the index. When the
index content may differ from the patch's base, or the index holds changes
another session staged, follow the guidance for coordinating sessions in a
shared checkout before staging.

When generated output is committed together with its sources, regenerate it for
each commit so that every commit is consistent on its own. Generated output that
a build produces from the working tree includes the uncommitted and untracked
sources of every session: when the output must reflect committed sources only,
build it in a temporary worktree checked out at the target commit.

**Never commit secrets** (.env, credentials.json, private keys).

### 3. Generate Commit Message

Analyze the diff to determine:

- **Type**: What kind of change is this?
- **Scope**: What area/module is affected?
- **Description**: One-line summary of what changed (present tense, imperative
  mood). The whole subject, including type and scope, must not exceed 50
  characters.
- **Body**: none when the subject says it all. Otherwise one short paragraph,
  about 60 words at most: the problem or constraint the diff does not show, with
  the occurrence that exposed it (what failed, and where). Leave out what the
  diff shows, the review or investigation that found the problem, bookkeeping
  the diff carries (closed todo items, updated tables), and test or apply
  results, which belong in the proposal unless the repository defines a trailer
  for them. Wrap every line at 72 characters.
- **Footers**: reference issues after an empty line: `Closes #123`, `Refs #456`.
  Keep hash issue references (`#123`, `owner/repo#123`), footer keywords, and
  lines starting with a word or hyphenated token followed by a colon and a space
  (`Note: ...`, `configured: ...`) out of the body (reword or rewrap them, or
  omit the hash sign): commitlint parses the first match and everything after it
  as the footer and warns about a missing empty line. Validate with the
  repository's commit linter to be sure.

### 4. Execute Commit

Write a multi-line message without a terminal through a quoted heredoc:

```bash
git commit -m "$(cat <<'EOF'
<type>[scope]: <description>

<optional body>

<optional footer>
EOF
)"
```

### 5. Amend or Reword an Unpushed Commit

Before a rebase, or to change the content or the message of an older unpushed
commit without a terminal, read
[references/rewrite-commits.md](references/rewrite-commits.md).

## Best Practices

- **Propose before executing**: propose the commit split (files per commit) and
  full messages, leaving unrelated in-progress changes out, and wait for
  approval. Give each proposed commit an identifier unique across the
  repositories in the proposal (for example, `H1` and `D1`) so partial approvals
  are unambiguous; when the user reviews commits one at a time, an approval
  covers only the commit under review: create it and stop. Say where the change
  sits (the working tree of which checkout, a worktree, or a branch) and the
  command that shows it.
- **Stage the exact paths of the approved commit**: never stage a directory
  wholesale when it may contain generated output or another session's work, and
  confirm the staged diff stat matches the proposal before committing: compare
  `git diff --cached --name-only` with the proposal's paths and stop on any
  other path, which is another session's staged work and makes the commit go
  through a temporary index, as the guidance for coordinating sessions in a
  shared checkout describes. Check it with
  `git diff --staged --numstat --no-renames`: with `diff.renames = copies` in
  the user's gitconfig, copy detection pairs a new generated file with a similar
  file modified in the same change and reports the difference between them as
  deletions.
- **Validate messages before proposing them**: when the repository lints commit
  messages, run each proposed message through that linter, with the repository
  configuration, before presenting the proposal. A lint run after committing
  finds a failure too late, and may only check the last commit of a batch while
  CI checks all the pushed commits. When the linter configuration changes,
  validate all the unpushed commits against it before pushing.
- **Push in two steps around a linter change that older commits fail**: the
  alternative to rewording those commits, where CI lints only the commits of a
  pushed range, with the configuration at its tip. The commits below the change
  go out first, in a push that ends below the change. Let that push's lint run
  complete before the next push: a concurrency group with `cancel-in-progress`
  cancels it when a newer run for the same ref starts (workflow syntax
  reference, `concurrency`), and the range then gets no verdict.
- **Wait for running verification gates**: if approval to commit arrives while a
  verification gate (linter, build, test suite) is still running, execute the
  commit only after the gate passes, and report the gate verdict together with
  the commit result.
- One logical change per commit.
- **Offer the fold first for a follow-up to an unpushed commit**: when a change
  belongs to the unit of a commit that the remote tip does not contain (read the
  tip first), propose folding it in (a fixup commit and an autosquash), with a
  new commit as the alternative. When a peer's commit sits above the target, a
  fold replays it, and the guidance for coordinating sessions in a shared
  checkout decides instead.
- **Lint a commit that adds files before offering the push** when the
  repository's linter reads tracked files only: the pre-commit lint never saw
  them, so the commit's own lint run is the first, and a finding there is fixed
  by amending before the push rather than by a commit after it.

## Git Safety Protocol

- Never update the Git configuration.
- Never skip hooks (`--no-verify`) unless the user asks.
- Never force push to the default branch.
- If a commit fails because of a hook, fix the cause and create a new commit;
  don't amend.
- In a containerized or volume-mounted sandbox, a container running as root may
  change the ownership of Git control files (`.git/config`, `.git/index`). When
  a commit fails with `Permission denied`, run `ls -la .git/` and report the
  ownership to the user so they can restore it (for example with `chown`).
