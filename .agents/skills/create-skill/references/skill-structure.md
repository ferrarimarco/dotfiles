# Skill Structure

The format is defined by the
[Agent Skills specification](https://agentskills.io/specification). This file
restates the parts an author needs.

## Contents

- Directory Layout
- Frontmatter
- Description
- Body Content
- Context Budgets
- File References
- Sources

## Directory Layout

```text
<name>/
├── SKILL.md      # Required: frontmatter and instructions
├── scripts/      # Optional: executable code the agent can run
├── references/   # Optional: documentation loaded on demand
├── assets/       # Optional: templates, images, data files
└── ...           # Any additional files or directories
```

- `scripts/`: self-contained programs that document their dependencies, recover
  from the conditions they can (create a missing file, fall back to a default),
  and otherwise fail with a message naming what is wrong and what is valid, so
  the agent does not diagnose a stack trace; every constant such as a timeout or
  a retry count is justified in a comment. `SKILL.md` says for each script
  whether the agent runs it or reads it as reference, and names the packages it
  needs instead of assuming they are installed.
- `references/`: focused documents, one topic per file, named for their content.
  Agents load them only when needed, so smaller files cost less context. State
  in `SKILL.md` when each file should be read. Give files over 100 lines a
  `## Contents` section at the top, since a partial read then still shows what
  the file holds. When a skill spans several variants, such as cloud providers,
  keep the workflow in `SKILL.md` and one reference file per variant; the same
  split applies to a path only some runs take.
- `assets/`: static resources such as document or configuration templates,
  diagrams, lookup tables, and schemas.

## Frontmatter

| Field           | Required | Constraints                                                                                                                                                                                                                           |
| --------------- | -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `name`          | Yes      | 1 to 64 characters. Lowercase letters, digits, and hyphens only. No leading, trailing, or consecutive hyphens. Must match the directory name.                                                                                         |
| `description`   | Yes      | 1 to 1,024 characters. States what the skill does and when to use it, with keywords that match the requests it should handle. Not in the first or second person (no "I can", "you can"), since it is injected into the system prompt. |
| `license`       | No       | A license name or the name of a bundled license file.                                                                                                                                                                                 |
| `compatibility` | No       | 1 to 500 characters. Only when the skill has real environment requirements: intended product, system packages, network access.                                                                                                        |
| `metadata`      | No       | A map from string keys to string values for properties outside the specification. Use reasonably unique key names.                                                                                                                    |
| `allowed-tools` | No       | Space-separated list of tools pre-approved to run, for example `Bash(git:*) Read`. Experimental; support varies between agents.                                                                                                       |

Claude's platform also rejects the words `anthropic` and `claude` in `name`, and
XML tags in either field.

## Description

The description is the only part of the skill loaded before activation, so it
alone decides whether the skill triggers.

- Shape: one sentence on what the skill does, then "Use when" followed by
  concrete triggers: the verbs and phrases users write, file types, situations,
  and `/<name>` when the skill is user-invocable.
- Write it as a `>-` folded block scalar, unquoted, so the multi-line value
  parses as one string.
- Models undertrigger. Make the description a little pushy: name the mentions
  and situations that should activate it even when the user does not ask for it
  by name.
- All "when to use" information belongs here, none in the body.
- Do not restate the body, list its steps, or name other skills.
- Skills are consulted for tasks the model cannot handle in one step. A one-line
  request may not trigger even a perfect description, so test triggering with
  substantive prompts.
- After writing, check that the harness lists the full description. Seeing only
  the title means the frontmatter did not parse.

## Body Content

The Markdown body after the frontmatter has no format restrictions. Layout: one
H1 with the skill title, a one- or two-sentence purpose statement, then H2
sections, numbered for procedures and thematic for bodies of expertise, in
imperative, concise prose and bullet lists. Recommended content:

- step-by-step instructions, with a checklist the reader copies and ticks off
  when a procedure has many steps;
- an output-format template when the result has a fixed shape;
- examples of inputs and their outputs;
- common edge cases.

Rules for the instructions:

- Match the freedom of an instruction to the fragility of the step: prose
  heuristics where several approaches work, a parameterized template where one
  pattern is preferred, an exact command with nothing to add where the sequence
  is fragile. Name one default and the condition that changes it, instead of
  listing alternatives.
- Bodies are timeless and use one term per concept: no date-conditional
  instructions (retired behavior goes in a collapsed "Old patterns" section or
  is dropped), and no synonyms for a tool, field, or action.
- For quality-critical output, build a feedback loop into the body: draft,
  validate against a script or a reference checklist, fix, repeat until clean.
  For batch or destructive work, have the reader write a plan file and validate
  it before executing.
- When a repository keeps per-skill contributor guidelines (such as
  `references/contributing.md`, linked by a one-sentence pointer in `SKILL.md`),
  scope them strictly to what the skill owns versus delegates and link to the
  repository's central contributor guide for generic build, test, and evaluation
  workflows.

## Context Budgets

Agents load skills progressively:

- Metadata, about 100 tokens: `name` and `description` are loaded at startup for
  every installed skill.
- Instructions, under about 5,000 tokens: the full `SKILL.md` body is loaded on
  activation. Keep it under 500 lines.
- Resources, as needed: files under `scripts/`, `references/`, and `assets/` are
  loaded only when required.

## File References

Reference other files with paths relative to the skill root, for example
`references/skill-structure.md` or `scripts/extract.py`. Keep references one
level deep from `SKILL.md`; avoid chains of references.

Name MCP tools fully qualified (`Server:tool`): a bare name may not resolve when
several servers are loaded.

## Sources

- [Agent Skills specification](https://agentskills.io/specification)
- [Claude Agent Skills overview](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/overview)
- [Claude Agent Skills best practices](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices)
- [Claude Code skills](https://code.claude.com/docs/en/skills)
- [Antigravity skills](https://antigravity.google/docs/skills/)
- [Anthropic skills repository](https://github.com/anthropics/skills)
