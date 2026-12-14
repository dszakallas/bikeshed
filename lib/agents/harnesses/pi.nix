{
  lib,
  mcpUtils ? import ../mcp-utils.nix { inherit lib; },
  ...
}:
rec {
  description = "Pi coding agent";

  mcpServers =
    servers:
    let
      cleaned = mcpUtils.cleanMcpServers servers;
      formattedServers = lib.mapAttrs (
        name: server:
        if server.type == "http" || server.type == "sse" then
          builtins.removeAttrs (server // { url = server.serverUrl; }) [
            "serverUrl"
            "type"
          ]
        else
          builtins.removeAttrs server [ "type" ]
      ) cleaned;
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
    defaultPackage = pkgs: pkgs.pi-coding-agent or null;
    defaultUserDirectory = ".pi/agent";
    defaultMemoryFile = "AGENTS.md";
    defaultLinkSkills = true;
    defaultMcp = {
      target = "mcp.json";
      format = "json";
      mergeKey = ".mcpServers";
    };
    defaultSettingsTarget = "settings.json";
    defaultWrapper = {
      enable = false;
      executable = null;
      executableName = "pi";
      environment =
        { userDirectory, ... }:
        {
          PI_CODING_AGENT_DIR = userDirectory;
        };
    };
  };

  projectConfiguration = {
    defaultLinkSkills = false;
    defaultSkillsDirectory = ".pi/skills";
    defaultMcp = {
      target = ".pi/mcp.json";
      format = "json";
      mergeKey = ".mcpServers";
    };
  };
}
