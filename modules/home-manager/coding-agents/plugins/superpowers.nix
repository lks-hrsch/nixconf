# https://github.com/obra/superpowers
_: {
  flake.modules.homeManager.coding-agents =
    { pkgs, ... }:
    let
      inherit (import ../../../../overlays/claude-plugin-sources.nix pkgs) superpowers;

      # Ship only .antigravity-plugin, assets and skills (drops contributor AGENTS.md and other adapters).
      superpowers-agy = pkgs.runCommand "superpowers-agy-plugin" { } ''
        mkdir -p $out/.antigravity-plugin
        cp ${superpowers}/.antigravity-plugin/plugin.json $out/.antigravity-plugin/plugin.json
        cp -r ${superpowers}/assets $out/assets
        cp -r ${superpowers}/skills $out/skills
        chmod -R u+w $out/skills
        # Upstream still names older agy tools (write_to_file/replace_file_content, no todo tool).
        # --replace-fail breaks the build if upstream updates this file.
        substituteInPlace $out/skills/using-superpowers/references/antigravity-tools.md \
          --replace-fail \
            '| Task tracking ("create a todo", "mark complete") | a **task artifact** — `write_to_file` with `IsArtifact: true` and `ArtifactType: "task"` (see [Task tracking](#task-tracking)). **Not** `manage_task`, which manages background processes. |

        ## Task tracking

        Antigravity has **no todo tool** (`manage_task` manages background
        processes — `list`/`kill`/`status`/`send_input` — it is *not* a checklist). When a
        skill says to create a todo list or track tasks, maintain a **task artifact**: a
        markdown checklist saved with `write_to_file` (`IsArtifact: true`,
        `ArtifactMetadata.ArtifactType: "task"`), edited with `replace_file_content` /
        `multi_replace_file_content` as you go.

        At the start of any multi-step task, create the task artifact listing every step of
        your plan. As you complete each step, edit the artifact to mark it done (`- [x]`).
        If the plan changes, update the checklist. Keep it current — it is your source of
        truth for what remains; once the conversation gets long, re-read it before starting
        each step.' \
            '| Task tracking ("create a todo", "mark complete") | `update_steps` for the live checklist (see [Task tracking](#task-tracking)). **Not** `manage_task`, which manages background processes. |
        | File write / edit | `write_file` / `edit_file` (not `write_to_file` or `replace_file_content`) |

        ## Task tracking

        Use `update_steps` for task checklists (`manage_task` manages background
        processes — `list`/`kill`/`status`/`send_input` — it is *not* a checklist).
        Always send the full step list with statuses (`pending`, `in_progress`, `done`,
        `skipped`, `failed`). For standalone persistent plans or reports, write an
        artifact with `write_file` (`ArtifactMetadata`) and update it with `edit_file`.'
      '';
    in
    {
      programs = {
        claude-code = {
          marketplaces.superpowers = superpowers;
          plugins.superpowers = superpowers;
        };
        antigravity-cli.plugins.superpowers = superpowers-agy;
        opencode.settings.plugins = [ "${superpowers}" ];
        agent-rules.superpowers = ''
          # Superpowers: plan and spec locations
          - Save plans to `.superpowers/plans/YYYY-MM-DD-<feature-name>.md` and specs to `docs/specs/YYYY-MM-DD-<topic>-design.md`, not under `docs/superpowers/`.
          - Leave both uncommitted unless the user asks.
        '';
      };
    };
}
