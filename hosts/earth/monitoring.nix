_: {
  # Earth's own Gatus check. The Gatus module itself is modules/nixos/gatus.nix.
  gatusChecks.earth =
    { web, reachable, ... }:
    [
      (web "meta" "gatus-earth" "https://gatus.earth.lukashirsch.de" reachable)
    ];

  configurations.nixos."earth".module = {
    gatus.sopsFile = ../../secrets/stacks-earth.yaml;

    # Public DNS sends *.deimos.mars to mercury (netbird proxy), which has no
    # prometheus or loki route; pin Alloy's push targets to deimos over wg0.
    networking.hosts."10.10.1.18" = [
      "prometheus.deimos.mars.lukashirsch.de"
      "loki.deimos.mars.lukashirsch.de"
    ];
  };
}
