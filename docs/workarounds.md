# Workarounds

Use one `## short-slug` entry per temporary fix. Record the date, affected
sites, reason, cost, removal condition and removal steps as shown below.
Mark each site with `WORKAROUND(short-slug): docs/workarounds.md`. Run
`just check-docs` to find missing entries or markers. Record lasting choices
and constraints in [Architecture](architecture.md) instead.

## nix-direnv-gcroots

- Added: 2026-12-13
- Where: `overlays/nix-direnv.nix`, the two `_nix_refresh_gcroots` calls in
  nix-direnv's `direnvrc`.
- Why: nix-direnv 3.2.0 touches `.direnv/flake-profile-*` on every load. The
  glob includes the watched `.rc` file. Shells in the same project then reload
  each other at every prompt ([#786](https://github.com/nix-community/nix-direnv/issues/786),
  [#810](https://github.com/nix-community/nix-direnv/issues/810)).
- Cost: `nh clean` can collect dev shell roots. Automatic `programs.nh.clean`
  is off. The patch fails if the version or expected call count changes.
- Remove when: the pinned nixpkgs ships the fix from
  [nix-direnv #790](https://github.com/nix-community/nix-direnv/pull/790).
- Remove by: delete the overlay file and this entry. Open two shells in the
  same project and check that alternating prompts do not reload the shell.

## direnv-bash-sigint

- Added: 2026-12-13
- Where: `_direnv_hook` in `global/home/.bashrc`.
- Why: Ctrl-C interrupts `direnv export bash` and Bash discards its partial
  environment changes. Each prompt then retries the load
  ([direnv #1653](https://github.com/direnv/direnv/issues/1653)). A no-op
  SIGINT trap lets Bash apply those changes while the child still stops.
- Cost: the override shadows upstream hook changes after 2.38.2. It also
  controls the color of the load output.
- Remove when: the packaged hook applies the partial changes after Ctrl-C
  ([direnv #1665](https://github.com/direnv/direnv/pull/1665)).
- Remove by: delete the override, marker and this entry. Keep `eval "$(direnv hook bash)"`.
  Handle coloring separately. Interrupt a slow load and check that the next
  prompt does not restart it.

<div align="right">

Updated by GPT-6.3 Astra

</div>
