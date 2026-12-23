#!/usr/bin/env bash
# Exercise the private-file hooks and the comment check in a disposable clone. Run from templates/project.
set -Eeuo pipefail

sandbox=$(mktemp -d)
trap 'rm -rf -- "$sandbox"' EXIT
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
unset GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS GIT_CONFIG_GLOBAL GIT_PREFIX
export HOME=$sandbox/home XDG_CONFIG_HOME=$sandbox/home/config AGE_IDENTITY=$sandbox/home/identity GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME" "$sandbox/bin" "$sandbox/project"
cp -R script justfile .gitignore "$sandbox/project"
cd "$sandbox/project"
chmod -R u+w .
git init -q
age-keygen -o "$AGE_IDENTITY" 2>"$sandbox/keygen.log"
just setup
just private-key-add "$AGE_IDENTITY"

printf '#!%s\n' "$(command -v bash)" >"$sandbox/bin/inject"
cat >>"$sandbox/bin/inject" <<'SH'
set -Eeuo pipefail
name=${0##*/}
export PATH=${PATH#*:}
case ${FAULT:-}:$name:${1:-} in
  staged:git:diff) exit 1 ;;
  plain:git:ls-files) printf '.env\0'; exit 1 ;;
  omitted:git:ls-files) printf '.env\0'; exit 0 ;;
  truncated:git:ls-files) printf '.env\0other'; exit 0 ;;
  copy:find:*) printf '.env.age\0'; exit 1 ;;
  sort:sort:*) exit 1 ;;
  hashes:git:hash-object) git "$@"; exit 1 ;;
  short:git:hash-object) cat >/dev/null; exec git hash-object --stdin </dev/null ;;
  malformed:git:hash-object) while read -r _; do echo invalid; done; exit 0 ;;
  replace:mv:*) if [[ ${!#} == "$DESTINATION" ]]; then exit 1; fi ;;
esac
exec "$name" "$@"
SH
chmod +x "$sandbox/bin/inject"
for name in git find mv sort; do ln -s inject "$sandbox/bin/$name"; done
export PATH=$sandbox/bin:$PATH

fail() { printf 'template check: %s\n' "$*" >&2; exit 1; }

failure_expect() {
  local message=$1
  shift
  if "$@" >"$sandbox/log" 2>&1; then fail "unexpected success: $*"; fi
  if ! grep -Fq -- "$message" "$sandbox/log"; then
    cat "$sandbox/log" >&2
    fail "missing diagnostic: $message"
  fi
}

state_save() {
  cp .git/private-state "$sandbox/state"
  git write-tree >"$sandbox/tree"
}

state_check() {
  [[ $(<.git/private-state) == "$(<"$sandbox/state")" ]] || fail 'sync state changed'
  [[ $(git write-tree) == "$(<"$sandbox/tree")" ]] || fail 'index changed'
  [[ -z $(find . -name '.private-tmp.*' -print -quit) ]] || fail 'temporary file not removed'
}

name='nested/site [1].private.yaml'
mkdir nested
printf initial >.env
printf original >"$name"
printf stable >other.private
printf public >.env.example
just private-encrypt
[[ ! -e .encrypted/.env.example.age ]] || fail 'encrypted a public example'
copy_hash=$(git hash-object .encrypted/other.private.age)
cp .encrypted/other.private.age "$sandbox/copy"
state_save

FAULT=staged failure_expect 'cannot list staged private files' script/private hook pre-commit
FAULT=omitted failure_expect 'private file missing from scan' script/private encrypt
FAULT=truncated failure_expect 'incomplete listing' script/private encrypt
rm other.private
FAULT=plain failure_expect 'cannot list private files' script/private encrypt
FAULT=hashes failure_expect 'cannot hash files' script/private encrypt
FAULT=short failure_expect 'incomplete hash scan' script/private encrypt
FAULT=malformed failure_expect 'invalid hash' script/private encrypt
FAULT='sort' failure_expect 'cannot sort private paths' script/private encrypt
[[ $(git hash-object .encrypted/other.private.age) == "$copy_hash" ]] || fail 'partial scan deleted a copy'
state_check
printf stable >other.private
rm .encrypted/other.private.age
FAULT=copy failure_expect 'cannot list encrypted copies' script/hook/post-checkout
[[ $(<other.private) == stable ]] || fail 'partial copy scan deleted plaintext'
state_check
cp "$sandbox/copy" .encrypted/other.private.age

printf incoming | age -e -R .encrypted/recipients -o .encrypted/.env.age
for hook in post-checkout post-commit post-merge post-rewrite; do
  FAULT=replace DESTINATION=.env failure_expect 'cannot replace .env' "script/hook/$hook"
  [[ $(<.env) == initial ]] || fail "$hook overwrote .env"
  state_check
done
script/hook/post-checkout
[[ $(<.env) == incoming ]] || fail 'post-checkout did not restore plaintext'
state_save
printf local >other.private
FAULT=replace DESTINATION=.encrypted/other.private.age failure_expect 'cannot replace .encrypted/other.private.age' script/private encrypt
[[ $(git hash-object .encrypted/other.private.age) == "$copy_hash" ]] || fail 'failed encryption replaced a copy'
state_check

printf edited >"$name"
printf upstream | age -e -R .encrypted/recipients -o ".encrypted/$name.age"
printf upstream | age -e -R .encrypted/recipients -o .encrypted/.env.age
printf mine >.env
failure_expect 'just private-decrypt --force nested/site\ \[1\].private.yaml' just private-decrypt
grep -F 'just private-encrypt --force .env' "$sandbox/log"
failure_expect 'usage:' just private-encrypt --force .env other.private
failure_expect 'usage:' just private-decrypt --force
failure_expect 'usage:' just private-encrypt --force
failure_expect 'no private file' just private-decrypt --force absent.private
state_check
just private-decrypt --force "$name"
[[ $(<"$name") == upstream && $(<.env) == mine && $(<other.private) == local ]] || fail 'decrypt exceeded its scope'
just private-encrypt --force .env
[[ $(age -d -i "$AGE_IDENTITY" .encrypted/.env.age) == mine ]] || fail 'encrypt lost local changes'
[[ $(git hash-object .encrypted/other.private.age) == "$copy_hash" ]] || fail 'encrypt exceeded its scope'

rm "$name"
just private-status | grep -F 'just private-decrypt --force nested/site\ \[1\].private.yaml'
just private-decrypt --force "$name"
[[ $(<"$name") == upstream && $(<other.private) == local ]] || fail 'restore exceeded its scope'
printf only-local >new.private
failure_expect 'no encrypted copy' just private-decrypt --force new.private
[[ $(<new.private) == only-local ]] || fail 'lost a never-synced file'
rm .encrypted/.env.age
printf edited >.env
failure_expect 'delete your local file: just private-decrypt --force .env' script/hook/post-merge
just private-decrypt --force .env
[[ ! -e .env && $(<other.private) == local ]] || fail 'deletion exceeded its scope'

just private-encrypt
rm other.private
script/private hook pre-commit
[[ ! -e .encrypted/other.private.age ]] || fail 'complete scan failed to propagate local deletion'
rm ".encrypted/$name.age"
script/hook/post-merge
[[ ! -e $name ]] || fail 'complete scan failed to propagate copy deletion'
just private-status | grep -F 'all private files in sync'

scanner=$PWD/script/comment-check.awk
mkdir "$sandbox/comments"
cd "$sandbox/comments"
printf '# one\n# two\n' >block.py
printf '/**\n * Adds.\n */\n' >doc.ts
printf '#x = 1\n#y = 2\n' >old-code.py
printf '# one\n# two\n' >.env.example
printf '#a {}\n#b {}\n' >id.css
printf '#include <a.h>\n#include <b.h>\n' >include.c
printf '// Copyright X\n// SPDX-License-Identifier: MIT\n' >license.go
printf '#!/usr/bin/env bash\n# purpose\n# shellcheck disable=SC2034\nX=1\n' >script
printf 'a\n// b\n// c\n' >update.nix
expected=$'block.py:1: 2 comment lines\ndoc.ts:1: 3 comment lines\nold-code.py:1: 2 comment lines'
actual=$(awk -f "$scanner" .env.example ./*)
[[ ${actual//.\//} == "$expected" ]] || fail "comment check reported: $actual"
