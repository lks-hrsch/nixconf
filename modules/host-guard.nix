# Refuse to switch a machine to another host's configuration.
_: {
  flake.modules.nixos.hostGuard =
    { config, ... }:
    {
      # Runs before switch-to-configuration touches anything, the bootloader included.
      # nixos and nixos-installer are the fresh-install and nixos-anywhere kexec names.
      system.preSwitchChecks.hostGuard = ''
        current=$(cat /proc/sys/kernel/hostname 2>/dev/null || true)
        if [ -n "$current" ] && [ "$current" != nixos ] && [ "$current" != nixos-installer ] && [ "$current" != "${config.networking.hostName}" ]; then
          echo "host-guard: refusing to $2 ${config.networking.hostName} on $current." >&2
          echo "host-guard: to rename on purpose: sudo hostname ${config.networking.hostName}, then retry." >&2
          exit 1
        fi
      '';
    };

  flake.modules.darwin.hostGuard =
    { config, lib, ... }:
    {
      # preActivation runs first in nix-darwin's activate script, before Homebrew's cleanup.
      system.activationScripts.preActivation.text = lib.mkIf (config.networking.localHostName != null) ''
        current=$(/usr/sbin/scutil --get LocalHostName 2>/dev/null || true)
        if [ -n "$current" ] && [ "$current" != "${config.networking.localHostName}" ]; then
          echo "host-guard: refusing to activate ${config.networking.localHostName} on $current." >&2
          echo "host-guard: to rename on purpose: sudo scutil --set LocalHostName ${config.networking.localHostName}, then retry." >&2
          exit 1
        fi
      '';
    };
}
