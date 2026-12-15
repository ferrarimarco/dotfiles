# Testing with Molecule

Read before writing, running, or debugging a Molecule test.

## Contents

- Runs and Wrappers
- Instances and Test Inventory
- Tags
- What a Passing Test Leaves Unproven

## Runs and Wrappers

- **A wrapper that builds one image tag for tests and playbook runs races:** two
  concurrent invocations with different build targets rebuild the same tag under
  each other. Give the test target its own tag, or run them one at a time.
- **Failures are layered:** a failing stage hides every failure after it. After
  a fix, rerun until both converge and idempotence pass before reporting the
  test as fixed, and expect defects that accumulated while the test was red.
- **Check free space on the Docker data root before a run**
  (`df -h "$(docker info --format '{{.DockerRootDir}}')"`): a full disk kills
  the converge with "No space left on device" at an arbitrary task, and the
  layered-failure rule then hides the real verdict.
- An unset environment variable interpolates to null in `molecule.yml`, which
  fails the schema validation for string fields: give optional variables a
  default (`${VAR:-""}`).
- The test mounts the working tree: don't edit the files under test while a run
  is in progress.
- **Molecule's record of the instances is its ephemeral directory:** have a
  wrapper that runs Molecule in a throwaway container keep that directory on the
  host (`MOLECULE_EPHEMERAL_DIRECTORY`), so a `converge` can be followed by
  `idempotence`, `verify`, or `login`; `test` and the default `check_sequence`
  destroy the instances first. Give it a directory that holds nothing else,
  since Molecule prunes it.
- **A fixed ephemeral directory shares that record between checkouts,** as fixed
  instance names are shared: have the wrapper refuse a command from a checkout
  other than the last one that used them, unless the command destroys them
  first.

## Instances and Test Inventory

- **Minimal test images expose missing prerequisites:** a module may need a
  Python library on the target that real hosts happen to have (for example,
  `ansible.builtin.deb822_repository` needs `python3-debian`). Prefer the
  module's own install option (`install_python_debian: true`, ansible-core 2.20
  and later) at its first use over reordering tasks: the option acts only when
  the library is missing.
- **Installer-generated files are absent from test images:** a node's SSH key or
  a product's state file exists only where the installer ran, so guard reads of
  them with a `stat` and let the role converge without them.
- **Enable a feature in the test inventory with a representative data item,**
  not with the flag alone: a flag without its data (a modules list, a mounts
  list) skips the loop that builds the feature's facts, so a code path only the
  real inventory exercises stays green in CI while every real run fails.
- When roles read secrets through plain variables that the inventory maps to
  `vault_*` names, a test inventory sets those variables to literal placeholders
  (`port: "1234"`) instead of mapping them to placeholder `vault_*` variables,
  which nothing else would reference.

## Tags

- **A task skipped by tags registers nothing:** unlike a task skipped by `when`,
  it leaves its `register` variable undefined, so consumers need
  `| default([])`.
- Tag the tasks that download large artifacts, start workloads, or load kernel
  modules (the test containers share the control machine's kernel) with
  `molecule-notest`, which Molecule skips by default, and cover what they
  validated with cheaper checks. A tagged task that scoped runs
  (`--tags <x>,untagged`) must still run also gets the `always` tag, since any
  tag removes it from `untagged`.
- **A tag scope reaches the prepare and verify playbooks too** (the
  provisioner's options, `tags` included, go to every playbook: read in
  `provisioner/ansible_playbook.py` at Molecule 26.9): a scope without
  `untagged` skips an untagged assertion and the step passes, and skips an
  untagged prepare task, so an assertion that runs anyway can find its fixture
  missing. Tag each assertion `always`, and since a scoped converge covers the
  selected parts only, condition it on its part being in scope: `'all'` or the
  part's tag in `ansible_run_tags` (`'untagged'` for a part whose tasks carry no
  tag), and that tag not in `ansible_skip_tags`. A prepare task that such an
  assertion needs gets the `always` tag too.

## What a Passing Test Leaves Unproven

- **One all-on instance tests no disabled branch and no check run:** add a
  second platform with the features off (shared variables in the scenario's
  `group_vars`, flags in `host_vars`), and put the `check` action before
  `converge` in `scenario.test_sequence` so the fresh instances get the gate
  every production apply goes through. The check run precedes every install, and
  a module's own install option acts only in a real run, so a `prepare` playbook
  installs what the image lacks and an installed host has (package lists, the
  library the check needs, the SSH server).
- **A play whose `hosts` pattern matches no instance tests nothing:** its roles
  never run in CI and the log says only "skipping: no hosts matched"; put the
  instance in the group with `groups:` on the platform, and read the log for
  that line after adding a play.
- **Put gated test data where the gate opens:** a role that acts only off the
  root filesystem (a path checked with `findmnt`) skips its initialization,
  service starts, and preflights when the test data sits on the instance's root
  filesystem; place it on a path mounted separately in the test instance (check
  with `findmnt` there; `/tmp` on some images and drivers) so the gated tasks
  run in CI, and record the reason in the comment beside the path in the test
  inventory.
- **An idempotence pass cannot tell a skipped action from a converged one:** a
  task that acts only on state a fresh instance lacks (a deletion, a migration,
  a repair) never runs in the test. Create that state in the prepare playbook,
  assert the result in a verify playbook, and confirm that the assertion fails
  with the action disabled.
- **A file rendered for a service the tests never start is first parsed on the
  host:** when the test run skips starting the workloads, nothing reads the
  configuration the role rendered for them, so a key the service rejects, or a
  file the configuration names and the stack does not mount, passes the test and
  stops the service at the apply. Converge, copy the rendered files out of the
  test instance, and run the service's own checker on them from the pinned image
  (`amtool check-config`, `promtool check config`), with the files at the paths
  the stack mounts them.
- **Test a playbook on its own, not only through a playbook that imports it with
  others:** plays of one run share the host's variables (`include_vars`, facts,
  registered results), so a role that reads another's variable can pass there
  and fail alone. A playbook that needs others applied first gets them in the
  prepare playbook, a run of its own.
- **A round trip through the code under test proves symmetry, not correctness:**
  a role that writes a value and reads it back, to a stand-in for a device or an
  API, is idempotent on a wrong rendering too. Compare what it wrote with
  literal values worked out by hand.
- **A captured output and a hand-made fixture test different things:** output
  captured from the real tool proves a parser against the fields and types a
  real system prints, but its values coincide (two counters equal, the rest
  zero), so a parser that reads the wrong field passes too. Keep beside it a
  hand-made case whose fields all differ.
- **A guard that fails the play is asserted from outside it:** an importing
  playbook cannot rescue a failed play, so the verify playbook runs the playbook
  under test with an `ansible-playbook` command on the controller (Molecule
  exports `ANSIBLE_CONFIG` and `MOLECULE_INVENTORY_FILE`, read at 26.9) and
  asserts on the exit status, the output (failures go to the standard error:
  Molecule's `ansible.cfg` sets `display_failed_stderr`), and the state.
