# https://github.com/mnemosyne-oss/mnemosyne — memory shared by all agents. Each machine has a private database;
# with `machine` set, the shared one syncs through deimos (hosts/mars/deimos/mnemosyne.nix).
_: {
  flake.modules.homeManager.coding-agents =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (import ./_mnemosyne-env.nix { inherit pkgs; }) python settings;
      secret = name: config.sops.secrets."mcp/mnemosyne/${name}".path;
      dataDir = "${config.home.homeDirectory}/.local/share/mnemosyne";
      sharedDir = "${dataDir}/shared";
      sharedDb = "${sharedDir}/mnemosyne.db";
      inherit (config.programs.mnemosyne) machine runner;
      synced = machine != null;

      syncScript = pkgs.writeShellScript "mnemosyne-sync" ''
        export PYTHONUNBUFFERED=1 # log each cycle right away
        ${pkgs.coreutils}/bin/mkdir -p "${sharedDir}"
        # sync only sees rows of its own session, so use the one of the MCP shared tools
        # Take over facts saved before sync was set up here; does nothing on later starts.
        ${runner} mnemosyne sync-init --db-path "${sharedDb}" --session-id mcp_shared_surface --claim-existing --yes || exit 1
        exec ${runner} mnemosyne sync \
          --remote https://mnemosyne.deimos.mars.lukashirsch.de \
          --db-path "${sharedDb}" \
          --session-id mcp_shared_surface \
          --encrypt-key-file "${config.sops.secrets."mnemosyne/encryption-key".path}" \
          --api-key-file "${config.sops.secrets."mnemosyne/api-key".path}" \
          --interval 300
      '';

      sleepScript = pkgs.writeShellScript "mnemosyne-sleep" ''
        # Without an LLM, sleep stores crude text and marks the notes as done, so wait for it first.
        tries=0
        until ${runner} python -c 'import sys; from mnemosyne.core import local_llm; sys.exit(not local_llm._call_remote_llm("Reply with: ok"))'; do
          tries=$((tries + 1))
          if [ "$tries" -ge 15 ]; then
            echo "The LLM does not answer, nothing was consolidated." >&2
            exit 1
          fi
          ${pkgs.coreutils}/bin/sleep 60
        done

        # Takes notes older than half the limit. Not for the shared database: its few facts should stay as they are.
        # The timeout and token limits are the hook's: a slow or empty answer would leave notes out of the summary.
        # At most 100 notes per summary (default 5000), as the built-in prompt always asks for 1-3 sentences; the next run takes the rest.
        # Reasoning off: it can use up the whole token limit, and Mnemosyne then stores crude text instead of a summary.
        export MNEMOSYNE_LLM_EXTRA_BODY='{"chat_template_kwargs":{"enable_thinking":false}}'
        result=$(MNEMOSYNE_WM_TTL_HOURS=168 MNEMOSYNE_SLEEP_BATCH=100 MNEMOSYNE_LLM_TIMEOUT=180 MNEMOSYNE_LLM_MAX_TOKENS=16000 ${runner} mnemosyne sleep --all-sessions) || exit 1
        echo "$result"
        # Mnemosyne exits 0 even when a session fails, or when it stored crude text ("aaak") because the LLM failed.
        [[ $result != *"'error_details': [{"* && $result != *"aaak'"* ]]
      '';

      # Lookups only; remember/update/forget/import/sleep and graph/triple writes stay on ask.
      readTools = map (tool: "mnemosyne_${tool}") [
        "recall"
        "recall_canonical"
        "get"
        "stats"
        "diagnose"
        "hygiene_audit"
        "shared_recall"
        "shared_stats"
        "triple_query"
        "graph_query"
        "scratchpad_read"
      ];
    in
    {
      options.programs.mnemosyne = {
        machine = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Sync shared facts (the mnemosyne_shared_* tools) using the keys in secrets/secrets-<machine>.yaml; null keeps them on this machine.";
        };

        runner = lib.mkOption {
          type = lib.types.package;
          readOnly = true;
          description = "Runs `mnemosyne` or `python` with Mnemosyne's settings and credentials, for the server and hooks.";
        };
      };

      config = {
        sops.secrets = {
          "mcp/mnemosyne/litellm-collana/url" = { };
          "mcp/mnemosyne/litellm-collana/token" = { };
          "mcp/mnemosyne/litellm/url" = { };
          "mcp/mnemosyne/litellm/token" = { };
        }
        // lib.optionalAttrs synced (
          lib.genAttrs [ "mnemosyne/api-key" "mnemosyne/encryption-key" ] (_: {
            sopsFile = ../../../../secrets/secrets-${machine}.yaml;
          })
        );

        # For use by hand.
        home.packages = [ (pkgs.writeShellScriptBin "mnemosyne-run" ''exec ${runner} "$@"'') ];

        programs = {
          # Credentials are read from sops at start, so they stay out of the Nix store.
          mnemosyne.runner = pkgs.writeShellScript "mnemosyne-run" ''
            umask 077
            # A project's dev shell can bring an older libstdc++; the embedding model then fails to load, without an error.
            unset LD_LIBRARY_PATH PYTHONPATH
            export MNEMOSYNE_DATA_DIR="''${MNEMOSYNE_DATA_DIR:-${dataDir}}"
            export MNEMOSYNE_SHARED_DB_PATH="${sharedDb}"
            # Every save deletes unconsolidated notes over this limit. Notes from sync arrive unconsolidated with their
            # old date, so the default (168) would delete them here, and through sync on every machine.
            export MNEMOSYNE_WM_TTL_HOURS="''${MNEMOSYNE_WM_TTL_HOURS:-876000}"
            export MNEMOSYNE_FASTEMBED_CACHE_DIR="${config.home.homeDirectory}/.cache/mnemosyne/fastembed"
            ${lib.concatMapAttrsStringSep "\n" (
              name: value: "export ${name}=${lib.escapeShellArg value}"
            ) settings}
            # Collana LiteLLM, then the personal one (gemma on the M1)
            export MNEMOSYNE_LLM_ENABLED=true
            export MNEMOSYNE_LLM_BASE_URL="$(${pkgs.coreutils}/bin/cat ${secret "litellm-collana/url"})"
            export MNEMOSYNE_LLM_API_KEY="$(${pkgs.coreutils}/bin/cat ${secret "litellm-collana/token"})"
            export MNEMOSYNE_LLM_MODEL=coding
            export MNEMOSYNE_LLM_FALLBACK_BASE_URL="$(${pkgs.coreutils}/bin/cat ${secret "litellm/url"})"
            export MNEMOSYNE_LLM_FALLBACK_API_KEY="$(${pkgs.coreutils}/bin/cat ${secret "litellm/token"})"
            export MNEMOSYNE_LLM_FALLBACK_MODELS=gemma-4-e2b
            cmd=$1
            shift
            exec "${python}/bin/$cmd" "$@"
          '';

          agent-rules.mnemosyne = ''
            # Memory: Mnemosyne
            - The `mnemosyne` MCP server holds what agents did on this machine, in every project. The start of a session shows only this project's newest entries, so call `mnemosyne_recall` (with the project's name in the query) before asking the user about, or working out again, an earlier decision, a past bug, or work in another repo.
            - Sessions are recorded automatically and older notes are consolidated into summaries. Facts every machine and agent should know (user preferences, corrections, workflow and system facts) go to `mnemosyne_shared_remember`, and `mnemosyne_shared_recall` searches them.
            - When the user asks you to remember something, use `mnemosyne_shared_remember` if it holds everywhere, else `mnemosyne_remember` with `veracity: "stated"` and `extract_entities: true`. Both store text as given: replace secrets with a pointer to where they are kept.
          '';

          mcp.servers.mnemosyne = {
            type = "stdio";
            command = "${runner}";
            args = [
              "mnemosyne"
              "mcp"
            ];
            description = "Local long-term memory (SQLite, FTS5 + local embeddings)";
          };

          claude-code.settings.permissions.allow = map (t: "mcp__plugin_hm_mnemosyne__${t}") readTools;
          antigravity-cli.permissions.allow = map (t: "mcp(mnemosyne/${t})") readTools;
          opencode-read-tools.mnemosyne = readTools;
        };

        systemd.user = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
          services = {
            mnemosyne-sleep = {
              Unit = {
                Description = "Consolidate old Mnemosyne working-memory notes";
                After = [ "sops-nix.service" ];
              };
              Service = {
                Type = "oneshot";
                ExecStart = "${sleepScript}";
              };
            };
          }
          // lib.optionalAttrs synced {
            mnemosyne-sync = {
              Unit = {
                Description = "Sync Mnemosyne shared-surface database";
                After = [ "sops-nix.service" ];
                Wants = [ "sops-nix.service" ];
              };
              Service = {
                ExecStart = "${syncScript}";
                Restart = "on-failure";
                RestartSec = 60;
              };
              Install.WantedBy = [ "default.target" ];
            };
          };

          timers.mnemosyne-sleep = {
            Unit.Description = "Mnemosyne memory consolidation every 3 hours";
            Timer = {
              OnStartupSec = "15min";
              OnUnitInactiveSec = "3h";
            };
            Install.WantedBy = [ "timers.target" ];
          };
        };

        launchd.agents = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin (
          {
            mnemosyne-sleep = {
              enable = true;
              config = {
                ProgramArguments = [ "${sleepScript}" ];
                RunAtLoad = true;
                StartInterval = 10800; # 3 h
                StandardOutPath = "${config.home.homeDirectory}/Library/Logs/mnemosyne-sleep.log";
                StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/mnemosyne-sleep.log";
              };
            };
          }
          // lib.optionalAttrs synced {
            mnemosyne-sync = {
              enable = true;
              config = {
                ProgramArguments = [ "${syncScript}" ];
                RunAtLoad = true;
                KeepAlive = true;
                ThrottleInterval = 60;
                StandardOutPath = "${config.home.homeDirectory}/Library/Logs/mnemosyne-sync.log";
                StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/mnemosyne-sync.log";
              };
            };
          }
        );
      };
    };
}
