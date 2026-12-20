# WORKAROUND(nix-direnv-gcroots): docs/workarounds.md
final: prev: {
  nix-direnv = prev.nix-direnv.overrideAttrs (old: {
    src = final.applyPatches {
      inherit (old) src;
      name = "nix-direnv-src";
      postPatch = ''
        rc=share/nix-direnv/direnvrc
        call='      _nix_refresh_gcroots'
        if [[ ${old.version} != 3.2.0 || $(grep -Fxc "$call" "$rc") != 2 ]]; then
          echo 'nix-direnv changed: review the gcroot workaround in docs/workarounds.md' >&2
          exit 1
        fi
        sed -i "/^$call\$/d" "$rc"
      '';
    };
  });
}
