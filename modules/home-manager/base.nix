{ config, ... }:
{
  flake.modules.homeManager.work =
    { ... }:
    {
      imports = with config.flake.modules.homeManager; [
        jetbrains
      ];

      programs.coding-agents.work.enable = true;
    };

  flake.modules.homeManager.base =
    { ... }:
    {
      imports = with config.flake.modules.homeManager; [
        coding-agents
        git
        gpg
        latex
        lazygit
        podman
        sops
        ssh
        stylix
        tmux
        uv
        zsh
      ];

      programs.home-manager.enable = true;
    };
}
