outer: {
  configurations.nixos."lkshrsch-workstation".module = {
    imports = [ outer.config.flake.modules.nixos.home-nas-mounts ];

    homeNasMountsSMB.enable = true;

    # NFS beside the SMB share until the OpenVAD small-file benchmark picks one.
    # The export allows only 192.168.1.40 (wired enp10s0)
    homeNasMountsNFS = {
      enable = true;
      shares = [ "datasets" ];
    };
  };
}
