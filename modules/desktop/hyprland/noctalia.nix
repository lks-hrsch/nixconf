{ inputs, config, ... }:
let
  inherit (config.repo.constants) location;
in
{
  flake.modules.homeManager.desktop-hyprland-noctalia =
    {
      lib,
      pkgs,
      osConfig,
      config,
      ...
    }:
    let
      inherit (osConfig.desktop.monitors) primary secondary;
      colors = config.lib.stylix.colors.withHashtag;
    in
    {
      imports = [
        inputs.noctalia.homeModules.default
      ];

      # Stable symlink so noctalia's wallpaper path survives rebuilds.
      # toString config.stylix.image gives a /nix/store/<hash>-... path that
      # changes on every rebuild; noctalia persists paths as runtime state
      # (wallpaper.last), so after a rebuild those persisted paths go stale.
      # A fixed symlink in the home dir breaks that cycle.
      home.file.".local/share/wallpaper/current.png".source = config.stylix.image;

      # Configure Noctalia Shell v5
      programs.noctalia = {
        enable = true;
        package = inputs.noctalia.packages.${pkgs.stdenv.hostPlatform.system}.default;

        # Stylix-driven palette (Catppuccin Mocha OLED base16 scheme from
        # modules/home-manager/stylix.nix), selected via theme.source = "custom".
        # Accents echo the cherry-blossom wallpaper (blossom / sky / train);
        # structural roles follow https://nix-community.github.io/stylix/styling.html
        # (base02/03 = selection/unfocused-border ramp, base08 = error).
        # Palette format 2 (src/theme/fixed_palette_json.cpp): a mode without a
        # `terminal` table is rejected and noctalia silently falls back to the
        # builtin palette. `light` is optional — it copies `dark` when absent.
        customPalettes.stylix = {
          version = 2;
          dark = {
            primary = colors.base0F; # flamingo — cherry-blossom accent (soft pastel by design)
            on_primary = colors.base00;
            secondary = colors.base07; # lavender — dusk sky; styleguide "light bg" slot, used as accent here
            on_secondary = colors.base00;
            tertiary = colors.base0D; # blue — the train
            on_tertiary = colors.base00;
            error = colors.base08; # red
            on_error = colors.base00;
            surface = colors.base00; # OLED black
            on_surface = colors.base05; # text
            surface_container = colors.base00;
            on_surface_variant = colors.base05;
            outline_variant = colors.base03; # surface1 — unfocused borders per styleguide
            shadow = colors.base00;
            hover = colors.base02; # surface0 — one ramp step above surface_container so hover is visible
            on_hover = colors.base05;
            # Standard base16 terminal mapping (as stylix uses for terminals);
            # black/white follow Catppuccin's surface1/surface2 ramp.
            terminal =
              let
                normal = {
                  black = colors.base03;
                  red = colors.base08;
                  green = colors.base0B;
                  yellow = colors.base0A;
                  blue = colors.base0D;
                  magenta = colors.base0E;
                  cyan = colors.base0C;
                  white = colors.base05;
                };
              in
              {
                inherit normal;
                bright = normal // {
                  black = colors.base04;
                  white = colors.base07;
                };
                foreground = colors.base05;
                background = colors.base00;
                cursor = colors.base06;
                cursor_text = colors.base00;
                selection_fg = colors.base05;
                selection_bg = colors.base02;
              };
          };
        };

        settings = {
          # ── Shell ────────────────────────────────────────────────────────────

          shell = {
            avatar_path = "${config.home.homeDirectory}/.face";
            clipboard_enabled = true;
            corner_radius_scale = 0.75;
            font_family = config.stylix.fonts.sansSerif.name;
            polkit_agent = true;
            settings_show_advanced = true;

            animation.enabled = false;
            greeter_sync.auto_sync = true;
            launcher.search_position = "top";

            panel = {
              control_center_placement = "floating";
              session_placement = "floating";
              session_position = "center";
              shadow = false;
              transparency_mode = "glass";
              wallpaper_placement = "floating";
              wallpaper_position = "center";
            };

            screen_corners.enabled = true;

            shadow.alpha = 0.0;
          };

          # ── Wallpaper ────────────────────────────────────────────────────────

          wallpaper =
            let
              stablePath = "${config.home.homeDirectory}/.local/share/wallpaper/current.png";
            in
            {
              enabled = true;
              directory = "${config.home.homeDirectory}/.local/share/wallpaper";
              # Stable path via home.file symlink above — survives rebuilds even
              # when noctalia persists wallpaper.last with the old path.
              default.path = stablePath;
              monitors = {
                ${primary}.path = stablePath;
              }
              // lib.optionalAttrs (secondary != null) {
                ${secondary}.path = stablePath;
              };
            };

          # ── Theme ────────────────────────────────────────────────────────────

          theme = {
            mode = "dark";
            source = "custom";
            custom_palette = "stylix";
            pure_black_dark = true;

            templates = {
              builtin_ids = [
                "ghostty"
                "hyprland"
                "qt"
              ];
              enable_builtin_templates = false;
              enable_community_templates = false;
            };
          };

          # ── Night Light ──────────────────────────────────────────────────────

          nightlight.enabled = true;

          brightness.sync_all_monitors = true;

          # ── Location ─────────────────────────────────────────────────────────

          location = {
            auto_locate = false;
            address = location;
          };

          # ── Idle ─────────────────────────────────────────────────────────────

          idle = {
            pre_action_fade_seconds = 5;
            behavior_order = [
              "screen-off"
              "lock"
            ];
            behavior = {
              "screen-off" = {
                timeout = 300;
                action = "screen_off";
                enabled = true;
              };
              lock = {
                timeout = 600;
                action = "lock";
                enabled = true;
              };
            };
          };

          # ── Weather ──────────────────────────────────────────────────────────
          # enabled defaults to true in v5 (config_types.h:902); set explicitly
          # since v5 is alpha and example.toml wrongly documents it as false.
          # Coordinates come from [location] above. unit: "imperial" = °F; any
          # other value = °C (struct default "metric"), so omit for Celsius.
          weather = {
            enabled = true;
            refresh_minutes = 30;
            effects = true; # animated rain/snow overlays in the weather panel
          };

          # ── Notifications ────────────────────────────────────────────────────

          notification.background_opacity = 0.75;

          # ── System Monitor ───────────────────────────────────────────────────

          system.monitor = {
            enabled = true;
            cpu_poll_seconds = 10;
            disk_poll_seconds = 10;
            gpu_poll_seconds = 10;
            memory_poll_seconds = 10;
            network_poll_seconds = 10;
          };

          # ── Control Center shortcuts ─────────────────────────────────────────

          control_center.shortcuts = [
            { type = "nightlight"; }
            { type = "bluetooth"; }
            { type = "wifi"; }
          ];

          # ── Bar ──────────────────────────────────────────────────────────────

          # Per-host overrides (osConfig.desktop.bar, modules/desktop/base.nix)
          # merge over these defaults — in practice just the `end` widget row.
          bar.main = lib.recursiveUpdate {
            position = "top";
            background_opacity = 0.0;
            capsule = true;
            capsule_border = "primary";
            capsule_fill = "surface";
            capsule_padding = 14.0;
            thickness = 24;
            radius = 32;
            padding = 8;
            margin_edge = 2;
            margin_ends = 0;
            shadow = false;

            start = [
              "control-center"
              "workspaces"
            ];
            center = [ "active_window" ];
            end = [
              "CPU"
              "ram"
              "temp"
              "gpu"
              "gpu-vram"
              "gpu-temperature"
              "network_rx"
              "network_tx"
              "tray"
              "caffeine"
              "date"
              "clock"
            ];

            monitor = {
              # Primary monitor — full bar from the main widget lists
              ${primary} = {
                enabled = true;
              };
            }
            // lib.optionalAttrs (secondary != null) {
              # Secondary (portrait) monitor — workspaces, plus weather/privacy
              # ported from a live GUI edit (2026-08-16)
              ${secondary} = {
                enabled = true;
                start = [ "weather" ];
                center = [ "workspaces" ];
                end = [ "privacy" ];
              };
            };
          } osConfig.desktop.bar;

          # ── Per-widget settings ──────────────────────────────────────────────
          widget = {
            "control-center".glyph = "snowflake";
            battery = {
              display_mode = "graphic";
              show_label = true;
            };
            CPU = {
              show_value = true;
              type = "sysmon";
              visualization = "none";
            };
            gpu = {
              show_value = true;
              stat = "gpu_usage";
              type = "sysmon";
              visualization = "none";
            };
            "gpu-temperature" = {
              glyph = "cpu-temperature";
              show_value = true;
              stat = "gpu_temp";
              type = "sysmon";
              visualization = "none";
            };
            "gpu-vram" = {
              show_value = true;
              stat = "gpu_vram";
              type = "sysmon";
              visualization = "none";
            };
            network_rx.visualization = "none";
            network_tx.visualization = "none";
            ram = {
              show_value = true;
              visualization = "none";
            };
            temp = {
              show_value = true;
              visualization = "none";
            };
            # max_length ported from a live GUI edit (2026-08-16)
            weather.max_length = 320;
            workspaces = {
              label_source = "name";
              max_label_chars = 3;
              style = "minimal";
            };
          };

          # ── Desktop widgets (disabled) ───────────────────────────────────────

          desktop_widgets.enabled = false;

          # ── Lockscreen widgets ───────────────────────────────────────────────

          lockscreen.monitors = [ primary ];

          lockscreen_widgets = {
            enabled = true;
            schema_version = 2;
            widget_order = [
              "lockscreen-login-box@${primary}"
            ]
            ++ lib.optionals (secondary != null) [ "lockscreen-login-box@${secondary}" ]
            ++ [
              "lockscreen-widget-0000000000000002"
              "lockscreen-widget-0000000000000003"
              "lockscreen-widget-0000000000000004"
              "lockscreen-widget-0000000000000005"
            ];

            grid = {
              cell_size = 64;
              major_interval = 4;
              visible = true;
            };

            # Per-host overrides (osConfig.desktop.lockscreen, modules/desktop/base.nix)
            # merge over these 2560x1440-primary defaults.
            widget = lib.recursiveUpdate (
              {
                # Login boxes — positions are monitor-geometry-specific
                "lockscreen-login-box@${primary}" = {
                  box_height = 0.0;
                  box_width = 0.0;
                  cx = 1280.0;
                  cy = 1317.0;
                  output = primary;
                  rotation = 0.0;
                  type = "login_box";
                };
              }
              // lib.optionalAttrs (secondary != null) {
                "lockscreen-login-box@${secondary}" = {
                  box_height = 0.0;
                  box_width = 0.0;
                  cx = 540.0;
                  cy = 1797.0;
                  output = secondary;
                  rotation = 0.0;
                  type = "login_box";
                };
              }
              // {
                "lockscreen-widget-0000000000000002" = {
                  box_height = 192.0;
                  box_width = 512.0;
                  cx = 1280.0;
                  cy = 560.0;
                  output = primary;
                  rotation = 0.0;
                  type = "weather";
                };
                "lockscreen-widget-0000000000000003" = {
                  box_height = 192.0;
                  box_width = 512.0;
                  cx = 1280.0;
                  cy = 240.0;
                  output = primary;
                  rotation = 0.0;
                  type = "clock";
                  settings.clock_style = "digital";
                };
                "lockscreen-widget-0000000000000004" = {
                  box_height = 192.0;
                  box_width = 512.0;
                  cx = 640.0;
                  cy = 240.0;
                  output = primary;
                  rotation = 0.0;
                  type = "sysmon";
                  settings = {
                    stat = "cpu_usage";
                    stat2 = "cpu_temp";
                  };
                };
                "lockscreen-widget-0000000000000005" = {
                  box_height = 448.0;
                  box_width = 704.0;
                  cx = 2016.0;
                  cy = 368.0;
                  output = primary;
                  rotation = 0.0;
                  type = "calendar";
                };
              }
            ) osConfig.desktop.lockscreen;
          };

          # ── Dock (disabled) ──────────────────────────────────────────────────

          dock.enabled = false;
        };
      };

      # Noctalia additions to Hyprland (lua config — see hyprland.nix)
      wayland.windowManager.hyprland.settings = {
        # Auto-start Noctalia via UWSM (keeps it in the compositor's app scope)
        on = [
          {
            _args = [
              "hyprland.start"
              (lib.generators.mkLuaInline ''
                function()
                  hl.exec_cmd("uwsm app -- noctalia")
                end'')
            ];
          }
        ];
        # Blur rule — v5 layer namespaces per official docs:
        # https://docs.noctalia.dev/v5/compositor-settings/hyprland/
        # ignore_alpha below the docs' 0.5: glass-mode panels render their
        # background at 0.55 alpha, leaving blur marginal at the 0.5 cutoff.
        layer_rule = [
          {
            name = "noctalia";
            match.namespace = "^noctalia-(bar-.+|notification|dock|panel|attached-panel|osd)$";
            blur = true;
            blur_popups = true;
            ignore_alpha = 0.2;
          }
        ];
        # The settings panel is an xdg window (not a layer surface) with an
        # opaque Surface background — force opacity so compositor blur applies
        window_rule = [
          {
            name = "noctalia-settings";
            match.class = "^dev\\.noctalia\\.Noctalia\\.Settings$";
            opacity = "0.9";
          }
        ];
      };
    };
}
