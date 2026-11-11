# Saved Memories

Read when the harness announces a memory store for the current project.

## Locate the Store

The store is managed by the harness, not version-controlled, and not shared
across machines or agents. Locate it from the harness's own context rather than
by guessing a path, and edit memories at their real home-directory location.
Claude Code announces the path in its system prompt
(`~/.claude/projects/<project>/memory/`), with `MEMORY.md` as the index and one
Markdown file per memory carrying `name`, `description`, and `metadata.type` of
`user | feedback | project | reference`.

## Classify Each Memory

Read `MEMORY.md` and every memory file it lists. If the memory directory or
`MEMORY.md` does not exist, state that and skip the memory steps.

- **Promote** a memory that encodes a durable rule about how the agent should
  work: typically `feedback` and `user` types, or `project` memories that state
  standing policy rather than point-in-time status. A promoted memory is a
  signal: it goes through the filter and the routing like one from the session.
- **Retire** a memory whose content no longer holds.
- **Transfer** the project state a memory records (a rollout's progress, paused
  work, incident history, measurements) to the project's knowledge base when the
  project has one (status tables, todo items, guides): the store is unversioned
  and every session rewrites it, so state kept there drifts from the repository.
  Transferred state is not a signal: it skips the filter and goes to the
  project's operational artifacts and nowhere else. Leave in the memory only
  what that repository must not hold (a private identifier), with a pointer to
  where the rest went.
- **Trim** a `MEMORY.md` line that carries state to a one-line pointer: the
  index loads into every session.
- **Keep** a memory that is machine-specific or an external reference
  (`reference` type), and project state when the project has no knowledge base.
  These are facts, not rules.

The plan lists every memory to delete or rewrite and every `MEMORY.md` line to
trim, with its rationale.

## Apply

- Remove a promoted or transferred memory only after its rule or state is
  written to the destination file, in the same apply step: delete the memory
  file and its `MEMORY.md` line.
- Rewrite a memory that keeps a remainder (state with no home in a repository, a
  private identifier) to hold only that and note where the rest went. Then
  re-read it, and its `MEMORY.md` line, against the destination: a fact the
  destination holds is removed, not repeated, and the commit history counts as a
  destination for what it records.
- Leave the other memories untouched, apart from a `MEMORY.md` line the plan
  trims.
