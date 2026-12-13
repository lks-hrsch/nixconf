# CrowdSec firewall bouncer (server role: mercury, earth, deimos, phobos). Pulls
# the bans (community blocklist plus what mercury's CrowdSec detects in its
# Traefik log, hosts/mercury/stacks/crowdsec.nix) from the LAPI on mercury over
# wg0 and writes them into the nftables sets below. Fails open: with wg0 or
# CrowdSec down nothing is blocked, and it retries until the LAPI answers.
_: {
  flake.modules.nixos.crowdsec-bouncer =
    { config, lib, ... }:
    let
      # The host's open TCP ports only: WireGuard, NetBird (UDP) and the
      # trusted interfaces stay reachable for a banned IP, so a ban on the home
      # IP cannot cut the VPN. DNAT'd container ports (forward path) are not
      # matched here; mercury's netbird-proxy has its own bouncer.
      ports = lib.concatMapStringsSep ", " toString config.networking.firewall.allowedTCPPorts;
      # Table, set and chain names as the module's defaults, so the bouncer finds them.
      table = family: set: addrType: {
        inherit family;
        content = ''
          set ${set} {
            type ${addrType}
            flags timeout
          }
          chain ${set}-chain {
            type filter hook input priority filter; policy accept;
            tcp dport { ${ports} } ${family} saddr @${set} drop
          }
        '';
      };
    in
    {
      # One key for all servers, registered in mercury's CrowdSec as BOUNCER_KEY_firewall.
      sops.secrets."crowdsec/firewall-bouncer-key" = {
        sopsFile = ../../secrets/stacks-mercury.yaml;
        restartUnits = [ "crowdsec-firewall-bouncer.service" ];
        # The module's config script reads $CREDENTIALS_DIRECTORY/API_KEY_FILE (see below).
        path = lib.mkIf config.boot.isContainer "/run/secrets/crowdsec-firewall-bouncer/API_KEY_FILE";
      };

      services.crowdsec-firewall-bouncer = {
        enable = true;
        # The module's own rule drops every packet from a banned IP; ours above.
        createRulesets = false;
        secrets.apiKeyPath = config.sops.secrets."crowdsec/firewall-bouncer-key".path;
        settings.api_url = "http://10.10.1.1:8080";
      };

      networking.nftables.tables = {
        crowdsec = table "ip" "crowdsec-blacklists" "ipv4_addr";
        crowdsec6 = table "ip6" "crowdsec6-blacklists" "ipv6_addr";
      };

      # The module's register dir is owned by the crowdsec user, which only exists
      # with services.crowdsec; tmpfiles would fail on it. Unused with apiKeyPath.
      systemd.tmpfiles.settings."10-crowdsec-firewall-bouncer" = lib.mkForce { };

      # The LAPI comes up well after boot (hub updates): keep retrying.
      systemd.services.crowdsec-firewall-bouncer = {
        startLimitIntervalSec = 0;
        serviceConfig = {
          Restart = "on-failure";
          RestartSec = 30;
          # The Incus LXCs (deimos, phobos) blank LoadCredential (zzz-lxc-service.conf),
          # so the key is read straight from sops, as root: a DynamicUser cannot read it.
          DynamicUser = lib.mkIf config.boot.isContainer (lib.mkForce false);
        };
        environment = lib.mkIf config.boot.isContainer {
          CREDENTIALS_DIRECTORY = "/run/secrets/crowdsec-firewall-bouncer";
        };
      };
    };
}
