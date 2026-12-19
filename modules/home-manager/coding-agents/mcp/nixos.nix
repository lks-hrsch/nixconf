_: {
  flake.modules.homeManager.coding-agents =
    { lib, pkgs, ... }:
    {
      programs = {
        mcp.servers.nixos = {
          type = "stdio";
          command = lib.getExe pkgs.unstable.mcp-nixos;
          description = "Real-time NixOS ecosystem search (130K+ packages, 23K+ system options)";
        };
        claude-code.settings.permissions.allow = [ "mcp__plugin_hm_nixos__*" ];
        antigravity-cli.permissions.allow = [ "mcp(nixos/*)" ];
      };
    };
}
