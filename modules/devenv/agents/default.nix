ctx:
{
  lib,
  config,
  pkgs,
  ...
}:
let
  agentsLib = ctx.lib.agents;
  configMerge = agentsLib.mkConfigMerge pkgs;

  mkMergeTask =
    description: path: managed:
    {
      format ? if lib.hasSuffix ".toml" path then "toml" else "json",
      mergeKey ? null,
    }:
    let
      ops =
        if mergeKey != null then
          [
            {
              inherit mergeKey;
              strategy = "replace";
              value = managed;
            }
          ]
        else
          lib.mapAttrsToList (key: value: {
            path = [ key ];
            inherit value;
            strategy = "replace";
          }) managed;
      opsFile = pkgs.writeText "mcp-ops.json" (builtins.toJSON ops);
    in
    {
      inherit description;
      exec = ''
        ${lib.getExe configMerge} "${path}" "${opsFile}" ${lib.escapeShellArg format}
      '';
      before = [ "devenv:enterShell" ];
    };

  mcpServers = lib.mkOption {
    type = agentsLib.mcpServersType;
    default = {
      devenv = {
        command = "devenv";
        args = [ "mcp" ];
        env = {
          DEVENV_ROOT = config.devenv.root;
        };
      };
    };
    description = ''
      MCP (Model Context Protocol) servers to configure.
      These servers provide additional capabilities and context to AI coding agents.
    '';
    example = lib.literalExpression ''
      {
        awslabs-iam-mcp-server = {
          command = lib.getExe pkgs.awslabs-iam-mcp-server;
          args = [ ];
          env = { };
        };
        github = {
          serverUrl = "https://api.githubcopilot.com/mcp/";
          headers = {
            Authorization = "Bearer GITHUB_PAT";
          };
        };
        linear = {
          httpUrl = "https://mcp.linear.app/mcp";
        };
        devenv = {
          command = "devenv";
          args = [ "mcp" ];
          env = {
            DEVENV_ROOT = config.devenv.root;
          };
        };
      }
    '';
  };

  assembled-skills = agentsLib.assembleSkills pkgs config.agents.skills.entries;

  mkProjectAgentModule =
    {
      name,
      description ? "${name} coding agent",
      defaultLinkSkills ? false,
      defaultSkillsDirectory ? ".${name}/skills",
      defaultMcp ? null,
    }:
    let
      cfg = config.agents.${name};
      mcpTarget = defaultMcp.target or null;
      mcpFormat =
        defaultMcp.format
          or (if lib.hasSuffix ".toml" (if mcpTarget != null then mcpTarget else "") then "toml" else "json");
      mcpMergeKey = defaultMcp.mergeKey or null;
    in
    {
      options = {
        enable = lib.mkEnableOption "Enable ${description}.";
        mcp = {
          enable = lib.mkEnableOption "Enable ${description} MCP configuration.";
          servers = lib.mkOption {
            type = lib.types.attrs;
            default = { };
            description = "${description} MCP servers configuration.";
          };
        };
        linkSkills = lib.mkOption {
          type = lib.types.bool;
          default = defaultLinkSkills;
          description = "Whether to link agent skills for ${description}.";
        };
        skillsDirectory = lib.mkOption {
          type = lib.types.str;
          default = defaultSkillsDirectory;
          description = "The directory where agent skills are linked for ${description}.";
        };
      };

      task =
        if mcpTarget != null then
          lib.mkIf (cfg.enable && cfg.mcp.enable) (
            mkMergeTask "Setup ${description}." "$DEVENV_ROOT/${mcpTarget}" cfg.mcp.servers {
              format = mcpFormat;
              mergeKey = mcpMergeKey;
            }
          )
        else
          null;

      skillLink = lib.optionalString (cfg.enable && cfg.linkSkills) ''
        link_skills "$DEVENV_ROOT/${cfg.skillsDirectory}"
      '';
    };

  agentModules = lib.mapAttrs (
    name: harness:
    let
      projectConfig =
        if harness ? projectConfiguration && harness.projectConfiguration != null then
          harness.projectConfiguration
        else
          { };
    in
    mkProjectAgentModule (
      {
        inherit name;
        description = harness.description or "${name} coding agent";
      }
      // projectConfig
    )
  ) agentsLib.harnesses;
in
{
  options = {
    agents = {
      mcp = {
        enable = lib.mkEnableOption "Enable generic MCP configuration.";
        servers = mcpServers;
      };

      skills = {
        enable = lib.mkEnableOption "Enable agent skills configuration.";
        entries = lib.mkOption {
          type = lib.types.attrsOf lib.types.path;
          default = { };
          description = "Agent skills to link. Each attribute name is the skill name and the value is a path or derivation to link.";
        };
      };
    }
    // (lib.mapAttrs (_: m: m.options) agentModules);
  };

  config = {
    tasks = {
      "mcp:setup" = lib.mkIf config.agents.mcp.enable (
        mkMergeTask "Setup generic coding agent configuration." "$DEVENV_ROOT/.agents/mcp_config.json"
          {
            mcpServers = config.agents.mcp.servers;
          }
          {
            format = "json";
            mergeKey = ".mcpServers";
          }
      );
      "skills:setup" = lib.mkIf config.agents.skills.enable {
        description = "Setup agent skills for the project.";
        exec = ''
          link_skills() {
            local target="$1"
            mkdir -p "$target"
            find "$target" -type l -exec rm -f {} +
            if [ -d "${assembled-skills}" ]; then
              for skill in "${assembled-skills}"/*; do
                if [ -e "$skill" ]; then
                  ln -sf "$skill" "$target/$(basename "$skill")"
                fi
              done
            fi
          }

          link_skills "$DEVENV_ROOT/.agents/skills"

          ${lib.concatStrings (lib.mapAttrsToList (_: m: m.skillLink) agentModules)}
        '';
        before = [ "devenv:enterShell" ];
      };
    }
    // (lib.mapAttrs' (name: m: lib.nameValuePair "${name}:setup" m.task) (
      lib.filterAttrs (_: m: m.task != null) agentModules
    ));
  };
}
