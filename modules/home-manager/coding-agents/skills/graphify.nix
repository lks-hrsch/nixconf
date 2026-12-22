_: {
  flake.modules.homeManager.coding-agents =
    { pkgs, ... }:
    let
      # graphify ships one SKILL.md per agent plus per-agent references/, so postFetch keeps the Claude and
      # opencode pairs in the layout `graphify install` writes (minus its .graphify_version stamp). Bump the
      # version with its hash: it also pins the CLI, which ../hooks/graphify.nix runs.
      graphifyVersion = "0.9.132";
      graphify = pkgs.fetchFromGitHub {
        name = "graphify-skills-${graphifyVersion}";
        owner = "Graphify-Labs";
        repo = "graphify";
        rev = "v${graphifyVersion}";
        hash = "sha256-nCoJUP7Zbl/A9zUBWTm7CSDaqgnwRAMqEgC82lyOnWI=";
        postFetch = ''
          tmp=$(mktemp -d)
          mkdir $tmp/claude $tmp/opencode
          mv $out/graphify/skills/claude/references $tmp/claude/references
          mv $out/graphify/skill.md $tmp/claude/SKILL.md
          mv $out/graphify/skills/opencode/references $tmp/opencode/references
          mv $out/graphify/skill-opencode.md $tmp/opencode/SKILL.md
          rm -rf $out
          mv $tmp $out
        '';
      };
      readVerbs = [
        "query"
        "explain"
        "path"
      ];
    in
    {
      programs = {
        claude-code = {
          skills.graphify = "${graphify}/claude";
          # What the hooks' nudges suggest; these only read the graph.
          settings.permissions.allow = map (verb: "Bash(graphify ${verb} *)") readVerbs;
        };
        antigravity-cli.permissions.allow = map (verb: "command(graphify ${verb})") readVerbs;
        opencode = {
          skills.graphify = "${graphify}/opencode";
          settings.permissions = map (verb: {
            action = "shell";
            resource = "graphify ${verb} *";
            effect = "allow";
          }) readVerbs;
        };

        # CLI the skill drives: PyPI package `graphifyy`, command `graphify`, installed to ~/.local/bin.
        uv.tool.packages = [ "graphifyy==${graphifyVersion}" ];
      };
    };
}
