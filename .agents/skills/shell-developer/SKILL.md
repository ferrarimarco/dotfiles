---
name: shell-developer
description: >-
  Develop and debug shell scripts for POSIX `sh`, Bash, and Zsh. Use when
  writing, editing, reviewing, or debugging a `.sh`, `.bash`, or `.zsh` file, a
  sourced profile fragment or function library, or shell embedded in another
  file (a Nix `writeShellApplication`, an Ansible `shell` task, a systemd
  `ExecStart=`, a workflow `run:` block, a Dockerfile `RUN`), and when a script
  fails under `errexit`, `nounset`, or `pipefail`, a `trap` cleanup does not
  run, or `read` parses empty input.
license: MIT
---

# Shell Developer

Write shell scripts that fail where the fault is. Each rule below names a shell
behavior that passes a first test and fails later.

## Script Header

- **Executed Bash scripts open with a shebang and the long-form options:**
  `#!/usr/bin/env bash`, then `set -o errexit`, `set -o nounset`, and
  `set -o pipefail` on separate lines, in every Bash script that runs as its own
  process, including a fragment a builder wraps with its own header (Nix
  `writeShellApplication` prepends the same three options, so the repeat is
  harmless): the file reads and lints as a complete script on its own. A file
  meant to be sourced (a shell profile fragment, a function library) leaves them
  out, since they would apply to the shell that sources it (an interactive shell
  then exits on the first failing command).

## Exit Status

- **`errexit` stops at a command substitution:** Bash turns it off inside `$(…)`
  unless `shopt -s inherit_errexit` is set, so a function called as `out="$(f)"`
  runs past its failing commands and returns the status of its last one
  (observed on Bash 5.2). Set the option after the header options where Bash 4.4
  or later is guaranteed; a Bash older than that rejects the option and
  `errexit` then ends the script, so there end each such command of the function
  with `|| return`.
- **Beware early-exiting pipe consumers under `pipefail`:** a consumer that
  exits at the first match (`grep -q`, `head`) closes the pipe while a large
  producer is still writing, failing the producer (cURL exit 23) and the
  pipeline; read the full stream (`grep <pattern> > /dev/null`) when exit status
  matters.
- **`read` reports an empty input two ways:** from a here-string of an empty
  variable (`read -r a b <<<"$out"`) it returns 0 with every variable empty,
  from a process substitution that printed nothing it returns 1 at EOF, and
  neither exposes the producer's exit status. Capture the producer's output into
  a variable first (its failure then fires `errexit`) and test it for emptiness
  before parsing.

## Cleanup Traps

- **An EXIT trap set inside a function runs without the function's locals:** on
  a normal return and on an `errexit` failure alike, the trap fires after the
  function's scope is gone, so `nounset` fails it on the first local it reads
  and the cleanup never runs; only an explicit `exit` inside the function still
  sees them (observed on Bash 5.2 and 5.3). Keep the trap's variables global, or
  run the cleanup and `trap - EXIT` before returning.

## Locale

- **`sort` orders by the locale:** under a locale such as `en_US.UTF-8` it can
  place `.github/x` after `config/y` (`sort(1)`, the warning); set `LC_ALL=C` on
  a `sort` whose output is compared with a literal list or with another tool's
  order.
