# Blockbench with the plugins from pkgs/blockbench-plugins. It keeps its plugin
# list in localStorage, so the patch adds the ones in BLOCKBENCH_PLUGIN_DIR at
# startup. The wrapper is separate: a plugin bump does not rebuild Blockbench.
final: prev: {
  blockbench-custom = prev.symlinkJoin {
    name = "blockbench-custom";
    paths = [
      (prev.blockbench.overrideAttrs (old: {
        patches = (old.patches or []) ++ [./blockbench.patch];
      }))
    ];
    nativeBuildInputs = [prev.makeWrapper];
    postBuild = ''
      wrapProgram $out/bin/blockbench \
        --set BLOCKBENCH_PLUGIN_DIR ${final.blockbench-plugins}
    '';
  };
}
