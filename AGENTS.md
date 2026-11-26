# AI Agent Instructions

@./.agents/AGENTS.md

## Repository rules

### Dotfile packages

- Dotfiles live under `packages/<package>/` mirroring `$HOME` paths, except
  `.agents/`, `.editorconfig`, and `.gitattributes`, which remain at the
  repository root and are linked by `scripts/dotfiles.sh`.
- Manage `$HOME` symlinks via `make link` (reconciles severed symlinks and links
  packages), `make check` (`make status`), and `make unlink`.

### Agent skills

- Skills live in `.agents/skills/<name>/SKILL.md`, one directory per skill.
- When adding a skill, add a one-line entry to the "Agent skills" section of
  `README.md` under the matching category, keeping categories and entries in
  alphabetical order.
- Create only the files in this repository. `make link` symlinks the whole
  skills directory into the home directory, so a new skill needs no linking;
  never create or repair home-directory symlinks manually.
- Frontmatter values: `license: MIT`, and `metadata.source: <url>` when the
  skill is adapted from external material.

### Formatting and linting

- Run `./scripts/lint.sh format [paths...]` to format files with `prettier` and
  `shfmt`, `./scripts/lint.sh fix` to run Super-Linter in fix mode, and
  `./scripts/lint.sh lint` to run the agent configuration size check and
  Super-Linter locally. `./scripts/lint.sh lint-agent-config` runs the size
  check alone; its ceilings are set beside the check in `scripts/lint.sh`.
