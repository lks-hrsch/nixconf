_: {
  flake.modules.homeManager.coding-agents =
    {
      pkgs,
      config,
      lib,
      ...
    }:
    let
      # anthropics/claude-plugins-official, pinned to latest main as of 2026-12-18
      official = pkgs.fetchFromGitHub {
        owner = "anthropics";
        repo = "claude-plugins-official";
        rev = "03ee161f621d745fa84a4b88e935cebdbf446fd3";
        hash = "sha256-IYhim1zZ51UyX1V6xh3IO+0Sb1Tnh3kYG3VgPkxyTWY=";
      };

      # 1Password stays Claude-only: its skill reads .env values, and agy has no Read(**/.env) deny rule.
      # Needs Settings > Developer > "Integrate with MCP clients" in the 1Password desktop app.
      onepassword = pkgs.fetchFromGitHub {
        owner = "1Password";
        repo = "1password-claude-plugin";
        rev = "006cacaf0b96995fb96a0c1266aa28b259add85f"; # 0.2.2
        hash = "sha256-XyC9IhrTgV2mwBDt1iqijpCqIeSdySQs7/wtaMWi+Uo=";
      };
      # yuting0624/antigravity-for-claude-code: delegates work to `agy` (../agy), v0.32.3
      antigravity = pkgs.fetchFromGitHub {
        owner = "yuting0624";
        repo = "antigravity-for-claude-code";
        rev = "8c3f87845dc251bdf637d2724f031505796e8b07";
        hash = "sha256-Wv1Y7J0lq3Q3BEET7LpHzZbbDlTLzjMVx6aErOtz65Y=";
      };
    in
    {
      # Decrypted at activation, read at runtime by the alias below — keeps secrets out of the Nix store.
      sops.secrets = {
        "claude-code/provider/collana/base-url" = { };
        "claude-code/provider/collana/auth-token" = { };
      };

      home = {
        packages =
          with pkgs;
          [
            nodejs_24
            # for the security-guidance and claude-security plugin hooks
            (unstable.python3.withPackages (ps: [ ps.claude-agent-sdk ]))
          ]
          # The 1password plugin runs `1password-mcp` from PATH; nixpkgs ships it only under share/.
          ++ lib.optional pkgs.stdenv.hostPlatform.isLinux (
            pkgs.runCommand "1password-mcp" { } ''
              mkdir -p $out/bin
              ln -s ${pkgs.unstable._1password-gui}/share/1password/1password-mcp $out/bin/1password-mcp
            ''
          );

        file = {
          ".claude/statusline-command.sh" = {
            text = builtins.readFile ./statusline.sh;
            executable = true;
          };
        }
        # HM wraps each plugin in a directory of top-level symlinks; Claude Code then skips any
        # manifest-declared hook/skill path whose realpath leaves that wrapper ("Path escapes plugin
        # directory"). Every plugin here ships its own plugin.json, so link the source itself.
        // lib.mapAttrs' (
          name: src:
          lib.nameValuePair "${config.programs.claude-code.configDir}/skills/${name}" {
            source = lib.mkForce src;
          }
        ) config.programs.claude-code.plugins;

        # Mirrors settings.env below: opencode's claude-agent provider runs `claude` without user settings.
        sessionVariables = {
          CLAUDE_CODE_CERT_STORE = "bundled";
          DISABLE_AUTOUPDATER = "1";
        };
      };

      programs = {
        claude-code = {
          enable = true;
          # wrapper prefixes LD_LIBRARY_PATH with alsa-lib, inherited by every shell it spawns;
          # stable alsa-lib keeps stable binaries (ffmpeg) off unstable's newer glibc
          package = pkgs.unstable.claude-code.override { inherit (pkgs) alsa-lib; };
          # Cross-agent plugins live in ../plugins/; 1Password stays Claude-only (see above).
          marketplaces = {
            "1password" = onepassword;
            antigravity-for-claude-code = antigravity;
          };

          plugins = {
            claude-md-management = "${official}/plugins/claude-md-management";
            claude-security = "${official}/plugins/claude-security";
            code-modernization = "${official}/plugins/code-modernization";
            code-simplifier = "${official}/plugins/code-simplifier";
            hookify = "${official}/plugins/hookify";
            security-guidance = "${official}/plugins/security-guidance";
            "1password" = onepassword;
            inherit antigravity;
          };

          lspServers = {
            typescript = {
              command = lib.getExe pkgs.unstable.typescript-language-server;
              args = [ "--stdio" ];
              # Prefers the project's typescript; TypeScript 7 ships no tsserver, so fall back to 5.
              initializationOptions.tsserver.fallbackPath = "${pkgs.unstable.typescript_5}/lib/node_modules/typescript/lib/tsserver.js";
              extensionToLanguage = {
                ".ts" = "typescript";
                ".tsx" = "typescriptreact";
                ".mts" = "typescript";
                ".cts" = "typescript";
                ".js" = "javascript";
                ".jsx" = "javascriptreact";
                ".mjs" = "javascript";
                ".cjs" = "javascript";
              };
            };
            pyright = {
              command = lib.getExe' pkgs.unstable.pyright "pyright-langserver";
              args = [ "--stdio" ];
              extensionToLanguage = {
                ".py" = "python";
                ".pyi" = "python";
              };
            };
            # Uses the cargo/rustc on PATH (devshell or rustup) for the sysroot.
            rust-analyzer = {
              command = lib.getExe pkgs.unstable.rust-analyzer;
              extensionToLanguage.".rs" = "rust";
            };
            # Same server as VS Code (vscode.nix).
            nil = {
              command = lib.getExe pkgs.unstable.nil;
              extensionToLanguage.".nix" = "nix";
            };
          }
          // lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
            # Xcode's sourcekit-lsp, matching the selected toolchain.
            sourcekit-lsp = {
              command = "/usr/bin/xcrun";
              args = [ "sourcekit-lsp" ];
              extensionToLanguage.".swift" = "swift";
            };
          };

          settings = {
            outputStyle = "Concise";
            skillListingBudgetFraction = 0.05;
            model = "opus";
            # Top-level effortLevel only applies to legacy/custom models (gateway aliases);
            effortLevel = "xhigh";
            modelSettings = {
              "claude-opus-5-6".effortLevel = "xhigh"; # 5.6 starts at medium, 5.5 levels don't carry over
              "claude-opus-5-5".effortLevel = "high";
              "claude-opus-5".effortLevel = "xhigh"; # fallback target of Opus 5.5
              "claude-sonnet-5-6".effortLevel = "xhigh";
              "claude-sonnet-5-5".effortLevel = "xhigh";
              "claude-haiku-5-5".effortLevel = "xhigh";
              "claude-fable-5-1".effortLevel = "high";
              "claude-fable-5-2".effortLevel = "high";
            };

            spinnerTipsEnabled = false;
            teammateMode = "auto";
            preferredNotifChannel = "terminal_bell";
            inputNeededNotifEnabled = true;
            agentPushNotifEnabled = true;
            cleanupPeriodDays = 30;

            autoCompactWindow = 400000; # Compact at 400K (upstream default for 1M models since 2.1.334) instead of near the 1M window: long contexts degrade quality and re-read a huge prefix each turn.
            attribution.sessionUrl = false;

            # claude.ai account skills, plugins and connectors stay out of Claude Code.
            syncClaudeAiSkills = false;
            syncClaudeAiPlugins = false;
            disableClaudeAiConnectors = true;

            # Claude Code's macOS system-store lookup fails on this machine (no TLS interception;
            # Apple curl + bundled store verify fine). Remove once the bug is fixed.
            env = {
              CLAUDE_CODE_CERT_STORE = "bundled";
              CLAUDE_CODE_SUBAGENT_MODEL = "sonnet"; # Subagents without an explicit model; a per-call model still wins.
              CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS = "1"; # Named subagents now launch as teammates.
              DISABLE_AUTOUPDATER = "1";
              CLAUDE_PLUGIN_OPTION_DEFAULT_TIER = "pro"; # antigravity plugin: agy-delegate uses Neon High, not agy's own setting
              # The plugin still has the old "Gemini 4 …" labels, which agy rejects. Remove once it follows the rename.
              CLAUDE_PLUGIN_OPTION_TIER_PRO = "Gemini Neon (High)";
              CLAUDE_PLUGIN_OPTION_TIER_FLASH = "Gemini Hydrogen (High)";
              CLAUDE_PLUGIN_OPTION_TIER_FLASH_LO = "Gemini Hydrogen (Low)";
            };

            permissions = {
              allow = [
                # file metadata (no content)
                "Bash(ls:*)"
                "Bash(stat:*)"
                "Bash(file:*)"
                "Bash(wc:*)"
                "Bash(du:*)"
                "Bash(df:*)"
                # navigation / output
                "Bash(pwd)"
                "Bash(which:*)"
                "Bash(basename:*)"
                "Bash(dirname:*)"
                "Bash(date:*)"
                "Bash(echo:*)"
                "Bash(printf:*)"
                # text transforms (stdin/pipeline, not file reading)
                "Bash(cut:*)"
                "Bash(tr:*)"
                # system info
                "Bash(ps:*)"
                "Bash(uname:*)"
                # git read-only (structure/history, no file content)
                "Bash(git log:*)"
                "Bash(git status:*)"
                "Bash(git branch)"
                "Bash(git branch -a)"
                "Bash(git branch --list *)"
                "Bash(git remote -v)"
                "Bash(git remote get-url *)"
                "Bash(git diff *)"
                "Bash(git show *)"
                "Bash(git blame *)"
                "Bash(git ls-files:*)"
                "Bash(git stash list:*)"
                "Bash(git rev-parse:*)"
                # nix read-only
                "Bash(nix flake show:*)"
                "Bash(nix path-info:*)"
                "Bash(nix eval *)"
                "Bash(nix flake check *)"
                "Bash(nix flake metadata *)"
                "Bash(nix search *)"
                "Bash(nix log *)"
                # search / json
                "Bash(rg *)"
                "Bash(jq *)"
                # web
                "WebSearch"
                "WebFetch(domain:github.com)"
                "WebFetch(domain:raw.githubusercontent.com)"
                "WebFetch(domain:nix.dev)"
                "WebFetch(domain:mynixos.com)"
                "WebFetch(domain:wiki.nixos.org)"
                # mcp (servers from ../mcp bring their own rules)
                "ListMcpResourcesTool"
                "ReadMcpResourceTool"
                "mcp__ide__getDiagnostics"
                # 1password: reads only; authenticate prompts in the app, writes/mounts stay on ask
                "mcp__plugin_1password_1password__list_environments"
                "mcp__plugin_1password_1password__list_secrets"
                "mcp__plugin_1password_1password__list_local_env_files"
                # grafana (user-scope ~/.claude.json): read-only only while it runs with --disable-write
                "mcp__grafana__*"
                # artifacts: reads only
                "mcp__claude-artifacts__guide"
                "mcp__claude-artifacts__read_*"
                "mcp__claude-artifacts__list_*"
                "mcp__claude-artifacts__get_artifact"
                "mcp__claude-artifacts__describe_*"
                "mcp__claude-artifacts__db_get"
                "mcp__claude-artifacts__db_list"
                "mcp__claude-artifacts__db_profiles"
                "mcp__claude-artifacts__db_rules_get"
                "mcp__claude-artifacts__db_usage"
                "mcp__claude-artifacts__db_whoami"
              ];
              # Prompts even in auto mode.
              ask = [ "Bash(git push *)" ];
              # Text-match guardrails against mistakes, not a security boundary (/bin/rm, bash -c bypass Bash rules).
              # Use Edit(...) for path rules: Write(...) path rules are ignored.
              deny = [
                # credentials (a Read deny also blocks Edit and cat/head/sed on the path)
                "Read(~/.ssh/**)"
                "Read(~/.gnupg/**)"
                "Read(~/.config/sops/**)"
                # decrypted sops-nix secrets (// = absolute path): home-manager links, macOS temp dir, NixOS /run
                "Read(~/.config/sops-nix/**)"
                "Read(//private/var/folders/**/secrets.d/**)"
                "Read(//var/folders/**/secrets.d/**)"
                "Read(//run/secrets/**)"
                "Read(//run/secrets.d/**)"
                "Read(//run/secrets-for-users/**)"
                "Read(~/.config/op/**)"
                "Read(~/.config/gh/**)"
                "Read(~/.aws/**)"
                "Read(~/.kube/**)"
                "Read(~/.netrc)"
                "Read(~/.git-credentials)"
                "Read(**/.env)"
                "Read(**/.env.*)"
                "Read(**/*.pem)"
                "Read(**/*.key)"
                "Read(**/.git/git-crypt/**)"
                # never deploy (see repo CLAUDE.md)
                "Bash(nixos-rebuild switch*)"
                "Bash(nixos-rebuild boot*)"
                "Bash(nixos-rebuild test*)"
                "Bash(darwin-rebuild switch*)"
                "Bash(darwin-rebuild activate*)"
                "Bash(./rebuild-*)"
                "Bash(nix run *rebuild*)"
                "Bash(sudo *)"
                # secret decryption
                "Bash(sops -d*)"
                "Bash(sops --decrypt*)"
                "Bash(sops decrypt*)"
                "Bash(git-crypt unlock*)"
                "Bash(git-crypt export-key*)"
                "Bash(op *)"
                "Bash(gpg --export-secret*)"
                "Bash(age -d*)"
                "Bash(security find-*-password*)"
                # destructive git / pipe-to-shell
                "Bash(git push --force*)"
                "Bash(git push -f*)"
                "Bash(git reset --hard*)"
                "Bash(git clean -f*)"
                "Bash(git filter-branch*)"
                "Bash(curl * | sh*)"
                "Bash(curl * | bash*)"
              ];
              defaultMode = "auto";
            };
            statusLine = {
              type = "command";
              command = "zsh ~/.claude/statusline-command.sh";
            };
            promptSuggestionEnabled = false;
            autoMemoryEnabled = true;
            autoDreamEnabled = true;
            remoteControlAtStartup = false; # Off so split-pane teammates stay local; start the lead with `claude --rc`.
            feedbackSurveyRate = 0;
            tui = "fullscreen";
          };
        };

        zsh.shellAliases =
          let
            secretPath = name: config.sops.secrets."claude-code/provider/${name}".path;
          in
          {
            claude = "claude --rc";
            claude-collana-private = "DISABLE_INTERLEAVED_THINKING=1 CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 ANTHROPIC_BASE_URL=\"$(cat ${secretPath "collana/base-url"})\" ANTHROPIC_AUTH_TOKEN=\"$(cat ${secretPath "collana/auth-token"})\" ANTHROPIC_MODEL=coding ANTHROPIC_DEFAULT_HAIKU_MODEL=coding ANTHROPIC_DEFAULT_SONNET_MODEL=coding ANTHROPIC_DEFAULT_OPUS_MODEL=general claude --teammate-mode in-process";
          };
      };
    };
}
