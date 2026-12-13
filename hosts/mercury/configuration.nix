## Edit this configuration file to define what should be installed on
## your system. Help is available in the configuration.nix(5) man page
## and in the NixOS manual (accessible by running `nixos-help`).

{ config, ... }:
{
  configurations.nixos."mercury".module =
    {
      modulesPath,
      ...
    }:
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
          throw "Missing hosts/mercury/facter.json. Run nixos-anywhere with --generate-hardware-config nixos-facter hosts/mercury/facter.json.";

      networking = {
        hostName = "mercury";
        # netcup nameservers
        nameservers = [
          "46.38.225.230"
          "46.38.252.230"
          "2a03:4000:0:1::e1e6"
        ];
        hosts = {
          "127.0.0.1" = [
            "mercury.lukashirsch.de"
            # services
            "netbird.lukashirsch.de"
            "authelia.lukashirsch.de"
            "auth.lukashirsch.de"
          ];
        };
      };
      hardware.graphics.enable = false; # not needed on a headless VPS Servers

      boot = {
        loader.grub = {
          efiSupport = true;
          efiInstallAsRemovable = true;
        };
        kernel.sysctl = {
          "net.core.rmem_max" = 7500000;
          "net.core.wmem_max" = 7500000;
        };
      };

      system.stateVersion = "26.11";
    };
}
