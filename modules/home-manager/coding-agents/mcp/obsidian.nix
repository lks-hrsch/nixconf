{ config, ... }:
let
  inherit (config.repo.constants) obsidianBasePath;
in
{
  # https://github.com/bitbonsai/mcpvault
  flake.modules.homeManager.coding-agents =
    { config, ... }:
    {
      programs = {
        mcp.servers.obsidian = {
          type = "stdio";
          command = "npx";
          args = [
            "@bitbonsai/mcpvault@0.19.1"
            # Private vault only — the work-develappers vault is not exposed via MCP.
            "${config.home.homeDirectory}/${obsidianBasePath}/private"
          ];
          description = "Secure access to local Obsidian vault for notes management";
        };

        # Named read tools only: a new mcpvault write tool must not be auto-allowed.
        claude-code.settings.permissions.allow = [
          "mcp__plugin_hm_obsidian__read_*"
          "mcp__plugin_hm_obsidian__list_*"
          "mcp__plugin_hm_obsidian__get_*"
          "mcp__plugin_hm_obsidian__search_notes"
          "mcp__plugin_hm_obsidian__wiki_link"
        ];
        antigravity-cli.permissions.allow = [
          "mcp(obsidian/read_note)"
          "mcp(obsidian/read_multiple_notes)"
          "mcp(obsidian/read_note_lines)"
          "mcp(obsidian/list_directory)"
          "mcp(obsidian/list_all_tags)"
          "mcp(obsidian/get_frontmatter)"
          "mcp(obsidian/get_note_outline)"
          "mcp(obsidian/get_notes_info)"
          "mcp(obsidian/get_vault_stats)"
          "mcp(obsidian/search_notes)"
          "mcp(obsidian/wiki_link)"
        ];
      };
    };
}
