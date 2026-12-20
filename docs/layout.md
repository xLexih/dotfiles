# Layout

Everything under `global/`, `modules/`, `hosts/<host>/` and `users/<user>/`
is imported automatically, so a new `.nix` file there is picked up without
being listed anywhere. `home/` directories are skipped: they hold dotfiles,
see [dotfiles.md](dotfiles.md).

## Hosts and users

`flake.nix` lists the hosts and which users live on them:

```nix
nixosConfigurations = lib.mapAttrs mkHost {
  desktop.users = ["lex"];
  laptop.users = ["lex"];
};
```

A host turns modules on in `hosts/<host>/default.nix`
(`modules.desktop.hyprland.enable`, `modules.theme.default`, ...). A user can do
the same for things that follow the person rather than the machine, such as
`modules.software.gaming.enable` in `users/lex/default.nix`.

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

`pkgs/omp-extensions/` contains one directory per extension with a
`package.json`, plus shared provider code in `shared/`. `users/lex/omp.nix`
installs the extensions after a switch. `just check-provider moyuu` runs the
packaged tests for one provider.

### OMP provider changes

Remove Surplus, GLM and old free-provider selections from your own model
roles in `~/.config/omp/agent/config.yml`. A switch does not edit that file.
Run `omp models refresh` after changing a key, group or access limits. OMP 19
caches discovery by provider, not by key.

| Provider | Setup |
| --- | --- |
| `gemini-free` | `/login gemini-free` or `GEMINI_FREE_API_KEY`. Check the project's billing tier in AI Studio first. A paid project can incur charges. |
| `moyuu` | `/login moyuu` or `MOYUU_API_KEY`. Use `/usage` for quota and `/moyuu-usage` for token details. |
| `openbroker` | `/login openbroker` or `OPENBROKER_API_KEY`. Account balances use GNK. |
| `tokenrouter` | `/login tokenrouter` or `TOKENROUTER_API_KEY`. Public default-group prices can differ from your bill. |
| `cline-api` | Paid only. Set `CLINE_ENABLE_PAID=1` before starting OMP, then `/login cline-api` or use `CLINE_API_KEY`. |
| `opencode-console` | Paid only. Use `/login opencode-console`. The old Zen credentials are not reused. |

## Verification

`just check` checks the flake, including both hosts, packages, the project
template, file layering and shell behavior. `just check-host laptop` checks
host evaluation and module checks. `just check-shell laptop` checks the
deployed Lua and QML along with desktop behavior. Use `just build desktop`
to build that host with `nh` without activating it.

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
