#!/usr/bin/env bash
# Exercise git sign in a disposable repository: bash pkgs/git-sign/test.sh
set -Eeuo pipefail

script=$(realpath "$(dirname "$0")/git-sign.sh")
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
env -i PATH="$PATH" HOME="$scratch" GIT_CONFIG_NOSYSTEM=1 GIT_PAGER=cat "$BASH" -Eeuo pipefail -s -- "$script" <<'TEST'
script=$1
mkdir -m 700 "$HOME/.ssh"
ssh-keygen -q -t ed25519 -N '' -f "$HOME/.ssh/id_ed25519"
ssh-keygen -q -t ed25519 -N '' -f "$HOME/other key"
git init -q "$HOME/test repo"
cd "$HOME/test repo"
git config user.name 'Signing Test'
git config --global user.email inherited@example.test
for flag in commit.gpgsign tag.gpgsign tag.forceSignAnnotated; do
  git config --global "$flag" true
done
signers=$PWD/.git/allowed_signers
read -r type material _ <"$HOME/other key.pub"
printf 'other@example.test %s %s' "$type" "$material" >"$signers"

setup() {
  printf '%s\n' "$@" | "$BASH" "$script" >"$HOME/log" 2>&1 || { cat "$HOME/log" >&2; exit 1; }
}

failure_check() {
  local expected=$1
  shift
  cp .git/config "$HOME/config.before"
  cp "$signers" "$HOME/signers.before"
  if printf '%s\n' "$@" | "$BASH" "$script" >"$HOME/log" 2>&1; then
    echo "expected failure: $expected" >&2
    exit 1
  fi
  grep -Fq "$expected" "$HOME/log" || { cat "$HOME/log" >&2; exit 1; }
  cmp .git/config "$HOME/config.before"
  cmp "$signers" "$HOME/signers.before"
  local file
  for file in .git/git-sign.*; do [[ ! -e $file ]]; done
}

setup signer@example.test ssh yes
[[ $(git config --local user.email) == signer@example.test ]]
[[ $(git config --local gpg.ssh.allowedSignersFile) == "$signers" ]]
[[ $(git config --local tag.gpgsign) == true ]]
[[ $(git count-objects -v | grep '^count:') == 'count: 0' ]]
grep -Fxq "other@example.test $type $material" "$signers"
grep -q '^signer@example.test ' "$signers"
cp "$signers" "$HOME/registered"
tree=$(git hash-object -t tree -w /dev/null)
commit=$(git commit-tree -S -m test "$tree")
git verify-commit "$commit"
git tag -m signed signed "$commit"
git verify-tag signed

setup '' ssh no
[[ $(git config tag.gpgsign) == false && $(git config tag.forceSignAnnotated) == false ]]
[[ $(git config commit.gpgsign) == true ]]
git tag -m unsigned unsigned "$commit"
[[ $(git cat-file -t unsigned) == tag ]]
[[ -z $(git for-each-ref --format='%(contents:signature)' refs/tags/unsigned) ]]
cmp "$signers" "$HOME/registered"

echo busy >.git/config.lock
failure_check 'cannot lock repository config' different@example.test ssh yes "$HOME/other key.pub"
[[ $(cat .git/config.lock) == busy ]]
rm .git/config.lock
git config gpg.ssh.revocationFile "$HOME/other key.pub"
failure_check 'signature does not verify' different@example.test ssh yes "$HOME/other key.pub"
git config --unset gpg.ssh.revocationFile
rm "$HOME/other key"
failure_check 'signing failed' different@example.test ssh yes "$HOME/other key.pub"

"$BASH" "$script" off
for flag in commit.gpgsign tag.gpgsign tag.forceSignAnnotated; do
  [[ $(git config "$flag") == false && $(git config --global "$flag") == true ]]
done
[[ $(git config --local user.email) == signer@example.test ]]
if git config --local --get-regexp '^(user.signingkey|gpg\.)'; then exit 1; else [[ $? == 1 ]]; fi
cmp "$signers" "$HOME/registered"
for flag in commit.gpgsign tag.gpgsign tag.forceSignAnnotated; do
  git config --global --unset "$flag"
done
"$BASH" "$script" off
if git config --local --get-regexp '^(commit|tag)\.'; then exit 1; else [[ $? == 1 ]]; fi
cmp "$signers" "$HOME/registered"
TEST
