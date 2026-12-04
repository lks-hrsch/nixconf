_: {
  flake.modules.nixos.zfs = _: {
    boot = {
      initrd = {
        supportedFilesystems = [ "zfs" ];
      };
      supportedFilesystems = [ "zfs" ];
      zfs = {
        # 26.11's default is `versionOlder stateVersion "26.11"` (true for every
        # host here); pin false: forcing the import risks importing a pool last
        # used on another system.
        forceImportRoot = false;
      };
    };

    # ZFS services
    services.zfs = {
      autoScrub.enable = true;
      autoSnapshot = {
        enable = true;
        flags = "-k -p --utc";
      };
      trim.enable = true;
    };
  };
}
