{ config, ... }:
{
  flake.modules.homeManager.work =
    { ... }:
    {
      imports = with config.flake.modules.homeManager; [
        jetbrains
      ];
    };

  flake.modules.homeManager.base =
    { ... }:
    {
      imports = with config.flake.modules.homeManager; [
        antigravity-cli
        claude-code
        git
        gpg
        latex
        lazygit
        mcp
        podman
        skills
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
