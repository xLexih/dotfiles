# Dotfiles

[Hjem](https://github.com/feel-co/hjem) copies `global/home/.config/kitty/kitty.conf`
to `~/.config/kitty/kitty.conf`. When several sources define the same path,
the build combines them from lowest to highest priority:

```
generated (dotfiles.files)  ->  global/home  ->  hosts/<host>/home  ->  users/<user>/home
```

- Text files (`.conf`, `.lua`, `.css`, `.ini`, shell files, ...) concatenate.
  Each nonempty part ends with a newline. The global `hyprland.lua` defines
  `mainMod`, the host adds monitors, and the user adds autostart and binds.
- For `.json`, two objects merge recursively. Otherwise the higher layer wins,
  even at the top level. For example, a host can set just `{"window.zoomLevel": 1}`
  in `.config/VSCodium/User/settings.json`, but must supply the whole array to
  replace `cmake-tools-kits.json`. A single JSON file keeps its formatting.
- For `.jsonc`, `.yaml`, `.yml`, `.toml`, `.qml`, `qmldir` and `.svg`, the
  highest layer replaces the others.
- Images (`.png`, `.jpg`, `.jpeg`, `.webp`, `.gif`, `.ico`) and fonts (`.ttf`,
  `.otf`, `.woff`, `.woff2`) come from the highest layer, byte for byte.

Hjem installs these files as writable copies (mode `0644`). **Switching
generations resets local edits.** For formats that support comments, files
from a `home/` directory start with a warning.

Modules can generate files with `dotfiles.files`, such as Hyprland's portal
config. A `home/` file at the same path extends or replaces that content.
The [theme command](themes.md) manages files such as kitty colors and GTK CSS
separately.

## Check local edits before a rebuild

```sh
dotfiles status
dotfiles diff
dotfiles diff .config/kitty/kitty.conf
dotfiles explain .config/hypr/hyprland.lua
```

`status` groups changes, missing files and unexpected file types. `diff` shows
edits from the installed version to the current copy, with mode changes and
binary differences reported separately. `explain` shows the expected store
file, mode, strategy and sources from lowest to highest priority. Paths are
relative to `$HOME` or absolute beneath it. None of these commands writes files.

The baseline is the **active generation**, not your current checkout. The
manifest at `/etc/dotfiles/<user>.json` records the resolved sources for
enabled copies in `hjem.users.<user>.files`, including direct Hjem copies.
Only explicit permissions are checked. Unmanaged files and Hjem symlinks are
outside the report. Port edits you want to keep to the appropriate source
before switching generations.

For VSCodium, comparison ignores JSON formatting, `workbench.colorTheme`,
`editor.semanticHighlighting.enabled` and the colors and TextMate scopes
set by the theme. Personal color keys and other token rules still count.

`status` and `diff` exit with `0` for a match, `1` for differences, or `2`
for errors such as an unknown path or unreadable file.

## Placeholders

Text files in `home/` can use `{{name}}`, filled in at build time. A module's
`dotfiles.files` text is already generated and is not substituted:

| Placeholder | Value |
| --- | --- |
| `{{qml.importPaths}}` | Quickshell's QML import paths, for qmllint |
| `{{pkgs.<attr>}}` | store path of a package, e.g. `{{pkgs.nix-direnv}}` |
| `{{host}}`, `{{flake}}` | host name, store path of this flake |

An unknown placeholder fails the build with the file name, so typos don't ship.
Modules add their own with `dotfiles.vars."name" = "value";`.

<div align="right">

Updated by GPT-6.3 Astra

</div>
