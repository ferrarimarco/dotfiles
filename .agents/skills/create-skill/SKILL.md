---
name: create-skill
description: >-
  Create a new agent skill, improve existing ones, and consolidate or remove
  duplicate skills. Use when the user asks to create, add, scaffold, or rework a
  skill, or when a session determines that a recurring task type needs its own
  skill, or when running skill ablation tests (with skill vs without skill, or
  pre-edit vs post-edit), or diagnosing why a skill didn't trigger, or when a
  skill produces wrong output, or invokes `/create-skill`.
license: MIT
---

# Create Skill

Author new skills, improve or consolidate existing ones, and diagnose skills
that misfire. Before writing or restructuring a skill, read
[references/skill-structure.md](references/skill-structure.md): it holds the
directory layout, the frontmatter constraints, the description and body rules,
and the size ceilings.

## Principles

- The description decides whether the skill loads; the body decides what happens
  next. Write each for its reader.
- Every line of `SKILL.md` costs context on each activation, so add only what
  the reader does not already know. A skill exists to fix recorded failures, so
  a line that restates what the model does unprompted is removed, and a fix that
  removes lines is a valid fix.
- `SKILL.md` holds the path most runs take. A path only some runs take (a
  variant, a rare case), and walkthroughs and code blocks, go to a `references/`
  file for that subtopic (adding one when none exists), with a pointer in
  `SKILL.md` that says when to read it.
- One skill per task type; overlapping skills split the trigger and drift apart.
- Skills do not depend on each other by name. When one needs another, describe
  the outcome in words that match the other skill's triggers.
- Generalizable knowledge only. Rules specific to one repository belong in that
  repository's `AGENTS.md`.
- Explain the why instead of issuing commands, and generalize past the test
  cases. All-caps ALWAYS and NEVER, rigid structures, and fixes that only
  satisfy the examples are warning signs: a skill runs across many prompts, and
  a model that understands the reason handles the ones you did not test.
- Ask the reader for a short explanation or a summary of the actions it took,
  never for its reasoning or thinking: a skill or tool description that asks the
  model to write out its reasoning can be declined by safety classifiers, and
  the summary is what the caller can verify anyway.
- Verify by behavior, not by reading: run the triggering prompt and compare
  outcomes.

## Skill Creation Process

### 1. Capture Intent

When the conversation already contains the workflow to capture, extract the
tools used, the sequence of steps, the corrections the user made, and the input
and output formats from history first. Then settle four questions with the user:
what the skill enables, which phrases and contexts should trigger it, the
expected output format, and whether test prompts are warranted. Objectively
verifiable outputs benefit from tests; subjective ones usually do not.

### 2. Resolve the Skills Directory

Find where the harness loads skills from and where that location is
version-controlled, since the two may differ. Harnesses read a user skills
directory such as `~/.claude/skills` or `~/.gemini/skills`, and a project may
add its own. When such a directory is a symlink into a dotfiles checkout, follow
it rather than assuming a path, in two plain commands:

```sh
realpath ~/.claude/skills
git -C <the printed path> rev-parse --show-toplevel
```

A session running in a worktree of that repository edits the worktree, not the
checkout the link points to: when the printed path lies in the checkout
`git worktree list` shows first and the session's directory does not, run
`git rev-parse --show-toplevel` without `-C` in place of the second command.

Create the skill in the version-controlled location, following that repository's
`AGENTS.md` for its conventions and registration rules, and read two or three
existing skills there first to match their style.

### 3. Decide Whether a Skill Is the Right Unit

A skill is warranted for a recurring task type with its own workflow or domain
knowledge (a tool, a technology, a procedure). A single rule that applies across
tasks belongs in an `AGENTS.md` file instead. Before creating a skill, list the
skills directory for an existing skill that already covers the task type and
extend it instead.

### 4. Name the Skill

- Kebab-case, verb-first, describing the task rather than the agent
  (`design-spec`, `troubleshoot-host`, `capture-learnings`), or
  `<technology>-developer` for technology expertise.
- Avoid names that collide with harness built-in commands or with widely
  distributed skills.
- The slash command is the skill name (`/<name>`).

### 5. Establish the Baseline

When tests are warranted, write three realistic prompts, the kind a user would
type, with concrete context such as filenames and casual phrasing, and fix the
success criteria for each. Run them against fresh subagents with no skill and
record the specific failures: the skill exists to fix those, not to document
what the model already does.

### 6. Write the Skill

Write the description, the other frontmatter fields, and the body following the
structure reference, with the minimum content that fixes the recorded failures
(or, without tests, the gaps found in step 1). When tests were written, run the
with-skill side against the baseline from step 5 as the ablation test in
improvement step 4.

### 7. Validate

Run the repository's linter and fix what it reports until it passes; where the
repository checks size ceilings for skills, that run is the check.

## Skill Improvement Process

Repeat steps 1 to 5 until the user is satisfied, the feedback comes back empty,
or further iterations stop producing meaningful change, then validate as in
creation step 7. Every test subagent must report the skills and reference files
it loaded and the steps it took, since the parent sees only its report.

### 1. Reproduce

Capture the exact prompt and the wrong or missing behavior before changing
anything.

### 2. Classify the Failure

- Did not trigger: the description lacks the phrases the user wrote, is too
  generic, or exceeds the length limit; or the frontmatter did not parse (see
  the Description section of the structure reference). To locate the gap, run
  eight to ten queries that should trigger and as many near misses against fresh
  subagents and read which ones misfire. Near misses share the domain but need
  something else: for a systemd skill, "write a cron entry for the nightly
  backup" is a near miss, while "my backup timer never fires after a reboot"
  should trigger. Obvious negatives test nothing.
- Triggered but wrong: the body is ambiguous, misses a step, or contradicts a
  rule in an `AGENTS.md` file.

### 3. Fix the Smallest Thing

Change only what explains the failure, preferring tightening or removing lines.
When the change widens what the skill covers, verify that the description
triggers on every task the body now covers, reconcile the purpose statement,
directives, and workflow steps, and keep the repository's registration (such as
a catalog entry) aligned. Search the other skills and the instruction files for
a rule on the same action, and resolve a contradiction in the same edit. Read
what the test subagents did, not only what they produced:

- drop instructions that send the model on unproductive work;
- a reference file no run opens is unneeded or its pointer does not say when to
  read it;
- a reference file every run opens belongs in `SKILL.md`.

### 4. Run an Ablation Test

Launch two fresh (non-forking) subagents in parallel with the same
self-contained prompt and judging criteria fixed in advance. The baseline
invokes no skill when creating, or reads a pre-edit copy of the skill directory
from the scratchpad when improving, so the test measures the change. Keep the
change only if the new version is better against the criteria in a way you can
name.

- A skill whose run edits a version-controlled checkout (the agent configuration
  repository included) gets a Git worktree per arm, so the arms neither collide
  nor write into the real tree.
- A skill whose procedure stops for user approval gets that approval granted in
  the prompt in advance, on the condition that the arm writes its plan out
  before continuing, so the test still records the plan (arms have been observed
  to honor this; confirm it in each arm's report).
- Where the harness has no subagents, move the skill directory out of the skills
  tree temporarily and start a fresh session for each run (harnesses that
  enumerate skills at startup ignore mid-session moves).
- When the skill serves multiple models, run the pair on at least the smallest
  and the largest.

### 5. Bundle Repeated Work

When test runs independently write the same helper script or repeat the same
multi-step approach, put it once in `scripts/` and point the skill at it.

### 6. Consolidate Duplicates

When two skills share triggers or content, merge into the more general one and
retire the other: delete its directory, reverse its registration steps from the
repository's `AGENTS.md`, and remove references to it across the remaining
skills and instruction files.
