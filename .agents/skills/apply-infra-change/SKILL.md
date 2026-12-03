---
name: apply-infra-change
description: >-
  Apply a change to a running service or host safely: an infrastructure or
  configuration apply, a version upgrade, a migration, a re-seed, a restore, a
  failover, or a rollback, whether driven by Ansible, Terraform, Nix, Compose,
  or by hand. Use when asked to apply, deploy, upgrade, migrate, restore, or
  roll back a service or host, when a dry-run or check run is about to be
  followed by the real run, when verifying that such a change took effect, or
  when a host is re-imaged or moved to a new operating system release, fails a
  version requirement, or lacks a path the previous release shipped.
license: MIT
---

# Apply an Infrastructure Change

Take a change from a reviewed plan to a verified result without damaging live
state along the way. The evidence from each step is what the report carries, not
the exit status of the tool.

## 1. Secure a Pre-Change Copy

Before a change that can damage a service's state (an upgrade across a breaking
release, a re-seed, a migration), run the service's backup job by hand and
record the snapshot it saved, so the copy also exercises the backup and restore
paths (and is encrypted at rest where the backup path encrypts). An ad-hoc
tarball is the fallback where no backup path exists.

A canary or a trial activation needs the copy first as well: a mode that returns
to the previous software on restart (a test activation, a container started
again from its old image) does not undo what the new version wrote to the
service's state on its first start (a migrated database).

## 2. Dry-Run and Review the Predictions

When the tool offers a dry-run or check mode (Ansible `--check --diff`,
`terraform plan`, `docker compose --dry-run up`), run it before the
state-changing run and review the predicted changes for unintended destructive
effects (deletions, teardowns, replacements), not just for errors. Treat an
unexpected destructive prediction as a bug to root-cause before applying.

A Compose stack applied after a gap recreates every container whose image pin
changed since the last run, and an Ansible check run whose pull and `up` are
`command` tasks predicts neither the pull nor the recreation. Before such an
apply, compare each service's pinned image with its running container's image
(`docker inspect --format '{{.Config.Image}}'`) and state which containers the
apply will upgrade. A string match is conclusive only for digest pins: with a
tag (or `pull_policy: always`), run `docker compose pull` first, then
`docker compose --dry-run up` to see which containers it would recreate. To
predict it without pulling, compare each image's local digest
(`docker image inspect --format '{{.RepoDigests}}'`) with the registry's
(`docker buildx imagetools inspect <image> --format '{{.Manifest.Digest}}'`):
equal digests mean the pull brings nothing (observed with Docker 29.10 and
Buildx 0.39 on images pulled by tag; an image with no repository digest proves
nothing). `docker compose --dry-run pull` does not answer it: its dry-run client
only resolves the reference, so it reports a pull either way
(`pkg/dryrun/dryrunclient.go` at Compose 5.8.1).

A deploy after a gap can also carry a major version bump of a service: read its
release notes against the deployed configuration first. A migrator that rewrites
a file the role renders (a version key, a renamed option) restarts the service
on every later run until the template follows the migrated file.

For a by-hand rewrite of a state file the service reads at startup (such as an
integration's stored configuration entry), dry-run the rewrite before stopping
anything: re-serialize the unchanged document and abort unless it matches byte
for byte (a store's layout can mix compact records inside an indented wrapper),
and assert on the count of records to change. Then run the stop, backup copy,
and edit as one `sh -e` script on the host whose `EXIT` trap starts the service,
using the host's own shell.

A restart applies everything that changed since the last start, not only the
change being made. Before restarting a machine, a guest, or a service, list what
it reads only at start (a guest's first-boot data such as cloud-init, pending
virtual machine configuration, an installed kernel, a unit file changed without
a restart) and compare the time each changed with the time of the last start.

## 3. Silence the Alerts the Downtime Will Raise

Before a change that takes hosts down (a reboot, a stop of a shared service),
silence the availability alerts of those hosts and of the guests and consumers
that go down with them (a hypervisor's guests, a share's clients).

- A silence covers the alert's own duration, not only the maintenance window: a
  reboot alert that fires for an hour after the boot outlives a one-hour silence
  added just before the reboot.
- Probe alerts carry the probed target as their instance, so a host silence
  misses them: add a second silence matching their alert names and an instance
  pattern for the host's probed targets (matchers within one silence are ANDed
  and anchored; the alert-name matcher alone silences every target's probes).
- When the change takes down a replica of the monitoring stack, or the machine
  that hosts one, create the silences on a replica that stays up, and silence
  that replica's alerts about its unreachable peer as well: they carry the
  surviving replica as their instance, so the host silence misses them.

## 4. Rehearse Recovery Paths on Scratch Targets

A verification of a restore, a migration rollback, or a failover runs against a
copy or a scratch location, never against live state, unless the user asked for
the real operation; an in-place restore run as a rehearsal rolled a live service
back by hours. A dry run of the command proves the command, not the outcome, so
it does not replace the scratch rehearsal.

Drill a recovery path by blocking the dependency from the client (a firewall
rule dropping the share's port on the consumer host) rather than by stopping the
shared service: the other consumers stay up, and the blocked case is the slow
one (a hung attempt bounded by a timeout) that a stopped service, which refuses
the connection at once, never exercises.

## 5. Put Detection in Place Before a Fix

When the change fixes a failure that monitoring did not catch, prefer adding or
repairing the check first and confirming it fires on the broken state, then
applying the fix and confirming the check clears. When the fix cannot wait,
reproduce the failure afterwards to exercise the check. A check never exercised
on the real failure is unverified.

## 6. Verify the Resulting State

After the operation completes, verify the actual resulting state with read-only
checks and report the evidence, rather than assuming success from the tool's
exit status.

- After a change made behind a silence, read the suppressed-alerts gauge and the
  notification counter of the alert manager to confirm nothing left.
- Read the boot time of every machine the change touched: an apply that the plan
  called an in-place update can have restarted it (compare the uptime on a
  machine without a real-time clock, whose boot time moves when its clock
  syncs).
- A reboot that had a purpose is verified by that purpose (the running kernel
  against the newest installed one): the marker that asked for the reboot is
  cleared by any boot, including one that changed nothing.
- A service unit reporting active does not guarantee the service accepts
  requests: verification probes issued right after activation need bounded
  retries.
- An exporter or endpoint answering is not data present: check for the series or
  records its consumers rely on (a metrics exporter can answer scrapes with none
  of the series the alerts use).
- A job that succeeds is not its input processed: after widening a backup set or
  a job's inputs, list what the run produced (the snapshot's paths and a file
  under each new one), since a sandboxed or permission-bound job skips a path it
  cannot see and exits 0.
- A message bus holding the right retained payloads is not the consumer having
  consumed them: read the consumer's own state store (its registry, its state
  database) before reporting the consumer healthy.
- After a reboot or restart, derive the list of running services from a fresh
  listing and report only what it shows: never carry an earlier "up" forward; a
  service absent from the new listing is a finding to report, not a gap to fill
  from the earlier one.
- A before-and-after difference is reported from a diff of the saved before and
  after outputs, never from counts remembered from different baselines.
- A check that filters out known noise reports the filter with its verdict and
  counts what the filter matched: "no errors" read from a filtered listing
  claims more than was checked, and known lines can hide a second recurring
  error among them.
- A wait armed before the action that triggers it (a push the user runs) keys on
  the state to reach (the version the host runs), not on an identifier predicted
  beforehand: a pull-based deployer can report the branch tip it fetched, which
  can carry later commits than the one awaited.
- Smoke-test through the consumer's access path: exercise the same stack real
  consumers use (same client software, credentials, and network route) instead
  of installing ad-hoc tools—for example, an ephemeral CIFS mount with
  production mount options and the deployed credentials file, followed by
  unmounting and removing the mount point (get approval first, since even an
  ephemeral mount is a state change), rather than adding `smbclient`.
- A DHCP reservation added for a host that holds a dynamic lease splits the name
  from the address until the host renews: depending on the server, DNS may
  answer the name with the reserved address right after the restart (a router
  that writes reservations to its hosts file does), while the host keeps its old
  address until its renewal time (by default half the lease, counted from when
  it was obtained), when the server refuses the old address and the host moves.
  Consumers that reconnect by name fail in that window. Right after the apply,
  renew the lease on the host (`dhcpcd -n <interface>`,
  `networkctl renew <interface>`, or the client's equivalent) and re-read the
  server's lease table: a state change the plan lists for approval, and one that
  drops the connections to the old address, the agent's own SSH session
  included, so run it detached when connected to that host.

## Hosts Moving to a New Release

- **Upgrade the host that fails a requirement, never patch around it:** a
  package pinned from another release, a binary installed beside the package
  manager, or an option that silences the check (pip's Python requirement) is
  state that drifts from the host's release and a second package manager to
  maintain; move the host to a release that meets the requirement.
- **Write for the release the fleet will run:** when a host is about to be
  re-imaged onto a new release, a role targets that release only: no version
  conditional keeps the old release working for a host that will not exist, and
  nothing is applied to the host about to be wiped; verify the new release
  through a rescue or test system, and record in the todo list which steps the
  old host must avoid until the re-image.
- **A missing path on a new release names a consumer to find, not a directory to
  create:** before creating a directory that the previous release shipped and
  the new one lacks, read what consumes the path (the man page, `strings` on the
  binary) and whether the release moved it; a directory nothing reads hides the
  defect behind a green run.
