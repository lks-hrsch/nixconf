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

        # The vault's own CLAUDE.md and AGENTS.md hold the details, but load only for sessions started inside it.
        agent-rules.obsidian = ''
          # Notes: Obsidian
          - The `obsidian` MCP server is the user's private vault: notes on their machines and homelab, software, studies, languages, travel, home projects and more. Search it when the answer depends on what the user owns, planned, decided or learned, and cite notes as `[[Note]]`. `_inbox/claude/index.md` is the catalog.
          - The user files notes themselves. Write proposals to your own folder, the only writable place: `_inbox/claude/` for Claude Code, `_inbox/opencode/` for every other agent. Read the vault's `CLAUDE.md` before the first write.
          - Notes are private: web searches and other outside requests use your own general wording, without note content.
        '';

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
        opencode-read-tools.obsidian = [
          "read_*"
          "list_*"
          "get_*"
          "search_notes"
          "wiki_link"
        ];
      };
    };
}
