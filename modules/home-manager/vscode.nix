{ config, ... }:
{
  flake.modules.homeManager.vscode =
    { pkgs, lib, ... }:
    let
      # resolves each id to the newest marketplace release whose engine range accepts our VS Code build
      # pad: nix4vscode needs major.minor.patch, nixpkgs ships e.g. "1.146"
      extensionsFor = pkgs.nix4vscode.forVscodeVersion (lib.versions.pad 3 pkgs.unstable.vscode.version);

      # extensions for all profiles
      # to pin a specific version append it to the id, e.g. "publisher.name.1.2.3"
      defaultExtensions = [
        "pkief.material-icon-theme"
        "christian-kohler.path-intellisense"
        "ms-vscode-remote.remote-containers"
        "ms-vscode-remote.remote-ssh"
        "ms-vscode-remote.remote-ssh-edit"

        # some useful tools
        "tomoki1207.pdf" # PDF viewer
        "davidanson.vscode-markdownlint"
        "tamasfe.even-better-toml"
        "ms-azuretools.vscode-containers"
        "mermaidchart.vscode-mermaid-chart"

        # git
        "mhutchie.git-graph"
        "donjayamanne.githistory"

        "github.vscode-pull-request-github"
        "github.vscode-github-actions"

        # AI Tools
        "anthropic.claude-code"

        # nix extensions
        "jnoortheen.nix-ide"

        # yaml
        "redhat.vscode-yaml"
      ];

      # settings for all profiles
      defaultSettings = {
        "telemetry.editStats.enabled" = false;
        "telemetry.feedback.enabled" = false;
        "telemetry.telemetryLevel" = "off";

        "update.mode" = "none";

        "editor.formatOnSave" = true;
        "editor.formatOnPaste" = true;
        "files.insertFinalNewline" = true;
        "workbench.editorLargeFileConfirmation" = 100; # 100 MB

        # Nix installs extensions read-only and pins their versions, so VS Code can never update them.
        "extensions.autoCheckUpdates" = false;
        "extensions.autoUpdate" = "off";
        "extensions.ignoreRecommendations" = true;

        "js/ts.updateImportsOnFileMove.enabled" = "always";
        # superpowers snapshot trees (~9k files, rewritten during agent runs) kept the file watcher at 300% CPU
        "files.watcherExclude" = {
          "**/.superpowers/**" = true;
        };
        # Setting this replaces VS Code's default list, so the defaults (1.147) are repeated; biomejs.dev is the addition.
        "json.schemaDownload.trustedDomains" = {
          "https://schemastore.azurewebsites.net/" = true;
          "https://raw.githubusercontent.com/microsoft/vscode/" = true;
          "https://raw.githubusercontent.com/devcontainers/spec/" = true;
          "https://www.schemastore.org/" = true;
          "https://json.schemastore.org/" = true;
          "https://spec.openapis.org/" = true;
          "https://json-schema.org/" = true;
          "https://developer.microsoft.com/json-schemas/" = true;
          "https://biomejs.dev" = true;
        };

        "diffEditor.ignoreTrimWhitespace" = false;

        # "git.autofetch" = "all";

        "[nix]" = {
          "editor.defaultFormatter" = "jnoortheen.nix-ide";
        };
        "nix.formatterPath" = lib.getExe pkgs.nixfmt;
        "nix.enableLanguageServer" = true;
        "nix.serverPath" = "nil";
        "nix.serverSettings" = {
          "nil" = {
            "formatting" = {
              "command" = [ (lib.getExe pkgs.nixfmt) ];
            };
          };
        };

        "github.gitProtocol" = "ssh";

        "github.copilot.chat.rateLimitAutoSwitchToAuto" = true;
        "github.copilot.nextEditSuggestions.enabled" = true;
        "github.copilot.nextEditSuggestions.extendedRange" = true;
        "github.copilot.nextEditSuggestions.fixes" = true;
        "github.copilot.chat.codesearch.enabled" = true;
        "github.copilot.chat.githubMcpServer.enabled" = true;
        "github.copilot.chat.switchAgent.enabled" = true;
        "github.copilot.chat.agent.backgroundTodoAgent.enabled" = true;

        "chat.mcp.gallery.enabled" = true;
        "chat.mcp.discovery.enabled" = {
          "claude-desktop" = true;
          "cursor-global" = true;
          "cursor-workspace" = true;
        };
        "chat.tools.compressOutput.enabled" = true;

        "claudeCode.hideOnboarding" = true;

        # terminals open in Ghostty, not the integrated terminal
        "terminal.explorerKind" = "external";
        "terminal.sourceControlRepositoriesKind" = "external";
        "terminal.external.osxExec" = "Ghostty.app";
        "terminal.external.linuxExec" = "ghostty";
        "terminal.integrated.hideOnStartup" = "always";
        "terminal.integrated.enablePersistentSessions" = false;
      };

      # terminal shortcuts open Ghostty in the workspace folder
      defaultKeybindings =
        lib.concatMap
          (key: [
            {
              inherit key;
              command = "-workbench.action.terminal.toggleTerminal";
            }
            {
              inherit key;
              command = "-workbench.action.terminal.new";
            }
            {
              inherit key;
              command = "workbench.action.terminal.openNativeConsole";
            }
          ])
          [
            "ctrl+`"
            "ctrl+shift+`"
          ];
    in
    {
      home.packages = with pkgs; [
        nil
        nixfmt

        # for MCP
        uv
        nodejs_24

        # for Python
        unstable.ruff

        # for YAML
        unstable.yaml-language-server
      ];

      programs = {
        gh = {
          enable = true;
        };

        vscode = {
          enable = true;
          package = pkgs.unstable.vscode;

          profiles = {
            default = {
              extensions = extensionsFor defaultExtensions;
              userSettings = defaultSettings;
              keybindings = defaultKeybindings;
              enableMcpIntegration = true;
            };

            "${config.flake.users.owner.username}" = {
              extensions = extensionsFor (
                defaultExtensions
                ++ [
                  # Add additional extensions specific to the owner profile here
                  # C/C++ extensions
                  "llvm-vs-code-extensions.vscode-clangd"
                  # vadimcn.vscode-lldb

                  # Rust extensions
                  "rust-lang.rust-analyzer"
                  "tauri-apps.tauri-vscode"

                  # python extensions
                  "ms-python.python"
                  "ms-python.vscode-pylance"
                  "ms-python.debugpy"
                  "charliermarsh.ruff"
                  "ms-toolsai.jupyter"
                  "ms-toolsai.jupyter-keymap"
                  "ms-toolsai.jupyter-renderers"
                  "ms-toolsai.vscode-jupyter-slideshow"
                  "ms-toolsai.vscode-jupyter-cell-tags"
                  "ms-toolsai.vscode-jupyter-powertoys"

                  # web development
                  "ms-vscode.vscode-typescript-next"
                  "bradlc.vscode-tailwindcss"
                  "biomejs.biome"
                  "ms-playwright.playwright"
                ]
              );
              userSettings = defaultSettings // {
                # Add additional settings specific to the owner profile here
                "playwright.pickLocatorCopyToClipboard" = true;
                "playwright.reuseBrowser" = true;

                "python.analysis.aiCodeActions" = {
                  "implementAbstractClasses" = true;
                  "generateSymbol" = true;
                  "convertFormatString" = true;
                };

                # Ruff is installed in this profile only; the .ruff actions keep Pylance's organiser from also running.
                "[python]" = {
                  "editor.defaultFormatter" = "charliermarsh.ruff";
                  "editor.codeActionsOnSave" = {
                    "source.fixAll.ruff" = "explicit";
                    "source.organizeImports.ruff" = "explicit";
                  };
                };
              };
              keybindings = defaultKeybindings;
              enableMcpIntegration = true;
            };
          };
        };
      };
    };
}
