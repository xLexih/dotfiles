# Drop the gcroot touch: it also touches the watched profile .rc, so shells in
# the same project reload each other. Tracked in docs/debt.md.
final: prev: {
  nix-direnv = prev.nix-direnv.overrideAttrs (old: {
    src = final.applyPatches {
      inherit (old) src;
      name = "nix-direnv-src";
      postPatch = "sed -i '/^ *_nix_refresh_gcroots$/d' share/nix-direnv/direnvrc";
    };
  });
}
