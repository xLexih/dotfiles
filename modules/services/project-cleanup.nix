{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.modules.services.project-cleanup;
in {
  options.modules.services.project-cleanup.enable = lib.mkEnableOption "idle cleanup of direnv projects (`project-cleanup`)";

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [pkgs.project-cleanup];

    systemd.user.services.project-cleanup = {
      description = "Clean up idle direnv projects";
      # The cleanups need the user's tools, not the minimal systemd PATH.
      environment.PATH = lib.mkForce "/run/wrappers/bin:/etc/profiles/per-user/%u/bin:/run/current-system/sw/bin";
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${lib.getExe pkgs.project-cleanup} scan";
        Nice = 10;
        IOSchedulingClass = "idle";
      };
    };

    systemd.user.timers.project-cleanup = {
      description = "Scan direnv projects for idle cleanup";
      wantedBy = ["timers.target"];
      timerConfig = {
        OnStartupSec = "5min";
        OnUnitInactiveSec = "5min";
        AccuracySec = "1min";
      };
    };
  };
}
