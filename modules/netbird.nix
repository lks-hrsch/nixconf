{ config, ... }:
let
  inherit (config.flake.users.owner) username;
in
{
  flake = {
    modules = {
      nixos.netbird =
        {
          config,
          lib,
          pkgs,
          ...
        }:
        {
          networking.nftables.enable = true; # netbird needs nftables
          # ML-KEM key rotation inside the tunnel; NetBird's own rule does not pass the NixOS firewall.
          networking.firewall.interfaces.${config.services.netbird.clients.wt0.interface}.allowedUDPPorts = [
            51833
          ];

          services.netbird = {
            # Set this to true if you want the GUI client
            package = pkgs.unstable.netbird;
            ui.enable = false;
            clients.wt0 = {
              # Port used to listen to wireguard connections
              port = lib.mkDefault 51822; # hosts behind the same NAT need their own forwarded port
              environment = {
                NB_MANAGEMENT_URL = "https://netbird.lukashirsch.de";
                # Post-quantum key exchange, permissive: peers without it still connect.
                NB_ENABLE_PQ_MLKEM = "true";
              };
              config.RosenpassEnabled = false; # deprecated, replaced by ML-KEM
              # Keep Podman bridges out of ICE candidates. Setting this replaces NetBird's
              # default list (client/internal/profilemanager/config.go), so restate it.
              config.IFaceBlackList = [
                "wt0" "wt" "utun" "tun0" "zt" "ZeroTier" "wg" "ts" "Tailscale" "tailscale"
                "docker" "veth" "br-" "lo" "nb-" "podman"
              ]
              # quadlet bridges are named after their network (prefix match)
              ++ lib.attrNames (config.virtualisation.quadlet.networks or { });
            };
          };

          # netbird creates the client's group as "netbird-<name>" (services/networking/netbird.nix).
          users.users.${username}.extraGroups = [ "netbird-wt0" ];
        };

      darwin.netbird = _: {
        # sudo netbird service install
        # sudo netbird service start
        # netbird up --management-url https://netbird.lukashirsch.de
        homebrew = {
          taps = [
            "netbirdio/tap"
          ];
          brews = [
            "netbirdio/tap/netbird"
          ];
          casks = [
            "netbirdio/tap/netbird-ui"
          ];
        };
      };
    };
  };
}
