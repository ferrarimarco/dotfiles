# Claude configuration file

@~/.agents/AGENTS.md

## Claude Code specifics

- The permission classifier can deny an already-approved command without showing
  a prompt. When that happens, offer both remedies: the exact command for the
  user to run with the `!` prefix (one-off), and, when the same class of command
  will recur, a Bash permission rule in the settings or a permission mode change
  so future approvals surface as prompts instead of denials. Never restructure
  the command to slip past the denial. A `!` command runs without a terminal
  (observed on Claude Code 2.1.311: an `ssh` to an unknown host failed with
  `ssh_askpass: exec(/usr/bin/ssh-askpass): No such file or directory` and "Host
  key verification failed"): give it the non-interactive options its prompts
  would need (an `accept-new` for a first SSH contact the user confirms, batch
  flags), or it fails on the prompt.
- A refusal that says a command "could not be checked for dangerous rm
  operations" means the removal check failed to parse it, not that it was denied
  (observed with a Zsh `${(@f)...}` expansion on Claude Code 2.1.311): run it
  again with plain syntax and explicit arguments.
- A worktree isolation refusal is not a permission denial: follow the rewrite
  its message states (plain, separate commands). A Git command on the main
  checkout is refused with the `!` prefix too (observed on Claude Code 2.1.311),
  so hand it over as the `coordinate-sessions` skill describes.
- Subagents inherit the session model unless the Agent tool call passes `model`.
  Apply the model-tier rule of `~/.agents/AGENTS.md` through that argument:
  `haiku` for the small tier, `sonnet` for the mid tier, `opus` for the top
  tier, and for the pre-push diff review `fable` when the session runs on Fable
  and `opus` otherwise. The `CLAUDE_CODE_SUBAGENT_MODEL` setting supplies the
  mid-tier default when the argument is omitted; it does not reach the built-in
  Explore and Plan agents, so pass the argument to them.
- `set -e` is inert in the Bash tool, which runs commands through `eval` inside
  an AND-list, where Zsh ignores `ERR_EXIT` (including in subshells; observed on
  Claude Code 2.1.326, where `set -e; false; echo reached` prints the line). Run
  a multi-step state-changing sequence under `zsh -ec '...'` (which honors `-e`
  without loading the interactive profile, so its functions and aliases are
  unavailable) or chain steps with `&&`.
- For a command expected to exceed the Bash tool's two-minute default, pass
  `timeout` (up to ten minutes) or wait on a condition with Monitor; start a
  longer run with `run_in_background` and redirect its output to a log file. A
  foreground call that outlives its timeout was moved to the background with an
  empty output file (observed on Claude Code 2.1.311, not documented; a run that
  outlives its timeout shows it).
- Unlike a background command, a subagent needs no wait: its completion arrives
  as a harness notification, as the Agent and ScheduleWakeup tool descriptions
  state, so never wait on its task output file with a loop that greps for a
  completion marker: the file can stay a stub and the loop outlives the agent
  (observed on Claude Code 2.1.311; `pgrep -af tasks/` lists such loops).
- A subagent's task output file is a symbolic link to its transcript (observed
  on Claude Code 2.1.345 with `ls -l`): to judge whether a subagent stalled,
  compare `stat -L` of that file with `date`, since without `-L` the link's own
  size and launch date print.
- Peer sessions address a session by its name, which ListAgents prints on its
  first line (run it before the first message that names this session: the name
  is not in the context, observed on Claude Code 2.1.311), and the default name
  (the directory plus two characters) says nothing about the work. The name is
  the user's to set (`/rename <theme>` in the session, `claude --name <theme>`
  at launch; the documentation of Claude Code 2.1.311 lists no tool that renames
  a session): once the session's theme is settled and the name is still the
  default, suggest the rename once.
- The agent receives no figure for its context usage (observed on Claude Code
  2.1.326: none appears in the context; the documentation shows usage through
  `/context` and the status line), so do not estimate a session's size. A
  compaction summary in the context is the one sign of a long session the agent
  sees: at the next unit boundary, offer the fresh session again even if an
  earlier offer was declined. Give its prompt in a fenced block to paste after
  `/clear <name>`, where the name labels the closed session for `/resume`.
