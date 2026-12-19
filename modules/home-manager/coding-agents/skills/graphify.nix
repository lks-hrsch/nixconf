_: {
  flake.modules.homeManager.coding-agents =
    { pkgs, ... }:
    let
      # graphify ships one SKILL.md per agent plus per-agent references/, so postFetch keeps the Claude
      # pair in the layout `graphify install` writes (minus its .graphify_version stamp). Bump the
      # version with its hash: it also pins the CLI, which ../hooks/graphify.nix runs.
      graphifyVersion = "0.9.130";
      graphify = pkgs.fetchFromGitHub {
        name = "graphify-skills-${graphifyVersion}";
        owner = "Graphify-Labs";
        repo = "graphify";
        rev = "v${graphifyVersion}";
        hash = "sha256-rxs/alTYou4xeUO/rR4MPqgG31MTP+Y2Vn5zcoChsgM=";
        postFetch = ''
          tmp=$(mktemp -d)
          mv $out/graphify/skills/claude/references $tmp/references
          mv $out/graphify/skill.md $tmp/SKILL.md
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
          skills.graphify = "${graphify}";
          # What the hooks' nudges suggest; these only read the graph.
          settings.permissions.allow = map (verb: "Bash(graphify ${verb} *)") readVerbs;
        };
        antigravity-cli.permissions.allow = map (verb: "command(graphify ${verb})") readVerbs;

        # CLI the skill drives: PyPI package `graphifyy`, command `graphify`, installed to ~/.local/bin.
        uv.tool.packages = [ "graphifyy==${graphifyVersion}" ];
      };
    };
}
