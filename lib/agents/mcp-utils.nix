{ lib }:
rec {
  cleanMcpServers =
    servers:
    let
      # If servers is already wrapped in e.g. { mcpServers = { ... }; } or { mcp = { ... }; }
      unwrapped =
        if servers ? mcpServers then
          servers.mcpServers
        else if servers ? mcp_servers then
          servers.mcp_servers
        else if servers ? mcp then
          servers.mcp
        else if servers ? servers then
          servers.servers
        else
          servers;

      stdioFields = [
        "command"
        "args"
        "env"
      ];
      urlFields = [
        "serverUrl"
        "headers"
      ];
    in
    lib.mapAttrs (
      name: server:
      let
        serverType = server.type or (if server ? command then "stdio" else "http");

        hasStdioField = builtins.any (field: server.${field} or null != null) stdioFields;
        hasUrlField = builtins.any (field: server.${field} or null != null) urlFields;

        validated =
          if serverType == "stdio" && hasUrlField then
            throw "MCP server '${name}': stdio type cannot have 'serverUrl' or 'headers' fields"
          else if (serverType == "http" || serverType == "sse") && hasStdioField then
            throw "MCP server '${name}': ${serverType} type cannot have 'command', 'args', or 'env' fields"
          else if (serverType == "http" || serverType == "sse") && server.serverUrl or null == null then
            throw "MCP server '${name}': ${serverType} type must have 'serverUrl'"
          else if serverType == "stdio" && server.command or null == null then
            throw "MCP server '${name}': stdio type must have 'command'"
          else if serverType == "stdio" && server.args or null == null then
            server // { args = [ ]; }
          else
            server;

        filtered = lib.filterAttrs (_: v: v != null) validated;

        cleanedFields =
          if serverType == "stdio" then
            lib.filterAttrs (k: _: builtins.elem k stdioFields) filtered
          else
            lib.filterAttrs (k: _: builtins.elem k urlFields) filtered;
      in
      cleanedFields
      // {
        type = serverType;
      }
      // lib.optionalAttrs (filtered ? serverUrl) {
        inherit (filtered) serverUrl;
      }
      // lib.optionalAttrs (filtered ? headers) {
        inherit (filtered) headers;
      }
    ) unwrapped;

  mkMergeScript =
    {
      pkgs,
      target,
      managed,
      format ? if lib.hasSuffix ".toml" target then "toml" else "json",
      mergeKey ? null,
      strategy ? "merge",
    }:
    let
      configMerge = pkgs.writeShellApplication {
        name = "bikeshed-config-merge";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.jq
          pkgs.yq-go
        ];
        text = builtins.readFile ./config-merge.sh;
      };
      ops =
        if mergeKey != null then
          [
            {
              inherit mergeKey strategy;
              value = managed;
            }
          ]
        else if strategy == "merge" then
          lib.concatLists (
            lib.mapAttrsToList (
              key: byName:
              lib.mapAttrsToList (name: spec: {
                path = [
                  key
                  name
                ];
                value = spec;
                strategy = "replace";
              }) byName
            ) managed
          )
        else
          lib.mapAttrsToList (key: value: {
            path = [ key ];
            inherit value;
            strategy = "replace";
          }) managed;
      opsJson = pkgs.writeText "mcp-ops.json" (builtins.toJSON ops);
    in
    ''
      run ${lib.getExe configMerge} "${target}" ${opsJson} ${lib.escapeShellArg format}
    '';

  mkJsonMergeScript =
    {
      pkgs,
      target,
      managed,
      strategy ? "merge",
      mergeKey ? null,
    }:
    mkMergeScript {
      inherit
        pkgs
        target
        managed
        strategy
        mergeKey
        ;
      format = "json";
    };

  mkTomlMergeScript =
    {
      pkgs,
      target,
      managed,
      strategy ? "merge",
      mcpKey ? "mcp_servers",
      mergeKey ? ".${mcpKey}",
    }:
    mkMergeScript {
      inherit
        pkgs
        target
        managed
        strategy
        mergeKey
        ;
      format = "toml";
    };
}
