{ config, ... }:
{
  configurations.nixos."lkshrsch-workstation".module =
    { pkgs, ... }:
    {
      imports = with config.flake.modules.nixos; [
        base
        podman
        netbird
        onepassword
        yubikey
        flatpak
        avahi
        pipewire
        librepods
        xserver
        zfs
        syncthing
        desktop
        desktop-hyprland
        gaming
        homeManager
      ];

      desktop.monitors = {
        primary = "DP-3";
        secondary = "DP-2";
      };

      networking = {
        hostName = "lkshrsch-workstation";
        hostId = "99c58a86"; # head -c 8 /etc/machine-id
        # Split network stack: systemd-networkd owns the wired LAN (enp10s0,); NetworkManager owns WiFi + VPNs (openvpn / netbird / wireguard).
        useNetworkd = true;
        # Suppress the global `99-*` DHCP catch-all .networks.
        useDHCP = false;
        networkmanager = {
          enable = true;
          dns = "systemd-resolved";
          wifi.powersave = true;
          plugins = [ pkgs.networkmanager-openvpn ];
          # Keep NM's hands off the wired NIC — networkd owns it.
          unmanaged = [ "interface-name:enp10s0" ];
        };
        firewall.allowedTCPPorts = [ 27040 ];
      };

      # systemd-resolved is load-bearing: NM uses `dns = "systemd-resolved"`,
      # and networkd hands the wired link's DNS + split-DNS domains to it.
      services.resolved.enable = true;
      systemd = {
        network = {
          enable = true;
          wait-online.extraArgs = [ "--interface=enp10s0" ];
          networks = {
            # Hand WiFi entirely to NetworkManager. nixos-facter emits a
            # `40-wlp11s0.network` (DHCP=yes); without this, networkd would run a
            # second DHCP client on the WiFi link NM owns.
            "05-wlp11s0-unmanaged" = {
              matchConfig.Name = "wlp11s0";
              linkConfig.Unmanaged = true;
            };
            "10-enp10s0-lan" = {
              matchConfig.Name = "enp10s0";
              networkConfig = {
                DHCP = "no";
                Address = "192.168.1.40/24";
                Gateway = "192.168.1.1";
                DNS = [ "192.168.1.1" ];
                # `~` prefix = routing-only split-DNS domains forwarded to resolved.
                Domains = "~mars.lukashirsch.de ~deimos.mars.lukashirsch.de";
                IPv6AcceptRA = true;
              };
            };
          };
        };
      };

      hardware = {
        bluetooth = {
          enable = true;
          powerOnBoot = true;
        };

        opentabletdriver = {
          enable = true;
          daemon.enable = true;
        };
      };

      environment.systemPackages = with pkgs; [
        nixos-icons
        lm_sensors
        ffmpeg_6-full
        gnugrep
        dig
        unstable.eduvpn-client
      ];

      # This option defines the first version of NixOS you have installed on this particular machine,
      # and is used to maintain compatibility with application data (e.g. databases) created on older NixOS versions.
      #
      # Most users should NEVER change this value after the initial install, for any reason,
      # even if you've upgraded your system to a new NixOS release.
      #
      # This value does NOT affect the Nixpkgs version your packages and OS are pulled from,
      # so changing it will NOT upgrade your system. See:
      # https://nixos.org/manual/nixos/stable/#sec-upgrading
      #
      # This value being lower than the current NixOS release does NOT mean your system is
      # out of date, out of support, or vulnerable.
      #
      # Do NOT change this value unless you have manually inspected all the changes it would make to your configuration,
      # and migrated your data accordingly.
      #
      # For more information, see `man configuration.nix` or:
      # https://nixos.org/manual/nixos/stable/options#opt-system.stateVersion
      system.stateVersion = "24.11";

      home-manager.users.${config.flake.users.owner.username}.imports = [
        (
          { pkgs, ... }:
          {
            programs.mnemosyne.machine = "lkshrsch-workstation"; # sync shared facts

            home.packages = with pkgs; [
              pkg-config
              rustdesk
              osu-lazer
              gimp3

              # dev tools
              # nasm # nasm compiler
              # gnumake # GNU make
              # cmake
              # ninja
              # clang
              # clang-tools

              # dev virtualization
              # grub2
              # libisoburn
              # qemu

              # extra tools
              fio
            ];
          }
        )
      ];
    };
}
