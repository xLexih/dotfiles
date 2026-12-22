{
  config,
  lib,
  pkgs,
  ...
}: {
  users.users.lex = {
    isNormalUser = true;
    extraGroups =
      ["wheel" "video" "audio" "networkmanager"]
      ++ lib.optional config.modules.software.docker.enable "docker"
      ++ lib.optional config.modules.software.virtual-machine.enable "libvirtd";
  };

  # `nh os switch` and friends work from any directory.
  programs.nh = {
    enable = true;
    flake = "${config.users.users.lex.home}/dotfiles";
  };

  fonts.packages = [pkgs.corefonts];

  # The default JDK, with JAVA_HOME; Tern's Ghidra backend needs JDK 25+.
  programs.java = {
    enable = true;
    package = pkgs.jdk25;
  };

  # Tern's Disassembler uses this Ghidra instead of downloading its own.
  environment.sessionVariables.GHIDRA_INSTALL_DIR = "${pkgs.ghidra}/lib/ghidra";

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

  modules.services = {
    project-cleanup.enable = true;
    otrust = {
      enable = true;
      user = "lex";
      configFile = "${config.users.users.lex.home}/.config/otrust/client.rhai";
    };
  };

  hjem.users.lex.files.".local/share/lutris/runners/proton/GE-Proton".source = pkgs.proton-ge-bin.steamcompattool;
}
