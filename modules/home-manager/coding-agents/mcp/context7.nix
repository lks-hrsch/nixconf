_: {
  flake.modules.homeManager.coding-agents.programs = {
    mcp.servers.context7 = {
      type = "http";
      url = "https://mcp.context7.com/mcp";
      # headers = {
      #   "CONTEXT7_API_KEY" = "YOUR_API_KEY"
      # };
      description = "Up-to-date code documentation from source repositories, version-specific";
    };
    claude-code.settings.permissions.allow = [ "mcp__plugin_hm_context7__*" ];
    antigravity-cli.permissions.allow = [ "mcp(context7/*)" ];
  };
}
