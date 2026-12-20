{ inputs, ... }:
{
  # Meridian: exposes this user's Claude Max subscription as a local
  # Anthropic-/OpenAI-compatible API on 0.0.0.0:3456 (LAN).
  #
  # MERIDIAN_API_KEY is REQUIRED for LAN exposure — without it anyone on the
  # network can burn the subscription. launchd services can't read the login
  # Keychain, so auth uses a long-lived `claude setup-token` OAuth token
  # instead of `claude login`. Both secrets come from sops at runtime and
  # never enter the Nix store or plist.
  configurations.darwin."lkshrsch-mb-pro-m1".module =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      # From meridian's flake; fall back to .default if the attr is renamed.
      meridianBase =
        inputs.meridian.packages.${pkgs.stdenv.hostPlatform.system}.meridian
          or inputs.meridian.packages.${pkgs.stdenv.hostPlatform.system}.default;
      agy = pkgs.unstable.antigravity-cli;
      # Meridian's Antigravity backend accepts exactly one agy version (1.5.27 at rev 41fa90e),
      # which nixpkgs skipped. Accept the packaged agy instead.
      # shortcut: untested upstream pairing, drop once Meridian's gate matches nixpkgs' agy.
      meridian = (meridianBase.override { claude-code = pkgs.unstable.claude-code; }).overrideAttrs (old: {
        postPatch = (old.postPatch or "") + ''
          substituteInPlace src/proxy/backends/antigravityRuntime.ts \
            --replace-fail 'AG_VALIDATED_CLI_VERSION = "1.5.27"' 'AG_VALIDATED_CLI_VERSION = "${agy.version}"'
        '';
        # Upstream's node_modules hash assumes its own bun; following our nixpkgs-unstable changes it.
        # shortcut: re-pin after each meridian bump (build prints the "got:" hash).
        passthru = old.passthru // {
          node_modules = old.passthru.node_modules.overrideAttrs {
            outputHash = "sha256-AM2ez86bMsXxn+M3QdQZ+u0mIVMM983SX/bPfboS38I=";
          };
        };
      });

      keyPath = config.sops.secrets."meridian/api-key".path;
      tokenPath = config.sops.secrets."meridian/oauth-token".path;

      start = pkgs.writeShellScript "meridian-start" ''
        # At boot launchd can start us before sops-install-secrets has
        # populated /run/secrets; running with an empty token yields empty
        # responses. Exit instead so KeepAlive retries once secrets exist.
        for f in "${keyPath}" "${tokenPath}"; do
          [ -s "$f" ] || { echo "meridian: $f missing, retrying" >&2; exit 1; }
        done
        export MERIDIAN_API_KEY="$(cat "${keyPath}")"
        export CLAUDE_CODE_OAUTH_TOKEN="$(cat "${tokenPath}")"
        # Isolated config dir with no .credentials.json — the SDK must not
        # fall back to on-disk creds and mask token failures (meridian#446).
        export CLAUDE_CONFIG_DIR="/Users/lkshrsch/.config/meridian/sdk-config"
        mkdir -p "$CLAUDE_CONFIG_DIR"
        exec ${meridian}/bin/meridian
      '';
    in
    {
      sops.secrets."meridian/api-key" = {
        sopsFile = ../../secrets/secrets-meridian.yaml;
        key = "meridian/api-key";
        owner = "lkshrsch";
        mode = "0400";
      };

      # claude setup-token; rotates annually — update sops and rebuild.
      sops.secrets."meridian/oauth-token" = {
        sopsFile = ../../secrets/secrets-meridian.yaml;
        key = "meridian/oauth-token";
        owner = "lkshrsch";
        mode = "0400";
      };

      # Same firewall gotcha as llama-cpp.nix. The listening binary is node,
      # extracted from the wrapper since meridian doesn't expose its nodejs.
      system.activationScripts.postActivation.text = ''
        sfw=/usr/libexec/ApplicationFirewall/socketfilterfw
        node=$(grep -o '/nix/store/[^" ]*/bin/node' "${meridian}/bin/meridian" | head -1)
        if [ -n "$node" ]; then
          "$sfw" --add "$node" >/dev/null
          "$sfw" --unblockapp "$node" >/dev/null
        fi
      '';

      # Daemon, not agent: nix-darwin loads agents as root into the system
      # domain anyway; a UserName daemon runs there as lkshrsch and starts
      # at boot without a login (headless clamshell server).
      # `command` (not ProgramArguments) so nix-darwin prepends wait4path:
      # at boot launchd can spawn before the /nix volume mounts (EX_CONFIG).
      launchd.daemons.meridian = {
        command = "${start}";
        serviceConfig = {
          UserName = "lkshrsch";
          GroupName = "staff";
          EnvironmentVariables = {
            MERIDIAN_HOST = "0.0.0.0";
            MERIDIAN_PORT = "3456";
            # Claude stays on /v1; Antigravity (Gemini via the signed-in agy CLI) on /antigravity/v1.
            # Text only: the tool bridge (MERIDIAN_AGY_ALLOW_TOOL_BRIDGE) runs agy with
            # --dangerously-skip-permissions.
            MERIDIAN_BACKEND = "combined";
            MERIDIAN_AGY_PATH = lib.getExe agy;
          };
          KeepAlive = true;
          RunAtLoad = true;
          StandardOutPath = "/Users/lkshrsch/Library/Logs/meridian.log";
          StandardErrorPath = "/Users/lkshrsch/Library/Logs/meridian.err.log";
        };
      };
    };
}
