# Coding agents: Claude Code and Antigravity (agy) from one shared set of skills, plugins, hooks and MCP servers.
#
# Every file in this tree adds to the one `coding-agents` module, so a new file needs no registration:
#   mcp/<server>.nix     one MCP server plus each agent's allow rules for it
#   hooks/<name>.nix     one hook, wired into every agent that supports it
#   plugins/<name>.nix   one cross-agent plugin, wired into both Claude Code and agy
#   skills/              skills shared by all agents
#   claude-code/, agy/   what only concerns that agent
_: {
  flake.modules.homeManager.coding-agents =
    { config, ... }:
    let
      skillPrecedence = ''
        # Skill precedence
        - Run `grilling` on explicit request. A finished grill satisfies `brainstorming`'s question phase: continue at approaches.
        - `writing-skills` owns skill descriptions ("Use when..."). `writing-for-agents` owns `CLAUDE.md` and `AGENTS.md` prose.
      '';
    in
    {
      programs = {
        mcp.enable = true;
        claude-code = {
          enableMcpIntegration = true;
          # Written to ~/.claude/rules/skill-precedence.md so it does not collide with unmanaged ~/.claude/CLAUDE.md.
          rules.skill-precedence = skillPrecedence;
        };
        antigravity-cli = {
          enableMcpIntegration = true;
          inherit (config.programs.claude-code) skills;
          # Written to ~/.gemini/AGENTS.md so it does not collide with existing ~/.gemini/GEMINI.md.
          context.AGENTS = skillPrecedence;
        };
      };
    };
}
