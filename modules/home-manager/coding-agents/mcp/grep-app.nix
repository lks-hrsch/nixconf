_: {
  flake.modules.homeManager.coding-agents.programs = {
    mcp.servers.grep-app = {
      type = "http";
      url = "https://mcp.grep.app";
      description = "Code search across public GitHub repositories with caching & batch operations";
    };
    claude-code.settings.permissions.allow = [ "mcp__plugin_hm_grep-app__*" ];
    antigravity-cli.permissions.allow = [ "mcp(grep-app/*)" ];
  };
}
