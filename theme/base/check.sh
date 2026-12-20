#!/usr/bin/env bash
# Exercise the packaged CLI in an isolated home during theme-check.
set -Eeuo pipefail
trap 'echo "theme-check: line $LINENO: $BASH_COMMAND" >&2' ERR
export HOME="$TMPDIR/home & test" XDG_RUNTIME_DIR=$TMPDIR/run
unset WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE DBUS_SESSION_BUS_ADDRESS XDG_STATE_HOME XDG_CACHE_HOME
mkdir -p "$HOME" "$XDG_RUNTIME_DIR"
metadata=$HOME/.config/theme/theme.json
state=$HOME/.local/state/theme
cache=$HOME/.cache/theme/dynamic

reject() {
  if "$@" >output 2>&1; then echo "unexpected success: $*" >&2; exit 1; fi
}

verify() {
  [[ $(theme current) == "$1" ]]
  theme check
  if grep -rEl '@((hex|r|g|b)_[[:alpha:]]+|gnomeAccent|HOME)@' "$HOME/.config"; then exit 1; fi
  if [[ -n ${2:-} ]]; then
    jq -e --arg variant "$2" '
      .variant == $variant and (.gtk["color-scheme"] | contains("prefer-" + $variant)) and
      (.vscode.base | ascii_downcase | contains($variant)) and
      .terminal.cursor == .colors.accent and .colors.selectionBg == .colors.accent
    ' "$metadata" >/dev/null
  fi
}

[[ $(theme list | tail -1) == dynamic ]]
[[ $(theme current) == "$defaultTheme" ]]
reject theme check
reject theme set dynamic
reject theme set ../hexagon
reject theme reload unknown
for name in $(theme list | grep -vx dynamic); do
  theme set "$name"
  verify "$name"
done

theme set hexagon
mv "$metadata" "$TMPDIR/previous-theme.json"
mkdir "$metadata"
reject theme set hexagon-light
rmdir "$metadata"
mv "$TMPDIR/previous-theme.json" "$metadata"
verify hexagon dark
theme next & pid1=$!
theme next & pid2=$!
wait "$pid1"
wait "$pid2"
theme prev
theme prev
verify hexagon dark
printf 'edited\n' >>"$HOME/.config/kitty/theme.conf"
reject theme check
grep -q edited "$HOME/.config/kitty/theme.conf"
theme apply
verify hexagon dark

settings=$HOME/.config/VSCodium/User/settings.json
mkdir -p "${settings%/*}"
printf '%s\n' '{"editor.fontSize":13,"workbench.colorCustomizations":{"custom.key":"#111111"}}' >"$settings"
chmod 600 "$settings"
theme reload vscode
jq -e '."editor.fontSize" == 13 and ."workbench.colorCustomizations"["custom.key"] == "#111111" and (."workbench.colorTheme" | contains("Dark"))' "$settings"
[[ $(stat -c %a "$settings") == 600 ]]
printf '%s\n' '{ // JSONC' '"editor.fontSize": 13,' '}' >bad-settings
cp bad-settings "$settings"
reject theme reload vscode
cmp bad-settings "$settings"
theme status | grep -q 'Failed reloads: vscode'
theme reload firefox
theme status | grep -q 'Failed reloads: vscode'
reject theme set hexagon-light
verify hexagon-light light
printf '{}\n' >"$settings"
theme reload vscode
theme status | grep -q 'Failed reloads: none'
rm "$settings"

magick -size 64x64 gradient:'#10301c'-'#2f8f5f' dark.png
magick -size 64x64 gradient:'#fbf3e6'-'#e9c9a0' 'light image.png'
theme wallpaper dark.png
verify hexagon-light light
theme set dynamic
verify dynamic dark
theme wallpaper 'light image.png'
verify dynamic light

cat >navy.svg <<'EOF'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 160 90">
<rect width="160" height="90" fill="#13304a"/>
<circle cx="120" cy="30" r="12" fill="#f29e4c"/>
</svg>
EOF
theme wallpaper navy.svg
verify dynamic dark
jq -e '(.colors.bg | .[5:7] > .[1:3]) and (.colors.accent | .[1:3] > .[5:7])' "$metadata"

surface_check() {
  jq -r '.colors.surface' "$metadata" | awk '{
    for (i = 2; i <= 6; i += 2) {
      n = strtonum("0x" substr($0, i, 2))
      if (i == 2 || n > hi) hi = n
      if (i == 2 || n < lo) lo = n
    }
    exit !(hi - lo >= 16)
  }'
}
surface_check
magick -size 128x128 xc:'#f3e4ce' -fill '#120097' -draw 'circle 64,64 64,78' outlier.png
theme wallpaper outlier.png
verify dynamic light
jq -e '.colors.accent | .[5:7] > .[1:3]' "$metadata"

magick -size 64x64 gradient:'#181818'-'#d0d0d0' gray.png
theme wallpaper gray.png
verify dynamic dark
surface_check
fallback_check() {
  local expected
  expected=$(matugen color hex "$1" --mode dark --dry-run --json hex | jq -r .colors.primary.default.color)
  jq -e --arg expected "$expected" '.colors.accent == ($expected | ascii_downcase)' "$metadata"
}
fallback_check "$fallbackAccent"
"$otherTheme" status | grep -q 'Cache: stale'
"$otherTheme" apply
fallback_check "$otherAccent"
theme apply
fallback_check "$fallbackAccent"
touch -r gray.png timestamp
cp dark.png gray.png
touch -r timestamp gray.png
theme status | grep -q 'Cache: stale'
theme apply
verify dynamic dark

sha256sum "$metadata" "$state/wallpaper" "$state/name" "$state/files" "$cache/checksums" >previous
printf 'not an image' >invalid.png
reject theme wallpaper invalid.png
reject theme wallpaper .
reject theme wallpaper missing.png
reject env WAYLAND_DISPLAY=absent theme wallpaper navy.svg
sha256sum --check previous
verify dynamic dark
cp invalid.png gray.png
reject theme set dynamic
theme apply
cmp "$metadata" "$cache/theme.json"
rm gray.png
reject theme set dynamic
reject theme check
theme apply
cmp "$metadata" "$cache/theme.json"
rm -r "$cache"
theme apply
verify "$defaultTheme"

for _ in 1 2; do
  before=$(<"$state/wallpaper")
  theme wallpaper default
  after=$(<"$state/wallpaper")
  [[ $after != "$before" && $after == */share/hypr/wall*.png ]]
  theme set dynamic
  verify dynamic
done

theme set "$defaultTheme"
verify "$defaultTheme"
installed=$(cd "$HOME" && find . -path ./.local/state -prune -o -path ./.cache -prune -o -type f -print | wc -l)
[[ $installed == "$(wc -l <"$state/files")" ]]

(
  source "$installer"
  transaction_begin
  protected_files=$work/hjem.json
  jq -n --arg user "$(id -un)" '{($user): ["transferred"]}' >"$protected_files"
  : >"$work/files"
  : >"$state/ownership"
  for path in stale transferred linked edited copied; do
    echo original >"$HOME/$path"
    printf '%s\t%s\n' "$(file_identity "$HOME/$path")" "$path" >>"$state/ownership"
  done
  echo edited >"$HOME/edited"
  ln -sf transferred "$HOME/linked"
  cp "$HOME/copied" "$HOME/replacement"
  mv "$HOME/replacement" "$HOME/copied"
  stale_stage
  transaction_publish
  [[ ! -e $HOME/stale && -f $HOME/transferred && -L $HOME/linked && -f $HOME/edited && -f $HOME/copied ]]
)
touch "$out"
