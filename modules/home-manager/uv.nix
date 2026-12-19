_: {
  # `programs.uv.tool.packages` from every module concatenates (also set in
  # modules/home-manager/coding-agents/skills/graphify.nix, currently `graphifyy`), so the final
  # install set is the union across every module the `base` aggregator imports.
  flake.modules.homeManager.uv = _: {
    # Hugging Face Hub CLI — installs the `hf` command (`hf auth login`, `hf download`, ...).
    # https://huggingface.co/docs/huggingface_hub/guides/cli
    programs.uv = {
      enable = true;
      tool = {
        packages = [
          "huggingface_hub"
          "kaggle"
        ];
        prune = true;
      };
    };

    # Upstream programs.uv installs tool shims in ~/.local/bin but never adds it to PATH.
    home.sessionPath = [ "$HOME/.local/bin" ];
  };
}
