top: {
  configurations.nixos."lkshrsch-workstation".module =
    { pkgs, ... }:
    let
      # eframe dlopens its windowing/GL backends at runtime instead of linking them.
      guiLibs = with pkgs; [
        libGL
        libxkbcommon
        wayland
        libx11
        libxcursor
        libxi
        libxrandr
      ];

      zensmu = pkgs.rustPlatform.buildRustPackage (finalAttrs: {
        pname = "zensmu";
        version = "0.8.0";

        src = pkgs.fetchFromGitHub {
          owner = "brauliobo";
          repo = "zensmu";
          tag = "v${finalAttrs.version}";
          hash = "sha256-IxWZ3kKO3ZMEDbddXP/taRwXqoOqEGf6etLB3p7ehBI=";
        };

        cargoHash = "sha256-JxCSxBYyF1doSrkTargYKyoB22LOBr/s5qaT4bAupWs=";

        nativeBuildInputs = [ pkgs.makeWrapper ];

        # Runs /bin/bash -n on distro packaging hooks; no /bin/bash in the sandbox.
        checkFlags = [
          "--skip=driver::tests::thin_packaging_hooks_are_consistent_valid_shell_and_delegate_to_zensmu"
        ];

        postFixup = ''
          wrapProgram $out/bin/zensmu-gui \
            --prefix LD_LIBRARY_PATH : ${pkgs.lib.makeLibraryPath guiLibs}
        '';

        meta = {
          description = "AMD Ryzen SMU control and telemetry (CLI, TUI, GUI)";
          homepage = "https://github.com/brauliobo/zensmu";
          license = pkgs.lib.licenses.mit;
          platforms = [ "x86_64-linux" ];
          mainProgram = "zensmu";
        };
      });
    in
    {
      # Swaps in the ryzen_smu >= 0.3.0 driver zensmu needs (see overlays/ryzen-smu.nix).
      nixpkgs.overlays = [ top.config.repo.overlays.ryzen-smu ];
      hardware.cpu.amd.ryzen-smu.enable = true;

      # zensmu-gui elevates via pkexec, which is opt-in on 26.11.
      security.polkit.enablePkexecWrapper = true;

      # System-wide so `sudo zensmu` and pkexec (zensmu-gui) resolve it.
      # Not wired: `zensmu driver install` (DKMS) and `persist save` (writes /usr/lib/systemd).
      environment.systemPackages = [ zensmu ];
    };
}
