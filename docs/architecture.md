# Architecture

One NixOS flake builds the desktop and laptop from shared system defaults,
host hardware settings and each user's packages and home files.

## Hosts and users

`flake.nix` lists the hosts and which users live on them:

```nix
nixosConfigurations = lib.mapAttrs mkHost {
  desktop.users = ["lex"];
  laptop.users = ["lex"];
};
```

For each host, `mkHost` passes `inputs`, `host` and `users` to the NixOS
modules. `import-tree` picks up `.nix` files under `global/`, `modules/`,
`hosts/<host>/` and the selected `users/<user>/` directories, skipping
`home/`. `mkHost` imports `theme/base` separately.

A host turns modules on in `hosts/<host>/default.nix`
(`modules.desktop.hyprland.enable`, `modules.theme.default`, ...). A user can do
the same for things that follow the person rather than the machine, such as
`modules.software.gaming.enable` in `users/lex/default.nix`.

`modules/dotfiles.nix` feeds generated files and the global, host and user
`home/` layers to `lib/dotfiles.nix`, in that order. On a switch, Hjem
installs the result as writable copies in `$HOME`, replacing local edits.
Run `dotfiles status` first. See [Dotfiles](dotfiles.md) for merge rules.
The [theme command](themes.md) manages its own files at runtime.

`modules.services.otrust` selects the client user and an external config file.
The root daemon skips startup if the file is absent. After provisioning
`~/.config/otrust/client.rhai`, start it with `sudo systemctl start otrust`.
Only trusted users should be able to change that file.

## Packages

| Need | Where |
| --- | --- |
| A package from nixpkgs | `users/<user>/packages.nix` |
| A package that needs a NixOS service, group or kernel module | `modules/software/<name>.nix`, enabled from a host or user |
| A tweak to a nixpkgs package (wrapper, patch, override) | `overlays/<name>.nix`, a plain `final: prev:` overlay picked up automatically |
| A package that doesn't exist in nixpkgs | `pkgs/<name>/package.nix`, a `callPackage` function exposed as `pkgs.<name>` |

`lib/packages.nix` loads the same package definitions for the host overlay
and standalone outputs such as `nix build .#hid-send`. Declare source inputs
as function arguments only in the packages that use them.

See [OMP](omp.md) for the user wrapper, managed settings, extensions and
provider setup.

## Decisions

Each entry records when a choice was made or first documented and why.

- 2026-10-01: Separate global, host and user layers so personal settings follow the user across machines.
- 2026-12-13: Keep rootful Docker and the `docker` group for socket activation and on-demand NVIDIA CDI generation.
- 2026-12-13: Leave temporary Flatpak apps outside the flake because they are not worth packaging.
- 2026-12-13: Keep explicit `$HOME` exceptions for tools that do not support XDG paths.
- 2026-12-20: Share package discovery so the host overlay and standalone builds use the same definitions.
- 2026-12-20: Keep the OpenCode Zen free-tier fetch patch and drop the paid OpenCode Console provider. OMP's built-in `opencode-zen` provider does not send the OpenCode client identity.
- 2026-12-21: Install Tern as `pkgs/stencil-tern` from Stencil's signed release binary, beside kitty. Tern turns off self-update and desktop integration in the Nix store, so a version bump updates it. Its session daemon starts when Tern opens; keep **Start at login** off, because that autostart entry would point to an old store path.
- 2026-12-21: Give Tern's Disassembler the nixpkgs Ghidra through `GHIDRA_INSTALL_DIR`, with JDK 25 as the default Java (`programs.java`, sets `JAVA_HOME`) and Python 3.13 beside 3.14 for the PyGhidra venv. IDA Free has no idalib and Binary Ninja Free has no headless use, so Tern cannot use them. Tern's auto-provisioned Ghidra would sit outside the flake and need Python 3.10–3.13 or `uv`.
- 2026-12-22: Pin Blockbench plugins in `pkgs/blockbench-plugins` and load them with a small patch in `overlays/blockbench.nix`. Blockbench keeps its plugin list in localStorage, so files on disk do not install a plugin. To add a store plugin, add its ID to `store` and update the hash. Disable a pinned plugin in the app instead of uninstalling it, because it returns at the next start.

## Constraints

### Docker privileges

`modules/software/docker.nix` starts Docker on demand. In this setup,
rootless Docker would start at login or need a socket proxy, could not
trigger the NVIDIA CDI generator on demand and would use a separate image
store. `extraGroups` in `users/lex/default.nix` gives `lex` access to the
rootful Docker socket. **Any process running as `lex` can gain root through
that socket.**

Drop rootful Docker and the group membership when rootless Docker supports
socket activation and CDI without a boot-time generator, or when GPU
containers are no longer needed.

### Flatpak apps

`global/default.nix` enables `services.flatpak`, but the flake does not
install Flatseal, Sober, Qt Design Studio or mcpelauncher. They live in
`/var/lib/flatpak`, so a new host or a reinstall will not have them. Drop
this exception once the apps are gone or declared through nixpkgs or
`nix-flatpak`.

### Files directly under `$HOME`

`global/xdg.nix` sets XDG paths for the whole session. These tools still
leave files or links outside those directories. Move the data and remove
each exception when the tool supports its XDG path.

- `~/.android`: adb ignores `ANDROID_USER_HOME` and writes its key and log here.
- `~/.dotnet/corefx`: .NET hardcodes `$HOME/.dotnet` for its certificate store.
- `~/.java`: the JDK writes its font cache and user preferences here. We
  dropped `_JAVA_OPTIONS` because it printed on every JVM start.
- `~/.kube/*.yaml`: the homelab project's `kubeconfig` command writes these
  files. Move them when it writes to `$XDG_CONFIG_HOME/kube`.
- `~/.claude`: a symlink to `~/.config/claude` for tools that ignore
  `CLAUDE_CONFIG_DIR`.

## Verification

| Command | Scope |
| --- | --- |
| `just check-docs` | README links and [workaround markers](workarounds.md) |
| `just check-host laptop` | Host evaluation and module checks |
| `just check-shell laptop` | Deployed Lua and QML plus desktop behavior |
| `just build laptop` | Build the laptop system with `nh` without activating it |
| `just check` | All flake checks, including both hosts, packages and the project template |

Nix excludes new files from a Git flake until Git tracks them.

## Templates

`templates/project` is a blank repo: dev shell, justfile, AGENTS.md and
age-encrypted private files. `nix flake init` without `-t` uses it, because
`global/nix.nix` points the registry's `templates` at this flake; it sees
template changes after a switch. NixOS's own templates are under
`nix flake init -t nixos-templates#<name>`.

nixpkgs comes from the nixos.org channel tarballs
(`https://channels.nixos.org/<branch>/nixexprs.tar.zst`), in this flake and in
the template: they are smaller than GitHub's archives and not rate limited.

<div align="right">

Updated by GPT-6.3 Astra, Claude Opus 5.5 and Claude Opus 5.6

</div>
