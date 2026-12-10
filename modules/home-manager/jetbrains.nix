_: {
  flake.modules.homeManager.jetbrains =
    { pkgs, ... }:
    {
      home.packages = with pkgs; [
        jetbrains-gateway

        datagrip

        # https://nixos.wiki/wiki/Android
        # android-studio
      ];
    };
}
