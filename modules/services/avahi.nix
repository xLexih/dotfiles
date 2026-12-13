{
  config,
  lib,
  ...
}: let
  cfg = config.modules.services.avahi;
in {
  options.modules.services.avahi.enable = lib.mkEnableOption "Avahi mDNS: resolves and publishes .local names (Sunshine announces through it)";

  config = lib.mkIf cfg.enable {
    services.avahi = {
      enable = true;
      nssmdns4 = true;
      openFirewall = true;
      settings.publish = {
        disable-publishing = false;
        disable-user-service-publishing = false;
        publish-addresses = true;
      };
    };

    # Avahi owns mDNS; a second stack in resolved made lookups unreliable.
    services.resolved.settings.Resolve.MulticastDNS = false;
  };
}
