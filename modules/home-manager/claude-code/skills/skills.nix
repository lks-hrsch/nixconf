# Declarative agent skills for Claude Code.
#
# Each skill pins a GitHub source; the fetched store path is handed to the native
# home-manager option programs.claude-code.skills, which symlinks it into ~/.claude/skills/<name>.
#
# To add a skill:
#   1. nix run nixpkgs#nix-prefetch-github -- <owner> <repo>
#   2. Add an entry below with the returned rev + hash and the subdir holding SKILL.md.
#   3. Rebuild.
_: {
  flake.modules.homeManager.skills =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      # mattpocock/skills is pinned once;
      mattpocockSkills = {
        owner = "mattpocock";
        repo = "skills";
        rev = "255351f0a1d3a3a1b6fcf87200c1110f5e8c5777";
        hash = "sha256-zSTPPKKHqIUP6wuTnUIVAudiBkyABNVHiwRk3flawY8=";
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
          # companion skills to the MCP servers in mcp.nix
          context7-mcp = {
            owner = "upstash";
            repo = "context7";
            rev = "2c1e8641a99d344a2a016e9aaf4c5c1f4c5c6744"; # ctx7@0.13.0
            hash = "sha256-JSlo9oqnbvG6lQUREY5PjuVYoDCB4cetld7llZ48m3c=";
            subdir = "skills/context7-mcp";
          };
          obsidian = {
            owner = "bitbonsai";
            repo = "mcpvault";
            rev = "5d4e68550e9fe27fc24b9e16d96b8ff5b39355d7"; # v0.18.4
            hash = "sha256-T+HlU151bA5Gf48v08qq6xsXJoSececlGPkywO/FluA=";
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

      # graphify ships one SKILL.md per agent plus per-agent references/, so postFetch keeps the Claude
      # pair in the layout `graphify install` writes (minus its .graphify_version stamp). Bump the
      # version with its hash: it also pins the CLI and the hooks below.
      graphifyVersion = "0.9.123";
      graphify = pkgs.fetchFromGitHub {
        name = "graphify-skills-${graphifyVersion}";
        owner = "Graphify-Labs";
        repo = "graphify";
        rev = "v${graphifyVersion}";
        hash = "sha256-X8wILY9XXA4an022Kc2QE1TOnMLatXVd8cHV7aIwylk=";
        postFetch = ''
          tmp=$(mktemp -d)
          mv $out/graphify/skills/claude/references $tmp/references
          mv $out/graphify/skill.md $tmp/SKILL.md
          rm -rf $out
          mv $tmp $out
        '';
      };
      # The uv tool below installs the CLI here; hooks need an absolute path, as `graphify install` writes.
      graphifyBin = "${config.home.homeDirectory}/.local/bin/graphify";
      graphifyHook = matcher: verb: {
        inherit matcher;
        hooks = [
          {
            type = "command";
            command = "${graphifyBin} hook-guard ${verb}";
            timeout = 10;
          }
        ];
      };
    in
    {
      programs = {
        claude-code.skills = skillPaths // {
          graphify = "${graphify}";
          reflect = ./reflect;
        };

        # The hooks of graphify's Claude plugin (hooks/hooks.json), on the uv-installed CLI instead of
        # uvx. They nudge toward `graphify query` when the repo has a graph-out/graph.json, never block
        # (GRAPHIFY_HOOK_STRICT unset), and fail open; compact resets the per-session nudge budget.
        claude-code.settings.hooks = {
          PreToolUse = [
            (graphifyHook "Bash|Grep" "search")
            (graphifyHook "Read|Glob" "read")
          ];
          SessionStart = [ (graphifyHook "compact" "compact") ];
        };

        # graphify CLI the skill drives: PyPI package `graphifyy`, command `graphify`.
        # programs.uv.tool comes from overlays/uv-module.nix, imported by claude-code.nix.
        uv.tool.packages = [ "graphifyy==${graphifyVersion}" ];
      };
    };
}
