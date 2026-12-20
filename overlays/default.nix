inputs: let
  inherit (inputs.nixpkgs) lib;
  local = lib.filterAttrs (name: type: type == "regular" && name != "default.nix" && lib.hasSuffix ".nix" name) (builtins.readDir ./.);
in
  [
    inputs.nix-cachyos-kernel.overlays.pinned
    (final: _: {llm-agents = inputs.llm-agents.packages.${final.stdenv.hostPlatform.system};})
    inputs.nix-vscode-extensions.overlays.default
    (final: _:
      import ../lib/packages.nix {
        inherit inputs;
        pkgs = final;
      })
  ]
  ++ map (name: import ./${name}) (lib.attrNames local)
