# The hooks of graphify's Claude plugin (hooks/hooks.json), on the uv-installed CLI (skills/graphify.nix)
# instead of uvx. They nudge toward `graphify query` when the repo has a graphify-out/graph.json, never block
# (GRAPHIFY_HOOK_STRICT unset), and fail open; compact resets the per-session nudge budget.
_: {
  flake.modules.homeManager.coding-agents =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      # Absolute path, as `graphify install` writes.
      graphify = "${config.home.homeDirectory}/.local/bin/graphify";
      hook = matcher: verb: {
        inherit matcher;
        hooks = [
          {
            type = "command";
            command = "${graphify} hook-guard ${verb}";
            timeout = 10;
          }
        ];
      };

      # agy's PreToolUse can't pass text to the model, so this runs before each model call: it replays the
      # tool calls just made as Claude's Bash/Read and injects the first nudge. agy greps through
      # run_command, and has no compaction event to reset the budget on.
      agyHook = pkgs.writeShellApplication {
        name = "graphify-agy-hook";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.jq
        ];
        text = ''
          input=$(cat)
          cwd=$(jq -r '.cwd // .workspacePaths[0] // empty' <<<"$input")
          transcript=$(jq -r 'select(.invocationNum > 0) | .transcriptPath // empty' <<<"$input")
          session=$(jq -r '.conversationId // empty' <<<"$input")
          nudge=""
          if [[ -x ${graphify} && -f $cwd/graphify-out/graph.json && -f $transcript ]]; then
            cd "$cwd"
            while IFS=$'\t' read -r kind call; do
              nudge=$(${graphify} hook-guard "$kind" <<<"$call" | jq -r '.hookSpecificOutput.additionalContext // empty') || nudge=""
              [[ -z $nudge ]] || break
            done < <(tac "$transcript" | jq -nr --arg session "$session" --arg cwd "$cwd" '
              # transcript.jsonl holds each argument JSON-encoded, quotes included
              def unquote: . as $raw | (try fromjson catch $raw) | if type == "string" then . else $raw end;
              first(inputs | select(.type == "PLANNER_RESPONSE")) | .tool_calls[]?
              | if .name == "run_command" then ["search", "Bash", {command: (.args.CommandLine | unquote)}]
                elif .name == "read_file" then ["read", "Read", {file_path: (.args.Path | unquote)}]
                else empty end
              | .[0] + "\t" + ({session_id: $session, cwd: $cwd, tool_name: .[1], tool_input: .[2]} | tojson)')
          fi
          jq -n --arg nudge "$nudge" \
            'if $nudge == "" then {} else {injectSteps: [{systemMessage: {systemMessage: $nudge}}]} end'
        '';
      };
    in
    {
      programs = {
        claude-code.settings.hooks = {
          PreToolUse = [
            (hook "Bash|Grep" "search")
            (hook "Read|Glob" "read")
          ];
          SessionStart = [ (hook "compact" "compact") ];
        };

        antigravity-cli.hooks.graphify.PreInvocation = [
          {
            type = "command";
            command = lib.getExe agyHook;
            timeout = 10;
          }
        ];

        opencode.settings.plugins = [
          {
            package = "${./opencode/graphify}";
            options.command = graphify;
          }
        ];
      };
    };
}
