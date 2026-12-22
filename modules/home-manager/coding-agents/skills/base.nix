# Declarative agent skills, shared by Claude Code and agy (../base.nix).
#
# Each skill pins a GitHub source; the fetched store path is handed to the native
# home-manager option programs.claude-code.skills, which symlinks it into ~/.claude/skills/<name>.
#
# To add a skill:
#   1. nix run nixpkgs#nix-prefetch-github -- <owner> <repo>
#   2. Add an entry below with the returned rev + hash and the subdir holding SKILL.md.
#   3. Rebuild.
_: {
  flake.modules.homeManager.coding-agents =
    { lib, pkgs, ... }:
    let
      # mattpocock/skills is pinned once;
      mattpocockSkills = {
        owner = "mattpocock";
        repo = "skills";
        rev = "6634aff3416b6cd9cc6ac825ab68349096ff35eb";
        hash = "sha256-4hKYMz0//J5qbnQK8kNRJ5Vf/4oVByDMbnRZwazRuGM=";
      };

      mattpocock =
        category: names:
        lib.genAttrs names (name: mattpocockSkills // { subdir = "skills/${category}/${name}"; });

      # name -> GitHub source pin + subdir containing SKILL.md
      skills =
        # Left out, superpowers owns these phases: diagnosing-bugs, implement, implement-spec, tdd,
        # to-spec, to-tickets.
        mattpocock "engineering" [
          "ask-matt"
          "code-review"
          "codebase-design"
          "domain-modeling"
          "grill-with-docs"
          "improve-codebase-architecture"
          "pr"
          "prototype"
          "research"
          "retro"
          "setup-matt-pocock-skills"
          "triage"
          "wayfinder"
          "wizard"
        ]
        // mattpocock "productivity" [
          "grill-me"
          "grilling"
          "handoff"
          "teach"
          "to-questionnaire"
          "wait-what"
          "writing-for-agents"
        ]
        // {
          # companion skills to the MCP servers in ../mcp
          obsidian = {
            owner = "bitbonsai";
            repo = "mcpvault";
            rev = "8ee4ac57b60bf92126ea53ff0cc1d41b06c480df"; # v0.19.1
            hash = "sha256-OzVY70qY1ouOUOm6ZTv7/UeEvuZOyoG1kJzUbSBMWMI=";
            subdir = "skills/obsidian";
          };
        };

      # name -> store path of the skill's directory (containing SKILL.md). Identical
      # pins share one fetchFromGitHub derivation, so a repo is fetched only once.
      skillPaths = lib.mapAttrs (
        _: s:
        "${
          pkgs.fetchFromGitHub {
            inherit (s)
              owner
              repo
              rev
              hash
              ;
          }
        }/${s.subdir}"
      ) skills;
    in
    {
      programs.claude-code.skills = skillPaths // {
        mnemosyne = ./mnemosyne;
        reflect = ./reflect;
      };
    };
}
