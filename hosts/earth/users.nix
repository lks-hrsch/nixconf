_: {
  configurations.nixos."earth".module =
    { config, ... }:
    {
      # Console login (netcup SCP) when SSH and wg0 are both down.
      sops.secrets."root-password-hash" = {
        sopsFile = ../../secrets/secrets-earth.yaml;
        neededForUsers = true;
        owner = "root";
        group = "root";
        mode = "0400";
      };

      users.users.root.hashedPasswordFile = config.sops.secrets."root-password-hash".path;
    };
}
