---
name: github-actions-developer
description: >-
  Develop and review GitHub Actions workflows so that an untrusted branch cannot
  weaken them. Use when creating, updating, debugging, or reviewing a file under
  `.github/workflows`, a reusable workflow, a `uses:` reference, a
  `pull_request` or `pull_request_target` trigger, OIDC token claims such as
  `job_workflow_ref`, repository rulesets, `fetch-depth`, or a CI job that diffs
  a pull request against its base.
license: MIT
---

# GitHub Actions Developer

Write workflows whose third-party code is pinned, whose gates an untrusted
branch cannot edit, and whose checkouts fetch only the history the job reads.

## Pin Actions

Pin third-party actions to a full commit SHA with the release tag in a trailing
comment (`uses: owner/action@<sha> # v1.2.3`), resolving the SHA from the tag
rather than from memory.

## Enforce Gates from a Ref the Branch Cannot Edit

A sanitization step, policy check, or credential gate inside a workflow file
that runs from a feature branch or a `pull_request` merge ref can be modified or
deleted by the same branch it constrains. GitHub OIDC's `job_workflow_ref` claim
on a standalone branch or `pull_request` run resolves to that branch or
`refs/pull/<N>/merge`, not to the default branch.

- Run credential gates and mint credentials from a workflow definition fixed to
  a protected ref: a reusable workflow on the default branch matched by
  `job_workflow_ref` (removing `uses:` forfeits the token), or a target-branch
  trigger that never executes untrusted branch code or hooks with secrets or
  write tokens.
- Pin merge-blocking policy workflows in repository rulesets, so the branch
  cannot replace `uses:` with a passing stub of the same job name.
- When restoring control paths from `<base>` before reading a branch checkout,
  restore in no-overlay mode
  (`git restore --source=<base> --staged --worktree --`, its default, or
  `git checkout --no-overlay <base> --`) across the candidate paths present in
  `<base>` or `HEAD` (`git ls-tree --name-only <base> -- <paths>` and the same
  for `HEAD`, without trailing slashes, skipping the restore when none match),
  so paths added on the branch are removed while absent paths do not abort the
  command.

## Bound Checkout Depth to the Commits the Diff Reads

A pull-request job that checks out the synthetic merge commit
(`refs/pull/<N>/merge`, where `HEAD^1` is the base branch tip and `HEAD^2` the
pull request head) and only diffs files against the base tip gets the pull
request's net merge diff from `fetch-depth: 2` and `git diff HEAD^1 HEAD`,
without the full commit graph that `fetch-depth: 0` (even with
`filter: blob:none`) transfers on every push.

Deeper history is needed by jobs that walk the pull request's commits
(`git log`, commit linters), compute a merge base (`A...B` or `origin/<base>`),
or share the step unguarded with multi-commit `push` runs: `fetch-depth: 2`
grafts `HEAD` after its immediate parents (leaving `HEAD^2` parentless on pull
requests and `HEAD~1` parentless on `push`) and omits `origin/<base>`.
