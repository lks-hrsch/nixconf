{ nixpkgs-unstable }:
_final: prev: {
  unstable = import nixpkgs-unstable {
    inherit (prev.stdenv.hostPlatform) system;
    inherit (prev) config;
    overlays = [
      # claude-code from the upstream release manifest when it is newer than nixpkgs-unstable's.
      # Bump: B=https://downloads.claude.ai/claude-code-releases; \
      #   curl -fsSL "$B/$(curl -fsSL $B/latest)/manifest.zst.json" -o overlays/claude-code-manifest.json
      (_: p: {
        claude-code =
          let
            manifest = p.lib.importJSON ./claude-code-manifest.json;
          in
          if p.lib.versionOlder p.claude-code.version manifest.version then
            p.claude-code.override { inherit manifest; }
          else
            p.claude-code;
      })
      # antigravity-cli from the upstream release manifest when it is newer than nixpkgs-unstable's.
      # Bump: B=https://storage.googleapis.com/antigravity-public/antigravity-cli; \
      #   curl -fsSL "$B/$(curl -fsSL $B/latest)/manifest.json" -o overlays/antigravity-cli-manifest.json
      (_: p: {
        antigravity-cli =
          let
            manifest = p.lib.importJSON ./antigravity-cli-manifest.json;
          in
          if p.lib.versionOlder p.antigravity-cli.version manifest.version then
            p.antigravity-cli.overrideAttrs (old: {
              passthru = old.passthru // {
                sources = {
                  inherit (manifest) version;
                  platforms = {
                    x86_64-linux = {
                      glibc = manifest.platforms.linux-x64;
                      musl = manifest.platforms.linux-x64-musl;
                    };
                    aarch64-linux = {
                      glibc = manifest.platforms.linux-arm;
                      musl = manifest.platforms.linux-arm-musl;
                    };
                    aarch64-darwin.libSystem = manifest.platforms.darwin-arm;
                    x86_64-darwin.libSystem = manifest.platforms.darwin-x64;
                  };
                };
              };
            })
          else
            p.antigravity-cli;
      })
      # opencode from the upstream release binaries when they are newer than nixpkgs-unstable's.
      # Bump: gh api repos/anomalyco/opencode/releases/latest \
      #   -q '{version: .tag_name[1:], digests: [.assets[] | {key: .name, value: .digest}] | from_entries}' \
      #   | jq . > overlays/opencode-manifest.json
      (_: p: {
        opencode =
          let
            manifest = p.lib.importJSON ./opencode-manifest.json;
            asset =
              {
                x86_64-linux = "opencode-linux-x64.tar.gz";
                aarch64-linux = "opencode-linux-arm64.tar.gz";
                aarch64-darwin = "opencode-darwin-arm64.zip";
              }
              .${p.stdenv.hostPlatform.system};
          in
          if p.lib.versionOlder p.opencode.version manifest.version then
            p.opencode.overrideAttrs {
              inherit (manifest) version;
              src = p.fetchurl {
                url = "https://github.com/anomalyco/opencode/releases/download/v${manifest.version}/${asset}";
                sha256 = p.lib.removePrefix "sha256:" manifest.digests.${asset};
              };
              sourceRoot = ".";
              bunDeps = null;
              nativeBuildInputs = [
                p.installShellFiles
                p.makeBinaryWrapper
                p.unzip
                p.writableTmpDirAsHomeHook
              ];
              patches = [ ];
              postPatch = "";
              configurePhase = "";
              # Laid out like a source build, so nixpkgs' installPhase (wrapper, completions) still applies. Releases
              # don't include the JSON schemas, so those stay at nixpkgs' version.
              buildPhase =
                p.lib.optionalString p.stdenv.hostPlatform.isLinux ''
                  patchelf --set-interpreter ${p.stdenv.cc.bintools.dynamicLinker} opencode
                ''
                + ''
                  mkdir -p packages/cli/dist/cli-release/bin
                  mv opencode packages/cli/dist/cli-release/bin/ # opencode uses $TMPDIR/opencode itself
                  install -Dm644 ${p.opencode}/share/theme.json services/site/public/v1/docs/theme.json
                  cd packages/cli
                  cp ${p.opencode}/share/{cli,config}.json .
                '';
            }
          else
            p.opencode;
      })
      # Obsidian's app:// onBeforeRequest handler reads `details.frame.origin`, but Electron leaves `frame`
      # undefined once the frame navigated or was destroyed -> "Cannot read properties of undefined
      # (reading 'origin')" main-process dialog. Drop when --replace-fail stops matching upstream.
      # Linux only: the darwin build unpacks a signed .app with no asar tool, and editing its asar breaks the signature.
      (_: p: {
        obsidian =
          if !p.stdenv.hostPlatform.isLinux then
            p.obsidian
          else
            p.obsidian.overrideAttrs (old: {
              preInstall = (old.preInstall or "") + ''
                asar extract resources/obsidian.asar obsidian-src
                substituteInPlace obsidian-src/main.js \
                  --replace-fail "C=d.origin," "C=d?.origin,"
                asar pack obsidian-src resources/obsidian.asar
              '';
            });
      })
    ];
  };
}
