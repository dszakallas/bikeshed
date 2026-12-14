{
  lib,
  mcpUtils ? import ../mcp-utils.nix { inherit lib; },
  ...
}:
rec {
  description = "Antigravity coding agent";

  mcpServers =
    servers:
    let
      cleaned = mcpUtils.cleanMcpServers servers;
      formattedServers = lib.mapAttrs (name: server: server // { type = server.type; }) cleaned;
    in
    {
      mcpServers = formattedServers;
    };

  formatMcpServers = mcpServers;

  mcpServer =
    {
      pkgs,
      strategy ? "merge",
      userDirectory,
      servers,
      target ? null,
    }:
    mcpUtils.mkMergeScript {
      inherit pkgs strategy;
      inherit (homeConfiguration.defaultMcp) format mergeKey;
      managed = mcpServers servers;
      target =
        if target != null then target else "${userDirectory}/${homeConfiguration.defaultMcp.target}";
    };

  homeConfiguration = {
    defaultPackage = pkgs: null;
    defaultUserDirectory = ".gemini/antigravity-cli";
    defaultMemoryDirectory = ".gemini";
    defaultMemoryFile = "GEMINI.md";
    defaultLinkSkills = true;
    defaultSkillsDirectory = ".gemini/config/skills";
    defaultMcp = {
      target = "mcp_config.json";
      format = "json";
      mergeKey = ".mcpServers";
    };
    defaultSettingsTarget = "settings.json";
    defaultWrapper = {
      enable = false;
      executable = null;
      executableName = "agy";
      environment =
        { memoryDirectory, ... }:
        {
          GEMINI_HOME = memoryDirectory;
        };
    };
  };

  projectConfiguration = {
    defaultLinkSkills = false;
    defaultSkillsDirectory = ".gemini/skills";
    defaultMcp = null;
  };
}
