# Oh My Pi: the pinned binary from pkgs/omp, managed overlays, agent
# conventions, and every extension from pkgs/omp-extensions.
#
# omp-look.yml (appearance) and omp-behavior.yml (behaviour) are passed with
# --config, so their keys win over ~/.config/omp/agent/config.yml. That file is
# not deployed from the repo and holds only what the user owns by hand: model
# roles.
{
  inputs,
  lib,
  pkgs,
  ...
}: let
  omp =
    pkgs.runCommand "omp-${pkgs.omp.version}" {
      nativeBuildInputs = [pkgs.makeWrapper];
      meta.mainProgram = "omp";
    } ''
      makeWrapper ${lib.getExe pkgs.omp} $out/bin/omp \
        --add-flags "--config ${./omp-look.yml}" \
        --add-flags "--config ${./omp-behavior.yml}" \
        --set PI_CONFIG_DIR .config/omp \
        --run 'export PI_NATIVES_DIR="''${XDG_CACHE_HOME:-$HOME/.cache}/omp/natives"' \
        --unset PI_CODING_AGENT_DIR
    '';

  extensions = lib.attrValues (lib.filterAttrs (_: lib.isDerivation) pkgs.omp-extensions);
  agentsMd = builtins.readFile ./omp-agents.md;
in {
  hjem.users.lex = {
    packages = [omp];

    files =
      {
        ".config/omp/agent/AGENTS.md" = {
          type = "copy";
          text = agentsMd;
        };
        # ~/.agents/skills is shared by omp, codex and pi. humanizer runs only
        # when called by name: omp hides it via skills.manualSkills in
        # omp-behavior.yml, codex via the policy below.
        ".agents/skills/humanizer/SKILL.md" = {
          type = "copy";
          source = "${inputs.humanizer}/SKILL.md";
        };
        ".agents/skills/humanizer/agents/openai.yaml" = {
          type = "copy";
          text = ''
            policy:
              allow_implicit_invocation: false
          '';
        };
        ".config/omp/agent/mcp.json" = {
          type = "copy";
          text = builtins.toJSON {
            "$schema" = "https://raw.githubusercontent.com/can1357/oh-my-pi/main/packages/coding-agent/src/config/mcp-schema.json";
            mcpServers = {
              # Served by the Blockbench plugin while the app is open.
              blockbench = {
                type = "http";
                url = "http://localhost:${toString pkgs.blockbench-plugins.mcpPort}/bb-mcp";
              };
              # `!` makes OMP run the command, so the token stays out of the store.
              otrust = {
                type = "http";
                url = "https://otrust.lexih.dev/mcp";
                headers.Authorization = "!sed 's/^/Bearer /' \"$HOME/.config/otrust/mcp-token\"";
              };
              # Credentials (SEARXNG_URL, BRAVE_API_KEY, ...) come from the
              # inherited environment. Listing them in `env` would pass the
              # bare names as literal values whenever they are unset.
              reach = {
                type = "stdio";
                command = "reach-mcp";
                args = ["--transport" "stdio"];
              };
            };
          };
        };
        ".config/omp/plugins/omp-plugins.lock.json" = {
          type = "copy";
          text = builtins.toJSON {
            plugins = lib.listToAttrs (map (ext:
              lib.nameValuePair ext.pname {
                inherit (ext) version;
                enabled = true;
                enabledFeatures = null;
              })
            extensions);
            settings = {};
          };
        };
      }
      // lib.listToAttrs (map (ext:
        lib.nameValuePair ".config/omp/plugins/node_modules/${ext.pname}" {
          source = "${ext}/lib/${ext.pname}";
        })
      extensions);
  };
}
