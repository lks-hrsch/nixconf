_: {
  # Antigravity CLI (`agy`), the Gemini-subscription counterpart of claude-code.nix.
  # Sign in once per machine with `agy login` (OS keyring, not declarable).
  flake.modules.homeManager.antigravity-cli =
    { pkgs, config, ... }:
    let
      home = config.home.homeDirectory;
    in
    {
      programs.antigravity-cli = {
        enable = true;
        package = pkgs.unstable.antigravity-cli;
        enableMcpIntegration = true;
        # agy writes settings.json itself (onboarding, /model, trust prompts); a read-only store
        # symlink fails with "failed to save settings". Declared values still win at activation.
        mutableSettings = true;
        # Same skills as Claude Code (skills/skills.nix).
        inherit (config.programs.claude-code) skills;

        settings = {
          # The /model label, not the id (gemini-4-neon-high).
          model = "Gemini 4 Neon (High)";
          # Lists replace saved ones on activation, so folders trusted in agy are reset: list them here.
          trustedWorkspaces = [ "${home}/Documents/repos.nosync/github.com.nosync/lkshrsch" ];
          agentMode = "auto";
          showTips = false;
          showFeedbackSurvey = false;
          notifications = true;
        };

        # Rules are action(target). command(x) matches leading whole words, per subcommand of a
        # pipe or &&, and misses /full/paths and `bash -c`, hence the regex: denies. deny > ask > allow.
        permissions = {
          allow = [
            "command(ls)"
            "command(stat)"
            "command(wc)"
            "command(pwd)"
            "command(which)"
            "command(git log)"
            "command(git status)"
            "command(git diff)"
            "command(git show)"
            "command(git blame)"
            "command(git ls-files)"
            "command(git rev-parse)"
            "command(nix eval)"
            "command(nix flake check)"
            "command(nix flake show)"
            "command(nix flake metadata)"
            "command(nix path-info)"
            "command(nix search)"
            "command(nix log)"
            "command(rg)"
            "command(jq)"
            "read_url(github.com)"
            "read_url(raw.githubusercontent.com)"
            "read_url(nix.dev)"
            "read_url(mynixos.com)"
            "read_url(wiki.nixos.org)"
            "mcp(nixos/*)"
            "mcp(context7/*)"
            "mcp(grep-app/*)"
            # obsidian: read tools only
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
          ask = [
            "command(git push)"
            "command(regex:(.*/)?(ba|z)?sh -c.*)"
          ];
          # Mirrors claude-code.nix's deny list. agy reads AGENTS.md, not CLAUDE.md (nixconf links one
          # to the other). Claude's **/.env, *.pem and *.key globs have no known equivalent.
          deny = [
            "read_file(${home}/.ssh)"
            "read_file(${home}/.gnupg)"
            "read_file(${home}/.config/sops)"
            "read_file(${home}/.config/sops-nix)"
            "read_file(/run/secrets)"
            "read_file(/run/secrets.d)"
            "read_file(/run/secrets-for-users)"
            "read_file(${home}/.config/op)"
            "read_file(${home}/.config/gh)"
            "read_file(${home}/.aws)"
            "read_file(${home}/.kube)"
            "read_file(${home}/.netrc)"
            "read_file(${home}/.git-credentials)"
            # never deploy (see repo CLAUDE.md)
            "command(regex:(.*/)?(sudo|nixos-rebuild|darwin-rebuild).*)" # a regex ending in an optional group never matches
            "command(regex:(.*/)?rebuild-.*)"
            "command(regex:nix run .*rebuild.*)"
            # secret decryption
            "command(sops -d)"
            "command(sops --decrypt)"
            "command(sops decrypt)"
            "command(git-crypt unlock)"
            "command(git-crypt export-key)"
            "command(op)"
            "command(gpg --export-secret)"
            "command(age -d)"
            "command(regex:security find-.*-password.*)"
            # destructive git
            "command(git push --force)"
            "command(git push -f)"
            "command(git reset --hard)"
            "command(git clean -f)"
            "command(git filter-branch)"
          ];
        };
      };
    };
}
