# Check Mode

Rules for tasks that check mode predicts differently from a real run, for tags
and destructive tasks in scoped runs, and for reading a `--check --diff` run.

Design tasks so `--check --diff` runs cleanly and truthfully, including on first
runs against unconfigured hosts:

- Reads must run in check mode: `check_mode: false` on state-query tasks.
- A later task that depends on a resource an earlier task would have created
  must tolerate its absence in check mode: either scope `failed_when` to accept
  the expected failure only in that case, or validate the **predicted** state
  (derived from data that does exist) instead of skipping the check entirely.
  Prefer predicting over skipping: a skipped verification hides drift. On a
  fresh host the resource is often a package the run only predicts: a module
  that needs a library to predict (`locale_gen` and `locales`,
  `deb822_repository` and `python3-debian`), a file a package ships
  (`lineinfile` on `sshd_config`), or a unit the `systemd` module cannot find
  (tolerate the missing unit for a `stopped` state, or in check mode).
- The same rule applied to writes: a write through `raw`, or through `command`
  or `shell` without `creates` or `removes`, is skipped in check mode, so a
  write gated on a computed difference leaves the check run silent. Pair it with
  a report task, a `debug` printing the differing values with `changed_when` on
  the same condition, so the check run shows the prediction and a converged
  target reports no change (a real run then counts the change twice, which is
  cosmetic).
- Verify idempotency and check-mode cleanliness after changes: a real run
  followed by a `--check --diff` run should report no changes.
- Always run `--check --diff` before an apply and **review the predictions, not
  just the exit status**: first confirm in the log that the intended task (and
  its item) actually ran, because a clean run that never exercised the change
  proves nothing; then root-cause unexpected `state: absent` or teardown
  predictions (see Variable Precedence Traps in `SKILL.md`) before applying. A
  declared change missing from the predictions is usually a skipped item, or one
  dropped by tags, `--limit`, or an empty loop list. Run with `-v` to see a
  skipped item's `skip_reason` and `false_condition`, or read the task's `when`
  against the item's fields: a `state` value no task matches (`present` where
  the task tests `state == 'file'`) disables the entry silently and leaves the
  file on the host as it was.
- An **intended** `state: absent` prediction on a directory still needs a look
  at the live directory's contents before the apply: a container bind mount can
  keep instance state (device identity, databases) under a path that looks like
  configuration, so the removal destroys state, not just config.
- Gate a role's destructive tasks (for example, an exclusive `authorized_keys`
  replacement in a bootstrap role) on host group or enablement variables, not on
  tags: `--tags <x>,untagged` runs every role's untagged tasks across every play
  and host in the invocation. Scoping the run to the narrowest playbook is the
  default invocation and a secondary safeguard, not a substitute for the
  variable gate.
- A task carrying any tag is no longer `untagged`: a skip-marker tag (for
  example `molecule-notest`) silently deselects the task from
  `--tags <x>,untagged` runs, so deployment steps that depend on it (such as
  restarting the services that read a changed configuration) quietly stop
  happening in scoped runs. When such a task must still run there, pair the
  marker with the `always` tag (`--skip-tags` beats `always`, so the test-skip
  behavior survives).
- **Check mode may not predict image pulls or container recreation:** `command`
  tasks running `docker compose` are skipped in check mode, and
  `community.docker.docker_compose_v2` runs `up --dry-run` (showing recreation,
  not pulls). Before applying after a gap, compare each service's pinned image
  with its running container's image and state which containers the apply will
  upgrade, as the procedure for applying an infrastructure change describes.
- **A step that acts only in a real run widens what the run reaches:** a module
  that sends without converging state (a Wake-on-LAN packet) does nothing in
  check mode, and `ansible.builtin.wait_for_connection` is skipped there (read
  in its action plugin at ansible-core 2.21), so the real run of a playbook
  chain can go on to configure hosts its check run found unreachable and
  predicted nothing for. Keep such a step in a playbook the chain does not
  import, so both runs reach the same hosts, and when a fix makes one work, list
  the playbooks that import it and what each run will now do.
- **`serial: 1` ends the play at the first host that fails or cannot be
  reached,** in check mode too (a fully failed batch breaks the play, read in
  the executor at ansible-core 2.21). A check run that must review every host
  takes `ignore_errors: "{{ ansible_check_mode }}"` on the guard that fails,
  which a real run does not ignore (`ignore_unreachable` for a down host).
- **Check with the tag scope the apply will use:** a full check on a host that
  only ever received tag-scoped runs mixes the change under review with the
  drift those runs never delivered, and the drift can be destructive (an
  inventory-wide SSH hardening that locks out the access in use, a config file
  removal). Read the full check separately, as a drift report, and apply with
  the scoped check's predictions.
- **A scoped check carries every unapplied commit in scope:** compare the
  check's per-file diff with your hunks
  (`git diff <base>..HEAD -- <rendered sources>` lists the rest, with the base
  from the project's apply log or the user) and, before applying, present that
  drift as the user's decision with its consequences (restarts, removals, the
  alerts it will raise).
- Know the check-mode artifacts: `ansible.builtin.get_url` always reports
  `changed` in check mode because it cannot verify remote content without
  downloading; confirm against the real run before treating it as drift.
- Modules that write atomically (`ansible.posix.authorized_key`, `template`,
  `copy`) rename a temporary file over the target, which replaces a symlink with
  a regular file while check mode shows a diff against the link target. When
  another system owns the file through that link (Proxmox links root's
  `authorized_keys` into its cluster filesystem and re-merges it at every boot),
  set the module's `follow: true` so it converges the link target, and leave the
  target's directory to its owner (`manage_dir: false`); otherwise the owner
  merges the stray file back later and the keys flap between runs and reboots.
  Declare the entries that owner always re-adds (the node's own key) as part of
  an exclusive set, instead of letting them come and go.
