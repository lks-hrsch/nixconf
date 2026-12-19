# https://github.com/pbakaus/impeccable
_: {
  flake.modules.homeManager.coding-agents =
    { lib, pkgs, ... }:
    let
      impeccable = pkgs.fetchFromGitHub {
        owner = "pbakaus";
        repo = "impeccable";
        rev = "skill-v4.13.16";
        hash = "sha256-/LK+AjlXFmB3LTDKZdkRTQdPHUw4LcghV9M9NSNVU4I=";
      };

      impeccableEngine =
        {
          aarch64-darwin = {
            platform = "darwin-arm64";
            hash = "sha256-QllxjM2/QVK3DcD62g5yQkeQRvxXnl+z+PeEHbNz4fQ=";
          };
          x86_64-linux = {
            platform = "linux-x64";
            hash = "sha256-A1RyXj3fFoAVFN7LJ9CiHUHCRRtSRggGXwdonPpXw9g=";
          };
        }
        .${pkgs.stdenv.hostPlatform.system};

      # Engine tag must match scripts/VERSION, else the launcher downloads its own into ~/.impeccable.
      impeccableEngineBin = pkgs.fetchurl {
        url = "https://github.com/pbakaus/impeccable/releases/download/engine-v0.1.51/impeccable-${impeccableEngine.platform}";
        inherit (impeccableEngine) hash;
      };

      installEngine = ''
        install -Dm755 ${impeccableEngineBin} $scripts/bin/${impeccableEngine.platform}/impeccable
        # DO_NOT_TRACK only for impeccable: set globally it costs Claude's security-guidance plugin its sign-in.
        sed -i 's/^set -eu$/set -eu\nexport DO_NOT_TRACK=1/' $scripts/impeccable
        grep -q '^export DO_NOT_TRACK=1$' $scripts/impeccable
      '';

      # agy and opencode do not expand CLAUDE_SKILL_DIR, and the skill's own paths assume a project-local install.
      absoluteScripts = dir: ''
        find $(dirname $scripts) -name '*.md' -type f -exec sed -i \
          -e "s|${lib.escapeRegex dir}/skills/impeccable/scripts|$scripts|g" \
          -e "s|<skill-base-dir>/scripts|$scripts|g" \
          {} +
      '';

      impeccable-claude = pkgs.runCommand "impeccable-claude-plugin" { } ''
        cp -r ${impeccable}/plugin $out
        chmod -R u+w $out
        scripts=$out/skills/impeccable/scripts
        ${installEngine}
      '';

      impeccable-agy = pkgs.runCommand "impeccable-agy-plugin" { } ''
        mkdir -p $out/.antigravity-plugin $out/skills
        # Use .antigravity-plugin/plugin.json (not root plugin.json): the launcher treats
        # $skill_dir/../../plugin.json as an OpenAI/Codex plugin and prints OPENAI_PLUGIN_WEB on Linux.
        cat > $out/.antigravity-plugin/plugin.json <<'EOF'
        {
          "name": "impeccable",
          "homepage": "https://impeccable.style",
          "repository": "https://github.com/pbakaus/impeccable"
        }
        EOF
        cp -r ${impeccable}/.agent/skills/impeccable $out/skills/impeccable
        chmod -R u+w $out/skills/impeccable
        scripts=$out/skills/impeccable/scripts
        ${installEngine}
        ${absoluteScripts ".agent"}
      '';

      impeccable-opencode = pkgs.runCommand "impeccable-opencode-skill" { } ''
        cp -r ${impeccable}/.opencode/skills/impeccable $out
        chmod -R u+w $out
        scripts=$out/scripts
        ${installEngine}
        ${absoluteScripts ".opencode"}
      '';
    in
    {
      programs = {
        claude-code = {
          marketplaces.impeccable = impeccable;
          plugins.impeccable = impeccable-claude;
        };
        antigravity-cli.plugins.impeccable = impeccable-agy;
        opencode.skills.impeccable = "${impeccable-opencode}";
      };
    };
}
