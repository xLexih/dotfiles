# OMP

`pkgs/omp/package.nix` pins the Oh My Pi release binary. `users/lex/omp.nix`
owns the `omp` wrapper that Hjem installs for `lex`. See
[Architecture](architecture.md#packages) for how the flake exposes packages.

## Settings and paths

- Edit model roles in `~/.config/omp/agent/config.yml`. This file belongs to
  the user. Do not add a copy to the repo.
- Edit appearance in `users/lex/omp-look.yml` and behavior in
  `users/lex/omp-behavior.yml`. The wrapper passes both with `--config` in
  that order. Their keys override the same keys in `config.yml`.
- Edit agent instructions in `users/lex/omp-agents.md`. On a switch, Hjem
  copies it to `~/.config/omp/agent/AGENTS.md`. It also writes `mcp.json` in
  that directory for Reach, which inherits credentials from the environment.

Both Pi and OMP read `PI_CODING_AGENT_DIR`. Only the Pi wrapper in
`overlays/pi-coding-agent.nix` should set it. The OMP wrapper unsets it and
sets `PI_CONFIG_DIR=.config/omp`, keeping agent data in `~/.config/omp/agent`.
It sets `PI_NATIVES_DIR` to `${XDG_CACHE_HOME:-$HOME/.cache}/omp/natives`.

## Extensions

`pkgs/omp-extensions/` contains one directory per extension and shared
provider code in `shared/`. Each `<name>/package.json` must name the package
`omp-<name>` and point both `main` and `omp.extensions` at `./src/index.ts`.
`just check-provider moyuu` runs the packaged tests for one provider.

On a switch, `users/lex/omp.nix` links the packaged extensions under
`~/.config/omp/plugins/node_modules/` and writes `omp-plugins.lock.json` in
`~/.config/omp/plugins/` with every extension enabled.

### OMP provider changes

Remove Surplus, GLM and old free-provider selections from your own model
roles in `~/.config/omp/agent/config.yml`. A switch does not edit that file.
Run `omp models refresh` after changing a key, group or access limits. OMP 19
caches discovery by provider, not by key.

| Provider | Setup |
| --- | --- |
| `gemini-free` | `/login gemini-free` or `GEMINI_FREE_API_KEY`. Check the project's billing tier in AI Studio first. A paid project can incur charges. |
| `moyuu` | `/login moyuu` or `MOYUU_API_KEY`. Use `/usage` for quota and `/moyuu-usage` for token details. |
| `openbroker` | `/login openbroker` or `OPENBROKER_API_KEY`. Account balances use GNK. |
| `tokenrouter` | `/login tokenrouter` or `TOKENROUTER_API_KEY`. Public default-group prices can differ from your bill. |
| `cline-api` | Paid only. Set `CLINE_ENABLE_PAID=1` before starting OMP, then `/login cline-api` or use `CLINE_API_KEY`. |
| `opencode-console` | Paid only. Use `/login opencode-console`. The old Zen credentials are not reused. |
