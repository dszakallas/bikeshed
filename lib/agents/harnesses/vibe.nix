{
  lib,
  mcpUtils ? import ../mcp-utils.nix { inherit lib; },
  ...
}:
rec {
  description = "Mistral Vibe coding agent";

  mcpServers =
    servers:
    let
      cleaned = mcpUtils.cleanMcpServers servers;
      formattedServers = lib.mapAttrsToList (
        name: server:
        if server.type == "http" || server.type == "sse" then
          {
            inherit name;
            transport =
              if server.type == "sse" then
                lib.warn "MCP server '${name}': sse transport is not supported by Mistral Vibe; mapping to 'http'." "http"
              else
                "http";
            url = server.serverUrl;
          }
          // lib.optionalAttrs (server ? headers) {
            auth = {
              type = "static";
              headers = server.headers;
            };
          }
        else
          {
            inherit name;
            transport = "stdio";
            inherit (server) command;
          }
          // lib.optionalAttrs (server ? args) { inherit (server) args; }
          // lib.optionalAttrs (server ? env) { inherit (server) env; }
      ) cleaned;
    in
    {
      mcp_servers = formattedServers;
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
    defaultPackage = pkgs: pkgs.mistral-vibe;
    defaultUserDirectory = ".vibe";
    defaultMemoryFile = "AGENTS.md";
    defaultLinkSkills = true;
    defaultMcp = {
      target = "config.toml";
      format = "toml";
      mergeKey = ".mcp_servers[].name";
    };
    defaultSettingsTarget = "config.toml";
    defaultWrapper = {
      enable = false;
      executable = null;
      executableName = "vibe";
      environment =
        { userDirectory, ... }:
        {
          VIBE_HOME = userDirectory;
        };
    };
  };

  projectConfiguration = {
    defaultLinkSkills = false;
    defaultSkillsDirectory = ".vibe/skills";
    defaultMcp = {
      target = ".vibe/config.toml";
      format = "toml";
      mergeKey = ".mcp_servers[].name";
    };
  };
}
