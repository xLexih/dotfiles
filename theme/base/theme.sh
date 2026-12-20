#!/usr/bin/env bash
# Switch the desktop theme. Run theme help for commands.
set -Eeuo pipefail

state=${XDG_STATE_HOME:-$HOME/.local/state}/theme
cache=${XDG_CACHE_HOME:-$HOME/.cache}/theme
dynamic=$cache/dynamic
metadata=$HOME/.config/theme/theme.json
home_escaped=$(printf '%s' "$HOME" | sed 's/[\\&|]/\\&/g')

die() {
  echo "theme: $*" >&2
  exit 1
}

names() {
  local path
  for path in "$themes"/*; do
    if [[ ${path##*/} != dynamic ]]; then echo "${path##*/}"; fi
  done
  echo dynamic
}

selection_read() {
  active=$default_theme
  if [[ -f $state/name ]]; then
    local selected
    selected=$(<"$state/name")
    if [[ $selected =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]*$ && -d $themes/$selected ]]; then active=$selected; fi
  fi
  wallpaper_read
}

table() {
  local marker name label variant detail
  while IFS= read -r name; do
    marker=' '
    if [[ $name == "$active" ]]; then marker='*'; fi
    detail=
    if [[ $name != dynamic ]]; then
      label=$(jq -er .label "$themes/$name/theme.json")
      variant=$(jq -er .variant "$themes/$name/theme.json")
    else
      label=Dynamic
      variant=-
      detail='  needs a wallpaper: theme wallpaper <image>'
      if [[ -n $wallpaper ]]; then
        detail="  from $wallpaper"
        if cache_fresh; then
          variant=$(jq -er .variant "$dynamic/theme.json")
        elif [[ -f $wallpaper ]]; then
          variant=auto
        else
          detail+=' (missing)'
        fi
      fi
    fi
    printf '%s %-16s  %-18s  %s%s\n' "$marker" "$name" "$label" "$variant" "$detail"
  done < <(names)
}

usage() {
  cat <<'USAGE'
Usage: theme [command]

  current             Print the selected theme (default command)
  list                List themes, marking the selection; names only when piped
  status              Show variant, wallpaper, cache and failed reloads
  check               Verify installed files and metadata without changing them
  set <name>          Apply a theme
  next, prev          Cycle forward or backward (the gear in the bar)
  apply               Reinstall the selection, undoing manual edits
  reload [target]     Retry one or all integrations without reinstalling
  wallpaper <image>   Set a PNG, JPEG, WebP or SVG wallpaper
  wallpaper default   Pick a different Hyprland wallpaper
  help                Show this help

Themes:
USAGE
  table | sed 's/^/  /'
  printf '\nReload targets:'
  local hook
  for hook in "$hooks"/*; do printf ' %s' "${hook##*/}"; done
  printf '\n\nSet a wallpaper first, then run theme set dynamic to follow its colors and brightness.\n'
}

status() {
  local variant='not installed' freshness='not generated' hook failures=()
  if [[ -f $metadata ]]; then variant=$(jq -er .variant "$metadata"); fi
  if [[ -n $wallpaper && ! -f $wallpaper ]]; then
    freshness='wallpaper missing'
  elif cache_fresh; then
    freshness=fresh
  elif [[ -d $dynamic ]]; then
    freshness=stale
  fi
  for hook in "$hooks"/*; do
    if [[ -f $state/failed/${hook##*/} ]]; then failures+=("${hook##*/}"); fi
  done
  printf 'Theme: %s\nVariant: %s\nWallpaper: %s\nCache: %s\nFailed reloads: %s\n' \
    "$active" "$variant" "${wallpaper:-none}" "$freshness" "${failures[*]:-none}"
}

check() {
  local dir=$themes/$active
  if [[ $active == dynamic ]]; then
    cache_fresh || die "dynamic cache is stale or unavailable; check the wallpaper and run theme apply"
    dir=$dynamic
  fi
  installed_check "$dir" "$active"
}

apply() {
  local name=$1 dir=$themes/$1
  [[ $name =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]*$ && -d $dir ]] || die "unknown theme: $name (themes: $(names | paste -sd ' '))"
  transaction_begin
  if [[ $name == dynamic ]]; then
    dynamic_stage "${2:-}"
  fi
  install_stage "$dir" "$name"
  transaction_publish
  reload
}

step() {
  local name i index=0 list=()
  while IFS= read -r name; do
    if [[ $name != dynamic || ( -f $wallpaper && -r $wallpaper ) ]]; then list+=("$name"); fi
  done < <(names)
  for i in "${!list[@]}"; do
    if [[ ${list[i]} == "$active" ]]; then index=$i; break; fi
  done
  if [[ $active == dynamic && ${list[-1]} != dynamic && $1 == 1 ]]; then index=-1; fi
  apply "${list[(index + $1 + ${#list[@]}) % ${#list[@]}]}"
}

command=${1:-current}
case $command in
  set | wallpaper) [[ $# == 2 && -n $2 ]] || die "$command needs one argument (see theme help)" ;;
  reload) (( $# <= 2 )) || die 'usage: theme reload [target]' ;;
  *) (( $# <= 1 )) || die "unexpected argument to $command (see theme help)" ;;
esac
case $command in
  set | next | prev | apply | reload | wallpaper)
    mkdir -p "$state"
    exec 9>"$state/lock"
    flock 9
    ;;
  check | status)
    if [[ -f $state/lock ]]; then
      exec 9<"$state/lock"
      flock -s 9
    fi
    ;;
esac
selection_read
case $command in
  current) echo "$active" ;;
  list) if [[ -t 1 ]]; then table; else names; fi ;;
  status) status ;;
  check) check ;;
  set) apply "$2" ;;
  next) step 1 ;;
  prev) step -1 ;;
  apply) apply "$active" recover ;;
  reload) reload "${2:-}" ;;
  wallpaper) wallpaper_set "$2" ;;
  help | -h | --help) usage ;;
  *) die "unknown command: $command (see theme help)" ;;
esac
