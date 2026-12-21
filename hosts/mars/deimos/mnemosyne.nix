# Relay for the shared Mnemosyne database (modules/home-manager/coding-agents/mcp/mnemosyne.nix).
# It stores encrypted changes and has no key.
_: {
  gatusChecks.deimos =
    { deimosHttp, ok, ... }:
    [
      (deimosHttp "mnemosyne" "/healthz" ok)
    ];

  configurations.nixos."deimos".module =
    {
      config,
      pkgs,
      ...
    }:
    let
      inherit
        (import ../../../modules/home-manager/coding-agents/mcp/_mnemosyne-env.nix { inherit pkgs; })
        python
        settings
        ;
      dataDir = "/mnt/nvme-pool/apps/mnemosyne";
      backupDir = "${dataDir}/backups";

      environment = settings // {
        HOME = dataDir;
        MNEMOSYNE_DATA_DIR = dataDir;
      };

      hardening = {
        User = "apps";
        Group = "apps";
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        NoNewPrivileges = true;
        ReadWritePaths = [ dataDir ];
        IPAddressDeny = "any";
        IPAddressAllow = "localhost";
      };
    in
    {
      sops.secrets."mnemosyne/api-key" = {
        sopsFile = ../../../secrets/secrets-mars-deimos.yaml;
        owner = "apps";
        restartUnits = [ "mnemosyne.service" ];
      };

      systemd = {
        tmpfiles.rules = [
          "d ${dataDir} 0750 568 568 -"
          "d ${backupDir} 0750 568 568 -"
        ];

        services = {
          mnemosyne = {
            description = "Mnemosyne sync relay";
            wantedBy = [ "multi-user.target" ];
            after = [ "network.target" ];
            inherit environment;
            serviceConfig = hardening // {
              ExecStart = "${python}/bin/mnemosyne sync-serve --port 8765 --db-path ${dataDir}/mnemosyne.db --initialize-surface --api-key-file ${
                config.sops.secrets."mnemosyne/api-key".path
              }";
              Restart = "always";
              RestartSec = 5;
              MemoryMax = "2G";
            };
          };

          mnemosyne-backup = {
            description = "Daily backup of the Mnemosyne relay database";
            inherit environment;
            serviceConfig = hardening // {
              Type = "oneshot";
            };
            script = ''
              ${python}/bin/mnemosyne backup ${backupDir}
              ${pkgs.findutils}/bin/find ${backupDir} -maxdepth 1 -type f -name 'mnemosyne_backup_*' -mtime +14 -delete
            '';
          };
        };

        timers.mnemosyne-backup = {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = "*-*-* 03:30:00";
            Persistent = true;
          };
        };
      };

      services.traefik.routes.mnemosyne = {
        hosts = [ "mnemosyne.${config.networking.fqdn}" ];
        url = "http://127.0.0.1:8765";
        middlewares = [ "internal-ipallowlist" ];
      };
    };
}
