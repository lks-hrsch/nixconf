# ~/.claude-work: a second Claude Code profile (CLAUDE_CONFIG_DIR) for the work login and gateways. It mirrors the
# base setup so those sessions get the same settings, statusline and skills.
_: {
  flake.modules.homeManager.coding-agents =
    {
      pkgs,
      config,
      lib,
      ...
    }:
    let
      # antigravity stays out: its delegation nudge would send work code to the personal Gemini login.
      pluginSkillNames =
        lib.attrNames (removeAttrs config.programs.claude-code.plugins [ "antigravity" ])
        ++ [
          "claude-code-home-manager"
        ];
    in
    {
      config = lib.mkIf config.programs.coding-agents.work.enable {
        sops.secrets = {
          "claude-code/provider/develappers/base-url" = { };
          "claude-code/provider/develappers/auth-token" = { };
        };

        home.file = {
          ".claude-work/statusline-command.sh" = {
            text = builtins.readFile ./statusline.sh;
            executable = true;
          };
          # Since 2.1.347 a set CLAUDE_CONFIG_DIR stops loading ~/.claude/CLAUDE.md, so import it.
          ".claude-work/CLAUDE.md".text = "@~/.claude/CLAUDE.md\n";
          # Same settings, but work runs Sonnet.
          ".claude-work/settings.json".source =
            pkgs.runCommand "claude-work-settings.json" { nativeBuildInputs = [ pkgs.jq ]; }
              ''
                jq '.model = "sonnet" | del(.extraKnownMarketplaces["antigravity-for-claude-code"])' \
                  ${config.home.file."${config.programs.claude-code.configDir}/settings.json".source} > $out
              '';
        }
        // lib.mapAttrs' (
          name: src:
          lib.nameValuePair ".claude-work/skills/${name}" {
            source = src;
            recursive = true;
          }
        ) config.programs.claude-code.skills
        // lib.mapAttrs' (
          name: content:
          lib.nameValuePair ".claude-work/rules/${name}.md" (
            if lib.hm.strings.isPathLike content then { source = content; } else { text = content; }
          )
        ) config.programs.claude-code.rules
        # HM links every plugin, and the plugin carrying the generated MCP/LSP servers, into
        # <configDir>/skills/<name>. Mirror those whole-directory links (recursive drops agents/commands).
        # Names come from the options: filtering config.home.file by prefix recurses infinitely.
        // lib.genAttrs' pluginSkillNames (
          name:
          lib.nameValuePair ".claude-work/skills/${name}" {
            inherit (config.home.file."${config.programs.claude-code.configDir}/skills/${name}") source;
          }
        );

        programs.zsh.shellAliases =
          let
            secretPath = name: config.sops.secrets."claude-code/provider/${name}".path;
          in
          {
            claude-work = "CLAUDE_CONFIG_DIR=\"$HOME/.claude-work\" claude --rc";
            claude-collana = "CLAUDE_CONFIG_DIR=\"$HOME/.claude-work\" claude-collana-private"; # zsh expands the alias from base.nix
            claude-develappers = "CLAUDE_CONFIG_DIR=\"$HOME/.claude-work\" DISABLE_INTERLEAVED_THINKING=1 CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 ANTHROPIC_BASE_URL=\"$(cat ${secretPath "develappers/base-url"})\" ANTHROPIC_AUTH_TOKEN=\"$(cat ${secretPath "develappers/auth-token"})\" ANTHROPIC_MODEL=develappers-coding ANTHROPIC_DEFAULT_HAIKU_MODEL=gemma-4-fast ANTHROPIC_DEFAULT_SONNET_MODEL=develappers-coding-low-think ANTHROPIC_DEFAULT_OPUS_MODEL=develappers-coding claude --teammate-mode in-process";
          };
      };
    };
}
