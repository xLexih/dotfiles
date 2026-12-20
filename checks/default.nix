{
  lib,
  pkgs,
  self,
  packages,
}: let
  desktopChecks = import ./desktop.nix {inherit lib pkgs;};
  hostChecks = host: system: let
    inherit (system.config) hjem;
  in
    {
      "eval-${host}" = pkgs.writeText "eval-${host}" (builtins.unsafeDiscardStringContext system.config.system.build.toplevel.drvPath);
      "system-${host}" = pkgs.linkFarmFromDrvs "system-checks-${host}" system.config.system.checks;
    }
    // lib.concatMapAttrs (user: home: desktopChecks "${host}-${user}" home.files) hjem.users;
in
  packages
  // lib.concatMapAttrs hostChecks self.nixosConfigurations
  // {
    formatting = pkgs.runCommand "alejandra-check" {} ''
      ${lib.getExe pkgs.alejandra} --check ${self}
      touch $out
    '';

    docs = pkgs.runCommand "docs" {} ''
      cd ${self}
      ${pkgs.python3}/bin/python3 ${./docs.py}
      touch $out
    '';

    dotfile-layers = import ./dotfiles.nix {inherit lib pkgs;};

    git-sign-behavior =
      pkgs.runCommand "git-sign-behavior" {
        nativeBuildInputs = with pkgs; [git openssh];
      } ''
        bash ${../pkgs/git-sign}/test.sh
        touch $out
      '';

    quickshell-behavior = pkgs.runCommand "quickshell-behavior" {} ''
      mkdir -p global/home/.config checks
      ln -s ${../global/home/.config/quickshell} global/home/.config/quickshell
      cp -r ${./quickshell} checks/quickshell
      ${lib.getExe pkgs.nodejs} --test checks/quickshell/*.test.mjs
      touch $out
    '';

    template =
      pkgs.runCommand "project-template" {
        nativeBuildInputs = with pkgs; [age git just openssh ssh-to-age];
      } ''
        export HOME=$TMPDIR/home
        mkdir "$HOME"
        cp -r ${../templates/project} project
        chmod -R u+w project
        cd project
        chmod +x script/check script/private script/hook/*
        patchShebangs script
        bash ${./template.sh}
        touch $out
      '';
  }
