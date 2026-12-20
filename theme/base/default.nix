{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  cfg = config.modules.theme;
  catalog = import ./render.nix {inherit cfg lib pkgs;};
  protected = lib.mapAttrs (_: hjem: lib.attrNames hjem.files) config.hjem.users;
  command = import ./command.nix {
    inherit catalog cfg lib pkgs protected;
    wallpapers = "${config.programs.hyprland.package}/share/hypr";
  };
  theme = command cfg.default;
in {
  imports = [(inputs.import-tree ./targets)];

  options.modules.theme = {
    default = lib.mkOption {
      type = lib.types.enum (lib.attrNames catalog.themes);
      default = "hexagon";
      description = "Named theme to use before the first selection or when the selection is unavailable.";
    };
    themes = lib.mkOption {
      type = lib.types.raw;
      readOnly = true;
      default = catalog.themes;
      description = "Every named theme with all options resolved.";
    };
    render = lib.mkOption {
      type = with lib.types; attrsOf (functionTo (attrsOf str));
      default = {};
      description = "Per target, a function from a theme to the files it writes, relative to $HOME. @HOME@ becomes the user's home directory.";
    };
    metadata = lib.mkOption {
      type = with lib.types; attrsOf (functionTo anything);
      default = {};
      description = "Extra values in theme.json, for reload hooks (`theme_get .<key>`).";
    };
    reload = lib.mkOption {
      type = with lib.types; attrsOf lines;
      default = {};
      description = "Independent Bash hooks using THEME_DIR and theme_get. Skip inactive apps; return nonzero on failure.";
    };
  };

  config = {
    environment.systemPackages = [theme];
    environment.etc.themes.source = catalog.directory;
    system.checks = [
      (import ./check.nix {inherit catalog cfg command lib pkgs theme;})
    ];

    systemd.services = lib.mapAttrs' (user: _:
      lib.nameValuePair "theme-${user}" {
        description = "Apply the theme of ${user}";
        wantedBy = ["hjem.target"];
        after = ["hjem-activate@${user}.service"];
        restartTriggers = [theme];
        serviceConfig = {
          Type = "oneshot";
          User = user;
          ExecStart = "${lib.getExe theme} apply";
        };
      })
    config.hjem.users;

    assertions =
      lib.mapAttrsToList (user: files: let
        clashes = lib.intersectLists catalog.paths files;
      in {
        assertion = clashes == [];
        message = "Theme files can't also be dotfiles of ${user}: ${lib.concatStringsSep ", " clashes}";
      })
      protected;
  };
}
