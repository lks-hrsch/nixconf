# Models that run the local `claude` with the work login from ../claude-code/work.nix.
_: {
  flake.modules.homeManager.coding-agents =
    { config, lib, ... }:
    let
      workClaude = modelID: {
        inherit modelID;
        name = "Claude ${modelID} (work)";
        settings.configDir = "~/.claude-work";
      };
    in
    {
      config = lib.mkIf config.programs.coding-agents.work.enable {
        programs.opencode.settings.providers.claude-agent.models = {
          work-opus = workClaude "opus";
          work-sonnet = workClaude "sonnet";
        };
      };
    };
}
