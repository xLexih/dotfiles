#!/usr/bin/env bash
# Manage the desktop theme: theme wallpaper IMAGE | default
set -Eeuo pipefail

wallpaper_read() {
  wallpaper=
  if [[ -f $state/wallpaper ]]; then wallpaper=$(<"$state/wallpaper"); fi
}

wallpaper_default() {
  local file choices=()
  for file in "$hyprland_walls"/wall*.png; do
    if [[ -f $file && $file != "$wallpaper" ]]; then choices+=("$file"); fi
  done
  ((${#choices[@]})) || die "no other wallpapers in $hyprland_walls"
  wallpaper=${choices[RANDOM % ${#choices[@]}]}
}

wallpaper_digest() {
  local hash
  hash=$(sha256sum <"$wallpaper")
  printf '%s\n' "${hash%% *}"
}

cache_matches() {
  [[ -f $dynamic/renderer && $(<"$dynamic/renderer") == "$renderer" && -f $dynamic/theme.json ]] &&
    jq -e --arg wallpaper "$wallpaper" '.wallpaper == $wallpaper and .name == "dynamic"' "$dynamic/theme.json" >/dev/null &&
    (cd "$dynamic" && sha256sum --check --status checksums)
}

cache_fresh() {
  [[ -f $wallpaper && -r $wallpaper && -f $dynamic/digest ]] &&
    [[ $(<"$dynamic/digest") == "$(wallpaper_digest)" ]] && cache_matches
}

dynamic_recover() {
  if cache_matches; then
    echo "theme: wallpaper unavailable; reusing the last rendered palette" >&2
    dir=$dynamic
  else
    echo "theme: wallpaper unavailable; switching to $default_theme" >&2
    name=$default_theme
    dir=$themes/$name
  fi
}

dynamic_stage() {
  local stage digest
  dir=$dynamic
  if cache_fresh; then return; fi
  if [[ ! -f $wallpaper || ! -r $wallpaper ]]; then
    if [[ ${1:-} == recover ]]; then dynamic_recover; return; fi
    die "dynamic needs a readable wallpaper: theme wallpaper <image>"
  fi
  digest=$(wallpaper_digest)
  mkdir -p "$cache"
  stage=$(mktemp -d "$cache/.stage.XXXXXXXX")
  scratch+=("$stage")
  "$renderer" "$wallpaper" "$stage" || {
    if [[ $? == 65 && ${1:-} == recover ]]; then dynamic_recover; return; fi
    die "cannot render $wallpaper; previous theme kept"
  }
  dir=$stage/dynamic
  files_check "$dir" dynamic
  [[ $(wallpaper_digest) == "$digest" ]] || die "wallpaper changed during rendering; retry"
  printf '%s\n' "$renderer" >"$dir/renderer"
  printf '%s\n' "$digest" >"$dir/digest"
  (cd "$dir" && find home files theme.json renderer digest -type f -exec sha256sum -- {} + >checksums)
  move_stage "$dir" "$dynamic"
}

wallpaper_set() {
  if [[ $1 == default ]]; then
    wallpaper_default
  else
    wallpaper=$(realpath -e -- "$1") || die "no such file: $1"
  fi
  [[ -f $wallpaper && -r $wallpaper && $wallpaper != *$'\n'* ]] || die "not a readable image: $1"
  transaction_begin
  dynamic_stage
  if [[ $active == dynamic ]]; then install_stage "$dir" dynamic; fi
  printf '%s\n' "$wallpaper" >"$work/wallpaper"
  move_stage "$work/wallpaper" "$state/wallpaper"
  transaction_publish "$wallpaper"
  if [[ $active == dynamic ]]; then reload; fi
}
