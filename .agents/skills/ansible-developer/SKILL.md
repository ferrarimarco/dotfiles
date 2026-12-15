---
name: ansible-developer
description: >-
  Develop declarative, idempotent Ansible roles, playbooks, and inventories. Use
  when the user asks to create, update, or debug Ansible code, roles, playbooks,
  templates, handlers, inventory variables, Ansible Vault references, check-mode
  (`--check --diff`) predictions, idempotence failures, Molecule tests, or
  ansible-lint configuration and findings, or when you need to develop Ansible
  automation.
license: MIT
---

# Ansible Developer

Develop Ansible roles, playbooks, and inventories that are idempotent,
check-mode friendly, and data-driven.

## Core Principles

- **Data-driven roles:** roles consume inventory data (`host_vars` /
  `group_vars` lists and dictionaries) with defaults that make every task a
  no-op on hosts that do not opt in (`| default([])`). Hosts opt in by declaring
  data, not by conditionals scattered in tasks.
- **Teardown must be reachable from the scope that created the resource:** a
  resource rendered per enabled item (one unit per Compose project) needs its
  removal in any run that disables the item, tag-scoped runs included; a sweep
  gated on full runs covers renamed or removed items only.
- **Idempotency is the contract:** every task must converge to the declared
  state and report `ok` on a second run. A task that flaps between `changed`
  states on consecutive runs is a bug, even if the end state is correct. For a
  timer-triggered service that runs to completion, declare the state of the
  timer, not of the service: a `started` service that exits is started again,
  and reports `changed`, on every run.
- **A virtual package name converges only through a single provider:** the apt
  module treats a virtual name as installed only when exactly one providing
  package exists and is installed; with several providing entries (two
  architectures, two versions) it hands the name to `apt-get`, which selects the
  installed provider and does nothing, and reports a change unread on every run.
  Declare the real package; `apt-cache showpkg <name>` lists the providers under
  "Reverse Provides".
- **The apt module does one thing per call:** with `upgrade` it exits after the
  upgrade, so an `autoclean` in the same task never runs (`autoremove` is passed
  to the upgrade as a flag), and `update_cache` refreshes nothing in check mode
  (read in the module at ansible-core 2.21). Give the refresh a task of its own
  with `check_mode: false` when a check run must predict against current lists.
- **Fully qualified collection names:** always use FQCNs
  (`ansible.builtin.copy`, `community.general.parted`, `ansible.posix.mount`).
- **Deployment gates and consumer endpoints must agree:** when a per-host flag
  gates a service's deployment while consumers reach it through a separate
  endpoint variable (e.g. `<service>_endpoint_fqdn`), nothing forces the
  endpoint host to be one where the gate is true — the service can silently
  never deploy while consumers point at a host that will never run it. Derive
  both from the same source, or verify the endpoint host actually renders the
  service.
- **Moving a workload re-points every consumer:** endpoint variables may live in
  a role's `vars`, not in the inventory. Before stating that nothing points at a
  host, grep inventory, role defaults and vars, and templates for the hostname
  and the `*_endpoint_fqdn` variables; then re-run the playbook for every host
  that reads them (monitoring probe targets included). Consumers configured
  outside the repository (a home automation integration's URL, a client's saved
  server address) are listed from the consumer's own configuration store and
  re-pointed there; a stale one logs a connection error every poll until someone
  reads that log.

## Variable Precedence Traps

- A role's `vars/` outrank the inventory: a setting a host class must override
  (a directory another package relocates) belongs in `defaults/`, since a
  `vars/main.yaml` value silently wins over `group_vars` and `host_vars`
  (positions 15 against 4 to 10 of the precedence list).
- The `default()` filter only fires for **undefined** variables. A variable
  defined in role `defaults/main.yaml` is always defined, so
  `{{ my_flag | default(true) }}` silently resolves to the role default, not to
  the fallback. Before relying on a `set_fact` with a `default()` fallback as a
  conditional-enablement pattern, verify no role default (or any other
  definition) shadows the variable.
- Symptom of a shadowed enablement flag: check mode predicts `state: absent` or
  service teardown for a feature that should be active. Root-cause the flag's
  effective value before applying.
- In a cross-host loop (e.g. `with_items: "{{ groups['all'] }}"`), the fallback
  in `hostvars[item].my_flag | default(my_flag)` resolves `my_flag` against the
  **play host**, not the item: hosts that do not define the flag silently
  inherit the current host's value. Use an explicit literal default
  (`| default(false)`), and keep it consistent with every other place that gates
  on the same flag.

## Read-Then-Act Pattern for Non-Idempotent Modules

When a module cannot converge reliably (for example, `community.general.zfs`
property handling), do not fight it. Build idempotency explicitly:

1. **Read** actual state with a command task registered under
   `changed_when: false` and `check_mode: false` (so the read also runs in check
   mode).
2. **Act** only on the delta, guarding each state-changing task with a `when`
   comparing desired against actual.
3. For property convergence, compare each property individually
   (`zfs get -H -o value <prop>` versus the declared value) and set only the
   ones that differ.

```yaml
- name: List existing ZFS datasets
  ansible.builtin.command: zfs list -H -o name -t filesystem
  register: zfs_datasets_actual
  changed_when: false
  check_mode: false
  become: true

# Check mode skips the creation: the report shows it (references/check-mode.md)
- name: Report the ZFS datasets to create
  ansible.builtin.debug:
    msg: "{{ item.name }}"
  when: item.name not in zfs_datasets_actual.stdout_lines
  changed_when: true
  with_items: "{{ zfs_datasets | default([]) }}"

- name: Create missing ZFS datasets
  ansible.builtin.command: zfs create -p {{ item.name }}
  become: true
  when: item.name not in zfs_datasets_actual.stdout_lines
  with_items: "{{ zfs_datasets | default([]) }}"
```

## Assert, Do Not Automate, Destructive Host State

Some operations are too destructive or device-specific to converge automatically
(disk partitioning of live systems, `zpool create`, RAID creation). For these:

- Record the creation parameters in inventory as **executable documentation**
  (device paths by stable identifiers such as `/dev/disk/by-id`, creation
  options).
- `ansible.builtin.assert` that the resource exists, with a `fail_msg` that
  contains the exact documented creation command, so creation stays a deliberate
  manual act and the playbook fails loudly instead of guessing.

## Check Mode, Containers, Templating, and Tests

Read the reference for the work at hand:

- [references/check-mode.md](references/check-mode.md): before writing a task
  that reads state, writes through `raw`, `command`, or `shell`, depends on a
  resource an earlier task creates, is destructive, carries a tag, or writes a
  file another system owns through a symlink; before a `--check --diff` run; and
  when reading its predictions.
- [references/containers.md](references/containers.md): before writing or
  debugging tasks that manage Compose projects or containers, or a Compose file
  or its template.
- [references/templating.md](references/templating.md): before writing or
  debugging a `{{ }}` expression with escapes, regular expressions, or
  list-building facts, or one inside a folded (`>-`) or quoted YAML scalar.
- [references/molecule.md](references/molecule.md): before writing, running, or
  debugging a Molecule test.

## Mount Points and Network Filesystems

- When a role pre-creates mount-point directories and also mounts over them, or
  manages directories on the mount, set `owner`, `group` and `mode` to match
  what the _mounted_ filesystem presents: for a CIFS mount without Unix
  extensions, the `uid=`, `gid=`, `dir_mode=` and `file_mode=` options, since
  the protocol stores neither and `chmod` and `chown` report success without
  effect (mount.cifs(8)); otherwise the task inspects the live mount on later
  runs and flaps, or check mode predicts a change the real run never makes
  (`dynperm` and `cifsacl` change this, so read the mount's options first).
- For network mounts, include `_netdev` and `nofail` options so hosts boot
  cleanly when the file server is down, and prefer stable DNS names (backed by
  DHCP reservations) over raw addresses in `src`.
- Remember `ansible.posix.mount` keys fstab entries by `path`: changing `src` or
  `opts` for the same path replaces the entry — useful for migrations, but
  review what it replaces.
- **`state: absent` removes the mount point:** `ansible.posix.mount` also
  deletes the directory and fails when it is not empty; `absent_from_fstab`
  (ansible.posix 1.5.1 and later) drops only the fstab line and leaves the
  directory alone, which is what a dead disk's entry needs while a placeholder
  tree still lives under its path.

## Secrets

- Secrets belong in Ansible Vault (host-, group-, or repo-scoped per the
  project's convention), referenced from configuration via `vault_*` variables.
  Never place secret material in tracked plaintext files or templates.
- Write secret-bearing files with `no_log: true`, restrictive `mode` (`0600`),
  and `owner`/`group` set explicitly.
- Agents typically cannot edit encrypted vault files. When a new vaulted
  variable is needed, tell the user the variable name and how to add it (e.g.,
  `ansible-vault edit`), then reference it by name. To verify a vaulted variable
  exists without exposing secret material, list key names only, e.g.
  `ansible-vault view <file> | grep -oE '^vault[a-zA-Z_0-9-]*'`. Anchor the
  filter on the project's vault variable prefix: when the view runs through a
  wrapper script, the wrapper's log lines share stdout with the decrypted
  content, and a generic `^[a-zA-Z_0-9-]+` filter surfaces them too.
- **Introduce vault references and their variables together.** A template that
  references an undefined `vault_*` variable fails to render, blocking every
  unrelated change to the same stack — including check-mode runs. When the
  feature the variable serves is optional, guard the referencing block with
  `is defined` so the configuration stays deployable without it.
- **Check-mode diffs embed rendered secrets.** `--check --diff` prints the full
  rendered content of secret-bearing templates. Keep such logs in a location
  outside the repository and mask secret values when quoting from them.

## Best Practices

- Name every task descriptively; task names are the run's user interface.
- **Start boot-supervised workloads through their host unit:** every workload
  the host brings up at boot gets a host-owned unit (a oneshot running
  `docker compose up`, wanted by the boot target and its mount units), and the
  playbook starts it from a `command` task (`systemctl start <unit>`, then
  reading that run's journal by invocation ID so `changed_when` can key on the
  output) rather than `systemd` module `state: started`, which flaps on oneshots
  and returns no journal.
- **Guard the access the run uses:** sshd keeps established sessions through a
  restart, so an SSH policy that rejects the login user (`PermitRootLogin no`
  with a root `ansible_user`, an `AllowUsers` without the user) finishes the run
  green and surfaces at the next connection. Assert that the policy admits
  `ansible_user` before the edits, and give every `sshd_config` edit
  `validate: sshd -t -f %s`, so a value sshd rejects fails the task before the
  restart. The validation needs root (`become` on the task) and host keys sshd
  can load: as another user it fails on a valid file with "no hostkeys
  available". Before the server package is installed there is no sshd to run,
  which the check mode reference covers for a fresh host.
- **An unreachable delegate drops the play host:** when the `delegate_to` host
  of a task cannot be reached, ansible-core marks the play host unreachable and
  removes it from the run (read in the strategy plugin at ansible-core 2.21), so
  a best-effort delegated action (a relay sending a wake packet) takes
  `ignore_unreachable: true` and leaves the verdict to a later task.
- **Keep SSH sessions alive through long tasks:** add
  `-o ServerAliveInterval=30 -o ServerAliveCountMax=3` to `ssh_common_args`
  (setting `ssh_args` replaces the `ControlMaster` and `ControlPersist`
  multiplexing defaults), so long idle tasks such as multi-gigabyte image pulls
  do not hang when an intermediate hop drops the connection.
- **Remove drift from a setting the role no longer manages by hand, not with a
  lingering `state: absent` task:** when a role stops managing a setting that
  one host still carries (a sysctl line, a file), remove it on that host with
  approval and delete the task, so the role carries no removal task to clean up
  later and a future need declares the setting afresh. A feature hosts can still
  opt out of keeps its teardown in the role (see the teardown rule).
- **A playbook whose effect is not gated by inventory data requires an explicit
  target:** a restore, a reset, or a one-off that acts on every host it reaches
  takes `hosts` from a variable with no default (`hosts: "{{ target_hosts }}"`),
  so a run without it fails when the play loads instead of fanning out, and a
  forgotten `--limit` cannot restore every host in the inventory. `hosts`
  resolves only from extra vars and play vars, never from inventory vars, so the
  target is passed as `-e target_hosts=...`; `--syntax-check`, `--list-hosts`,
  and lint presubmits over such a playbook need the same `-e`, because the play
  is validated before the syntax-check short-circuit. A test reaches such a
  playbook through a test playbook that imports only it, with `vars:`, which the
  import merges into each play's variables (read in the playbook include at
  ansible-core 2.21). Converge playbooks, whose tasks are no-ops on hosts that
  declare no data, keep `hosts: all`.
- **`import_playbook` does not deduplicate:** a playbook that several others
  import, so that each runs on its own, runs once per import in a playbook that
  imports them all. To run its role once, put a `when` on a fact on the role in
  the play, and end the role with two tasks tagged `always`: a handler flush,
  then the task that sets that fact. The role's handlers inherit the condition
  (read in the role and block code at ansible-core 2.21) and are skipped once
  the fact is set: a flush that a tag scope filters out leaves them to the
  play's next implicit flush, after the fact, and a later notification from
  outside the role is skipped too. The fact lasts one run, and a later import
  that passes different `vars:` is skipped as well.
- Use `become: true` at task level, not play level, so read-only tasks stay
  unprivileged where possible.
- Keep role variable names prefixed and unambiguous
  (`<role_or_feature>_<what>`), and document expected structure next to
  non-obvious defaults.
- **Converge opt-in packages both ways, with removal a guarded per-entry
  opt-in:** derive the apt state from the enablement flag
  (`state: "{{ 'present' if <feature>_enabled else 'absent' }}"`) instead of a
  `when`-gated install task, so hosts that opt out actively remove packages
  instead of skipping. Ownership is not known at design time (a release can add
  a dependency on a package a stack declared removable), so the removal acts
  only on the entries that opt in to it: an entry without the opt-in, such as a
  package another role or the base system also needs, stays installed when the
  feature is off. Before removing, the role simulates the removal of the
  installed opted-in packages with the package manager's dry run and fails when
  it would take a package the list does not name. Pass package lists directly to
  `name`: the `ansible.builtin.apt` documentation notes that a `loop` processes
  each package individually and that passing the list is much more efficient.
- Prefer `systemd` units, timers, and handlers over cron entries and ad-hoc
  restarts; notify handlers from the tasks that change the relevant files.
- **Checkov's `uri` HTTPS check reads the literal value:** `CKV2_ANSIBLE_1`
  requires `url` to start with `https://` as written, so a value that is only a
  variable fails; start it with the literal scheme and template the rest (the
  `get_url` check, `CKV2_ANSIBLE_2`, only rejects `http://` and `ftp://`).
- **ansible-lint picks the project root and logs it with the reason:** the
  working directory (or the common parent of the paths it is given) when it
  holds `.git`, otherwise the directory of the configuration file, or the parent
  of a `.config` directory that holds it (read in `file_utils.py` at
  ansible-lint 26.8). Only from that root does it find the roles and install the
  role and collections of `requirements.yml`. A playbook reached through
  `import_playbook` that fails its syntax check, as one does when a collection
  is not installed, is logged as `Failed to load` and skipped while the run
  passes (read in `utils.py` at 26.8), so read a passing run's error lines. The
  requirements go to `<project>/.ansible`, where the next run of any other
  linter reads them as part of the repository, unless `ANSIBLE_HOME` or another
  Ansible path variable is set (read in ansible-lint 26.8 and its
  `ansible_compat/prerun.py`).
- **A file that seeds another system's first start is rendered once:** when the
  consumer treats a changed file as a new identity (cloud-init user data on a
  hypervisor that hashes it), `force: false` writes it only when absent. The
  copy action then returns before applying the owner and the mode as well (read
  at ansible-core 2.21); report a seed that drifted by comparing its `stat`
  checksum with `lookup('ansible.builtin.template', …) | hash('sha1')`.
- When a task list grows beyond one concern, split it into included task files
  (`ansible.builtin.include_tasks`) gated by the data that activates them.
