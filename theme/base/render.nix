{
  cfg,
  lib,
  pkgs,
}: let
  evaluate = name: module:
    (lib.evalModules {
      modules = [./options.nix {inherit name;} module];
      specialArgs = {
        inherit pkgs;
        isTemplate = name == "dynamic";
      };
    }).config;

  files = lib.filterAttrs (name: type: type == "regular" && lib.hasSuffix ".nix" name) (builtins.readDir ../.);
  themes = lib.mapAttrs' (file: _: let
    name = lib.removeSuffix ".nix" file;
  in
    assert lib.assertMsg (name != "dynamic") "theme: dynamic is reserved for wallpaper palettes";
      lib.nameValuePair name (evaluate name ../${file}))
  files;

  mapping = import ./dynamic.nix;
  templates = lib.mapAttrs (variant: roles:
    assert lib.attrNames roles == lib.attrNames (import ./palettes.nix).${variant};
      evaluate "dynamic" {
        inherit variant;
        gnomeAccent = "@gnomeAccent@";
        palette = lib.mapAttrs (key: _: "#@hex_${key}@") roles;
      })
  mapping.roles;

  describe = theme:
    {
      inherit (theme) name label variant colors terminal fonts;
      cursor = {inherit (theme.cursor) name size;};
    }
    // lib.mapAttrs (_: value: value theme) cfg.metadata;

  render = name: theme: let
    home = lib.foldlAttrs (acc: target: generate: let
      output = generate theme;
      clashes = lib.intersectLists (lib.attrNames output) ([".config/theme/theme.json"] ++ lib.attrNames acc);
    in
      assert lib.assertMsg (clashes == []) "theme: duplicate paths from ${target}: ${lib.concatStringsSep ", " clashes}";
        acc // output) {}
    cfg.render;
    paths = lib.attrNames home;
  in {
    inherit paths;
    directory = pkgs.linkFarm "theme-${name}" (
      {
        "theme.json" = pkgs.writeText "theme-${name}.json" (builtins.toJSON (describe theme));
        files = pkgs.writeText "theme-${name}-files" (lib.concatLines paths);
      }
      // lib.mapAttrs' (path: text:
        lib.nameValuePair "home/${path}" (pkgs.writeText "theme-${name}-${lib.strings.sanitizeDerivationName (baseNameOf path)}" text))
      home
    );
  };

  named = lib.mapAttrs render themes;
  dynamic = lib.mapAttrs (variant: render "dynamic-${variant}") templates;
  directories = lib.mapAttrs (_: theme: theme.directory);
in {
  inherit themes mapping evaluate;
  paths = [".config/theme/theme.json"] ++ lib.unique (lib.concatMap (theme: theme.paths) (lib.attrValues named ++ lib.attrValues dynamic));
  directory = pkgs.linkFarm "themes" (directories named // {dynamic = pkgs.linkFarm "theme-dynamic" (directories dynamic);});
}
