{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.modules.desktop.hyprland;

  # Session services start with Hyprland (hyprland-session.target ships with
  # the package; Hyprland and hyprland.lua start it) and stop when it exits.
  sessionService = description: command: {
    inherit description;
    partOf = ["graphical-session.target"];
    after = ["graphical-session.target"];
    wantedBy = ["hyprland-session.target"];
    # Theme switches and Hyprland crashes restart these more than 5 times in 10 s.
    startLimitIntervalSec = 0;
    serviceConfig = {
      ExecStart = command;
      Restart = "on-failure";
      RestartSec = 1;
      Slice = "session.slice";
    };
  };

  # Turns the blue-light filter on (4500 K) or off until the next scheduled
  # profile in ~/.config/hypr/hyprsunset.conf.
  nightLight = pkgs.writeShellApplication {
    name = "night-light";
    runtimeInputs = [config.programs.hyprland.package];
    text = ''
      if [ "$(hyprctl hyprsunset identity get)" = false ]; then
        hyprctl hyprsunset identity true
      else
        hyprctl hyprsunset temperature 4500
        hyprctl hyprsunset identity false
      fi
    '';
  };

  powerProfileSession = pkgs.writeShellApplication {
    name = "power-profile-session";
    runtimeInputs = [config.programs.hyprland.package pkgs.glib];
    text = ''
      export LC_ALL=C
      interface=org.freedesktop.UPower.PowerProfiles
      target=(--system --dest "$interface" --object-path /org/freedesktop/UPower/PowerProfiles)

      profile_apply() {
        local profile
        profile=$(gdbus call "''${target[@]}" --method org.freedesktop.DBus.Properties.Get "$interface" ActiveProfile)
        case "$profile" in
          *"'power-saver'"*) hyprctl eval 'powerSaverSet(true)' ;;
          *"'balanced'"* | *"'performance'"*) hyprctl eval 'powerSaverSet(false)' ;;
          *) echo "Unknown power profile: $profile" >&2; exit 1 ;;
        esac
      }

      if [[ $1 == apply ]]; then
        profile_apply
        exit 0
      fi

      gdbus monitor "''${target[@]}" | while read -r line; do
        case "$line" in
          "The name $interface is owned by "* | *ActiveProfile*) profile_apply ;;
        esac
      done
    '';
  };

  # Hyprland is started with `start-hyprland` from a TTY login. On hybrid
  # laptops the wrapper first lets the compositor drive displays attached to
  # the NVIDIA GPU (see compositorShell in nvidia.nix).
  inherit (config.modules.hardware.graphics.nvidia) compositorShell;
  startHyprland = pkgs.writeShellScriptBin "start-hyprland" ''
    ${compositorShell}
    exec ${config.programs.hyprland.package}/bin/start-hyprland "$@"
  '';

  # At shutdown logind stops the login session (Hyprland, Xwayland) and the
  # user manager at the same time, so session services crashed on the
  # vanishing display. Run under a delay lock, this stops them first when
  # logind announces the shutdown.
  stopSessionOnShutdown = pkgs.writeShellApplication {
    name = "stop-session-on-shutdown";
    runtimeInputs = [pkgs.glib config.systemd.package];
    text = ''
      while read -r line; do
        case "$line" in
          *"PrepareForShutdown (true"*)
            systemctl --user stop graphical-session.target
            exit 0
            ;;
        esac
      done < <(gdbus monitor --system --dest org.freedesktop.login1 --object-path /org/freedesktop/login1)
    '';
  };
in {
  options.modules.desktop.hyprland.enable = lib.mkEnableOption "the Hyprland desktop";

  config = lib.mkIf cfg.enable {
    programs.hyprland = {
      enable = true;
      xwayland.enable = true;
    };

    services.gnome.gnome-keyring.enable = true;
    # gcr only exports SSH_AUTH_SOCK to the systemd user env; the TTY-launched
    # Hyprland session never reads that, so set it for login shells too.
    environment.extraInit = ''
      if [ -z "$SSH_AUTH_SOCK" ] && [ -n "$XDG_RUNTIME_DIR" ]; then
        export SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/gcr/ssh"
      fi
    '';
    security.polkit.enable = true;
    security.pam.services.login.enableGnomeKeyring = true;
    # Installs hyprlock with its PAM service; without /etc/pam.d/hyprlock it
    # falls back to pam.d/other, which denies, and the screen can't be unlocked.
    programs.hyprlock.enable = true;

    # programs.hyprland already adds its portal, built against the configured
    # Hyprland; listing pkgs.xdg-desktop-portal-hyprland again would install a
    # second build with the same unit and D-Bus names.
    xdg.portal = {
      enable = true;
      extraPortals = [pkgs.xdg-desktop-portal-gtk];
      config.common = {
        default = ["hyprland" "gtk"];
        "org.freedesktop.impl.portal.Settings" = ["gtk"];
        "org.freedesktop.impl.portal.FileChooser" = ["gtk"];
      };
    };

    systemd.user.services = {
      # Restores the last wallpaper by itself; `theme wallpaper <image>` sets one.
      awww = sessionService "Wallpaper" "${pkgs.awww}/bin/awww-daemon";
      swayosd = sessionService "Volume and brightness OSD" "${pkgs.swayosd}/bin/swayosd-server --style %h/.config/swayosd/style.css";
      hyprsunset = sessionService "Blue-light filter" (lib.getExe pkgs.hyprsunset);
      power-profile-session =
        lib.recursiveUpdate
        (sessionService "Display settings for the power profile" "${lib.getExe powerProfileSession} watch")
        {serviceConfig.ExecReload = "${lib.getExe powerProfileSession} apply";};
      # The password dialog for privileged actions in GUI apps (mounting
      # disks, virt-manager, fwupd).
      hyprpolkitagent = sessionService "Polkit authentication agent" "${pkgs.hyprpolkitagent}/libexec/hyprpolkitagent";
      # Exits with 0 when Hyprland crashes; without it no app can capture the screen.
      xdg-desktop-portal-hyprland = {
        enableDefaultPath = false;
        startLimitIntervalSec = 0;
        serviceConfig = {
          Restart = "always";
          RestartSec = 1;
        };
      };
      session-shutdown = {
        description = "Stop the graphical session before shutdown";
        wantedBy = ["hyprland-session.target"];
        serviceConfig = {
          ExecStart = "${config.systemd.package}/bin/systemd-inhibit --what=shutdown --mode=delay --who=Hyprland --why='Stopping session services' ${lib.getExe stopSessionOnShutdown}";
          Slice = "session.slice";
        };
      };
      # PAM unlocks the login keyring at login, but a daemon it starts itself
      # quits after two minutes unless the session initializes it, which only
      # GNOME's autostart does. Started with the user manager instead, the
      # daemon is already running when PAM unlocks it.
      gnome-keyring = {
        description = "GNOME Keyring";
        wantedBy = ["default.target"];
        serviceConfig = {
          ExecStart = "/run/wrappers/bin/gnome-keyring-daemon --foreground --components=secrets --control-directory=%t/keyring";
          # Login waits for the user manager to start, so PAM finds the socket.
          ExecStartPost = "${pkgs.bash}/bin/sh -c 'until [ -S %t/keyring/control ]; do sleep 0.05; done'";
          TimeoutStartSec = 5;
          Restart = "on-failure";
        };
      };
    };

    # The OSD server gets Caps/Num/Scroll Lock key events from this root
    # backend over D-Bus.
    services.dbus.packages = [pkgs.swayosd];
    systemd.services.swayosd-libinput-backend = {
      description = "SwayOSD LibInput backend";
      wantedBy = ["graphical.target"];
      serviceConfig = {
        Type = "dbus";
        BusName = "org.erikreider.swayosd";
        ExecStart = "${pkgs.swayosd}/bin/swayosd-libinput-backend";
        Restart = "on-failure";
      };
    };

    # Lets the video group (and swayosd) change the backlight.
    services.udev.packages = [pkgs.swayosd];

    environment.systemPackages = with pkgs;
      lib.optional (compositorShell != "") (lib.hiPrio startHyprland)
      ++ [
        awww
        brightnessctl
        cliphist
        egl-wayland
        grim
        hyprcursor
        hypridle
        hyprpicker
        hyprshot
        hyprsunset
        libnotify
        nightLight
        playerctl
        quickshell
        rofi
        flameshot # screenshot annotation
        slurp
        swayosd
        wev
        wl-clipboard
      ];

    environment.sessionVariables = {
      NIXOS_OZONE_WL = "1";
      ELECTRON_OZONE_PLATFORM_HINT = "auto";
      MOZ_ENABLE_WAYLAND = "1";
      QT_QPA_PLATFORM = "wayland;xcb";
      CLUTTER_BACKEND = "wayland";
      XDG_CURRENT_DESKTOP = "Hyprland";
      XDG_SESSION_DESKTOP = "Hyprland";
      XDG_SESSION_TYPE = "wayland";
      GTK_USE_PORTAL = "1";
    };
  };
}
