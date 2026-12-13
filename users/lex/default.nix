{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  otrust = inputs.otrust.packages.${pkgs.stdenv.hostPlatform.system}.default;
in {
  users.groups.otrust = {};

  users.users.lex = {
    isNormalUser = true;
    extraGroups = ["wheel" "video" "audio" "networkmanager" "docker" "libvirtd" "otrust"];
  };

  # `nh os switch` and friends work from any directory.
  programs.nh = {
    enable = true;
    flake = "${config.users.users.lex.home}/dotfiles";
  };

  fonts.packages = [pkgs.corefonts];

  modules.software = {
    docker = {
      enable = true;
      nvidia.enable = true;
    };
    gaming.enable = true;
    kdeconnect.enable = true;
    obs.enable = true;
    sunshine.enable = true;
    virtual-machine.enable = true;
    waydroid.enable = true;
  };

  modules.services.project-cleanup.enable = true;

  systemd.services.otrust = {
    description = "oTrust client";
    wants = ["network-online.target"];
    after = ["network-online.target"];
    wantedBy = ["multi-user.target"];
    serviceConfig = {
      ExecStart = "${lib.getExe otrust} daemon --config ${config.users.users.lex.home}/.config/otrust/client.rhai";
      Restart = "on-failure";
      RestartSec = 2;
      KillSignal = "SIGTERM";
      TimeoutStopSec = 15;
      NoNewPrivileges = true;
      ProtectHome = "read-only";
      PrivateTmp = true;
    };
  };

  hjem.users.lex.files.".local/share/lutris/runners/proton/GE-Proton".source = pkgs.proton-ge-bin.steamcompattool;
}
