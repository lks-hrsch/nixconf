#!/usr/bin/env zsh
# agy status line: same look as Claude Code's, by translating agy's JSON and handing it to that script.
# agy sends no line counts, so that part is left out.
# https://antigravity.google/docs/cli/statusline.md

# CLAUDE_CONFIG_DIR below keeps Claude's [PONYTAIL] badge out of agy's line.
# agy has one quota bucket set for Gemini and one for the other models ("3p").
jq '
  (if (.model.id // "" | test("gemini"; "i")) then "gemini" else "3p" end) as $family
  | def window($name): .quota["\($family)-\($name)"]
      | if .remaining_fraction == null then null else {
          used_percentage: ((1 - .remaining_fraction) * 100),
          resets_at: (if .reset_in_seconds then now + .reset_in_seconds else null end)
        } end;
  {
    model, context_window, workspace, cwd,
    effort: {level: .model.effort},
    cost: {total_cost_usd: .cost.total_usd},
    rate_limits: {five_hour: window("5h"), seven_day: window("weekly")}
  }
' | CLAUDE_CONFIG_DIR="$HOME/.gemini/antigravity-cli" zsh "$HOME/.claude/statusline-command.sh"
