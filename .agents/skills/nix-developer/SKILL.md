---
name: nix-developer
description: >-
  Develop declarative Nix and NixOS configurations. Use when the user asks to
  create, update, or debug Nix code, flakes and `flake.lock`, Nix development
  shells, Home Manager setups, NixOS hosts and modules, derivations, NixOS VM
  tests (`nixosTest`), `nix fmt` or treefmt, or reproducible environments, when
  NixOS hosts move to a new release (`system.stateVersion`, switch inhibitors, a
  `switch-to-configuration` that reports a failure), or you need to develop Nix
  code.
license: MIT
---

# Nix Developer

Develop modern, reproducible Nix and NixOS configurations.

## Core Principles

- **Prefer Flakes:** Always default to using Nix Flakes (`flake.nix`) for new
  configurations and shells, as they are the modern standard for
  reproducibility.
- **Formatting and linting:** Configure `treefmt` to run `nixfmt`, `deadnix`,
  and `statix`. Run formatting with `nix fmt` from the flake's directory: its
  arguments are files to format, and it resolves the flake from the current
  directory, so `nix fmt <flake directory>` run from elsewhere fails with "is
  not part of a flake" (nix 2.34). For more information, see
  [references/nix-treefmt.md](references/nix-treefmt.md).

## Workflows

### 1. Set up a project environment

When tasked with setting up a project environment:

- Create a `flake.nix` with an `outputs` function providing a
  `devShells.<system>.default`.
- Use `mkShell` from `nixpkgs` to define `buildInputs` (runtime dependencies)
  and `nativeBuildInputs` (build tools).
- Include standard development tools (e.g., linters, LSPs) relevant to the
  project's primary languages.
- Recommend setting up `direnv` with `use flake` in `.envrc` for automatic shell
  loading.

### 2. NixOS Host Configuration

When configuring a NixOS machine, prioritize testability and separation of
concerns by splitting configuration layers:

- **Logical Configuration (`configuration.nix`):** Declare all logical
  features—roles, logical packages, system services (e.g. SSH), local users,
  state version, and network parameters. This file should remain agnostic of
  physical hardware.
- **Physical Entrypoint (`default.nix`):** A thin entrypoint module that only
  imports the logical configuration (`configuration.nix`), physical hardware
  profile (`hardware.nix`), and disk partition definitions (`disko.nix`).
- **Submodule Encapsulation:** Keep the high-level entrypoint clean by importing
  hardware/filesystem modules (e.g., `inputs.disko.nixosModules.disko`) directly
  inside the configuration submodules that require them (e.g., `disko.nix`),
  rather than at the top level.
- **Expose via Flakes:** Expose the complete target system under
  `nixosConfigurations` in `flake.nix` importing the physical `default.nix`
  entrypoint.
- **Comment every role option a host file sets:** each value gets a comment with
  its meaning and the reason for the value (the reservation an address comes
  from, what an interface restricts); hostnames stay in the values, out of the
  comments.
- **Discover per-kind files instead of listing them:** a role whose variants
  live in files under a directory (platforms, payload types) registers them from
  `builtins.readDir`, keyed by filename, each taking one shared argument set
  with `...`, as the flake discovers hosts; option enums derive from the
  listing.

### 3. Home Manager (User Environment)

When configuring user-specific dotfiles or packages:

- Utilize `home-manager` as a NixOS module or as a standalone flake output.
- Structure configurations by grouping related programs (e.g., `git`, `shell`,
  `editor`).

### 4. Integration Testing and Verification

Verify NixOS host configurations with sandboxed VM integration tests:

- **Service-Aware VM Testing:** Use the NixOS test framework (`nixosTest` /
  `pkgs.testers.nixosTest`) to run VMs in QEMU. Prioritize declarative,
  auto-deriving test generators (`make-test.nix`) that analyze the host's
  evaluated system configuration to dynamically provision QEMU serial devices
  and dynamically concatenate Python test assertions.
- **Automatic Flake Discovery:** Avoid manual check declarations. Configure
  `flake.nix` checks to auto-scan the `hosts/` directory and automatically
  register any host that has a `test.nix` file, ensuring CI instantly tests any
  new host configuration.
- **Pure-Evaluation Mocking:** Utilize conditional paths (`builtins.pathExists`)
  and VM-overrides (`lib.mkVMOverride`) in the test suite to dynamically mock
  out private/non-tracked keys and configuration files, ensuring isolated tests
  evaluate successfully.
- **Read the Reference Guide:** For a complete walkthrough, implementation
  example, and advanced debugging/mocking tips, see
  [references/nix-testing.md](references/nix-testing.md).

### 5. NixOS Release Upgrade

Before moving NixOS hosts to a new release, and when a switch across releases
reports a failure, read
[references/nixos-release-upgrade.md](references/nixos-release-upgrade.md): what
to evaluate and compare before the change, why `system.stateVersion` stays, and
what such a switch does to the boot entry and to changes that need a restart.

## Best Practices

- **Module reconciliation defaults:** before keeping part of a service's
  configuration imperative (managed through its API or GUI), read the module's
  activation-time reconciliation behavior in the nixpkgs source at the version
  in use (locate the deployed generation's setup unit in the module source, read
  its script, and note the API verbs and which calls can fail silently). Many
  modules delete or replace undeclared objects on every activation by default
  (e.g. `services.syncthing` `overrideDevices` and `overrideFolders` default to
  `true` and delete undeclared devices and folders even when none are declared),
  strip imperatively added fields from declared objects, or reset undeclared
  keys when any key in a settings section is declared. Disable such flags
  explicitly, leave sections holding imperative fields undeclared, and verify
  imperative state survives activation. When the behavior is a defect, check
  nixpkgs master for an upstream fix before designing a workaround, and record
  which release delivers it. The same reading covers access control: a module
  that always writes an ACL or password file (as `services.mosquitto` does per
  listener) denies what the daemon's defaults allow, so an open service needs
  explicit permissive settings.
- **A derivation output carries no ownership or special bits:** the store
  normalizes every file to root, strips setuid, setgid, and sticky bits, and
  removes write bits, so an artifact that must exist as an unpacked tree with
  them (a root filesystem to export over NFS) is produced at runtime by a
  privileged unit from a pin declared in Nix (URL and hash verified after the
  download); an image or archive that carries them inside (an ext4 image from
  `mkfs.ext4 -d` run under `fakeroot`, without which the image records the build
  user as owner) can still be a derivation.
- **The configuration's shape cannot depend on `config`:** the set of options a
  module defines, its `imports`, and the list a `lib.mkMerge` merges cannot be
  computed from an option at or beneath the level the merge sits at, which at
  the root of `config` is every option (a root merge list mapped over the
  declared hosts fails with infinite recursion); list every candidate statically
  and guard each with `lib.mkIf`. A value under one option may come from
  `config`, attribute names and a merge list included (a unit per declared host
  under `systemd.services` evaluates fine).
- **Activation waits for every unit it starts:** switch-to-configuration blocks
  on the jobs it submits, so a `Type=oneshot` that downloads or unpacks for
  minutes holds the deployment; make such a unit `Type=exec` with
  `RemainAfterExit` and a readiness stamp its consumers check.
- **A transient unit has none of the declared units' default path:** NixOS gives
  declared units coreutils and friends through their generated `PATH`, while a
  `systemd-run` command runs with systemd's compiled-in default, its own `bin`
  directory (so `systemctl` resolves and `rm` does not); the executable it runs
  carries every tool it calls (`writeShellApplication` `runtimeInputs`,
  coreutils included).
- **Developer Workflow and Debugging:**
  - A check proves only what its steps exercise, and its comment claims no more:
    a persistence claim needs a restart between the write and the read (for
    example, Mosquitto serves retained messages from memory and writes to disk
    at shutdown, on `SIGUSR1`, or every `autosave_interval`), and an access-rule
    claim needs a client of each identity the consumers use.
  - The test driver's `machine.succeed` runs commands under `pipefail`, so avoid
    early-exiting pipe consumers (`grep -q`) on large output.
  - `machine.wait_for_unit` proves the unit is active, not that the service
    accepts requests: assert on behavior with
    `machine.wait_until_succeeds(..., timeout=N)` instead of a one-shot
    `machine.succeed`.
  - `nix config show system-features` run as a user prints the client's value:
    `kvm` is included when `/dev/kvm` is accessible (nix.conf,
    `system-features`), so a user outside the device's group does not see it
    while the daemon can accept builds that require it (that gap observed on nix
    2.34; probe with a trivial derivation that sets `requiredSystemFeatures`).
  - For inspecting compiled test scripts (`config.testScriptString`), handling
    asynchronous udev device races (`machine.wait_for_file`), and interactive VM
    debugging, see [references/nix-testing.md](references/nix-testing.md).

### Flake development

- Explicitly pin the flake to a release branch (e.g.,
  `url = "github:NixOS/nixpkgs/nixos-25.11"`).
- Use `inputs.nixpkgs.follows` to unify `nixpkgs` across all inputs.
- Pass inputs to modules using `specialArgs = { inherit inputs; }`.
- In a Git repository, flake evaluation only sees Git-tracked files: `git add`
  newly created files before building or evaluating, or they are invisible and
  evaluation fails with a "not tracked by Git" error.
- Build flake checks with `--no-link` when the repository's `result` symlink
  carries meaning (e.g. staged build artifacts another tool consumes), so the
  check build does not clobber it.

### References

- [Nix command reference](https://nix.dev/manual/nix/latest/command-ref/command-ref)
- [treefmt example](references/nix-treefmt.md)
- [NixOS Integration Testing Reference Guide](references/nix-testing.md)
- [NixOS release upgrade](references/nixos-release-upgrade.md)
