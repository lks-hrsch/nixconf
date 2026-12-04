_: {
  flake.modules.nixos.avahi =
    { lib, config, ... }:
    {
      services = {
        avahi = {
          # Only enable Avahi on non-container systems (not in LXC/Docker)
          enable = lib.mkDefault (!config.boot.isContainer);

          # Publish this host's hostname and addresses via mDNS so that
          # <hostname>.local resolves from other machines on the LAN.
          # Gated on !isContainer for the same reason as avahi.enable above.
          settings.publish = lib.mkIf (!config.boot.isContainer) {
            "disable-publishing" = false;
            publish-addresses = true;
            publish-workstation = true;
          };

          nssmdns4 = lib.mkIf (!config.boot.isContainer) true;
        };

        # When avahi owns mDNS, prevent systemd-resolved from running a competing
        # mDNS responder (which causes intermittent .local resolution failures).
        resolved = lib.mkIf config.services.avahi.enable {
          settings.Resolve = {
            MulticastDNS = "no";
            LLMNR = "no";
          };
        };
      };
    };
}
