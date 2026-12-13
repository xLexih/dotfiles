set -Eeuo pipefail

# Bold and dim only: the terminal theme owns the colors.
if [[ -t 1 && -z ${NO_COLOR-} ]]; then
  b=$'\e[1m' d=$'\e[2m' r=$'\e[0m'
else
  b='' d='' r=''
fi

usage() {
  cat >&2 <<'USAGE'
usage:
  git sign          set up commit and tag signing for this repository
  git sign status   show this repository's signing settings
  git sign off      remove them
Settings go to .git/config only. Answers come from stdin, so
`git sign </dev/null` takes every default.
USAGE
}

die() {
  printf 'git sign: %s\n' "$*" >&2
  exit 1
}

step() { printf '\n%s%s%s\n' "$b" "$1" "$r"; }

# Print a command the way a user would type it (quotes only where needed),
# then run it.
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

# ask VAR PROMPT DEFAULT: empty answer or EOF keeps the default.
# Locals here and in pick start with _ so they never shadow the caller's VAR.
ask() {
  local _in=''
  read -r -p "  $2 ${d}[$3]${r} " _in || true
  printf -v "$1" '%s' "${_in:-$3}"
}

# pick VAR PROMPT DEFAULT ITEM...: accepts an item number or a literal value.
pick() {
  local _var=$1 _prompt=$2 _def=$3 _i=0 _item _reply
  shift 3
  for _item; do printf '  %s%d%s  %s\n' "$d" $((++_i)) "$r" "${_item/#"$HOME"/\~}"; done
  ask _reply "$_prompt" "${_def/#"$HOME"/\~}"
  _reply=${_reply/#\~/$HOME}
  if [[ $_reply =~ ^[0-9]+$ ]] && ((_reply >= 1 && _reply <= $#)); then _reply=${!_reply}; fi
  printf -v "$_var" '%s' "$_reply"
}

setup_ssh() {
  local -a keys=()
  local f def='' pub type material
  for f in "$HOME"/.ssh/*.pub; do [[ -f $f ]] && keys+=("$f"); done
  # Default to the key ssh offers GitHub, where the Verified badge is shown.
  while read -r _ f; do
    f=${f/#\~/$HOME}
    if [[ -f $f.pub ]]; then def=$f.pub && break; fi
  done < <(ssh -G github.com 2>/dev/null | grep '^identityfile ' || true)
  def=${def:-${keys[0]-}}

  step Key
  pick pub key "$def" "${keys[@]}"
  [[ $pub != *.pub && -f $pub.pub ]] && pub=$pub.pub
  ssh-keygen -lf "$pub" >/dev/null 2>&1 || die "not an SSH public key: $pub"
  read -r type material _ <"$pub"
  if ! ssh-add -L 2>/dev/null | grep -qF "$type $material" && [[ ! -f ${pub%.pub} ]]; then
    die "no private key for $pub in ssh-agent or next to it"
  fi

  step Configure
  run git config --local gpg.format ssh
  run git config --local user.signingkey "$pub"
  # Git verifies SSH signatures (log --show-signature, verify-commit) only
  # against this list; GitHub keeps its own.
  local signers=$common/allowed_signers line="$email $type $material"
  printf '  %s$ echo %s >> %s%s\n' "$d" "${line@Q}" "$signers" "$r"
  grep -qxF "$line" "$signers" 2>/dev/null || printf '%s\n' "$line" >>"$signers"
  run git config --local gpg.ssh.allowedSignersFile "$signers"

  github="add $pub as a Signing Key: https://github.com/settings/ssh/new"
}

setup_gpg() {
  command -v gpg >/dev/null || die "gpg not found"
  local -a keys
  local key
  mapfile -t keys < <(gpg --list-secret-keys --with-colons 2>/dev/null |
    awk -F: '$1 == "sec" { id = $5 } $1 == "uid" && id { print id "  " $10; id = "" }')
  ((${#keys[@]})) || die "no secret GPG keys; create one with: gpg --full-generate-key"

  step Key
  pick key key "${keys[0]%% *}" "${keys[@]}"
  key=${key%% *}
  gpg --list-secret-keys "$key" >/dev/null 2>&1 || die "no secret GPG key $key"

  step Configure
  run git config --local gpg.format openpgp
  run git config --local user.signingkey "$key"

  github="add the output of \`gpg --armor --export $key\`: https://github.com/settings/gpg/new"
}

setup() {
  local format tags tree commit github
  printf '%sSigning for %s%s\n' "$b" "$top" "$r"

  step Identity
  local current
  current=$(git config user.email || true)
  ask email email "$current"
  [[ -n $email ]] || die "an email is required; GitHub matches it against your verified emails"

  step Format
  pick format format ssh ssh openpgp
  ask tags "sign tags too" Y
  case $format in
    ssh) setup_ssh ;;
    openpgp | gpg) setup_gpg ;;
    *) die "unknown format: $format" ;;
  esac
  [[ $email == "$current" ]] || run git config --local user.email "$email"
  run git config --local commit.gpgsign true
  if [[ $tags == [Yy]* ]]; then run git config --local tag.gpgsign true; fi

  # A signed commit object no branch points to; git gc drops it later.
  step Test
  tree=$(git hash-object -t tree /dev/null)
  show git commit-tree -S -m 'git sign: test' "$tree"
  commit=$(git commit-tree -S -m 'git sign: test' "$tree") || die "signing failed"
  run git verify-commit "$commit" || die "signature does not verify"

  step Done
  printf '  GitHub: %s\n' "$github"
}

status() {
  git config --local --get-regexp '^(user\.(email|signingkey)|gpg\..*|commit\.gpgsign|tag\.gpgsign)$' ||
    echo "no local signing settings"
}

off() {
  local key signers
  signers=$(git config --local gpg.ssh.allowedSignersFile || true)
  for key in commit.gpgsign tag.gpgsign user.signingkey gpg.format gpg.ssh.allowedSignersFile; do
    if git config --local --get "$key" >/dev/null; then run git config --local --unset "$key"; fi
  done
  if [[ $signers == "$common/allowed_signers" && -f $signers ]]; then run rm "$signers"; fi
}

case ${1-} in
  -h | --help | help)
    usage
    exit
    ;;
esac
top=$(git rev-parse --show-toplevel 2>/dev/null) || die "not inside a git work tree"
# Shared by all worktrees, like .git/config itself.
common=$(git rev-parse --path-format=absolute --git-common-dir)

case ${1-} in
  '') setup ;;
  status) status ;;
  off) off ;;
  *)
    usage
    exit 2
    ;;
esac
