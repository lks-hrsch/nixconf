_: {
  # opencode 2 (https://opencode.ai). It discovers ~/.claude/skills on its own, so shared skills need no wiring;
  # ../skills and ../plugins only set the ones that ship an opencode variant.
  flake.modules.homeManager.coding-agents =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      home = config.home.homeDirectory;
      # {file:} is read by opencode at start, so credentials stay out of the Nix store.
      gateway = prefix: {
        baseURL = "{file:${config.sops.secrets."${prefix}/url".path}}";
        apiKey = "{file:${config.sops.secrets."${prefix}/token".path}}";
      };
      workClaude = modelID: {
        inherit modelID;
        name = "Claude ${modelID} (work)";
        settings.configDir = "~/.claude-work";
      };
      # For each MCP server in opencode-read-tools: `ask` for all its tools, then `allow` for the read ones.
      # ask/allow take the tool's action and resource, like `rule "ask"`.
      mcpRules =
        ask: allow:
        lib.concatLists (
          lib.mapAttrsToList (
            server: tools: [ (ask "${server}_*" "*") ] ++ map (tool: allow "${server}_${tool}" "*") tools
          ) config.programs.opencode-read-tools
        );
      webfetchDomains = [
        "github.com"
        "raw.githubusercontent.com"
        "nix.dev"
        "mynixos.com"
        "wiki.nixos.org"
      ];
      rule = effect: action: resource: { inherit action resource effect; };
      deny = action: rule "deny" action;
      # A command by name, by path, or after a prefix such as `env`, `xargs` or `VAR=value`. That last form also
      # matches the name as an argument (`rg sudo`), so `op` skips it.
      denyCommand =
        command:
        map (prefix: deny "tool.use" "shell:${prefix}${command} *") (
          [
            ""
            "*/"
          ]
          ++ lib.optional (command != "op") "* "
        );
      # Secret files, matched the way the read and edit tools see them: paths inside the project are relative.
      secretPaths = [
        "*.ssh/*"
        "*.gnupg/*"
        "*.config/sops/*"
        "*.config/sops-nix/*"
        "*/secrets.d/*" # where the sops-nix links point, on Linux and macOS
        "/run/secrets*"
        "*.config/op/*"
        "*.config/gh/*"
        "*.aws/*"
        "*.kube/*"
        "*.netrc"
        "*.git-credentials"
        "*.local/share/opencode/auth.json"
        "*.env"
        "*.env.*"
        "*.pem"
        "*.key"
        "*.git/git-crypt/*"
      ];
      # Shell commands are plain text, so they only match a path written out in them. `.env` must end a word, and
      # `*.pem`/`*.key` are left out: they would block `jq .key`.
      shellPaths = lib.concatMap (
        path:
        if path == "*.env" then
          [
            "*.env"
            "*.env *"
          ]
        else
          lib.optional (path != "*.pem" && path != "*.key") "*${path}*"
      ) secretPaths;
    in
    {
      options.programs.opencode-read-tools = lib.mkOption {
        type = lib.types.attrsOf (lib.types.listOf lib.types.str);
        default = { };
        description = "Per MCP server, the tools (wildcards allowed) opencode may run unasked; the rest always ask, even with auto-accept.";
      };

      config = {
        sops.secrets = {
          "opencode/provider/litellm/url" = { };
          "opencode/provider/litellm/token" = { };
        };

        programs.opencode = {
          enable = true;
          package = pkgs.unstable.opencode;
          # The overlay's release binaries ship no JSON schema, and nixpkgs' is for an older opencode.
          validateFiles.config = false;

          # Stylix still sets the theme through tui.json, which opencode 2 ignores; see sessionVariables below.
          tui = lib.mkForce { };

          settings = {
            update = "disable"; # updated through nixpkgs
            # Needs /connect once; until then opencode picks the first model it finds.
            model = "claude-agent/opus";

            # Personal Claude and Gemini need no entry, only /connect: "Claude Agent" runs the local `claude` with its
            # own login, "Google AI Ultra plan" is Google's sign-in for other apps. Never reuse agy's login: Google
            # suspends accounts for that.
            providers = {
              claude-agent.models = {
                work-opus = workClaude "opus";
                work-sonnet = workClaude "sonnet";
              };
              # Both read their model list from the proxy.
              litellm.settings = gateway "opencode/provider/litellm"; # own key, limited to models with tool use
              collana = {
                name = "Collana";
                package = "@opencode/ai/providers/openai-compatible";
                settings = gateway "mcp/mnemosyne/litellm-collana"; # Mnemosyne's key
                discovery.format = "litellm";
              };
            };

            plugins = lib.mkAfter [ "${../hooks/opencode/claude-agent}" ];

            # The last matching rule wins, and opencode allows everything by default.
            permissions = lib.mkBefore (
              [
                (rule "ask" "shell" "*")
                (rule "ask" "webfetch" "*")
                (rule "ask" "external_directory" "*")
              ]
              ++ map (rule "allow" "shell") [
                "ls *"
                "stat *"
                "wc *"
                "pwd *"
                "which *"
                "git log *"
                "git status *"
                "git diff *"
                "git show *"
                "git blame *"
                "git ls-files *"
                "git rev-parse *"
                "nix eval *"
                "nix flake check *"
                "nix flake show *"
                "nix flake metadata *"
                "nix path-info *"
                "nix search *"
                "nix log *"
                "rg *"
                "jq *"
              ]
              ++ map (domain: rule "allow" "webfetch" "https://${domain}/*") webfetchDomains
              ++ map (rule "allow" "external_directory") [
                "/nix/store/*"
                "${home}/.claude/skills/*"
                "${home}/.config/opencode/skills/*"
              ]
              ++ mcpRules (rule "ask") (rule "allow")
            );

            # Mirrors ../claude-code's deny list. Policies, not permissions: they also beat project config, "Allow
            # always" and auto-accept. The last matching statement wins.
            policies =
              lib.concatMap (path: [
                (deny "tool.use" "read:${path}")
                (deny "tool.use" "edit:${path}")
                (deny "tool.use" "external_directory:${path}") # also covers the grep and glob tools outside the project
              ]) secretPaths
              ++ map (path: deny "tool.use" "shell:${path}") shellPaths
              ++ lib.concatMap denyCommand [
                # never deploy (see repo CLAUDE.md)
                "sudo"
                "nixos-rebuild switch"
                "nixos-rebuild boot"
                "nixos-rebuild test"
                "darwin-rebuild switch"
                "darwin-rebuild activate"
                # secret decryption
                "sops -d"
                "sops --decrypt"
                "sops decrypt"
                "git-crypt unlock"
                "git-crypt export-key"
                "op"
                "gpg --export-secret*"
                "age -d"
                "security find-*-password"
                # destructive git
                "git push --force*"
                "git push -f"
                "git push * --force*"
                "git push * -f"
                "git reset --hard"
                "git clean -f*"
                "git filter-branch"
              ]
              # opencode's own hosted models: the silent fallback while nothing else is connected, and some of the free
              # ones train on prompts.
              ++ [ (deny "provider.use" "opencode") ]
              ++ map (deny "tool.use") [
                "shell:./rebuild-*"
                "shell:nix run *rebuild*"
                # `curl … | sh`: the scanner checks each command of a pipeline on its own
                "shell:sh"
                "shell:bash"
                "shell:zsh"
              ]
              # Auto-accept still asks for these.
              ++ mcpRules (tool: _: deny "experimental.tool.auto" "${tool}:*") (
                tool: _: rule "allow" "experimental.tool.auto" "${tool}:*"
              )
              ++ [
                (deny "experimental.tool.auto" "shell:git push *")
                (deny "experimental.tool.auto" "shell:*sh -c *") # the rules above only see the -c string as one word
                (deny "experimental.tool.auto" "webfetch:*")
              ]
              ++ map (
                domain: rule "allow" "experimental.tool.auto" "webfetch:https://${domain}/*"
              ) webfetchDomains
              # Skills of Claude-only plugins, found through ~/.claude/skills.
              ++ map (deny "skill.use") [
                "1password-environments"
                # claude-mem (its handoff is shadowed by the shared one)
                "backup-setup"
                "codex-setup"
                "learn-codebase"
                "mem-search"
                "mode-creator"
                "smart-explore"
                # claude-security
                "attack-surface-analysis"
                "ci-review"
                "claude-security"
                "hosted"
                "install-cli"
                "threat-model"
                # claude-md-management, hookify
                "claude-md-improver"
                "writing-rules"
                # antigravity: Google's terms bar other agents from driving agy on a personal plan
                "antigravity"
                "migrate-to-antigravity"
              ];
          };
        };

        # Not programs.opencode.cli: that makes cli.json read-only, and opencode saves its own UI settings there.
        # These win over cli.json, so the app's own toggles for them don't stick.
        home.sessionVariables.OPENCODE_CLI_CONFIG_CONTENT = lib.escape [ "\\" "\"" "$" "`" ] (
          builtins.toJSON {
            theme.name = "stylix";
            # Approves every request the policies above don't deny or mark as `experimental.tool.auto`, like `opencode --auto`.
            session.permissions = "autoaccept";
          }
        );
      };
    };
}
