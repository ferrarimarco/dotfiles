# Post-Apply Review

Read after applying a non-trivial change: new rules, rewritten sections, or a
new skill.

Have a fresh subagent or the harness's code review check the diff across every
edited repository, runbooks and todo items included, against:

- steps 6 and 8 of the skill;
- the tool's source or documentation at the version in use;
- where existing rules were merged, moved, or rewritten: the qualifiers,
  conditions, scope, and version evidence the rewrite dropped.

The brief asks the reviewer to tag each finding with the step 6 or step 8 rule
it violates, if any.

- A tagged finding is a capture defect whatever its severity, since the rule
  existed and the run skipped it.
- An untagged finding about the lesson's substance is a lesson defect.

Fix both in the target file. Then propose the capture defects as a follow-up
plan for this skill in the step 7 format, with the review log as evidence,
awaiting approval. The review report is the only record of these defects: the
fix lands before any commit, so the commit history never shows them.
