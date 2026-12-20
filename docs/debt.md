# Debt

Workarounds that stand in for a proper fix. Each entry says when to remove it.
Add an entry when you patch around upstream; delete it with the workaround.

## nix-direnv gcroot touch

- **Where:** `overlays/nix-direnv.nix`
- **Why:** nix-direnv 3.2.0 touches `.direnv/flake-profile-*` on every load.
  The glob also hits the watched `.rc`, so shells in the same project reload
  each other at every prompt ([#786](https://github.com/nix-community/nix-direnv/issues/786),
  [#810](https://github.com/nix-community/nix-direnv/issues/810)).
- **Cost:** `nh clean` can collect the dev shell roots. `programs.nh.clean` is
  off, so nothing collects them today.
- **Remove when:** nixpkgs ships [nix-direnv #790](https://github.com/nix-community/nix-direnv/pull/790).
  The patch fails if the version changes or it no longer finds exactly two
  refresh calls. Check the new source before removing the overlay and this entry.

## direnv bash hook override

- **Where:** `_direnv_hook` in `global/home/.bashrc`
- **Why:** direnv's bash hook loses its partial diff on Ctrl-C, so every
  prompt restarts the slow load (upstream issue #1665). The override traps
  SIGINT with a no-op so the diff is applied. It also mutes the load output.
- **Cost:** direnv hook changes after 2.38.2 do not reach this shell.
- **Remove when:** #1665 is fixed. Keep only the coloring part, or drop it.

## Rootful Docker with the docker group

- **Where:** `modules/software/docker.nix`, `extraGroups` in
  `users/lex/default.nix`
- **Why:** rootless Docker loses socket activation (it would start at login
  or need a socket proxy), can't trigger the on-demand NVIDIA CDI generator,
  and keeps images in a separate store.
- **Cost:** the `docker` group is root-equivalent: any process running as lex
  can get root through the socket.
- **Remove when:** rootless Docker supports socket activation and CDI without
  a boot-time generator, or GPU containers are no longer needed.

## Imperative Flatpak apps

- **Where:** `services.flatpak` in `global/default.nix`; apps live in
  `/var/lib/flatpak` (Flatseal, Sober, Qt Design Studio, mcpelauncher).
- **Why:** temporary installs that aren't worth packaging.
- **Cost:** not reproducible; a reinstall or a new host loses them.
- **Remove when:** the apps are gone or declared (nixpkgs or `nix-flatpak`).

## Dotfiles that stay in $HOME

- `~/.android`: adb ignores `ANDROID_USER_HOME` and writes its key and log
  there.
- `~/.dotnet/corefx`: .NET hardcodes `$HOME/.dotnet` for its certificate
  store.
- `~/.java`: the JDK writes its font cache there. User prefs live there too
  since `_JAVA_OPTIONS` was dropped (it printed on every JVM start).
- `~/.kube/*.yaml`: the homelab project's `kubeconfig` command writes them.
  Move them once that tool writes to `$XDG_CONFIG_HOME/kube`.
- `~/.claude`: a symlink to `~/.config/claude` for tools that ignore
  `CLAUDE_CONFIG_DIR`.
- **Remove when:** the tool gains an XDG location; then move the data.
