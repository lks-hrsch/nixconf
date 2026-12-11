{ inputs, ... }:
{
  # Merges into the shared Linux desktop module (workstation + thinkpad).
  flake.modules.nixos.desktop =
    { pkgs, ... }:
    {
      # FHS variant so MCP servers launched via npx/uvx/docker resolve.
      environment.systemPackages = [
        inputs.claude-desktop.packages.${pkgs.stdenv.hostPlatform.system}.claude-desktop-fhs
      ];

      # Chromium only auto-picks libsecret on GNOME/KDE-like desktops; on Hyprland it
      # falls back to the plaintext "basic" store. The upstream launcher maps this var.
      environment.sessionVariables.CLAUDE_PASSWORD_STORE = "gnome-libsecret";
    };
}
