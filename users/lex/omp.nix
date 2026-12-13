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
      # Stage OMP under XDG_CONFIG_HOME before its data/state/cache split.
      # PI_CODING_AGENT_DIR is unset so PI_CONFIG_DIR controls the default
      # agent directory instead of the global Pi path.
      makeWrapper ${lib.getExe pkgs.omp} $out/bin/omp \
        --add-flags "--config ${./omp-look.yml}" \
        --add-flags "--config ${./omp-behavior.yml}" \
        --run 'export PI_CONFIG_DIR=.config/omp' \
        --unset PI_CODING_AGENT_DIR \
        --set-default ONNXRUNTIME_NODE_INSTALL_CUDA skip \
        --prefix LD_LIBRARY_PATH : ${lib.getLib pkgs.stdenv.cc.cc}/lib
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
        ".config/codex/AGENTS.md" = {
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
            "$schema" = "https://raw.githubusercontent.com/can1357/oh-my-pi/main/packages/omp/schema/mcp.json";
            mcpServers = {
              reach = {
                type = "stdio";
                command = "reach-mcp";
                args = ["--transport" "stdio"];
                env = {
                  # Optional credentials, read from the environment. Missing
                  # vars simply leave the corresponding source unavailable;
                  # no secrets live in this repo.
                  SEARXNG_URL = "SEARXNG_URL";
                  BRAVE_API_KEY = "BRAVE_API_KEY";
                  JINA_API_KEY = "JINA_API_KEY";
                  GH_TOKEN = "GH_TOKEN";
                  AUTH_TOKEN = "AUTH_TOKEN";
                  CT0 = "CT0";
                  ZHIHU_COOKIE = "ZHIHU_COOKIE";
                  XUEQIU_COOKIE = "XUEQIU_COOKIE";
                };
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
