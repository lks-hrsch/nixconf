_: {
  gatusChecks.mercury =
    { web, reachable, ... }:
    [
      (web "mercury" "traefik-mercury" "https://traefik.mercury.lukashirsch.de/" reachable)
    ];

  configurations.nixos."mercury".module = {
    traefik.sopsFile = ../../secrets/stacks-mercury.yaml;

    services.traefik = {
      staticConfigOptions = {
        entryPoints = {
          websecure.transport.respondingTimeouts = {
            readTimeout = "0s";
            writeTimeout = "0s";
            idleTimeout = "60s";
          };
          mqtts = {
            address = ":8883";
            transport.respondingTimeouts = {
              readTimeout = "0s";
              writeTimeout = "0s";
              idleTimeout = "60s";
            };
          };
        };
        serversTransport.forwardingTimeouts = {
          responseHeaderTimeout = "0s";
          idleConnTimeout = "0s";
        };
        certificatesResolvers.letsencrypt.acme.dnsChallenge.propagation.delayBeforeChecks = "20s";
      };
      dynamicConfigOptions = {
        # Admin UIs: wg0, NetBird (wt0) and the proxy bridge.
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
