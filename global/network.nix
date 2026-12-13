{
  boot.kernelModules = ["tun"];

  networking = {
    nftables.enable = true;
    firewall = {
      enable = true;
      allowPing = true;
    };
    networkmanager = {
      enable = true;
      dhcp = "internal";
      wifi.powersave = false;
      wifi.macAddress = "random";
      connectionConfig."ipv6.ip6-privacy" = 2;
    };
  };

  services.resolved.enable = true;

  hardware.bluetooth = {
    enable = true;
    powerOnBoot = false;
    settings.General = {
      ControllerMode = "dual";
      Experimental = true;
    };
  };
  services.blueman.enable = true;
}
