{
  bash,
  coreutils,
  direnv,
  libnotify,
  nix-direnv,
  python3,
  systemd,
  writeShellApplication,
}: let
  direnvrc = ../../global/home/.config/direnv/direnvrc;
in
  writeShellApplication {
    name = "project-cleanup";
    runtimeInputs = [bash coreutils direnv libnotify systemd];
    text = ''exec ${python3}/bin/python3 -EsB ${./src}/main.py "$@"'';
    derivationArgs.postCheck = ''
      export PATH="$out/bin:${direnv}/bin:${bash}/bin:$PATH"
      ${python3}/bin/python3 -EsB ${./test.py} ${direnvrc} ${nix-direnv}
    '';
  }
