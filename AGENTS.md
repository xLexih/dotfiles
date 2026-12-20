# Dotfiles agent guide

## Commands

- Never use imperative package managers. NixOS only; wrap repo tooling with
  `nix develop --command <cmd>` when direnv isn't loaded.
- Run `just` to list recipes. Use the smallest relevant check; `just check` runs the full flake checks.
- Use `just build laptop` or `just build desktop` to build without activation.
- Only switch when asked. Run `dotfiles status` first: activation resets managed home files.
- Never commit unless asked. Use Conventional Commits, one logical change per commit.

## Changes

- Read the relevant [topic](README.md#docs) before editing. Follow the [style guide](docs/style.md).
- Check [architecture](docs/architecture.md) before adding a module, package or overlay. Git flakes omit untracked files.
- Edit [home file sources](docs/dotfiles.md), not installed copies. Check all layers: generated, global, host, then user.
- Keep `~/.config/omp/agent/config.yml` user-owned. See [OMP](docs/omp.md) for managed settings and global agent rules.
- Treat `templates/project/` as a separate project. Change it only for new-project behavior.

## Documentation

- Update the relevant docs with the code. Link each new `docs/<topic>.md` once under `## Docs` in `README.md`.
- Credit the model when writing or revising Markdown. Follow [Markdown attribution](docs/style.md#markdown-attribution).
- Record lasting design choices under Decisions in `docs/architecture.md`: `YYYY-MM-DD: choice, reason`.
- Add a [workaround](docs/workarounds.md) and a `WORKAROUND(<slug>): docs/workarounds.md` comment at each affected site together. Remove them together.
- Check each “Remove when” condition on dependency updates. Run `just check-docs` after changing the index, entries or markers.

## Maintaining this guide

- Add a project rule when the user sets one or a recurring mistake exposes a gap. State the action and report the rule change.
- Keep this file under 80 lines. Merge overlapping rules and remove obsolete ones. Do not repeat global instructions.
- Put code style in `docs/style.md`, topic details in `docs/` and task state in `.agent/CONTINUITY.md`.

<div align="right">

Updated by GPT-6.3 Astra

</div>
