# https://github.com/mnemosyne-oss/mnemosyne — one memory pool shared by all agents.
_: {
  flake.modules.homeManager.coding-agents =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      # CPU-only package set: the workstation's global cudaSupport would build CUDA onnxruntime,
      # OpenCV and OpenVINO from source for a tiny embedding model; this one comes from the cache.
      cpuPkgs = import pkgs.unstable.path {
        inherit (pkgs.stdenv.hostPlatform) system;
        config = pkgs.unstable.config // {
          cudaSupport = false;
        };
      };
      python = cpuPkgs.python3.withPackages (ps: [
        (ps.toPythonModule (ps.callPackage ./_mnemosyne-package.nix { }))
      ]);
      secret = name: config.sops.secrets."mcp/mnemosyne/${name}".path;

      # Lookups only; remember/update/forget/import/sleep and graph/triple writes stay on ask.
      readTools = map (tool: "mnemosyne_${tool}") [
        "recall"
        "recall_canonical"
        "get"
        "stats"
        "diagnose"
        "shared_recall"
        "shared_stats"
        "triple_query"
        "graph_query"
        "scratchpad_read"
      ];
    in
    {
      options.programs.mnemosyne.runner = lib.mkOption {
        type = lib.types.package;
        readOnly = true;
        description = "Runs `mnemosyne` or `python` with Mnemosyne's settings and credentials, for the server and hooks.";
      };

      config = {
        sops.secrets = {
          "mcp/mnemosyne/litellm-collana/url" = { };
          "mcp/mnemosyne/litellm-collana/token" = { };
          "mcp/mnemosyne/litellm/url" = { };
          "mcp/mnemosyne/litellm/token" = { };
        };

        programs = {
          # Credentials are read from sops at start, so they stay out of the Nix store.
          mnemosyne.runner =
            (pkgs.writeShellScript "mnemosyne-run" ''
              export MNEMOSYNE_DATA_DIR="${config.home.homeDirectory}/.local/share/mnemosyne"
              # fastembed downloads its ONNX model here on first use
              export MNEMOSYNE_FASTEMBED_CACHE_DIR="${config.home.homeDirectory}/.cache/mnemosyne/fastembed"
              export MNEMOSYNE_DEFAULT_SCOPE=global
              export MNEMOSYNE_CROSS_SESSION=true
              # default gate drops memories that share too few words with the query, even on a strong embedding match
              export MNEMOSYNE_LEXICAL_GATE_MIN=0
              # Keep everything (100 years, 1M rows). By default each write deletes unconsolidated memories older
              # than 7 days, and only the Hermes plugin ever consolidates on its own.
              export MNEMOSYNE_WM_TTL_HOURS=876000
              export MNEMOSYNE_WM_MAX_ITEMS=1000000
              # LLM: Collana LiteLLM (same "coding" model as claude-mem), then personal LiteLLM (M1 gemma).
              export MNEMOSYNE_LLM_ENABLED=true
              export MNEMOSYNE_LLM_BASE_URL="$(cat ${secret "litellm-collana/url"})"
              export MNEMOSYNE_LLM_API_KEY="$(cat ${secret "litellm-collana/token"})"
              export MNEMOSYNE_LLM_MODEL=coding
              export MNEMOSYNE_LLM_FALLBACK_BASE_URL="$(cat ${secret "litellm/url"})"
              export MNEMOSYNE_LLM_FALLBACK_API_KEY="$(cat ${secret "litellm/token"})"
              export MNEMOSYNE_LLM_FALLBACK_MODELS=gemma-4-e2b
              cmd=$1
              shift
              exec "${python}/bin/$cmd" "$@"
            '')
            // {
              python = "${python}/bin/python"; # without credentials, for build-time checks
            };

          agent-rules.mnemosyne = ''
            # Memory: Mnemosyne
            - The `mnemosyne` MCP server holds what every agent did in every project. The start of a session shows only this project's newest entries, so call `mnemosyne_recall` before asking the user about, or working out again, an earlier decision, a past bug, or work in another repo. Put the project's name in the query, since results come from all projects.
            - Sessions are recorded automatically. Call `mnemosyne_remember` when the user asks you to remember something, with `veracity: "stated"`, so the other agents know it too. It stores text as given: replace secrets with a pointer to where they are kept.
          '';

          mcp.servers.mnemosyne = {
            type = "stdio";
            command = "${config.programs.mnemosyne.runner}";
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
      };
    };
}
