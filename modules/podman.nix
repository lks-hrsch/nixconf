{ config, ... }:
let
  inherit (config.flake.users.owner) username;
in
{
  flake = {
    modules = {
      nixos.podman =
        { pkgs, ... }:
        {
          # https://mynixos.com/nixpkgs/options/virtualisation.podman
          # https://nixos.wiki/wiki/Podman
          # virtualisation.podman.enable already installs the podman package itself.
          environment.systemPackages = [ pkgs.podman-compose ];

          virtualisation = {
            containers = {
              enable = true;
            };
            podman = {
              enable = true;
              autoPrune.enable = true;
              defaultNetwork.settings = {
                dns_enabled = true;
              };
              dockerCompat = true; # Enable Docker compatibility mode
              dockerSocket.enable = true; # Enable Docker socket for compatibility
            };
            quadlet = {
              enable = true;
              autoUpdate.enable = true;
            };
          };

          # dockerSocket.enable creates this group; membership is required to connect.
          users.users.${username}.extraGroups = [ "podman" ];
          # Pinned (not dynamic) so containers can join it by number via addGroups —
          # podman resolves group names inside the container's /etc/group, not the host's.
          users.groups.podman.gid = 569;
        };

      darwin.podman = _: {
        # https://github.com/podman-desktop/podman-desktop/issues/13922

        homebrew = {
          brews = [
            "helm"
            "docker"
            "docker-compose"
            "podman"
            "podman-compose"
          ];
          casks = [
            "podman-desktop"
          ];
        };
      };

      homeManager.podman =
        { pkgs, lib, ... }:
        {
          home.packages = with pkgs; [
            kubectl
            # minikube >= 1.39 ships a bin/kubectl shim; the real kubectl must win.
            (lib.lowPrio minikube)
          ];

          programs.k9s.enable = true;

          # applehv (vfkit) is the only podman machine provider with Rosetta; libkrun hard-codes it off.
          # Changing provider/rosetta only applies to a machine created afterwards (podman machine rm + init).
          xdg.configFile."containers/containers.conf" = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
            text = ''
              [engine]
              # pin compose to podman-compose: otherwise `podman compose` prefers the
              # docker-compose binary on PATH, which would drive the Docker daemon
              compose_providers = ["/opt/homebrew/bin/podman-compose"]

              [machine]
              provider = "applehv"
              rosetta = true
            '';
          };
        };
    };
  };
}
