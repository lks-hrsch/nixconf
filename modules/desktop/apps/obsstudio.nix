_: {
  flake.modules.homeManager.obsstudio =
    { pkgs, lib, ... }:
    lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      programs.obs-studio.enable = true;
    };
}
