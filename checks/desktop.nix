{
  lib,
  pkgs,
}: name: files: let
  hyprland = files.".config/hypr/hyprland.lua" or null;
  prefix = ".config/quickshell/";
  shell = lib.filterAttrs (path: file: lib.hasPrefix prefix path && file.enable) files;
  sources = lib.mapAttrs' (path: file: lib.nameValuePair (lib.removePrefix prefix path) file.source) shell;
in
  lib.optionalAttrs (hyprland != null && hyprland.enable) {
    "hyprland-${name}" = pkgs.runCommand "hyprland-${name}" {} ''
      ${pkgs.lua}/bin/luac -p ${hyprland.source}
      touch $out
    '';
  }
  // lib.optionalAttrs (shell != {}) {
    "quickshell-${name}" =
      pkgs.runCommand "quickshell-${name}" {
        config = pkgs.linkFarm "quickshell" sources;
      } ''
        cp -rL "$config" qml
        cd qml
        mapfile -t imports < <(sed -n 's/^AdditionalImportPaths=//p' .qmllint.ini | tr -d ' ' | tr ',' '\n' | sed 's/^/-I/')
        mapfile -d $'\0' modules < <(find . -name qmldir -printf '-i\0%p\0')
        mapfile -d $'\0' files < <(find . -name '*.qml' -print0)
        ${pkgs.qt6.qtdeclarative}/bin/qmllint "''${imports[@]}" "''${modules[@]}" "''${files[@]}" > "$TMPDIR/lint" 2>&1 || { cat "$TMPDIR/lint"; exit 1; }
        if grep '\[import\]' "$TMPDIR/lint"; then exit 1; fi
        touch $out
      '';
  }
