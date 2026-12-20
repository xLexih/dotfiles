{
  config,
  host,
  inputs,
  lib,
  pkgs,
  users,
  ...
}: let
  cfg = config.dotfiles;

  layerRead = directory: let
    root = ../. + "/${directory}";
  in
    lib.optionalAttrs (builtins.pathExists root) (lib.listToAttrs (map (source: let
      path = lib.removePrefix "${toString root}/" (toString source);
    in
      lib.nameValuePair path {
        inherit source;
        text = builtins.readFile source;
        origin = "${directory}/${path}";
      }) (lib.filesystem.listFilesRecursive root)));

  global = layerRead "global/home";
  machine = layerRead "hosts/${host}/home";
  rendered = lib.genAttrs users (user:
    import ../lib/dotfiles.nix {
      inherit lib pkgs;
      inherit (cfg) files vars;
      layers = [global machine (layerRead "users/${user}/home")];
    });

  copy = path: file:
    {
      type = "copy";
      permissions = "644";
    }
    // (
      if file ? json
      then {
        source = pkgs.runCommand (baseNameOf path) {
          inherit (file) json;
          passAsFile = ["json"];
        } ''${lib.getExe pkgs.jq} . "$jsonPath" > "$out"'';
      }
      else if file ? source
      then {inherit (file) source;}
      else {inherit (file) text;}
    );

  manifest = user: files: let
    home = config.hjem.users.${user};
    copies = lib.filterAttrs (_: file: file.enable && file.type == "copy") home.files;
    theme = config.modules.theme;
    vscode = theme.metadata.vscode theme.themes.${theme.default};
  in
    lib.mapAttrs' (name: file: let
      path = lib.removePrefix "${home.directory}/" file.target;
      details =
        files.${
          name
        } or {
          strategy = "copy";
          contributors = [''hjem.users.${user}.files."${name}"''];
        };
    in
      lib.nameValuePair path ({
          inherit (details) strategy contributors;
          inherit (file) source permissions;
        }
        // lib.optionalAttrs (path == ".config/VSCodium/User/settings.json") {
          colors = lib.attrNames vscode.colors;
          scopes = map (rule: rule.scope) vscode.tokenColors;
        }))
    copies;
in {
  options.dotfiles = {
    vars = lib.mkOption {
      type = with lib.types; attrsOf str;
      default = {};
      description = "Values for `{{name}}` placeholders in layered files. `{{pkgs.<attr>}}` always resolves to a package path.";
    };
    files = lib.mkOption {
      type = with lib.types; attrsOf lines;
      default = {};
      description = "Generated files, relative to $HOME, layered below the files of every user.";
    };
  };

  config = {
    dotfiles.vars = {
      inherit host;
      flake = "${inputs.self}";
    };

    hjem.users =
      lib.mapAttrs (_: files: {
        files = lib.mapAttrs copy files;
        packages = [pkgs.dotfiles];
      })
      rendered;

    environment.etc = lib.mapAttrs' (user: files:
      lib.nameValuePair "dotfiles/${user}.json" {
        text = builtins.toJSON (manifest user files);
      })
    rendered;
  };
}
