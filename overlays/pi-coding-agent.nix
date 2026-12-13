# pi keeps its data in ~/.pi unless PI_CODING_AGENT_DIR is set. Set it here,
# not as a session variable: omp reads the same variable for its own agent
# directory.
final: prev: {
  pi-coding-agent = prev.symlinkJoin {
    inherit (prev.pi-coding-agent) name meta;
    paths = [prev.pi-coding-agent];
    nativeBuildInputs = [prev.makeWrapper];
    postBuild = ''
      wrapProgram $out/bin/pi \
        --run 'export PI_CODING_AGENT_DIR="''${PI_CODING_AGENT_DIR:-''${XDG_CONFIG_HOME:-$HOME/.config}/pi/agent}"'
    '';
  };
}
