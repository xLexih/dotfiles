{
  config,
  inputs,
  lib,
  pkgs,
  utils,
  ...
}: let
  cfg = config.modules.services.otrust;
  otrust = inputs.otrust.packages.${pkgs.stdenv.hostPlatform.system}.default;
in {
  options.modules.services.otrust = {
    enable = lib.mkEnableOption "the oTrust client daemon and CLI";
    user = lib.mkOption {
      type = lib.types.nonEmptyStr;
      description = "User who receives the CLI and may control the daemon through its socket.";
    };
    configFile = lib.mkOption {
      type = lib.types.externalPath;
      default = "/etc/otrust/client.rhai";
      description = "Trusted client configuration read as root at runtime. The service skips startup if it is absent.";
    };
  };

  config = lib.mkIf cfg.enable {
    users.groups.otrust = {};
    users.users.${cfg.user}.extraGroups = ["otrust"];
    hjem.users.${cfg.user}.packages = [otrust];

    systemd.services.otrust = {
      description = "oTrust client";
      wants = ["network-online.target"];
      after = ["network-online.target"];
      wantedBy = ["multi-user.target"];
      path = [pkgs.iproute2];
      unitConfig.ConditionPathExists = lib.replaceStrings ["%"] ["%%"] cfg.configFile;
      serviceConfig = {
        User = "root";
        ExecStart = "${lib.getExe otrust} daemon --config ${utils.escapeSystemdExecArg cfg.configFile}";
        Restart = "on-failure";
        RestartSec = 2;
        KillSignal = "SIGTERM";
        TimeoutStopSec = 15;
        NoNewPrivileges = true;
        # Private home directories and token files need read access beyond upstream's network and socket capabilities.
        CapabilityBoundingSet = ["CAP_NET_ADMIN" "CAP_CHOWN" "CAP_DAC_READ_SEARCH"];
        ProtectHome = "read-only";
        PrivateTmp = true;
      };
    };
  };
}
