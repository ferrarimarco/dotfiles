# dotfiles

[![CI](https://github.com/ferrarimarco/dotfiles/actions/workflows/main.yml/badge.svg)](https://github.com/ferrarimarco/dotfiles/actions/workflows/main.yml)

These are the dotfiles I use on my systems and development environments.

## Installation

To install these dotfiles:

1. Clone this repository with Git.
1. Set up the dotfiles.

   If you're on a Unix-based system (Linux, macOS, Windows Subsystem for Linux),
   run:

   ```sh
   SSH_AUTH_SOCK="${SSH_AUTH_SOCK:-}" ./setup.sh
   ```

   If you're on Windows, open a PowerShell session and run:

   ```powershell
   setup-windows.ps1
   ```

All the dotfiles will be symlinked to their destinations so you can update them
just by pulling the latest changes.

## Contents

This section describes the customizations and configurations included in these
dotfiles.

### Agent skills

#### Design

- `design-spec`: Design specifications for new features.
- `validate-spec`: Validate a specification (spec), design document, or
  technical guide to spot ambiguities, inconsistencies, and unclear or missing
  instructions, data, information, or requirements.

#### Development

- `ansible-developer`: Develop Ansible roles and playbooks.
- `git-commit`: Execute Git commit with conventional commit message.
- `github-actions-developer`: Develop GitHub Actions workflows with pinned
  actions, gates an untrusted branch cannot edit, bounded checkouts, and one run
  per commit.
- `nix-developer`: Develop declarative Nix and NixOS configurations.
- `prometheus-developer`: Develop Prometheus alerting rules and the PromQL
  behind them.
- `shell-developer`: Develop POSIX shell, Bash, and Zsh scripts.
- `systemd-developer`: Develop and debug systemd units, timers, sandboxing, and
  watchdogs.
- `terraform-developer`: Develop declarative Terraform configurations.

#### Operations

- `apply-infra-change`: Apply a change to a running service or host with a
  pre-change backup, a reviewed dry-run, and verified results.
- `troubleshoot-host`: Investigate an unresponsive, frozen, or crashed host
  after recovery.
- `tune-host-power`: Estimate and lower the power consumption of a physical host
  with measured baselines and reversible experiments.

#### Workflow

- `capture-learnings`: Distill durable lessons from the current session and
  saved memories into version-controlled agent instructions and skills, and
  transfer project state out of memories.
- `coordinate-sessions`: Work beside other agent sessions in the same checkout
  or in worktrees of one repository without carrying, unstaging, or rewriting
  their work.
- `create-skill`: Create, improve, consolidate, and diagnose agent skills.
- `fetch-web-source`: Fetch documentation or source at the version in use when a
  web page does not serve it.

#### Writing

- `edit-google-docs`: Inspect and edit Google Docs through the Docs API while
  preserving native styles and keeping suggestions small.

### Software configuration

The dotfiles include configuration files for the following software:

- Antigravity CLI
- Claude Code
- cURL
- Git:
  - [`.gitconfig`](.gitconfig): Global Git config containing core preferences,
    and productivity aliases.
  - [`gitignore`](gitignore): Global Git ignore list to exclude common
    temporary, system, and editor files.
- iTerm2
- Nano
- Nix
- SSH client:
  - [`.ssh/config`](.ssh/config): generic client configuration. It includes
    `~/.ssh/config.d/*` first, so host blocks that are local to a machine (which
    key authenticates to which host, agent forwarding) live there, outside the
    repository, and take precedence. Keys are added to the agent on first use
    with an eight-hour lifetime, but only on the machine that owns the agent: on
    a remote host the agent is the one forwarded from the client, and the key
    would be sent there.
  - The shells reuse the SSH agent that the host already runs instead of
    starting one per terminal: the inherited socket, the one the systemd user
    manager publishes, well-known socket paths, and agents started by hand, in
    this order. On Crostini, `setup.sh` pulls Debian's `ssh-agent.service` into
    the user session because no graphical session starts it there.
- Terraform
- Tmux
- Visual Studio Code
- Wget
- Windows Subsystem for Linux

### Shell customizations

The dotfiles include customization and configuration files for different shells.

To avoid repetitions, the customizations are categorized considering the type of
shell they are applicable to. All the customizations are in the
[`.shells`](.shells) directory:

- The [`.bash`](.shells/.bash/) directory contains scripts for Bash.
- The [`.sh`](.shells/.sh/) directory contains scripts for the Bourne shell.
- The [`.zsh`](.shells/.zsh/) directory contains scripts for the Z shell.
- The scripts in the [`.all`](.shells/.all/) directory are executed by all the
  shells.

### Git hooks

The dotfiles include the following Git hooks. For each Git hook type,
`.git-hooks/git-hook-runner.sh` will run the hooks listed in the
`.git-hooks/<Git hook name>.d` directory in alphabetic order.

- `commit-msg` hooks:
  - `100-gerrit-commit-msg`: adds a `Change-Id` trailer to the commit message.
    Useful when working with Gerrit. This hook runs on every commit, but it
    exits without modifying the message because the global Git configuration
    sets `gerrit.createChangeId` to `false`. Enable it for a given repository by
    running the following command in that repository:

    ```sh
    git config --bool gerrit.createChangeId "true"
    ```
