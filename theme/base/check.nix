{
  catalog,
  cfg,
  command,
  lib,
  pkgs,
  theme,
}: let
  custom = catalog.evaluate "custom" {
    variant = "light";
    palette.accent = "#6622cc";
    terminal.cursor = "#334455";
    roles.link = "#543210";
  };
  alternative =
    if cfg.default == "hexagon"
    then "hexagon-light"
    else "hexagon";
in
  assert custom.colors.bg == (import ./palettes.nix).light.bg;
  assert custom.roles.selectionBg == custom.palette.accent;
  assert custom.terminal.normal.magenta == custom.palette.accent;
  assert custom.terminal.normal.black == custom.palette.fg;
  assert custom.terminal.cursor == "#334455";
  assert custom.terminal.url == "#543210";
    pkgs.runCommand "theme-check" {
      nativeBuildInputs = [theme pkgs.imagemagick pkgs.jq pkgs.matugen];
      otherTheme = lib.getExe (command alternative);
      defaultTheme = cfg.default;
      fallbackAccent = catalog.themes.${cfg.default}.palette.accent;
      otherAccent = catalog.themes.${alternative}.palette.accent;
      installer = ./install.sh;
    } (builtins.readFile ./check.sh)
