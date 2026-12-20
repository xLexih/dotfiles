#!/usr/bin/env bash
# Configure signing for this repository: git sign [status|off].
set -Eeuo pipefail

if [[ -t 1 && -z ${NO_COLOR-} ]]; then
  b=$'\e[1m' d=$'\e[2m' r=$'\e[0m'
else
  b='' d='' r=''
fi

usage() {
  cat >&2 <<'USAGE'
usage:
  git sign          set up commit and tag signing for this repository
  git sign status   show signing settings and their scope
  git sign off      disable automatic signing here; keep email and signer files
Setup signs and verifies a temporary commit before changing local settings.
Press Enter for defaults, or use `git sign </dev/null` to accept them all.
USAGE
}

die() {
  printf 'git sign: %s\n' "$*" >&2
  exit 1
}

step() { printf '\n%s%s%s\n' "$b" "$1" "$r"; }

show() {
  local a out=''
  for a; do
    [[ $a =~ ^[][A-Za-z0-9_./:@=+,%~-]+$ ]] || a=${a@Q}
    out+=" $a"
  done
  printf '  %s$%s%s\n' "$d" "$out" "$r"
}
run() {
  show "$@"
  "$@"
}

ask() {
  local _in=''
  read -r -p "  $2 ${d}[$3]${r} " _in || true
  printf -v "$1" '%s' "${_in:-$3}"
}

pick() {
  local _var=$1 _prompt=$2 _def=$3 _i=0 _item _reply
  shift 3
  for _item; do printf '  %s%d%s  %s\n' "$d" $((++_i)) "$r" "${_item/#"$HOME"/\~}"; done
  ask _reply "$_prompt" "${_def/#"$HOME"/\~}"
  _reply=${_reply/#\~/$HOME}
  if [[ $_reply =~ ^[0-9]+$ ]] && ((_reply >= 1 && _reply <= $#)); then _reply=${!_reply}; fi
  printf -v "$_var" '%s' "$_reply"
}

ssh_prepare() {
  local -a keys=()
  local f def='' pub type material
  for f in "$HOME"/.ssh/*.pub; do [[ -f $f ]] && keys+=("$f"); done
  def=${keys[0]-}
  if ((${#keys[@]} > 1)); then
    while read -r option f; do
      [[ $option == identityfile ]] || continue
      f=${f/#\~/$HOME}
      if [[ -f $f.pub ]]; then def=$f.pub && break; fi
    done < <(ssh -G github.com 2>/dev/null)
  fi

  step Key
  pick pub key "$def" "${keys[@]}"
  [[ $pub != *.pub && -f $pub.pub ]] && pub=$pub.pub
  [[ -f $pub ]] || die "no SSH public key: $pub"
  key=$(realpath -s -- "$pub")
  read -r type material _ <"$key" || die "cannot read SSH public key: $key"
  printf '%s %s\n' "$type" "$material" | ssh-keygen -lf - >/dev/null || die "not an SSH public key: $key"

  local line="$email $type $material" candidate=$work/allowed_signers
  if [[ -e $signers || -L $signers ]]; then
    [[ -f $signers && ! -L $signers ]] || die "expected a regular file: $signers"
    cp -p "$signers" "$work/original"
    cp -p "$work/original" "$candidate"
  else
    : >"$candidate"
  fi
  if ! grep -Fxq -- "$line" "$candidate"; then
    if [[ -n $(tail -c 1 "$candidate") ]]; then printf '\n' >>"$candidate"; fi
    printf '%s\n' "$line" >>"$candidate"
  fi

  github="add $pub as a Signing Key: https://github.com/settings/ssh/new"
}

gpg_prepare() {
  command -v gpg >/dev/null || die "gpg not found"
  local -a keys
  mapfile -t keys < <(gpg --list-secret-keys --with-colons 2>/dev/null |
    awk -F: '$1 == "sec" { id = $5 } $1 == "uid" && id { print id "  " $10; id = "" }')
  ((${#keys[@]})) || die "no secret GPG keys; create one with: gpg --full-generate-key"

  step Key
  pick key key "${keys[0]%% *}" "${keys[@]}"
  key=${key%% *}
  gpg --list-secret-keys -- "$key" >/dev/null || die "no secret GPG key $key"

  github="add the output of \`gpg --armor --export $key\`: https://github.com/settings/gpg/new"
}

signature_test() (
  local tree commit setting
  local -a command=(git)
  for setting in "${settings[@]}"; do command+=(-c "$setting"); done
  if [[ $format == ssh ]]; then command+=(-c "gpg.ssh.allowedSignersFile=$work/allowed_signers"); fi

  export GIT_OBJECT_DIRECTORY=$work/objects
  mkdir "$GIT_OBJECT_DIRECTORY"
  tree=$(git hash-object -t tree -w /dev/null)
  show "${command[@]}" commit-tree -S -m 'git sign: test' "$tree"
  commit=$("${command[@]}" commit-tree -S -m 'git sign: test' "$tree") || die "signing failed"
  run "${command[@]}" verify-commit "$commit" || die "signature does not verify"
)

cleanup() {
  if [[ $lock -ef $work/lock ]]; then
    # A staged config means the signer list was published but the config was not.
    if [[ -f $work/config && $signers -ef $work/allowed_signers ]]; then
      if [[ -f $work/original ]]; then mv -T "$work/original" "$signers"; else rm "$signers"; fi
    fi
    rm "$lock"
  fi
  rm -rf "$work"
}

settings_save() {
  local setting
  [[ ! -L $common/config ]] || die "refusing to replace a symlink: $common/config"
  : >"$work/lock"
  ln -T "$work/lock" "$lock" || die "cannot lock repository config"
  cp -p "$common/config" "$work/config"
  if [[ $format == ssh ]]; then settings+=("gpg.ssh.allowedSignersFile=$signers"); fi
  for setting in "${settings[@]}"; do
    run git config --file "$work/config" --replace-all "${setting%%=*}" "${setting#*=}"
  done

  if [[ $format == ssh ]]; then
    if [[ -f $work/original ]]; then
      cmp -s "$work/original" "$signers" || die "signer list changed during setup"
    elif [[ -e $signers || -L $signers ]]; then
      die "signer list appeared during setup"
    fi
    if [[ ! -f $work/original ]] || ! cmp -s "$work/allowed_signers" "$work/original"; then
      ln "$work/allowed_signers" "$work/publish"
      mv -T "$work/publish" "$signers"
    fi
  fi
  mv -T "$work/config" "$common/config"
}

setup() {
  local current email format tags key github
  local -a settings
  printf '%sSigning for %s%s\n' "$b" "$top" "$r"

  step Identity
  current=$(git config --default '' --get user.email)
  ask email email "$current"
  [[ -n $email ]] || die "an email is required; GitHub matches it against your verified emails"

  step Format
  pick format format ssh ssh openpgp
  ask tags "sign tags too? (y/n)" Y
  case ${tags,,} in
    y | yes) tags=true ;;
    n | no) tags=false ;;
    *) die "answer yes or no for tag signing" ;;
  esac

  work=$(mktemp -d "$common/git-sign.XXXXXXXX")
  trap cleanup EXIT
  trap 'exit 1' INT TERM HUP
  case $format in
    ssh) ssh_prepare ;;
    openpgp | gpg)
      format=openpgp
      gpg_prepare
      ;;
    *) die "unknown format: $format" ;;
  esac

  settings=("gpg.format=$format" "user.signingkey=$key" commit.gpgsign=true
    "tag.gpgsign=$tags" "tag.forceSignAnnotated=$tags")
  [[ $email == "$current" ]] || settings+=("user.email=$email")
  step Test
  signature_test

  step Configure
  settings_save

  step Done
  printf '  GitHub: %s\n' "$github"
}

status() {
  git config --show-scope --get-regexp '^(user\.(email|signingkey)|gpg\..*|commit\.gpgsign|tag\.(gpgsign|forcesignannotated))$' || {
    [[ $? == 1 ]] || die "cannot read signing settings"
    echo "no signing settings"
  }
}

off() {
  local key inherited
  for key in commit.gpgsign tag.gpgsign tag.forceSignAnnotated user.signingkey gpg.format gpg.ssh.allowedSignersFile; do
    if git config --local --get "$key" >/dev/null; then run git config --local --unset-all "$key"; fi
  done
  for key in commit.gpgsign tag.gpgsign tag.forceSignAnnotated; do
    inherited=$(git config --type=bool --default=false --get "$key")
    if [[ $inherited == true ]]; then run git config --local "$key" false; fi
  done
}

case ${1-} in
  -h | --help | help)
    usage
    exit
    ;;
esac
top=$(git rev-parse --show-toplevel 2>/dev/null) || die "not inside a git work tree"
common=$(git rev-parse --path-format=absolute --git-common-dir)
signers=$common/allowed_signers
lock=$common/config.lock

case ${1-} in
  '') setup ;;
  status) status ;;
  off) off ;;
  *)
    usage
    exit 2
    ;;
esac
