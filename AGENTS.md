# Dotfiles instructions

NixOS flake repo: `hosts/` + `users/` + `modules/` + `global/`, with `pkgs/`
as flake outputs. Home files layer `global/home` < `hosts/<host>/home` <
`users/<user>/home` (same relative path lands in `$HOME`); managed copies are
writable but reset on rebuild.

- Never use imperative package managers. NixOS only; wrap repo tooling with
  `nix develop --command <cmd>` when direnv isn't loaded.
- `users/lex/omp.nix` owns the OMP wrapper and its managed `--config` overlays.
  It deploys `users/lex/omp-agents.md` to `~/.config/omp/agent/AGENTS.md`.
- `~/.config/omp/agent/config.yml` is user-owned (model roles) and not deployed
  from the repo. Managed omp settings live in `users/lex/omp-behavior.yml` and
  `omp-look.yml` and win over it; don't add a repo copy of config.yml.
- omp honours `PI_CODING_AGENT_DIR` (set only by the pi wrapper in
  `overlays/pi-coding-agent.nix`); the omp
  wrapper unsets it and sets `PI_CONFIG_DIR=.config/omp`, so omp's agent data
  lives in `~/.config/omp/agent`.
- Run `just` to list checks and `just check` for the complete flake check.
- Use `nh os build -H <host> .` for `laptop` or `desktop`. Only run `nh os switch .` when asked.
- Follow `templates/project/docs/style.md` for code style.
- Conventional Commits, one logical change per commit. Never commit unless asked.
