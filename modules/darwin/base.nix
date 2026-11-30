{
  config,
  self,
  inputs,
  ...
}:
let
  inherit (config.repo) overlays;
  revision = self.rev or self.dirtyRev or null;
in
{
  flake.modules.darwin.base =
    { ... }:
    {
      imports = [
        config.flake.modules.darwin.onepassword
        config.flake.modules.darwin.homebrew
        config.flake.modules.darwin.hostGuard
        config.flake.modules.darwin.nixvim
        config.flake.modules.darwin.lazygit
        config.flake.modules.darwin.time
        config.flake.modules.darwin.users
        config.flake.modules.darwin.sops
        config.flake.modules.darwin.ssh
        config.flake.modules.darwin.zsh

        config.flake.modules.darwin.homeManager

        inputs.nixvim.nixDarwinModules.nixvim
        inputs.sops-nix.darwinModules.sops
      ]
      ++ [
        (
          { config, lib, ... }:
          {
            nixpkgs = {
              hostPlatform = lib.mkDefault "aarch64-darwin";
              config.allowUnfree = lib.mkDefault true;
              overlays = [
                overlays.unstable
                overlays.firefox-addons
                overlays.nix4vscode
              ];
            };

            security.pam.services.sudo_local = {
              touchIdAuth = true;
              watchIdAuth = true;
              reattach = true; # pam_reattach: Touch ID also works for sudo inside tmux
            };

            networking = {
              applicationFirewall = {
                enable = true;
                enableStealthMode = true;
              };

              computerName = lib.mkDefault config.networking.hostName;
              localHostName = lib.mkDefault config.networking.hostName;
            };

            # this will allow you to use nix-darwin with Determinate.
            nix.enable = false;

            system = {
              configurationRevision = revision;
              stateVersion = 6;

              defaults = {
                CustomUserPreferences = {
                  "com.apple.desktopservices" = {
                    DSDontWriteNetworkStores = true;
                    DSDontWriteUSBStores = true;
                  };
                };
                dock = {
                  expose-group-apps = true;
                  launchanim = false;
                  mru-spaces = false;
                  show-recents = true;
                  tilesize = 36;
                  magnification = false;
                  persistent-apps = [
                    { app = "/System/Applications/Apps.app"; }
                    { app = "/Applications/Safari.app"; }
                    { app = "/Applications/Firefox.app"; }
                    { app = "/System/Applications/Mail.app"; }
                    { app = "/System/Applications/Siri AI.app"; }
                    { app = "/Applications/Claude.app"; }
                    { app = "/System/Applications/Utilities/Activity Monitor.app"; }
                    { app = "/System/Applications/System Settings.app"; }
                  ];
                };
                finder = {
                  AppleShowAllFiles = true;
                  AppleShowAllExtensions = true;
                  FXEnableExtensionChangeWarning = false;
                  FXPreferredViewStyle = "Nlsv";
                  FXRemoveOldTrashItems = true;
                  ShowPathbar = true;
                  ShowStatusBar = true;
                  _FXShowPosixPathInTitle = true;
                  _FXSortFoldersFirst = true;
                  FXDefaultSearchScope = "SCcf"; # search the current folder
                };
                loginwindow = {
                  DisableConsoleAccess = true;
                  GuestEnabled = false;
                };
                NSGlobalDomain = {
                  AppleInterfaceStyle = "Dark";
                  AppleMeasurementUnits = "Centimeters";
                  AppleShowAllExtensions = true;
                  AppleShowAllFiles = true;
                  AppleShowScrollBars = "WhenScrolling";
                  AppleTemperatureUnit = "Celsius";
                  _HIHideMenuBar = false;
                };
                spaces.spans-displays = false;
                smb.NetBIOSName = lib.mkDefault config.networking.hostName;
                universalaccess.reduceMotion = true;
                WindowManager = {
                  EnableStandardClickToShowDesktop = false;
                };
              };
            };
          }
        )
      ];
    };
}
