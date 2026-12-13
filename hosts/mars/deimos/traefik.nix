_: {
  gatusChecks.deimos =
    { deimosHttp, ok, ... }:
    [
      # ok, not reachable: a 403 from internal-ipallowlist must fail the check.
      (deimosHttp "traefik" "/dashboard/" ok)
    ];

  configurations.nixos."deimos".module = {
    traefik.sopsFile = ../../../secrets/stacks-mars-deimos.yaml;

    services.traefik = {
      staticConfigOptions = {
        certificatesResolvers.letsencrypt.acme.dnsChallenge.propagation = {
          # The router's DNS Override sends every LAN port-53 query to
          # Blocky, so lego's direct check against Cloudflare's
          # nameservers gets REFUSED and times out. Skip it and wait;
          # Let's Encrypt still validates from the internet.
          disableChecks = true;
          delayBeforeChecks = "60s";
        };
      };
      # Combined allowlist for UIs without their own login.
      dynamicConfigOptions.http.middlewares.internal-ipallowlist.ipAllowList.sourceRange = [
        "192.168.1.0/24" # local
        "10.10.1.0/24" # wg0
        "10.10.10.0/24" # wt0
        "172.30.0.0/24" # proxy bridge
      ];
    };
  };
}
