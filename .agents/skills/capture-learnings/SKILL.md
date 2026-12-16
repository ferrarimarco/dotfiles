---
name: capture-learnings
description: >-
  Distill durable lessons from the current session, or from several sessions
  that one of them collects, and saved memories into version-controlled agent
  configuration: global and project AGENTS.md files and skills, promoting
  graduated memories, transferring the project state they hold to the project's
  knowledge base, and removing them afterward. Use when the user asks to capture
  learnings, improve agent instructions or skills, promote or clean up memories,
  or invokes `/capture-learnings`, and when a peer session asks this one for its
  capture plan.
license: MIT
---

# Capture Learnings

Turn what a session taught into short, version-controlled rules, and leave every
file the capture touches no larger than its ceiling. Terms: a signal is an event
in the session, a lesson is a signal that passes the filter, a rule is the text
written to a destination.

```text
- [ ] 1. Resolve the configuration layout
- [ ] 2. Mine the session for signals
- [ ] 3. Review saved memories (when a store exists)
- [ ] 4. Filter the signals into lessons
- [ ] 5. Route each lesson to one destination
- [ ] 6. Write and verify each rule
- [ ] 7. Present the plan and wait for approval
- [ ] 8. Apply, format, and lint until clean
- [ ] 9. Review (non-trivial changes), then test skill procedure changes
```

When the user asks one session to collect the learnings of several, or a peer
session asks this one for its capture plan, read
[references/multi-session.md](references/multi-session.md) first.

## 1. Resolve the Configuration Layout

Never assume where the dotfiles repository is checked out; resolve it from the
global instructions file, which every harness links, in two plain commands:

```sh
realpath ~/.agents/AGENTS.md
git -C <directory of the printed path> rev-parse --show-toplevel
```

When the session runs in a worktree of that repository (the printed path lies in
the checkout that `git worktree list` shows first, and the session's directory
does not), skip the second command: the worktree is the checkout to edit
(`git rev-parse --show-toplevel`, without `-C`).

- `~/.agents/AGENTS.md`: global instructions loaded by all agents.
- `~/.claude/CLAUDE.md`: references the global file and holds only rules
  specific to Claude Code.
- `<root>/.agents/skills`: one directory per skill. `~/.claude/skills` links to
  it where Claude Code is installed; use `realpath ~/.claude/skills` as a
  cross-check when it exists.
- `<project>/AGENTS.md` and `<project>/.agents/skills`: rules and skills of the
  repository being worked on. A project with only a `CLAUDE.md` or
  `.claude/skills` uses those; when the file includes another, edit the included
  file.

For global configuration, edit only the resolved files inside the dotfiles
checkout, or a worktree of it when step 8 calls for one. Never replace a symlink
with a regular file, and never edit an unlinked copy under the home directory.

## 2. Mine the Session for Signals

Review the conversation, this capture run included, for:

- user corrections, and rejected or interrupted tool calls;
- questions the agent had to ask, mistakes caused by missing, ambiguous, or
  contradictory instructions, and workflow steps or environment quirks learned
  the hard way;
- statements the agent made and later corrected or disproved (an attribution, a
  count off the wrong listing, a "nothing changed"), with the check that would
  have caught each one first;
- sentences on how a tool behaves that the session wrote into committed pages,
  which step 6 verifies like a new rule;
- detection and recovery gaps: an incident monitoring missed or caught late, or
  a recovery a runbook step would have shortened (note whether the check existed
  before the fix, since a check added with the fix never saw the real failure);
- test fixtures or CI matrices that never exercise a code path real data uses;
- review gaps in code or document reviews: external reviewer or bot comments the
  agent's review missed, delegated-review findings its self-check missed, and
  ad-hoc findings no skill or instruction covers;
- later corrections to rules earlier capture runs wrote (the target file's
  commit history shows them), which are signals about this skill's process too.

A signal about this run itself, or one that matches no bullet above or no
destination in step 5, is kept as a signal for this skill rather than dropped.

## 3. Review Saved Memories

When the harness announces a memory store for the project, read
[references/memories.md](references/memories.md) and classify every memory as it
says. With no store, state that and skip this step.

## 4. Filter the Signals into Lessons

A lesson generalizes beyond the session. Discard:

- one-off facts, and anything derivable from a repository's own code or docs;
- generic good practice with no fact the agent lacked: the lesson is what was
  not known, not the reminder to be careful;
- anything existing instructions cover: search every destination in step 5 (each
  skill's `references/` included, and for a project lesson the guides its
  `AGENTS.md` points to) and extend the home found instead of opening a second
  one. A covering rule the session (or this run) failed to apply is a
  reachability gap, fixed by adding the check to the step where the agent was
  working;
- anything the session already wrote to a project's knowledge base (guides,
  specifications, todo items), once verified that it landed where the next
  change is written against, not only inside an incident's own section.

Capture project lessons during the session, in the project's own knowledge base;
propose the uncaptured ones alongside cross-project lessons, even when the
project checkout is on an in-flight branch or pending changelist. Check the
target files' recent history and working tree for capture edits from concurrent
sessions, and reconcile instead of duplicating.

## 5. Route Each Lesson to One Destination

Take the first destination that matches, never two:

1. An existing skill for that task type: `<project>/.agents/skills/*` for a
   repository-specific convention, `<root>/.agents/skills/*` when it holds
   across repositories. A lesson spanning a technology skill and an operational
   skill goes in one of them only.
2. The project's `AGENTS.md`, for cross-task rules specific to one repository.
3. The global `~/.agents/AGENTS.md`, only for a rule that matters in a session
   touching no particular technology, tool, or platform, and that fits an
   existing section; the agent's own shell and the commands it runs count, since
   every session uses them, while a rule that fails only in a shell script goes
   to the skill for shell scripts. A rule that names any other technology
   belongs to its skill, however widely it applies; with no skill for it,
   propose one (item 4), or leave a single quirk in the plan's list of uncovered
   task types until it recurs.
4. A new skill, only when a recurring task type has no home; propose its name
   and description in the plan. Either way, the plan names the task types the
   session performed that no skill covers, so recurrence can be judged across
   runs.
5. `~/.claude/CLAUDE.md`, only for rules specific to Claude Code.
6. The project's operational artifacts (alert rules, runbooks, todo items,
   status tables, guides), through the project's pipeline, when the lesson is a
   check or procedure the project should run rather than an agent rule. An agent
   that skipped monitoring the project already had is an instruction gap, not a
   monitoring gap.

Before writing the rule for a lesson routed to a skill, load the skill authoring
procedure: it decides whether the text goes in `SKILL.md` or a reference file,
what the edit must keep aligned (the description's triggers, the catalog entry),
and how a procedure change is tested.

A defect in how a lesson was captured or routed is a separate lesson for this
skill; the lesson itself takes its own route. It amends the bullet of the step
where the run was working, and adds a bullet only when none covers that check.

## 6. Write and Verify Each Rule

Write:

- **Shape:** a bold lead where the target's bullets carry one, then the
  condition and the action, and nothing the lead does not describe. Add at most
  one parenthetical example. In an always-loaded file (an `AGENTS.md`,
  `CLAUDE.md`) add the mechanism only when the action looks wrong without it,
  and keep the rule within about 40 words after the lead; a longer one moves its
  detail to a skill reference. In a skill, keep the reason to a clause.
- **Leave the session out:** its narrative, figures, dates, and hosts go in the
  plan's rationale column. A behavior seen in a run is looked up in the tool's
  source or documentation first: one stated there is cited as read there, and
  only an undocumented one is labeled as observed, in a parenthetical naming the
  version and the check that confirms it.
- **Merge before adding:** search the destination, the other skills, and the
  global instructions for overlapping or interacting rules, and read the
  destination section whole, the destination's opening scope and workflow, and
  the skills that hand work to it (found by the outcome they describe, since
  skills do not name each other). A rule on a directive or topic the section
  already covers merges into that bullet when its bold lead still describes the
  merged text, and gets its own bullet otherwise. An accreted section gets a
  rewrite instead of a new bullet; tighten what the edit makes redundant, and
  move out, in the same plan, a rule of that section that fails the step 5 test
  for its file. A rewrite or a tightening keeps active failure signatures,
  recovery commands, and routing qualifiers. Resolve a contradiction with an
  existing rule, or a term reused with another meaning, before the plan, by
  default in the new rule.
- **Check the neighbor:** print the bullet that will follow the insertion. One
  that opens with a positional reference ("The same rule", "the bullet above")
  binds to whatever precedes it, so insert elsewhere or give it a self-contained
  lead in the same hunk.
- **Keep each file under its ceiling:** count each target's words before and
  after, and run the size check of its repository's linter when there is one. A
  net reduction is a valid outcome. An edit that leaves a file over the ceiling
  its repository's linter enforces includes, in the same plan, the merge, move,
  or deletion that brings it back under. An edit that takes a file past the size
  where the linter asks for structure (a contents section) adds that structure
  in the same plan, instead of routing the lesson to another file.

Verify:

- Check a claim about a tool's behavior against its source or documentation at
  the version in use, read by this run: a reviewer's or subagent's summary is a
  claim, not evidence. Separate what a CLI wrapper transforms from what the
  underlying tool or API returns, name the responsible component, and fetch
  documentation that is not installed.
- Check the rule against the as-built design it touches (a unit's comment, a
  role's documented decision).
- Propose a workaround only after checking the tool for a native option.
- Write a tendency as a tendency, with how to check the specific case, and a
  consequence inferred from verified parts as an inference ("can", not "does"),
  after reading the rest of the cited page for a passage that refutes it; gate a
  provider- or topology-specific check (such as separate credential and billing
  accounts) on the condition where it applies, never as a universal.
- Scope steps and CLI flags with a token, time, or disk cost (subagent passes, a
  flag that copies the whole checkout) to the cases where they pay off.
- Before planning a change to a skill's procedure that claims a new behavior,
  run the pre-edit skill on one seeded prompt, criteria fixed first, on the
  smallest and the largest model the skill serves: a behavior every run already
  shows is listed in the plan as not reproduced instead of written as a rule.
  Step 9 reuses these runs as its baseline.
- Test the rule against its motivating example and the neighboring case the next
  agent meets (a path absent from one ref, or resolved against another ref or
  workspace), running prescribed commands on a scratch fixture when practical;
  scope down or state the boundary of a rule that silences, deletes, reports, or
  breaks more than its example.
- Verify each prescribed command's preconditions, and its order relative to the
  checks that depend on it.
- Keep rules for the public dotfiles generic: no internal hostnames, URLs,
  package names, identifiers, or wrapper-specific output tokens.

## 7. Present the Plan and Wait

Present the plan in this format and wait for approval:

````markdown
### <target file> (<words before> → <words after>, ceiling <n or none>)

```diff
<unified diff hunk whose context lines show its placement>
```

| Hunk   | Rationale                 | Evidence                                                 |
| ------ | ------------------------- | -------------------------------------------------------- |
| <lead> | <session event or memory> | <source and version read, command run, or "expectation"> |

### Memories

| Memory | Action | Rationale |
| ------ | ------ | --------- |

### Lessons not reproduced

### Task types no skill covers

### Total word change
````

- Each lesson appears under one file. A move is a hunk in the source and one in
  the destination sharing one row, placed under the destination.
- The row of a hunk that extends a bullet states that the bold lead still
  describes the merged text, and whether the rule is an absolute or a tendency
  with its check.
- The plan closes with the total word change across its files: per-file ceilings
  do not bound the configuration tree.

## 8. Apply the Approved Plan

- Check each repository's working tree first: defer or coordinate around other
  sessions' uncommitted changes, and when the checkout holds an unrelated
  in-flight branch or pending changelist, apply in a separate worktree or
  workspace unless the user directs folding the edits into it.
- Edit in place, in the target file's style, giving unrelated lessons in one
  section their own bullet, with no positional reference to a neighbor ("the
  bullet above").
- Handle memories as [references/memories.md](references/memories.md) says, in
  the same apply step as the rule or state they hold.
- Route edits to a project's own files through that repository's validation
  pipeline and commit conventions; dotfiles edits follow the dotfiles flow.
- Run the formatter and inspect its diff: a rewrite beyond the edited lines (a
  list turned loose by a stray empty line) is a structural defect to fix. Then
  run the linter, fix what it reports, and repeat until it passes, verifying any
  automatic fix in context.

## 9. Review and Test

After a non-trivial change (new rules, rewritten sections, or a new skill), read
[references/review.md](references/review.md) and run the review it describes.

A change to a skill's procedure that claims a new behavior (a step now reached,
a plan now proposed) is verified by a skill ablation test (the pre-edit against
the post-edit skill on one seeded prompt, criteria fixed first), not by
argument, after the review has landed its fixes and before the commit is
proposed; a fact or wording edit needs no run.

Do not commit unless asked.
