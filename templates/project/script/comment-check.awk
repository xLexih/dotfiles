# comment-check: print each run of two or more comment lines. Usage: awk -f script/comment-check.awk <file>...

function style_find(path, name, ext) {
  name = path
  sub(/.*\//, "", name)
  ext = name
  sub(/.*\./, "", ext)
  if (name ~ /^(Makefile|Dockerfile|justfile|\.envrc|\.gitignore|\.gitattributes|\.dockerignore|\.editorconfig)$/) return "hash"
  if (ext ~ /^(awk|bash|cfg|cmake|conf|ex|exs|fish|ini|jl|just|mk|nix|pl|py|r|rb|sh|tf|toml|yaml|yml|zsh)$/) return "hash"
  if (ext ~ /^(c|cc|cjs|cpp|cs|css|dart|glsl|go|h|hpp|java|js|jsx|kt|less|mjs|php|proto|qml|rs|scala|scss|svelte|swift|ts|tsx|vue|zig)$/) return "slash"
  if (ext ~ /^(hs|lua|sql)$/) return "dash"
  return ""
}

function run_add() {
  if (!lines++) start = FNR
  if (/Copyright|SPDX-License-Identifier/) license = 1
}

function run_end() {
  if (lines > 1 && !(license && start <= 3)) printf "%s:%d: %d comment lines\n", file, start, lines
  lines = license = 0
}

FNR == 1 {
  run_end()
  file = FILENAME
  block = 0
  style = style_find(file)
  if (/^#!/) {
    if (style == "") style = "hash"
    next
  }
}

style == "" { next }

block {
  run_add()
  if (/\*\//) block = 0
  next
}

/^[[:space:]]*(#|\/\/\/?)[[:space:]]*(shellcheck |syntax=|yaml-language-server:|go:|@ts-|eslint-|<reference )/ { next }

(style != "hash" || file ~ /\.nix$/) && /^[[:space:]]*\/\*/ && (!/\*\// || /\*\/[[:space:]]*$/) {
  run_add()
  block = !/\*\//
  next
}

(style == "hash" && /^[[:space:]]*#/) || (style == "slash" && /^[[:space:]]*\/\//) || (style == "dash" && /^[[:space:]]*--/) {
  run_add()
  next
}

{ run_end() }

END { run_end() }
