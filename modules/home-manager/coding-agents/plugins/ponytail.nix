# https://github.com/DietrichGebert/ponytail
_: {
  flake.modules.homeManager.coding-agents =
    { lib, pkgs, ... }:
    let
      inherit (import ../../../../overlays/claude-plugin-sources.nix pkgs) ponytail;

      trimmedSkills = [
        "ponytail-gain"
        "ponytail-help"
        "ponytail-audit"
      ];

      ponytail-claude = pkgs.runCommand "ponytail-claude-plugin" { nativeBuildInputs = [ pkgs.jq ]; } ''
        cp -r ${ponytail} $out
        chmod -R u+w $out
        ${lib.concatMapStringsSep "\n" (
          s: "rm -r $out/skills/${s} $out/.opencode/command/${s}.md"
        ) trimmedSkills}
        jq '.hooks -= ["./hooks/claude-band.json"]' ${ponytail}/.claude-plugin/plugin.json > $out/.claude-plugin/plugin.json
        rm -r $out/.openclaw # OpenClaw copy of skills/, unused by Claude Code
      '';

      ponytail-agy = pkgs.runCommand "ponytail-agy-plugin" { } ''
        mkdir -p $out/rules
        cp ${ponytail-claude}/plugin.json $out/plugin.json
        cp -r ${ponytail-claude}/skills $out/skills
        chmod -R u+w $out/skills
        rm -f $out/skills/plugin.json
        # Native agy plugins load always-on rules from rules/AGENTS.md, not repo-root AGENTS.md.
        # Upstream hooks use Claude/Codex schemas, so persistent `/ponytail` level switching stays Claude-only.
        cp ${ponytail-claude}/AGENTS.md $out/rules/AGENTS.md
      '';
    in
    {
      programs = {
        claude-code = {
          marketplaces.ponytail = ponytail;
          plugins.ponytail = ponytail-claude;
        };
        antigravity-cli.plugins.ponytail = ponytail-agy;
        opencode.settings.plugins = [ "${ponytail-claude}" ]; # the repo holds every agent's adapter
      };
    };
}
