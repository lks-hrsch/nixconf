# Automatic memory on top of the Mnemosyne MCP server (mcp/mnemosyne.nix): recent memories at session
# start, and observations distilled from the transcript after every turn. Logic in mnemosyne.py.
_: {
  flake.modules.homeManager.coding-agents =
    {
      config,
      pkgs,
      ...
    }:
    let
      inherit (config.programs.mnemosyne) runner;
      script = pkgs.runCommand "mnemosyne-hook.py" { } ''
        ${runner.python} ${./mnemosyne.test.py} ${./mnemosyne.py}
        cp ${./mnemosyne.py} $out
      '';
      hook = agent: event: {
        type = "command";
        command = "${runner} python ${script} ${agent} ${event}";
        timeout = 15;
      };
    in
    {
      programs = {
        claude-code.settings.hooks = {
          SessionStart = [
            {
              matcher = "startup|clear|compact";
              hooks = [ (hook "claude" "start") ];
            }
          ];
          Stop = [ { hooks = [ (hook "claude" "stop") ]; } ];
        };

        antigravity-cli.hooks.mnemosyne = {
          SessionStart = [ (hook "agy" "start") ];
          Stop = [ (hook "agy" "stop") ];
        };

        opencode.settings.plugins = [
          {
            package = "${./opencode/mnemosyne}";
            options.command = [
              "${runner}"
              "python"
              "${script}"
            ];
          }
        ];
      };
    };
}
