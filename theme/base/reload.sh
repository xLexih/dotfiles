#!/usr/bin/env bash
# Run installed theme hooks independently and remember failures by target.
set -Eeuo pipefail

session_find() {
  export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
  export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=$XDG_RUNTIME_DIR/bus}"
  if [[ -z ${HYPRLAND_INSTANCE_SIGNATURE:-} && -d $XDG_RUNTIME_DIR/hypr ]]; then
    HYPRLAND_INSTANCE_SIGNATURE=$(find "$XDG_RUNTIME_DIR/hypr" -mindepth 1 -maxdepth 1 -type d -printf '%T@ %f\n' |
      sort -n | tail -1 | cut -d' ' -f2)
    export HYPRLAND_INSTANCE_SIGNATURE
  fi
}

reload() {
  local target script i failed=0
  local -a scripts=("$hooks"/*) pids=()
  if [[ -n ${1:-} ]]; then
    [[ $1 != */* && -f $hooks/$1 ]] || die "unknown reload target: $1 (see theme help)"
    scripts=("$hooks/$1")
  fi
  [[ -f $metadata ]] || die "no installed theme; run theme apply"
  session_find
  mkdir -p "$state/failed"
  export THEME_DIR=${metadata%/*}
  for script in "${scripts[@]}"; do
    "$BASH" "$script" 9>&- &
    pids+=("$!")
  done
  for i in "${!pids[@]}"; do
    target=${scripts[i]##*/}
    if wait "${pids[i]}"; then
      rm -f -- "$state/failed/$target"
    else
      printf 'theme: %s reload failed (exit %s); retry with theme reload %s\n' "$target" "$?" "$target" >&2
      touch "$state/failed/$target"
      failed=1
    fi
  done
  return "$failed"
}
