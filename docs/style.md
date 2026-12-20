# Style guide

## Changes

- Extend the existing pattern. When you replace an interface, migrate its callers
  and delete the old implementation in the same change.
- Check input at the boundary: files, commands, user input and network responses.
  Report errors with the path or operation that failed. Do not hide them behind
  a default value.
- Split files by responsibility. Aim for about 300 lines. Avoid wrappers that
  only forward arguments.
- Name new commands and functions object first, action second (`dotfiles diff`).
  Use a bare verb when there is no object (`build`). Follow the naming conventions
  of external interfaces such as NixOS options.

## Comments

Explain a constraint the code cannot show. Keep it to one line where possible.
Use comments for diagnostic search terms, tool help and
[workaround markers](workarounds.md). Delete stale comments and old code.

## Nix

- Use `nix fmt <file>` (Alejandra) on the Nix files you change.
- Set options in the layer that owns the choice. See the
  [architecture](architecture.md) for host, user, module and package boundaries.
- Use `inputs.<name>` for flake inputs. Check `flake.lock` before relying on an
  upstream option or API.

## Shell and just

- Start standalone Bash scripts with `#!/usr/bin/env bash` and `set -Eeuo pipefail`.
  Do not set shell options globally in sourced files such as `.bashrc`.
- Keep recipes to five lines or fewer. Put longer checks in `checks/` and
  installed commands in `pkgs/`. Pass arguments through the justfile's
  positional parameters, quoted as `"$1"` or `"$@"`.

## README

Keep the centered title, one-sentence summary and badges. Show the repository
map and the commands to build and apply it. Put explanations in `docs/`.
Use one `- [Topic](docs/topic.md): description` line per file under `## Docs`,
then the right-aligned generator credit.
