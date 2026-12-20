#!/usr/bin/env bash
# Stage theme files and state, then publish or roll back the whole switch.
set -Eeuo pipefail

scratch=() sources=() destinations=() exchanges=()
published=0

transaction_finish() {
  local i
  while ((published)); do
    i=$((--published))
    if [[ ${exchanges[i]} == yes ]]; then
      mv -T --exchange --no-copy -- "${destinations[i]}" "${sources[i]}"
    else
      mv -T --no-copy -- "${destinations[i]}" "${sources[i]}"
    fi
  done
  rm -rf -- "${scratch[@]}"
}

transaction_begin() {
  trap transaction_finish EXIT
  trap 'exit 130' INT TERM HUP
  work=$(mktemp -d "$state/.stage.XXXXXXXX")
  scratch+=("$work")
}

move_stage() {
  sources+=("$1")
  destinations+=("$2")
}

transaction_publish() {
  local i from to
  for i in "${!sources[@]}"; do
    from=${sources[i]}
    to=${destinations[i]}
    if [[ -e $to || -L $to ]]; then
      exchanges+=(yes)
      mv -T --exchange --no-copy -- "$from" "$to"
    else
      exchanges+=(no)
      mv -T --no-copy -- "$from" "$to"
    fi
    published=$((i + 1))
  done
  if [[ -n ${1:-} && -n ${WAYLAND_DISPLAY:-} ]]; then
    awww img --transition-type fade --transition-duration 1 "$1" 9>&-
  fi
  published=0
}

file_identity() {
  local identity digest
  identity=$(stat -c '%d:%i' -- "$1")
  digest=$(sha256sum <"$1")
  printf '%s:%s\n' "$identity" "${digest%% *}"
}

path_check() {
  [[ $1 != /* && $1 != *$'\t'* && -n $1 && /$1/ != *'/../'* && /$1/ != *'/./'* && /$1/ != *'//'* ]] ||
    die "unsafe theme path: $1"
}

file_stage() {
  local target=$HOME/$2 parent tmp identity
  parent=${target%/*}
  [[ ! -L $target && ( ! -e $target || -f $target ) ]] || die "refusing to replace $target"
  mkdir -p -- "$parent"
  tmp=$(mktemp "$parent/.theme.XXXXXXXX")
  scratch+=("$tmp")
  sed "s|@HOME@|$home_escaped|g" "$1" >"$tmp"
  chmod 644 "$tmp"
  identity=$(file_identity "$tmp")
  printf '%s\t%s\n' "$identity" "$2" >>"$work/ownership"
  move_stage "$tmp" "$target"
}

stale_stage() {
  local identity path target backup user
  [[ -f $state/ownership ]] || return 0
  user=$(id -un)
  jq -r --arg user "$user" '.[$user][]?' "$protected_files" >"$work/protected"
  while IFS=$'\t' read -r identity path; do
    path_check "$path"
    if grep -Fxq -- "$path" "$work/files" "$work/protected"; then continue; fi
    target=$HOME/$path
    [[ -f $target && ! -L $target && $(realpath -e -- "$target") == "$target" ]] || continue
    [[ $(file_identity "$target") == "$identity" ]] || continue
    backup=$(mktemp -d "${target%/*}/.theme.XXXXXXXX")
    scratch+=("$backup")
    move_stage "$target" "$backup/previous"
  done <"$state/ownership"
}

metadata_check() {
  local unreadable
  jq -e --arg name "$2" '
    .name == $name and (.variant == "dark" or .variant == "light")
    and (.colors | length > 0 and all(.[]; test("^#[0-9a-fA-F]{6}$")))
    and (.terminal | type == "object")
  ' "$1" >/dev/null || die "invalid theme metadata: $1"
  unreadable=$(jq -r -f "$contrast" "$1")
  [[ -z $unreadable ]] || die "unreadable colors in $2: $unreadable"
}

files_check() {
  local path
  metadata_check "$1/theme.json" "$2"
  while IFS= read -r path; do
    path_check "$path"
    [[ -f $1/home/$path ]] || die "missing theme file: $path"
  done <"$1/files"
  if grep -rE '@((hex|r|g|b)_[[:alpha:]]+|gnomeAccent)@' "$1/home" "$1/theme.json" >/dev/null; then
    die "unresolved palette token in $2"
  fi
}

install_stage() {
  local dir=$1 name=$2 path
  files_check "$dir" "$name"
  { cat "$dir/files"; echo .config/theme/theme.json; } >"$work/files"
  while IFS= read -r path; do
    file_stage "$dir/home/$path" "$path"
  done <"$dir/files"
  file_stage "$dir/theme.json" .config/theme/theme.json
  stale_stage
  printf '%s\n' "$name" >"$work/name"
  for path in files ownership name; do
    move_stage "$work/$path" "$state/$path"
  done
}

installed_check() {
  local dir=$1 name=$2 path source
  files_check "$dir" "$name"
  metadata_check "$metadata" "$name"
  { cat "$dir/files"; echo .config/theme/theme.json; } | cmp -s - "$state/files" || die "outdated theme manifest; run theme apply"
  while IFS= read -r path; do
    source=$dir/home/$path
    if [[ $path == .config/theme/theme.json ]]; then source=$dir/theme.json; fi
    if [[ -L $HOME/$path ]] || ! sed "s|@HOME@|$home_escaped|g" "$source" | cmp -s - "$HOME/$path"; then
      die "missing or modified: $path; run theme apply"
    fi
  done <"$state/files"
  echo "$name: installed files and metadata match"
}
