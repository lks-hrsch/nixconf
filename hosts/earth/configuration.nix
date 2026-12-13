{ config, ... }:
{
  configurations.nixos."earth".module =
    { modulesPath, pkgs, ... }:
    {
      imports = with config.flake.modules.nixos; [
        base
        podman
        netbird
        server
        (modulesPath + "/installer/scan/not-detected.nix")
        (modulesPath + "/profiles/qemu-guest.nix")
      ];

      # netcup SCP talks to the agent (status, consistent snapshots via fsfreeze).
      services.qemuGuest.enable = true;

      hardware.facter.reportPath =
        if builtins.pathExists ./facter.json then
          ./facter.json
        else
          throw "Missing hosts/earth/facter.json. Run nixos-anywhere with --generate-hardware-config nixos-facter hosts/earth/facter.json.";

      networking = {
        hostName = "earth";
        # netcup nameservers (as mercury); not wg0 Blocky, so the hub endpoints resolve publicly
        nameservers = [
          "46.38.225.230"
          "46.38.252.230"
          "2a03:4000:0:1::e1e6"
        ];
        # Public DNS points these at mercury; push Alloy to deimos over wg0 (as mercury).
        hosts = {
          "127.0.0.1" = [
            "earth.staudenstuebler.de"
            "earth.lukashirsch.de"
          ];
        };
      };
      hardware.graphics.enable = false;

      boot.loader.grub = {
        efiSupport = true;
        efiInstallAsRemovable = true;
      };

      system.stateVersion = "26.11";
    };
}
