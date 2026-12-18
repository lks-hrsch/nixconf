outer: {
  configurations.nixos."lkshrsch-thinkpad-e590".module = {
    imports = [ outer.config.flake.modules.nixos.home-nas-mounts ];

    homeNasMountsSMB.enable = true;
  };
}
