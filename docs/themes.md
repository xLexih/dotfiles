# Themes

A named theme in `theme/` overrides the dark or light defaults. Wallpaper
palettes use the same defaults and application renderers.

Click the gear at the bottom of the bar to switch themes. Right-click to
go back. No rebuild is needed.

| Command | Action |
| --- | --- |
| `theme list` | List available themes. |
| `theme set <name>` | Select a theme. |
| `theme next`, `theme prev` | Cycle forward or backward. |
| `theme wallpaper <image>` | Set an image, including SVG, and prepare the [dynamic theme](#dynamic-theme). |
| `theme wallpaper default` | Use a Hyprland wallpaper. |
| `theme status` | Show the selection, installed variant, wallpaper, cache freshness and failed reloads. |
| `theme check` | Compare installed files and metadata with the selected theme without changing them. |
| `theme apply` | Restore the generated files. This overwrites edits to files the theme still owns. |
| `theme reload [target]` | Retry one or all integrations without reinstalling files. |
| `theme help` | List commands, themes and reload targets. |

Kitty, Hyprland borders, the bar, Firefox, VSCodium, the volume popup and
the GTK dark/light preference change immediately. GTK and Qt apps pick up
the new colors when they start. Each user's choice survives rebuilds.
`modules.theme.default` applies until the user picks a theme.

## Named themes

Create `theme/mytheme.nix`. It’s a module evaluated against
`theme/base/options.nix`. You can set as little as one color:

```nix
{
  variant = "light";
  palette.accent = "#6622cc";
  gnomeAccent = "purple";
}
```

The file name becomes the theme name. Use letters, numbers, `_` or `-`,
starting with a letter or number. `dynamic` is reserved. After a rebuild,
the theme appears in `theme list` and the gear cycle, and can be selected as
`modules.theme.default`. The default must be a named theme.

`theme/base/palettes.nix` defines the two Hexagon palettes. The variant
selects defaults for `bg`, `bgDark`, `bgDarker`, `surface`, `overlay`, `fg`,
`fgMuted`, `accent`, `accentAlt`, `accentBright`, `shadow`, `red`, `green`,
`yellow`, `blue` and `cyan`. Override any subset with `#rrggbb` colors. An
invalid color fails evaluation. Dependent roles and terminal colors follow
your overrides unless you set them explicitly.

Everything else has a default derived from `palette` or `variant` and can be
overridden in the theme file:

| Option | Default |
| --- | --- |
| `variant` | `"dark"`; picks the dark or light GTK theme, Kvantum theme, KDE look and feel, and the dark/light preference reported to GTK, Firefox and VSCode |
| `roles.*` | what a color is used for: `selectionBg`, `border`, `focus`, `hoverBg`, `link`, ... |
| `terminal.*` | kitty and VSCode terminal colors, including `normal.*` and `bright.*` ANSI colors: `accent` cursor, `overlay` selection, `surface` inactive tabs; on light themes ANSI black and bright white are `fg`. Shell prompts use ANSI colors (magenta, green, bright black/magenta), so open terminals recolor on a switch |
| `spicetify.*` | Spotify `color.ini` keys |
| `gtk`, `cursor` | adw-gtk3, Bibata-Modern-Classic 24 |
| `icons` | Papirus-Dark or Papirus-Light by `variant`, folders tinted to match `gnomeAccent` |
| `fonts` | Noto Sans 11, JetBrains Mono 11 |
| `qt.kvantum`, `qt.lookAndFeel`, `qt.colorScheme` | KvArc(Dark), Breeze (Dark), the capitalized theme name |
| `gnomeAccent` | `"blue"` |

To reference your own palette in an override, take `config`:

```nix
{config, ...}: {
  palette.accent = "#c6a0ff";
  terminal.cursor = config.palette.accent;
  roles.selectionFg = config.palette.bg;
}
```

Targets read `colors` (the merged `palette` and `roles`) and `label` (the name
in title case). Both are read-only.

`hexagon.nix` overrides Spotify’s panel shades. `hexagon-light.nix` uses
the light palette and changes the GNOME accent.

## Switching

`base/render.nix` renders the named themes and two dynamic templates into
`/etc/themes`. Each has `theme.json`, a list of files, and a `home/` tree.
`base/command.nix` assembles the CLI (`theme.sh`), wallpaper selection and
caching (`wallpaper.sh`), installation (`install.sh`) and reloads (`reload.sh`).

`theme set`, `next`, `prev`, `wallpaper`, `apply` and `reload` serialize on
`~/.local/state/theme/lock`. A switch validates the render, stages files
beside their destinations, then renames them into place, including
`~/.config/theme/theme.json`. If publication or setting the wallpaper fails,
the previous files, cache and selection are restored. Reloads run only after
publication. A failed reload returns an error but leaves the new theme
installed. Its name stays in `theme status` until that hook succeeds.

The state directory holds the selected name, wallpaper path, installed paths
and file identities. Stale cleanup removes only an unchanged regular file
that the theme installed. Files now managed by Hjem (even copies), symlinks,
edits and replacements stay in place. A path claimed by both a theme and
Hjem fails the build. `theme apply` does overwrite edits to paths still
owned by the selected theme.

After a rebuild, `theme-<user>` reapplies the choice after Hjem finishes.
Hyprland runs `theme reload` at login. The `theme-check` system check runs
the CLI in an isolated home, exercising named and generated palettes,
readability, installation, recovery, ownership, caching and reload failures.

## Dynamic theme

Select `theme set dynamic` to follow the wallpaper. Its dominant color
tints the surfaces, screen frame and text. Its most vivid color supplies
the accent. Changing the wallpaper recolors the desktop while `dynamic` is
active.

`theme wallpaper <image>` validates the image and prepares the dynamic
theme even if a named theme is active. In a Wayland session, awww displays
the image. `theme wallpaper default` chooses another Hyprland `wall*.png`.
`theme set dynamic` and the gear cycle need a readable wallpaper. If you
remove the image or it can no longer be decoded, `theme apply` reuses the
last palette while the renderer still matches. Otherwise it warns and uses
the named default. While `dynamic` is selected, `theme check` reports a
missing or changed source until you select a valid wallpaper.

1. `dynamic.sh` rasterizes SVGs with resvg and measures the mean grayscale
   brightness of the first frame. Images at or above 50% use the light
   template. Both color schemes use this mode, regardless of accent color.
2. [Matugen](https://github.com/InioX/matugen) extracts a dominant and a
   vivid seed. If no usable color is found, the configured default theme’s
   accent supplies the seed. Matugen harmonizes that theme’s green, yellow,
   blue and cyan with the image.
3. `dynamic.nix` maps surfaces and text from the dominant scheme, `accent`
   from the vivid one and `accentAlt` from the dominant primary (the vivid
   tertiary if both seeds are identical). `tint.awk` gives neutral surfaces
   and text the dominant hue while keeping OKLCH lightness, scaling chroma
   down for muted images and clipping it to the sRGB gamut.
4. The renderer fills explicit hex and RGB channel tokens and picks the
   GNOME accent by hue. The CLI checks the files for unresolved tokens and
   readability before publishing the cache at `~/.cache/theme/dynamic`.
   Reuse requires a matching image path and content hash, intact cached
   files and the same Nix renderer, including its tools, mapping, templates
   and default colors.

Targets should reformat colors with `base/lib.nix`. Compute blends at
runtime, for example with CSS `color-mix()` or `alpha()`, since wallpaper
colors are unknown when Nix renders the templates.

## Targets

Each file in `theme/base/targets/` handles one program. A target can set:

- `modules.theme.render.<target> = theme: { "<path in $HOME>" = text; }`:
  files rendered for every theme. `@HOME@` expands at install time.
- `modules.theme.reload.<target>`: a separate strict Bash script run after
  a switch. `theme_get <jq filter>` reads `$THEME_DIR/theme.json` from
  `~/.config/theme`. Hooks run in parallel. Exit successfully for an inactive
  app; let real errors propagate so `theme status` can identify the target.
- `modules.theme.metadata.<key> = theme: value`: extra `theme.json` values for
  reload hooks.

| Target | Files | After a switch |
| --- | --- | --- |
| `gtk.nix` | GTK 3/4 `gtk.css` overriding libadwaita's named colors, `settings.ini`, `~/.config/gtk-2.0/gtkrc` (via `GTK2_RC_FILES`) | writes GTK theme, icons, cursor, fonts and dark/light to dconf; libadwaita, Firefox and Electron follow the preference live, CSS applies to newly started apps; restarts the GTK portal, which draws file choosers for Firefox and Electron |
| `qt.nix` | qt5ct/qt6ct, Kvantum, kdeglobals, KDE color scheme | newly started Qt apps |
| `kitty.nix` | `~/.config/kitty/theme.conf` | every kitty window reloads |
| `hyprland.nix` | `~/.config/hypr/theme.lua` (borders, shadow, cursor), share-picker stylesheet | re-runs `theme.lua`, sets the cursor |
| `palette.nix` | `~/.config/theme/palette.sh` | new shells source it; the bar watches `theme.json` |
| `man.nix` | `~/.config/theme/man.sh` (`less` `TERMCAP` colors for `man`) | new shells source it |
| `firefox/` | `~/.config/theme/firefox.css` | Firefox polls every 250 ms and retries failed reads. `theme reload firefox` requests another read. Websites follow the desktop dark/light preference. |
| `vscode.nix` | colors and token rules in `theme.json` | `theme reload vscode` merges managed settings into VSCodium’s existing `settings.json` |
| `swayosd/` | popup style sheet | restarts the popup service |
| `hyprtoolkit.nix` | `~/.config/hypr/hyprtoolkit.conf` (colors, icon theme, font) | restarts the polkit agent |
| `spicetify/` | Spotify `color.ini` and `user.css` (built into Spotify with `modules.theme.default`), `~/.config/theme/spicetify.css` | Spotify links that file after its built-in colors, and `theme.js` swaps changes in within 2 seconds |

VSCodium’s `~/.config/VSCodium/User/settings.json` must be a regular file,
not a symlink, containing one strict JSON object. The hook preserves the
file mode and unrelated settings. It sets `workbench.colorTheme`, merges
generated `workbench.colorCustomizations` entries and
`editor.tokenColorCustomizations.textMateRules`, and disables
`editor.semanticHighlighting.enabled`. Comments or trailing commas (JSONC)
cause a diagnostic and leave the file untouched. Remove them and retry
`theme reload vscode`.

Where a program reads a real style sheet, the rules live in a static file
(`firefox/theme.css`, `swayosd/style.css`) that uses variables, and the
target only writes the theme's colors above it (`cssVariables` and
`gtkColors` in `lib.nix`). The sheet stays readable as CSS, and every theme,
the dynamic one included, shares it.

Firefox only reads `userChrome.css` and `userContent.css` at startup, and a
custom WebExtension theme would need Mozilla's signature. Instead an
AutoConfig script (`firefox/default.nix`, run by Firefox at startup with
full privileges) registers `~/.config/theme/firefox.css` as a user style
sheet, checks the file every 250 ms and swaps the sheet when `theme`
replaces it. One sheet covers the browser window, menus and panels, `about:`
pages and Sidebery, scoped with `@-moz-document`.
The script itself only runs at startup: after a rebuild that changes it,
quit Firefox completely (Ctrl+Q) and start it again. Opening a new window
while an old Firefox is still running reuses the old process.

To support another program, add a file to `theme/base/targets/`. If it needs
a new color, add a role or a target-specific option in `theme/base/options.nix`.
Derive the default from the palette, as `spicetify.*` does, so existing
themes still work.

<div align="right">

Updated by GPT-6.3 Astra

</div>
