# Pinned Blockbench plugins, one <id>/<id>.js per directory. The patched
# Blockbench in overlays/blockbench.nix loads every plugin in here.
{
  fetchFromGitHub,
  fetchurl,
  lib,
  runCommand,
}: let
  store = [
    "colour_gradient_generator"
    "geckolib"
    "gltf_importer"
    "hytale_plugin"
    "mesh_tools"
    "texture_stitcher"
  ];

  src = fetchFromGitHub {
    owner = "JannisX11";
    repo = "blockbench-plugins";
    rev = "50064fd48ca4f6874409a5bf7183ba63b0565a12";
    sparseCheckout = map (id: "plugins/${id}") store;
    hash = "sha256-E1DKLNUsIzBtVihJYUIe669QFT8/bi0GrrKq02IvvN4=";
  };

  mcpVersion = "1.10.1";
  # Upstream defaults to 3000, which web dev servers use.
  mcpPort = 26463;
  mcp = fetchurl {
    url = "https://jasonjgardner.github.io/blockbench-mcp-plugin/releases/v${mcpVersion}/mcp.js";
    hash = "sha256-uWMrtdG78w8EPvsg3nSeYwzK+LPPw9K6hZqlM5RXJ4M=";
  };
in
  runCommand "blockbench-plugins-0-unstable-2026-12-19" {
    passthru = {inherit mcpPort;};
    meta = {
      description = "Blockbench plugins, including the MCP server";
      homepage = "https://github.com/JannisX11/blockbench-plugins";
      platforms = lib.platforms.linux;
    };
  } ''
    for id in ${toString store}; do
      install -Dm644 -t $out/$id ${src}/plugins/$id/$id.js
      for icon in ${src}/plugins/$id/icon.*; do
        [ ! -e "$icon" ] || install -m644 -t $out/$id "$icon"
      done
    done
    install -Dm644 ${mcp} $out/mcp/mcp.js
    # Unused by the bundle, and it would let risky_eval run programs.
    substituteInPlace $out/mcp/mcp.js \
      --replace-fail "let process = requireNativeModule('process');" "let process;" \
      --replace-fail 'ym=3000,Sl="/bb-mcp"' 'ym=${toString mcpPort},Sl="/bb-mcp"' \
      --replace-fail 'type:"number",value:3000,' 'type:"number",value:${toString mcpPort},'
  ''
