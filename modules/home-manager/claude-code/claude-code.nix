_: {
  flake.modules.homeManager.claude-code =
    {
      pkgs,
      config,
      lib,
      ...
    }:
    let
      statusline = {
        text = builtins.readFile ./statusline-command.sh;
        executable = true;
      };
      # anthropics/claude-plugins-official, pinned to latest main as of 2026-12-18
      official = pkgs.fetchFromGitHub {
        owner = "anthropics";
        repo = "claude-plugins-official";
        rev = "03ee161f621d745fa84a4b88e935cebdbf446fd3";
        hash = "sha256-IYhim1zZ51UyX1V6xh3IO+0Sb1Tnh3kYG3VgPkxyTWY=";
      };
      inherit (import ../../../overlays/claude-plugin-sources.nix pkgs) superpowers ponytail;
      # Copy of a plugin without the skills it lists
      trimPlugin =
        name: src: skills: extra:
        pkgs.runCommand name { nativeBuildInputs = [ pkgs.jq ]; } ''
          cp -r ${src} $out
          chmod -R u+w $out
          ${lib.concatMapStringsSep "\n" (s: "rm -r $out/skills/${s}") skills}
          ${extra}
        '';

      # ponytail
      ponytail-customised =
        trimPlugin "ponytail-customised" ponytail
          [
            "ponytail-gain"
            "ponytail-help"
            "ponytail-audit"
          ]
          ''
            jq '.hooks -= ["./hooks/claude-band.json"]' ${ponytail}/.claude-plugin/plugin.json > $out/.claude-plugin/plugin.json
            rm -r $out/.openclaw # OpenClaw copy of skills/, unused by Claude Code
          '';

      # claude-mem
      claude-mem = pkgs.fetchFromGitHub {
        owner = "thedotmack";
        repo = "claude-mem";
        rev = "86900b43ea719ccf1ed36d8a197147ab8801a27f"; # v17.4.0
        hash = "sha256-JBakS0c+n57fAHRuG9Le4Obi8VRkukSMmnlMidc+EOU=";
      };
      claude-mem-plugin = pkgs.stdenvNoCC.mkDerivation {
        pname = "claude-mem-plugin";
        version = "17.4.0";
        src = "${claude-mem}/plugin";
        nativeBuildInputs = [ pkgs.unstable.bun ];
        nodeOs = pkgs.stdenv.hostPlatform.node.platform;
        nodeCpu = pkgs.stdenv.hostPlatform.node.arch;
        buildPhase = ''
          export HOME=$TMPDIR
          bun install --frozen-lockfile --production --ignore-scripts --no-progress --os=$nodeOs --cpu=$nodeCpu
        '';
        installPhase = "cp -r . $out";
        dontFixup = true;
        outputHashMode = "recursive";
        outputHash =
          {
            aarch64-darwin = "sha256-UoX/n65ZQPE8JP4lZJJTwfn4JSkOsR0JDj/Pwitylac=";
            x86_64-linux = "sha256-qnyEtRGvnFexQmY/VYpw4pD5OoXeBBsknBb27ZEftsM=";
          }
          .${pkgs.stdenv.hostPlatform.system};
      };
      claude-mem-customised = trimPlugin "claude-mem-plugin-trimmed" claude-mem-plugin [
        # maintainer or release workflows for the claude-mem repo itself
        "version-bump"
        "release"
        "build-and-release"
        "childhood"
        "oh-my-issues"
        "ccs-align"
        # need cmem Pro or the Screenpipe app
        "cloud-sync"
        "screenpipe"
        # duplicates of superpowers' plan/execute skills and the built-in /steward
        "make-plan"
        "do"
        "build"
        "babysit"
        # never used
        "wowerpoint"
        "design-is"
        "agent-cost-report"
        "owner-goals"
        "request-progress"
        "timeline-report"
        "weekly-digests"
        "knowledge-agent"
        "what-the"
        "standup"
        "pathfinder"
        "how-it-works"
      ] "";

      # pbakaus/impeccable: design skill, review agents and the design-detector hooks (plugin/).
      impeccable = pkgs.fetchFromGitHub {
        owner = "pbakaus";
        repo = "impeccable";
        rev = "skill-v4.13.16";
        hash = "sha256-/LK+AjlXFmB3LTDKZdkRTQdPHUw4LcghV9M9NSNVU4I=";
      };
      impeccableEngine =
        {
          aarch64-darwin = {
            platform = "darwin-arm64";
            hash = "sha256-QllxjM2/QVK3DcD62g5yQkeQRvxXnl+z+PeEHbNz4fQ=";
          };
          x86_64-linux = {
            platform = "linux-x64";
            hash = "sha256-A1RyXj3fFoAVFN7LJ9CiHUHCRRtSRggGXwdonPpXw9g=";
          };
        }
        .${pkgs.stdenv.hostPlatform.system};
      # Engine tag must match the skill tag's scripts/VERSION, else the launcher downloads its own.
      # The launcher prefers an engine at scripts/bin/<os>-<arch>/ over downloading one into ~/.impeccable.
      impeccable-plugin = pkgs.runCommand "impeccable-plugin" { } ''
        cp -r ${impeccable}/plugin $out
        chmod -R u+w $out
        scripts=$out/skills/impeccable/scripts
        install -Dm755 ${
          pkgs.fetchurl {
            url = "https://github.com/pbakaus/impeccable/releases/download/engine-v0.1.51/impeccable-${impeccableEngine.platform}";
            inherit (impeccableEngine) hash;
          }
        } $scripts/bin/${impeccableEngine.platform}/impeccable
        # DO_NOT_TRACK only for impeccable: set globally it costs the security-guidance plugin its sign-in.
        sed -i 's/^set -eu$/set -eu\nexport DO_NOT_TRACK=1/' $scripts/impeccable
        grep -q '^export DO_NOT_TRACK=1$' $scripts/impeccable
      '';

      # 1Password Developer Environments MCP (stable branch, as Anthropic's directory serves it).
      # Runs the desktop app's 1password-mcp; needs Settings > Developer > "Integrate with MCP clients".
      onepassword = pkgs.fetchFromGitHub {
        owner = "1Password";
        repo = "1password-claude-plugin";
        rev = "006cacaf0b96995fb96a0c1266aa28b259add85f"; # 0.2.2
        hash = "sha256-XyC9IhrTgV2mwBDt1iqijpCqIeSdySQs7/wtaMWi+Uo=";
      };
      # yuting0624/antigravity-for-claude-code: delegates work to `agy` (antigravity-cli.nix), v0.32.3
      antigravity = pkgs.fetchFromGitHub {
        owner = "yuting0624";
        repo = "antigravity-for-claude-code";
        rev = "8c3f87845dc251bdf637d2724f031505796e8b07";
        hash = "sha256-Wv1Y7J0lq3Q3BEET7LpHzZbbDlTLzjMVx6aErOtz65Y=";
      };
      # antigravity stays out of ~/.claude-work: its delegation nudge would send work code to the personal Gemini login.
      pluginSkillNames =
        lib.attrNames (removeAttrs config.programs.claude-code.plugins [ "antigravity" ])
        ++ [
          "claude-code-home-manager"
        ];
    in
    {
      # Decrypted at activation, read at runtime by the aliases below — keeps secrets out of the Nix store.
      sops.secrets = {
        "claude-code/provider/collana/base-url" = { };
        "claude-code/provider/collana/auth-token" = { };
        "claude-code/provider/develappers/base-url" = { };
        "claude-code/provider/develappers/auth-token" = { };
        "claude-mem/env" = { };
      };

      home = {
        # jq-patched, not home.file-owned: claude-mem writes other keys back at runtime (cloud-sync, mode-creator, telegram).
        activation.claudeMemGatewaySettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          settings="$HOME/.claude-mem/settings.json"
          if [ -f "$settings" ]; then
            # Tier models default to haiku/sonnet, which Claude Code expands to full Anthropic IDs the gateway rejects.
            run ${lib.getExe pkgs.jq} \
              '.CLAUDE_MEM_PROVIDER = "claude" | .CLAUDE_MEM_CLAUDE_AUTH_METHOD = "gateway" | .CLAUDE_MEM_MODEL = "coding" | .CLAUDE_MEM_TIER_SIMPLE_MODEL = "coding" | .CLAUDE_MEM_TIER_FAST_MODEL = "coding" | .CLAUDE_MEM_TIER_SMART_MODEL = "coding" | .CLAUDE_CODE_PATH = "${config.home.profileDirectory}/bin/claude"' \
              "$settings" > "$settings.tmp" && run mv "$settings.tmp" "$settings"
          fi
        '';

        # Mirrors settings.env below for processes outliving the session that spawned them: the
        # claude-mem worker keeps the env of whichever session started it, and its observer needs this.
        sessionVariables = {
          CLAUDE_CODE_CERT_STORE = "bundled";
          CLAUDE_MEM_TELEMETRY = "0";
          CLAUDE_MEM_DELIVERABLES_ENABLED = "false";
          CLAUDE_MEM_AUTO_UPDATE = "false";
          DISABLE_AUTOUPDATER = "1";
        };

        packages =
          with pkgs;
          [
            nodejs_24
            # claude-mem compiles its launcher with this: macOS 27 kills binaries from Bun older than 1.4.1.
            unstable.bun
            # claude-mem smart_outline/smart_search shell out to it (0.26 or newer)
            unstable.tree-sitter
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
          ".claude/statusline-command.sh" = statusline;

          # claude-mem gateway credentials, symlinked out of the Nix store
          ".claude-mem/.env".source =
            config.lib.file.mkOutOfStoreSymlink
              config.sops.secrets."claude-mem/env".path;

          # ~/.claude-work: CLAUDE_CONFIG_DIR for claude-work/-collana/-develappers — mirrors the
          # base setup so those sessions get the same settings, statusline and skills.
          ".claude-work/statusline-command.sh" = statusline;
          # Since 2.1.347 a set CLAUDE_CONFIG_DIR stops loading ~/.claude/CLAUDE.md, so import it.
          ".claude-work/CLAUDE.md".text = "@~/.claude/CLAUDE.md\n";
          # Same settings, but work runs Sonnet with an Opus advisor.
          ".claude-work/settings.json".source =
            pkgs.runCommand "claude-work-settings.json" { nativeBuildInputs = [ pkgs.jq ]; }
              ''
                jq '.model = "sonnet" | .advisorModel = "opus" | del(.extraKnownMarketplaces["antigravity-for-claude-code"])' \
                  ${config.home.file."${config.programs.claude-code.configDir}/settings.json".source} > $out
              '';
        }
        // lib.mapAttrs' (
          name: src:
          lib.nameValuePair ".claude-work/skills/${name}" {
            source = src;
            recursive = true;
          }
        ) config.programs.claude-code.skills
        # HM links every plugin, and the plugin carrying the generated MCP/LSP servers, into
        # <configDir>/skills/<name>. Mirror those whole-directory links (recursive drops agents/commands).
        # Names come from the options: filtering config.home.file by prefix recurses infinitely.
        # HM wraps each plugin in a directory of top-level symlinks; Claude Code then skips any
        # manifest-declared hook/skill path whose realpath leaves that wrapper ("Path escapes plugin
        # directory"). Every plugin here ships its own plugin.json, so link the source itself.
        // lib.mapAttrs' (
          name: src:
          lib.nameValuePair "${config.programs.claude-code.configDir}/skills/${name}" {
            source = lib.mkForce src;
          }
        ) config.programs.claude-code.plugins
        // lib.genAttrs' pluginSkillNames (
          name:
          lib.nameValuePair ".claude-work/skills/${name}" {
            inherit (config.home.file."${config.programs.claude-code.configDir}/skills/${name}") source;
          }
        );
      };

      programs = {
        claude-code = {
          enable = true;
          enableMcpIntegration = true;
          # wrapper prefixes LD_LIBRARY_PATH with alsa-lib, inherited by every shell it spawns;
          # stable alsa-lib keeps stable binaries (ffmpeg) off unstable's newer glibc
          package = pkgs.unstable.claude-code.override { inherit (pkgs) alsa-lib; };
          marketplaces = {
            inherit superpowers;
            inherit claude-mem;
            inherit ponytail;
            inherit impeccable;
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
            inherit superpowers;
            claude-mem = claude-mem-customised;
            ponytail = ponytail-customised;
            impeccable = impeccable-plugin;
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
            # Fable advises Opus sessions and Sonnet subagents; ~/.claude-work/settings.json overrides it.
            # Gateway models have no advisor rank, so it stays off there.
            advisorModel = "fable";
            # Top-level effortLevel only applies to legacy/custom models (gateway aliases);
            effortLevel = "xhigh";
            modelSettings = {
              "claude-opus-5-5".effortLevel = "high";
              "claude-opus-5".effortLevel = "xhigh"; # fallback target of Opus 5.5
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
              CLAUDE_MEM_TELEMETRY = "0"; # Not global DO_NOT_TRACK: it costs the security-guidance plugin its sign-in.
              CLAUDE_MEM_DELIVERABLES_ENABLED = "false"; # The v15.3.0 Stop hook copies written files to ~/.claude-mem/deliverables, *.key included.
              CLAUDE_MEM_AUTO_UPDATE = "false"; # v15.14.0 auto-update rewrites ~/.claude/plugins behind the Nix pin.
              CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS = "1"; # Named subagents now launch as teammates.
              DISABLE_AUTOUPDATER = "1";
              CLAUDE_PLUGIN_OPTION_DEFAULT_TIER = "pro"; # antigravity plugin: agy-delegate uses Neon High (with fallbacks), not agy's own setting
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
                # mcp
                "mcp__plugin_hm_context7__*"
                "mcp__plugin_hm_nixos__*"
                "mcp__plugin_hm_grep-app__*"
                "ListMcpResourcesTool"
                "ReadMcpResourceTool"
                "mcp__ide__getDiagnostics"
                # obsidian: named read tools only (a new mcpvault write tool must not be auto-allowed)
                "mcp__plugin_hm_obsidian__read_*"
                "mcp__plugin_hm_obsidian__list_*"
                "mcp__plugin_hm_obsidian__get_*"
                "mcp__plugin_hm_obsidian__search_notes"
                "mcp__plugin_hm_obsidian__wiki_link"
                # grafana (user-scope ~/.claude.json): read-only only while it runs with --disable-write
                "mcp__grafana__*"
                # claude-mem: lookups only; save_memory, work_state_write and the corpus builders write
                "mcp__plugin_claude-mem_mcp-search__search"
                "mcp__plugin_claude-mem_mcp-search__dumb_search"
                "mcp__plugin_claude-mem_mcp-search__timeline"
                "mcp__plugin_claude-mem_mcp-search__get_observations"
                "mcp__plugin_claude-mem_mcp-search__get_tool_uses"
                "mcp__plugin_claude-mem_mcp-search__get_review_stack"
                "mcp__plugin_claude-mem_mcp-search__work_state_read"
                "mcp__plugin_claude-mem_mcp-search__session_start_context"
                "mcp__plugin_claude-mem_mcp-search__list_corpora"
                "mcp__plugin_claude-mem_mcp-search__smart_*"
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
              command = "bash ~/.claude/statusline-command.sh";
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
            claude-work = "CLAUDE_CONFIG_DIR=\"$HOME/.claude-work\" claude --rc";
            claude-collana-private = "DISABLE_INTERLEAVED_THINKING=1 CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 ANTHROPIC_BASE_URL=\"$(cat ${secretPath "collana/base-url"})\" ANTHROPIC_AUTH_TOKEN=\"$(cat ${secretPath "collana/auth-token"})\" ANTHROPIC_MODEL=coding ANTHROPIC_DEFAULT_HAIKU_MODEL=coding ANTHROPIC_DEFAULT_SONNET_MODEL=coding ANTHROPIC_DEFAULT_OPUS_MODEL=general claude --teammate-mode in-process";
            claude-collana = "CLAUDE_CONFIG_DIR=\"$HOME/.claude-work\" DISABLE_INTERLEAVED_THINKING=1 CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 ANTHROPIC_BASE_URL=\"$(cat ${secretPath "collana/base-url"})\" ANTHROPIC_AUTH_TOKEN=\"$(cat ${secretPath "collana/auth-token"})\" ANTHROPIC_MODEL=coding ANTHROPIC_DEFAULT_HAIKU_MODEL=coding ANTHROPIC_DEFAULT_SONNET_MODEL=coding ANTHROPIC_DEFAULT_OPUS_MODEL=general claude --teammate-mode in-process";
            claude-develappers = "CLAUDE_CONFIG_DIR=\"$HOME/.claude-work\" DISABLE_INTERLEAVED_THINKING=1 CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 ANTHROPIC_BASE_URL=\"$(cat ${secretPath "develappers/base-url"})\" ANTHROPIC_AUTH_TOKEN=\"$(cat ${secretPath "develappers/auth-token"})\" ANTHROPIC_MODEL=develappers-coding ANTHROPIC_DEFAULT_HAIKU_MODEL=gemma-4-fast ANTHROPIC_DEFAULT_SONNET_MODEL=develappers-coding-low-think ANTHROPIC_DEFAULT_OPUS_MODEL=develappers-coding claude --teammate-mode in-process";
          };
      };
    };
}
