_: {
  flake = {
    # System-level SOPS configuration (NixOS and Darwin)
    modules =
      let
        commonSystemSops =
          { pkgs, ... }:
          {
            environment.systemPackages = with pkgs; [
              # for decryption and encryption of secrets
              sops
              age
            ];

            sops = {
              age.keyFile = "/etc/sops/age/keys.txt";
              age.sshKeyPaths = [ ]; # Don't look for SSH keys, only use age keys
              gnupg.sshKeyPaths = [ ]; # Also disable for gnupg
              defaultSopsFile = ../secrets/secrets.yaml;
              defaultSopsFormat = "yaml";

              secrets."ssh-public-key".sopsFile = ../secrets/secrets-common.yaml;
              secrets."ssh-public-key-mars".sopsFile = ../secrets/secrets-common.yaml;
            };
          };
      in
      {
        nixos.sops = commonSystemSops;
        darwin.sops = commonSystemSops;

        # Home-Manager level SOPS configuration
        homeManager.sops =
          {
            config,
            lib,
            pkgs,
            ...
          }:
          {
            sops = {
              age.keyFile = "${config.home.homeDirectory}/.config/sops/age/keys.txt";
              # Don't look for SSH keys, only use age keys
              age.sshKeyPaths = [ ];
              # Also disable for gnupg
              gnupg.sshKeyPaths = [ ];
              defaultSopsFile = ../secrets/secrets.yaml;
              defaultSopsFormat = "yaml";

              secrets = {
                "ssh-extra-config" = { };
                "git/user-lks-hrsch" = { };

                "mcp/grafana/url" = { };
                "mcp/grafana/token" = { };
              };
            };

            launchd.agents.sops-nix = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
              config = {
                EnvironmentVariables = {
                  PATH = lib.mkForce "/usr/bin:/bin:/usr/sbin:/sbin";
                };
              };
            };
          };
      };
  };
}
