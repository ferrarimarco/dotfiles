---
name: github-actions-developer
description: >-
  Develop and review GitHub Actions workflows so that an untrusted branch cannot
  weaken them and a commit does not run them twice. Use when creating, updating,
  debugging, or reviewing a file under `.github/workflows`, a reusable workflow,
  a `uses:` reference, a `pull_request` or `pull_request_target` trigger, OIDC
  token claims such as `job_workflow_ref`, repository rulesets, `fetch-depth`, a
  CI job that diffs a pull request against its base, a workflow's triggers or
  path filters, duplicate runs and the cost of a workflow, an environment's
  protection rules, or a GitHub Pages deployment and its publishing source.
license: MIT
---

# GitHub Actions Developer

Write workflows whose third-party code is pinned, whose gates an untrusted
branch cannot edit, whose checkouts fetch only the history the job reads, that
run once per commit, and that publish a GitHub Pages site from a workflow.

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
- An environment's protection rules (a deployment branch policy, required
  reviewers) bind only the jobs that name that environment, and the name sits in
  the workflow file the branch edits. Before calling one the gate of a
  deployment, read what else the target checks: `actions/deploy-pages` lets a
  job name another environment (its readme at v5.0.1, "Security
  Considerations"), and the same readme says the Pages API validates the ref
  claim of the job's OIDC token, so only a run from a branch shows what is
  refused.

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

## Run Once per Commit

- **Limit `push` to the default branch when `pull_request` covers the rest:** an
  unfiltered `push` tests the head commit that the pull request's run already
  tests merged with its base, and its path filter is a two-dot diff between the
  pushed head and the previous one (workflow syntax reference), so a rebase can
  match the paths the base branch changed. What then gets no run: a branch
  without a pull request, a pull request with a merge conflict (events
  reference), and, with only `branches` defined, a tag push, so add `tags` where
  a workflow releases from them.
- **Before narrowing a trigger, compare what the remaining one covers:** diff
  the `paths` and each job's `if` between the events, since a narrower
  `pull_request` filter leaves its missing paths untested until the merge. The
  `branches` filters do not compare: on `pull_request` they match the branch a
  pull request targets.
- **Measure a workflow's cost over several runs before changing it:** group the
  recent runs by event and branch from `gh run list` with
  `--json event,headBranch,headSha`, where a commit with both events ran twice,
  and read job and step durations from the REST jobs endpoint of several runs,
  since one run may be the cold-cache case (`gh run view --json jobs` has job
  times but no step times at gh 2.23.0).

## Publish GitHub Pages from a Workflow

Read [references/pages.md](references/pages.md) before moving a GitHub Pages
site from a branch source to a workflow deployment.
