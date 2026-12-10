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
