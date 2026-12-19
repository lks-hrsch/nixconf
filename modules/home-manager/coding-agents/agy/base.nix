_: {
  # Antigravity CLI (`agy`), the Gemini-subscription counterpart of ../claude-code.
  # Sign in once per machine with `agy login` (OS keyring, not declarable).
  flake.modules.homeManager.coding-agents =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      home = config.home.homeDirectory;
    in
    {
      options.programs.antigravity-cli = {
        hooks = lib.mkOption {
          inherit (pkgs.formats.json { }) type;
          default = { };
          description = "Named agy hooks, one per file in ../hooks.";
        };

        plugins = lib.mkOption {
          type = lib.types.attrsOf (lib.types.either lib.types.package lib.types.path);
          default = { };
          description = ''
            Native Antigravity plugins, linked into ~/.gemini/config/plugins/<name>.
            Each directory must ship plugin.json (or .antigravity-plugin/plugin.json) and may
            contain skills/, rules/AGENTS.md, mcp_config.json, and root hooks.json.
          '';
        };
      };

      config.home.file = {
        # agy reads hooks from here only, not from its settings.json.
        ".gemini/config/hooks.json".text = builtins.toJSON config.programs.antigravity-cli.hooks;
        ".gemini/antigravity-cli/statusline.sh" = {
          source = ./statusline.sh;
          executable = true;
        };
      }
      # recursive = true mirrors home-manager's antigravity-cli.skills layout so every plugin
      # directory and subdir is a real directory (not a directory symlink) for agy's scanner.
      // lib.mapAttrs' (
        name: source:
        lib.nameValuePair ".gemini/config/plugins/${name}" {
          inherit source;
          recursive = true;
        }
      ) config.programs.antigravity-cli.plugins;

      config.programs.antigravity-cli = {
        enable = true;
        package = pkgs.unstable.antigravity-cli;
        # agy writes settings.json itself (onboarding, /model, trust prompts); a read-only store
        # symlink fails with "failed to save settings". Declared values still win at activation.
        mutableSettings = true;

        settings = {
          # The /model label, not the id (gemini-4-neon-high).
          model = "Gemini 4 Neon (High)";
          # Lists replace saved ones on activation, so folders trusted in agy are reset: list them here.
          trustedWorkspaces = [
            "${home}/Documents/repos.nosync/github.com.nosync/lkshrsch"
            "${home}/repos.nosync"
            "/etc/nixos"
          ];
          agentMode = "auto";
          showTips = false;
          showFeedbackSurvey = false;
          notifications = true;
          statusLine = {
            type = "command";
            command = "zsh ~/.gemini/antigravity-cli/statusline.sh";
          };
        };

        # Rules are action(target). command(x) matches leading whole words, per subcommand of a
        # pipe or &&, and misses /full/paths and `bash -c`, hence the regex: denies. A regex: is also
        # matched word by word, so none can span a pipe. deny > ask > allow.
        permissions = {
          # MCP servers bring their own rules (../mcp).
          allow = [
            # agy's sandbox mounts only FHS paths and what read_file rules allow. Without these it can't
            # start (agy itself is in the store), find bash, or run nix.
            "read_file(/nix/store)"
            "read_file(/run/current-system)"
            "read_file(/nix/var/nix)"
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
          ];
          ask = [
            "command(git push)"
            "command(regex:(.*/)?(ba|z)?sh)" # any shell call, so also `curl ... | sh`
          ];
          # Mirrors ../claude-code's deny list. agy reads AGENTS.md, not CLAUDE.md (nixconf links one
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
