{
  catalog,
  cfg,
  lib,
  pkgs,
  protected,
  wallpapers,
}: let
  hooks = pkgs.linkFarm "theme-hooks" (lib.mapAttrs (target: script:
    pkgs.writeShellScript "theme-reload-${target}" ''
      set -Eeuo pipefail
      theme_get() {
        ${lib.getExe pkgs.jq} -er "$1" "$THEME_DIR/theme.json"
      }
      ${script}
    '')
  cfg.reload);

  renderer = palette: let
    matugenConfig = pkgs.writeText "matugen.toml" ''
      [config]
      fallback_color = "${palette.accent}"
      [config.custom_colors]
      ${lib.concatMapStrings (key: ''
        ${key} = { color = "${palette.${key}}", blend = true }
      '') ["green" "yellow" "blue" "cyan"]}
      [templates]
    '';
  in
    pkgs.writeShellApplication {
      name = "theme-render";
      runtimeInputs = with pkgs; [coreutils findutils gawk gnused imagemagick jq matugen resvg];
      text = ''
        templates=${catalog.directory}/dynamic
        matugen_config=${matugenConfig}
        mapping=${pkgs.writeText "dynamic.json" (builtins.toJSON catalog.mapping)}
        tint=${./tint.awk}
        ${builtins.readFile ./dynamic.sh}
      '';
    };
in
  default:
    pkgs.writeShellApplication {
      name = "theme";
      runtimeInputs = with pkgs; [awww coreutils diffutils findutils gnugrep gnused jq util-linux];
      text = ''
        themes=${catalog.directory}
        default_theme=${lib.escapeShellArg default}
        renderer=${lib.getExe (renderer catalog.themes.${default}.palette)}
        hooks=${hooks}
        protected_files=${pkgs.writeText "theme-protected.json" (builtins.toJSON protected)}
        hyprland_walls=${wallpapers}
        contrast=${./contrast.jq}
        ${builtins.readFile ./wallpaper.sh}

        ${builtins.readFile ./install.sh}
        ${builtins.readFile ./reload.sh}
        ${builtins.readFile ./theme.sh}
      '';
    }
