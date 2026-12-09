# Companion Home Module: cairn-companion user configuration
# Imports the cairn-companion home-manager module so users can configure
# services.cairn-companion.* (daemon, CLI, TUI, spokes, channels, persona).
{
  inputs,
  osConfig,
  lib,
  pkgs,
  ...
}:
let
  isEnabled = (osConfig.services.companion.enable or false);
  hasModule = isEnabled && inputs ? cairn-companion;

  # Point companion at the MCP gateway over HTTP. Left to its own devices
  # the wrapper auto-detects ~/.config/mcp/mcp_servers.json — the gateway's
  # INTERNAL config — and hands it to claude, which then spawns every server
  # as its own stdio child minus the secrets (passwordCommand is a gateway
  # extension claude ignores). github and home-assistant die on missing
  # tokens, brave-search dies on a missing node, and the voice assistant
  # cheerfully tells you the gateway is down while the gateway sits there
  # healthy.
  #
  # The entry name is load-bearing: companion-core builds its anonymous
  # deny list as mcp__cairn-mcp-gateway__<server>__<tool>.
  mcpEnabled = osConfig.services.ai.mcp.enable or false;
  gatewayUrl = osConfig.services.ai.mcp.gatewayUrl or null;
  mcpConfig = pkgs.writeText "companion-mcp-config.json" (
    builtins.toJSON {
      mcpServers.cairn-mcp-gateway = {
        type = "http";
        url = "${gatewayUrl}/mcp";
      };
    }
  );
in
{
  imports = lib.optional hasModule inputs.cairn-companion.homeManagerModules.default;

  config = lib.optionalAttrs (hasModule && mcpEnabled && gatewayUrl != null) {
    services.cairn-companion.mcpConfigFile = lib.mkDefault mcpConfig;
  };
}
