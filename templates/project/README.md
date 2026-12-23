<div align="center">

# project

**One sentence that says what this project does**

[![Nix](https://img.shields.io/badge/nix-6A91FA?logo=nixos&logoColor=white)](https://nixos.org)

</div>

```
docs/       project documentation
script/     scripts that the justfile uses
.encrypted/ encrypted copies of the private files (git tracks these)
```

## Set up a clone

1. Run `direnv allow`, or run `nix develop`.
2. Run `just setup`. This installs the git hooks, selects your key and decrypts the private files.

To show all commands, run `just`.

## Private files

Keep `.env`, `.env.*`, `*.private` and `*.private.*` out of Git. Files ending in `.example` are public. Use regular files, not symlinks, and avoid tabs and newlines in their names.

When you commit, a git hook encrypts the changed private files into `.encrypted/`. When you check out or pull, a git hook decrypts them. Git refuses a commit with nothing staged, so if only private files changed, run `just private-encrypt` before you commit.

```bash
just private-status
just private-key-add ~/.ssh/id_ed25519          # give a key access, then commit
just private-remove config.private.yaml
```

### Recover from a hook failure

The Git operation may already have finished. Run `just private-status` and fix
any scan or write errors. After a checkout, rerun `just private-decrypt`.
Before a commit, rerun `just private-encrypt`.

For a conflict, choose **one** command for the exact path named in the message, relative to the project root:

- `just private-encrypt --force config.private.yaml` keeps the local version and stages its encrypted copy.
- `just private-decrypt --force config.private.yaml` takes the encrypted version and discards local edits.

Each command affects only that file. If the chosen side deleted a previously synchronized file, the other side is deleted too. To restore a locally deleted file, choose `private-decrypt --force` with its path. Bare `--force` is refused.

### Revoke a key

1. Remove the line of the key from `.encrypted/recipients`.
2. Run `just private-reencrypt`.
3. Commit.
4. Change the secrets that the key could read.

## Docs

- [Style guide](docs/style.md): code style rules for this project
- [Workarounds](docs/workarounds.md): temporary changes and when to remove them
