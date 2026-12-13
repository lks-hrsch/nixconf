_: {
  gatusChecks.earth =
    { web, reachable, ... }:
    [
      (web "earth" "traefik-earth" "https://traefik.earth.lukashirsch.de/" reachable)
    ];

  configurations.nixos."earth".module = {
    traefik.sopsFile = ../../secrets/stacks-earth.yaml;

    services.traefik = {
      staticConfigOptions.certificatesResolvers.letsencrypt.acme.dnsChallenge.propagation.delayBeforeChecks =
        "20s";
      dynamicConfigOptions = {
        # Admin UIs and the test slot: wg0, NetBird (wt0) and the proxy bridge.
        http.middlewares.internal-ipallowlist.ipAllowList.sourceRange = [
          "10.10.1.0/24" # wg0
          "10.10.10.0/24" # wt0
          "172.30.0.0/24" # proxy bridge
        ];
        tls.options.default.minVersion = "VersionTLS12";
      };
    };
  };
}
