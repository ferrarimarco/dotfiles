---
name: capture-learnings
description: >-
  Distill durable lessons from the current session and saved memories into
  version-controlled agent configuration: global and project AGENTS.md files and
  skills, promoting graduated memories, transferring the project state they hold
  to the project's knowledge base, and removing them afterward. Use when the
  user asks to capture learnings, improve agent instructions or skills, promote
  or clean up memories, or invokes `/capture-learnings`.
license: MIT
---

# Capture Learnings

Turn what a session taught into durable, version-controlled instructions. The
output is a set of tightened AGENTS.md files and skills, project state
transferred from memories to the project's knowledge base, and a cleaned-up
memory store; the process is analyze, verify, propose, wait for approval, apply,
then review.

## 1. Resolve the Configuration Layout

Never assume where the dotfiles repository is checked out; resolve it at
invocation time from the global instructions file, which every harness links:

```sh
git -C "$(dirname "$(realpath ~/.agents/AGENTS.md)")" rev-parse --show-toplevel
```

- `~/.agents/AGENTS.md`: global instructions loaded by all agents. Resolve with
  `realpath ~/.agents/AGENTS.md`.
- `~/.claude/CLAUDE.md`: Claude-specific entry point that references
  `~/.agents/AGENTS.md` and holds only rules specific to Claude.
- `<root>/.agents/skills`: one directory per skill, each with a `SKILL.md`.
  `~/.claude/skills` links to it where Claude Code is installed; use
  `realpath ~/.claude/skills` as a cross-check when it exists.
- `<project>/AGENTS.md` and `<project>/.agents/skills`: project-specific rules
  and skills in the repository being worked on, if present. If the project has
  only a `CLAUDE.md` (or `.claude/skills`), treat it as the project file or
  skills directory; if it includes another file, edit the included file.
- Per-project memories: a store the harness manages for the current project, not
  version-controlled and not shared across machines or agents. Locate it from
  the harness's own context rather than by guessing a path; if the harness
  announces no store, treat it as absent. Edit memories at their real
  home-directory location. Claude Code announces the path in its system prompt
  (`~/.claude/projects/<project>/memory/`), with `MEMORY.md` as the index and
  one Markdown file per memory carrying `name`, `description`, and
  `metadata.type` of `user | feedback | project | reference`.

For global configuration, edit only the resolved files inside the dotfiles
checkout, or a worktree of that repository when step 8 calls for one. Never
replace a symlink with a regular file, and never edit an unlinked copy under the
home directory.

## 2. Mine the Session for Signals

Review the conversation (including this capture run itself) for:

- user corrections, and rejected or interrupted tool calls;
- questions the agent had to ask, mistakes caused by missing, ambiguous, or
  contradictory instructions, and workflow steps or environment quirks learned
  the hard way;
- statements the agent made and corrected later, or disproved during this run
  (an attribution, a count off the wrong listing, a "nothing changed"), with the
  check that would have caught each one first;
- detection and recovery gaps: an incident monitoring missed or caught late, or
  a recovery a runbook step would have shortened (note whether the check existed
  before the fix, since a check added with the fix never saw the real failure);
- test fixtures or CI matrices that never exercise a code path real data uses;
- review gaps in code or document reviews: external reviewer or bot comments the
  agent's review missed, delegated-review findings on the agent's output that
  its self-check missed, and ad-hoc findings not yet covered by existing skills
  or instructions;
- later corrections to rules earlier capture runs wrote (shown in the target
  file's commit history), which are signals about this skill's process as well
  as the target.

Route lessons from this run itself (conventions looked up, rules rewritten after
a check) and any signal kind that matched no bullet above or no destination in
step 5 to this skill rather than dropping them.

## 3. Review Saved Memories

Read the current project's `MEMORY.md` and every memory file it lists. If the
memory directory or `MEMORY.md` does not exist, state that and skip this step.

- **Promote** a memory that encodes a durable rule about how the agent should
  work: typically `feedback` and `user` types, or `project` memories that state
  standing policy rather than point-in-time status.
- **Retire** a memory whose content no longer holds; list it in the plan for
  deletion.
- **Transfer** the project state a memory records (a rollout's progress, paused
  work, incident history, measurements) to the project's knowledge base when the
  project has one (status tables, todo items, guides): the store is unversioned
  and every session rewrites it, so state kept there drifts from the repository.
  Leave in the memory only what that repository must not hold (a private
  identifier), with a pointer to where the rest went.
- **Trim** a `MEMORY.md` line that carries state to a one-line pointer: the
  index loads into every session.
- **Keep** a memory that is machine-specific or an external reference
  (`reference` type), and project state when the project has no knowledge base.
  These are facts, not rules.

## 4. Filter for Durability

Propose only lessons that generalize beyond the session; state transferred out
of a memory in step 3 is not a lesson and skips this filter. Discard:

- one-off facts, or anything derivable from a repository's own code or docs;
- anything already covered by existing instructions: search every destination in
  step 5 (each skill's `references/` included, and for a project-routed rule the
  project's guides its `AGENTS.md` points to) first, and extend the home found
  rather than opening a second one; a covering rule the session (or this run)
  failed to apply is a reachability gap, fixed by adding the check to the step
  where the agent was working;
- anything the session already captured in a project's knowledge base (guides,
  specifications, todo items): verify it landed where the next change is written
  against (the reference pattern, guide, or convention list), not only inside an
  incident's own section.

Capture project-routed lessons during the session, in the project's own
knowledge base, while the context is fresh; propose uncaptured project-specific
lessons for `<project>/.agents/skills`, `<project>/AGENTS.md`, or project
documentation alongside cross-project lessons, even when the project checkout is
on an in-flight branch or pending changelist. Check the target files' recent
history and working tree for capture edits from concurrent sessions, and
reconcile instead of duplicating.

## 5. Route Each Finding

Route each session finding and promoted memory to the first matching destination
in this priority order, never to both a skill and `AGENTS.md`:

1. An existing skill for that task type: `<project>/.agents/skills/*` for a
   repository-specific convention, or `<root>/.agents/skills/*` when it holds
   across repositories, never both. When a lesson spans a technology skill and
   an operational skill, the procedure goes in one of them only. Within a skill,
   put walkthroughs and code blocks in the `references/` file for that subtopic
   (adding one when none exists) and keep `SKILL.md` to a pointer. An agent that
   skipped monitoring the project already had is an instruction gap, not a
   monitoring gap.
2. The project's `AGENTS.md`, for cross-task rules specific to one repository.
3. The global `~/.agents/AGENTS.md`, only for rules that apply across all
   projects and fit its existing sections.
4. A new skill, only when a recurring task type has no home; propose its name
   and description in the plan. Whether or not one is proposed, the plan names
   the task types the session performed that no skill covers, so the decision is
   visible and recurrence can be judged across runs.
5. `~/.claude/CLAUDE.md`, only for rules specific to Claude Code.
6. The project's operational artifacts (alert rules, runbooks, todo items,
   status tables), through the project's pipeline, when the lesson is a check or
   procedure the project should run rather than an agent rule. State transferred
   out of a memory in step 3 goes here and nowhere else.

A defect in how a lesson was captured or routed is a separate finding, routed to
this skill; the lesson itself takes its own route.

## 6. Verify Each Proposed Rule

- Search the destination and the global instructions for overlapping or
  interacting rules, and for a term the new rule reuses with another meaning,
  and read the destination section whole, naming the bullets on the same
  directive or topic: a new bullet on a directive or topic the section already
  covers merges into that bullet, and an accreted section gets a rewrite instead
  of a new bullet when its bold lead still describes the merged text (a lesson
  the lead does not describe gets its own bullet beside it); resolve a
  contradiction with an existing rule before the plan, by default in the new
  rule. Write each rule as condition, mechanism, and action, with at most a
  parenthetical example, and check it against the as-built design it touches (a
  unit's comment, a role's documented decision) before proposing it; the session
  narrative, its figures and dates included, stays in the plan's rationale
  column. Before placing a hunk, print the bullet that will follow it: a
  neighbor that opens with a positional reference ("The same rule", "the bullet
  above") binds to whatever precedes it, so the insertion goes elsewhere or the
  neighbor gets a self-contained lead in the same hunk.
- Check any claim about a tool's or module's behavior against its source or
  documentation at the version in use, separating what a CLI wrapper transforms
  from what the underlying tool or API returns, and name the responsible
  component. The evidence is a source the run itself read: a reviewer's or a
  subagent's summary of a document is a claim to check, not evidence; when the
  tool's documentation is not installed, fetch it rather than write from the
  observation. Label an observed, undocumented behavior as observed, naming the
  version and the check that confirms it.
- Propose a workaround only after checking the tool for a native option.
- Write a tendency as a tendency, with how to check the specific case, and gate
  a provider- or topology-specific check (such as separate credential and
  billing accounts) on the condition where it applies, never as a universal.
- Scope workflow steps with non-trivial token or time cost (such as subagent
  passes) to the cases where they pay off, skipping trivial work.
- Test each rule against its motivating example and the neighboring case the
  next agent meets (a second host behind the same probe, an unloaded unit, a
  path present on only one ref or neither), running prescribed local commands on
  a scratch fixture when practical; scope down or state the boundary of any rule
  that silences, deletes, reports, or breaks more than its example.
- Keep rules routed to the public dotfiles (`~/.agents/AGENTS.md` and
  `<root>/.agents/skills/*`) generic, omitting internal corporate hostnames,
  URLs, package names, identifiers, and wrapper-specific output tokens.
- Follow the repository's skill conventions (`AGENTS.md`, `README.md`) when
  creating or extending a skill: verify that `description` triggers on every
  task the body covers, reconcile the purpose statement, directives, and
  workflow steps when the scope widens, and keep the `README.md` catalog entry
  aligned.

## 7. Present the Plan and Wait

The plan presented for approval must list:

- the proposed edits, per target file: the proposed text as a unified diff hunk
  whose context lines show its placement, followed by one table row per hunk
  with two columns, its rationale (the session event or memory) and its evidence
  (source file and version read, command run, or "expectation"); a hunk that
  extends an existing bullet states in its row that the bold lead still
  describes the merged text and whether the rule is an absolute or a tendency
  with its check; each finding appears under one file only, a move as a hunk in
  the source and one in the destination sharing one row, placed under the
  destination;
- the memories to delete or rewrite afterward and the `MEMORY.md` lines to trim,
  as a table with two columns: the action and its rationale.

## 8. Apply the Approved Plan

- Edit in place in the target file's imperative, concise style, giving unrelated
  lessons in the same section their own bullet with a bold lead and no
  positional reference to a neighbor ("the bullet above"). A net line-count
  reduction is a valid outcome.
- Remove a promoted or transferred memory only after its rule or state is
  written to the destination file, in the same apply step: delete the memory
  file and its `MEMORY.md` line, or rewrite a memory that keeps a remainder
  (state with no home in a repository, a private identifier) to hold only that
  and note where the rest went, then re-read it against the destination: a fact
  the destination holds is removed, not repeated, and the commit history counts
  as a destination for what it records. Re-read the memory's `MEMORY.md` line
  with it. Leave the other memories untouched, apart from a `MEMORY.md` line the
  plan trims.
- Check each repository's working tree before editing: defer or coordinate
  around uncommitted changes from other sessions, and when the active checkout
  holds an unrelated in-flight branch or pending changelist, apply in a separate
  worktree or workspace unless the user directs folding the edits into it.
- Route edits to a project's own files through that repository's validation
  pipeline and commit conventions; dotfiles edits follow the dotfiles flow. Run
  the formatter before review and inspect its diff (a rewrite beyond the edited
  lines, such as a list turned loose by a stray empty line, is a structural
  defect to fix), then run the repository's linter and verify any automatic fix
  in context.
- A change to a skill's procedure that claims a new behavior (a step now
  reached, a plan now proposed) is verified by a skill ablation test (the
  pre-edit against the post-edit skill on one seeded prompt, criteria fixed
  first) after the review below has landed its fixes and before the commit is
  proposed, not by argument; a fact or wording edit needs no run.

After applying a non-trivial change (new rules, rewritten sections, or a new
skill), have a fresh subagent or the harness's code review check the diff across
every edited repository (including runbooks and todo items) against steps 6 and
8, the tool's source or docs at the version in use, and, where existing rules
were merged or rewritten, for qualifiers, conditions, scope, and version
evidence the rewrite dropped. The brief asks the reviewer to tag each finding
with the step 6 or step 8 rule it violates, if any. A tagged finding is a
capture defect whatever its severity, since the rule existed and the run skipped
it; an untagged finding about the lesson's substance is a lesson defect. Fix
both in the target file, then propose the capture defects as a follow-up plan
for this skill in the step 7 format, with the review log as evidence and the
check added to the step where the run was working, as step 4 prescribes,
awaiting approval. The review report is the only record of these defects, since
the fix lands before any commit and the commit history never shows them. Do not
commit unless asked.
