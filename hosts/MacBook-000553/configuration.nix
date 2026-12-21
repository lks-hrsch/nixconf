{ config, ... }:
{
  configurations.darwin."MacBook-000553".module =
    { ... }:
    {
      imports = with config.flake.modules.darwin; [
        base
        podman
        netbird
        work
        tether
      ];

      networking.hostName = "MacBook-000553";

      home-manager.users.${config.flake.users.owner.username}.programs.mnemosyne.machine =
        "MacBook-000553"; # sync shared facts
    };
}
