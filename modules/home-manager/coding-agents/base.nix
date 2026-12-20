# Coding agents: Claude Code, Antigravity (agy) and opencode from one shared set of skills, plugins, hooks and MCP servers.
#
# Every file in this tree adds to the one `coding-agents` module, so a new file needs no registration:
#   mcp/<server>.nix     one MCP server plus each agent's allow rules and, if useful, a programs.agent-rules hint for it
#   hooks/<name>.nix     one hook, wired into every agent that supports it
#   plugins/<name>.nix   one cross-agent plugin, wired into every agent
#   skills/              skills shared by all agents
#   claude-code/, agy/, opencode/   what only concerns that agent; its work.nix needs programs.coding-agents.work.enable
_: {
  flake.modules.homeManager.coding-agents =
    { config, lib, ... }:
    let
      inherit (config.programs) agent-rules;
      allRules = lib.concatStringsSep "\n" (lib.attrValues agent-rules);
    in
    {
      options.programs = {
        agent-rules = lib.mkOption {
          type = lib.types.attrsOf lib.types.lines;
          description = "Instructions every agent loads in every session, by topic. Each topic starts with its own heading.";
        };
        coding-agents.work.enable = lib.mkEnableOption "the work setup of each coding agent (its work.nix)";
      };

      config.programs = {
        agent-rules.skill-precedence = ''
          # Skill precedence
          - Run `grilling` on explicit request. A finished grill satisfies `brainstorming`'s question phase: continue at approaches.
          - `writing-skills` owns skill descriptions ("Use when..."). `writing-for-agents` owns `CLAUDE.md` and `AGENTS.md` prose.
        '';

        mcp.enable = true;
        claude-code = {
          enableMcpIntegration = true;
          # Written to ~/.claude/rules/<topic>.md so they do not collide with unmanaged ~/.claude/CLAUDE.md.
          rules = agent-rules;
        };
        antigravity-cli = {
          enableMcpIntegration = true;
          inherit (config.programs.claude-code) skills;
          # Written to ~/.gemini/AGENTS.md so it does not collide with existing ~/.gemini/GEMINI.md.
          context.AGENTS = allRules;
        };
        opencode = {
          enableMcpIntegration = true;
          context = allRules;
        };
      };
    };
}
