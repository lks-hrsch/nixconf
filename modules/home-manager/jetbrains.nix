_: {
  flake.modules.homeManager.jetbrains =
    { pkgs, ... }:
    {
      home.packages = with pkgs; [
        jetbrains.gateway

        jetbrains.datagrip

        # https://nixos.wiki/wiki/Android
        # android-studio
      ];
    };
}
