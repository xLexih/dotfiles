{
  pkgs,
  unit,
  setup ? "",
}: let
  systemctl = "${pkgs.systemd}/bin/systemctl --user";
in ''
  [[ -S $XDG_RUNTIME_DIR/bus ]] || exit 0
  ${setup}
  if ${systemctl} is-active --quiet ${unit}; then
    ${systemctl} try-restart ${unit}
  else
    status=$?
    case $status in
      3|4) exit 0 ;;
      *) exit "$status" ;;
    esac
  fi
''
