# NixOS Release Upgrade

Read before moving a flake's `nixpkgs` input to the next NixOS release, and when
a switch across releases reports a failure.

## Before the Change

- **`system.stateVersion` stays at its value:** it records the release whose
  on-disk layouts the host's data was created with, and modules read it to keep
  those layouts, so raising it upgrades nothing and can move where a service
  looks for its data. To see what it gates in the new release, search the
  nixpkgs modules for the release string beside `stateVersion`.
- **Evaluate before editing:** run the flake's checks against the new release
  without touching the lock, and the same command without the override as the
  baseline, since an output can fail on every release:

  ```sh
  nix flake check --no-build --keep-going --no-write-lock-file \
    --override-input nixpkgs github:NixOS/nixpkgs/nixos-<release>
  ```

  `--no-build` cannot evaluate an output that imports from a derivation not yet
  in the store and fails with "path ... is not valid" (observed on nix 2.34):
  evaluate that output's `drvPath` with `nix eval`, which builds the import.

- **Read the defaults that moved, not only the release notes:** evaluate the
  options the notes name on both releases (`nix eval` on
  `nixosConfigurations.<host>.config.<option>`, with and without the override),
  and compare one built system with the running one
  (`nix store diff-closures <running> <new>`) for the versions that move.
- **Update the one input:** `nix flake update nixpkgs` leaves the locks of the
  other inputs alone, so a failure is attributable to the release.

## What a Switch Across Releases Does

- **The boot entry is written before activation:**
  `switch-to-configuration switch` installs the bootloader entry, then
  activates, and exits with status 4 when a unit failed to start or reload (read
  in the `switch-to-configuration-ng` source of nixos-26.05). A switch that
  reports a failure can therefore leave a working system whose next boot is the
  new one. Read which units failed in its output, and confirm the next boot (on
  systemd-boot, the default entry of `bootctl list`; in a container that boots
  through an init script, the `exec` line of `/sbin/init`) before choosing
  between a restart and a rollback.
- **Switch inhibitors start with 26.05:** a system lists them in its
  `switch-inhibitors` file (`system.switch.inhibitors`), and the pre-switch
  check refuses `switch` and `test` when a value differs between the running
  system and the new one, comparing only the keys both systems have. It skips
  `boot` and `dry-activate`, and `NIXOS_NO_CHECK=1` turns off every pre-switch
  check. A system built from an earlier release has no such file, so the first
  upgrade past it applies in place even a change the new release marks as
  needing a reboot.
- **A unit that is reloaded instead of restarted can fail the in-place switch
  when its implementation changes:** systemd asks the running process to reload
  the way the new unit defines, and the old implementation may never answer (the
  switch prints "Failed to reload" with the unit's name and the journal "Reload
  operation timed out"; observed with systemd 260 when the D-Bus default moved
  to dbus-broker in 26.05). The switch reports status 4, and a restart of the
  host, not of the unit, brings the new implementation up. A tool that deploys
  on its own (a GitOps agent) can record such a switch as failed and not retry
  it: read its record after the restart too.
- **`boot` and a restart avoid the in-place switch:**
  `switch-to-configuration boot` installs the boot entry and exits without
  activating (same source), so the old processes never run under the new units.
  It costs a restart per host, which a release upgrade usually needs anyway.
