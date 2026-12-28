{ config, pkgs, lib, ... }:

let
  riftToggleStack = pkgs.writeShellScript "rift-toggle-stack" ''
    mode="$(/opt/homebrew/bin/rift-cli query workspaces | ${pkgs.jq}/bin/jq -r '([.[] | select(.is_focused)] + [.[] | select(.is_active)])[0].layout_mode // empty')"
    if [ "$mode" = "stack" ]; then
      exec /opt/homebrew/bin/rift-cli execute workspace set-layout traditional
    else
      exec /opt/homebrew/bin/rift-cli execute workspace set-layout stack
    fi
  '';

  riftTileOrFlip = pkgs.writeShellScript "rift-tile-or-flip" ''
    mode="$(/opt/homebrew/bin/rift-cli query workspaces | ${pkgs.jq}/bin/jq -r '([.[] | select(.is_focused)] + [.[] | select(.is_active)])[0].layout_mode // empty')"
    if [ "$mode" = "stack" ]; then
      exec /opt/homebrew/bin/rift-cli execute workspace set-layout traditional
    else
      exec /opt/homebrew/bin/rift-cli execute layout toggle-orientation
    fi
  '';

  riftCycleWindow = pkgs.writeShellScript "rift-cycle-window" ''
    dir="''${1:-next}"
    target="$(/opt/homebrew/bin/rift-cli query workspaces | ${pkgs.jq}/bin/jq -r --arg dir "$dir" '
      ([.[] | select(.is_focused)] + [.[] | select(.is_active)])[0].windows // []
      | length as $n
      | if $n < 2 then empty else
          (to_entries | map(select(.value.is_focused)) | .[0].key // 0) as $i
          | (if $dir == "prev" then ($i - 1 + $n) % $n else ($i + 1) % $n end) as $next
          | .[$next]
          | "\(.id | tojson)\t\(.window_server_id // "")"
        end
    ')"
    [ -n "$target" ] || exit 0
    wid="$(printf '%s' "$target" | cut -f1)"
    wsid="$(printf '%s' "$target" | cut -f2)"
    if [ -n "$wsid" ]; then
      exec /opt/homebrew/bin/rift-cli execute window focus --window-id "$wid" --window-server-id "$wsid"
    else
      exec /opt/homebrew/bin/rift-cli execute window focus --window-id "$wid"
    fi
  '';
in
{
  config = lib.mkIf pkgs.stdenv.isDarwin {
    # Start Rift at login. Mirrors the plist `rift service install` writes and
    # keeps its label, so `rift service restart|stop` act on this agent.
    # Accessibility is granted to Rift.app; launching the bundle binary
    # directly keeps Rift, not the terminal, as the responsible process.
    launchd.agents.rift = {
      enable = true;
      config = {
        Label = "git.acsandmann.rift";
        ProgramArguments = [ "/opt/homebrew/opt/rift/Rift.app/Contents/MacOS/rift" ];
        EnvironmentVariables = {
          LANG = "en_US.UTF-8";
          PATH = "${config.home.profileDirectory}/bin:/opt/homebrew/bin:/opt/homebrew/sbin:/usr/bin:/bin:/usr/sbin:/sbin";
          RUST_LOG = "error,warn,info";
        };
        RunAtLoad = true;
        # Restart after a crash, but stay stopped after quitting from the menu bar.
        KeepAlive = {
          SuccessfulExit = false;
          Crashed = true;
        };
        ProcessType = "Interactive";
        LimitLoadToSessionType = "Aqua";
        Nice = -20;
        StandardOutPath = "${config.home.homeDirectory}/Library/Logs/rift.out.log";
        StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/rift.err.log";
      };
    };

    xdg.configFile."rift/config.toml".text = ''
      [settings]
      animate = false
      default_disable = false

      focus_follows_mouse = false
      mouse_follows_focus = false
      mouse_hides_on_focus = false

      auto_switch_workspace_on_activation = true
      auto_focus_blacklist = [
        "com.1password.1password",
        "com.apple.SecurityAgent",
        "com.apple.Spotlight",
        "com.apple.dock",
        "com.apple.systemuiserver",
      ]

      run_on_start = []
      hot_reload = true

      [settings.layout]
      mode = "stack"
      window_insertion_point = "next_to_selection"
      exit_fullscreen_on_move_focus = false

      [settings.layout.traditional]
      equalize_nodes = true

      [settings.layout.stack]
      stack_offset = 0.0
      default_orientation = "perpendicular"

      [settings.layout.gaps.outer]
      top = 8
      left = 8
      bottom = 8
      right = 8

      [settings.layout.gaps.inner]
      horizontal = 8
      vertical = 8

      [settings.ui.mission_control]
      enabled = true
      activate_on_hotkey_release = false
      prevent_wrapping = false
      show_empty_workspaces = false
      window_previews = false
      hide_toolbar = true

      [settings.ui.menu_bar]
      enabled = true
      show_empty = false
      show_binding_mode = true
      mode = "all"
      active_label = "index"
      display_style = "label"

      [settings.ui.stack_line]
      enabled = false

      [virtual_workspaces]
      mode = "per_display"
      enabled = true
      default_workspace_count = 9
      auto_assign_windows = true
      preserve_focus_per_workspace = true
      restore_windows_to_active_workspace = false
      workspace_auto_back_and_forth = false
      prevent_wrapping = false
      reapply_app_rules_on_title_change = false
      workspace_rules = []
      workspace_names = ["1", "2", "3", "4", "5", "6", "7", "8", "9"]

      app_rules = [
        { app_id = "com.1password.1password", manage = false },
      ]

      [keys]
      "Alt + Slash" = { exec = ["${riftTileOrFlip}"] }
      "Alt + Comma" = { exec = ["${riftToggleStack}"] }
      "Alt + F" = "toggle_fullscreen"

      "Alt + H" = { move_focus = "left" }
      "Alt + J" = { move_focus = "down" }
      "Alt + K" = { move_focus = "up" }
      "Alt + L" = { move_focus = "right" }

      "Alt + Shift + H" = { move_node = "left" }
      "Alt + Shift + J" = { move_node = "down" }
      "Alt + Shift + K" = { move_node = "up" }
      "Alt + Shift + L" = { move_node = "right" }

      "Alt + Minus" = { resize_window_shrink = "smart" }
      "Alt + Equal" = { resize_window_grow = "smart" }

      "Alt + 1" = { switch_to_workspace = 0 }
      "Alt + 2" = { switch_to_workspace = 1 }
      "Alt + 3" = { switch_to_workspace = 2 }
      "Alt + 4" = { switch_to_workspace = 3 }
      "Alt + 5" = { switch_to_workspace = 4 }
      "Alt + 6" = { switch_to_workspace = 5 }
      "Alt + 7" = { switch_to_workspace = 6 }
      "Alt + 8" = { switch_to_workspace = 7 }
      "Alt + 9" = { switch_to_workspace = 8 }

      "Alt + Shift + 1" = { move_window_to_workspace = 0 }
      "Alt + Shift + 2" = { move_window_to_workspace = 1 }
      "Alt + Shift + 3" = { move_window_to_workspace = 2 }
      "Alt + Shift + 4" = { move_window_to_workspace = 3 }
      "Alt + Shift + 5" = { move_window_to_workspace = 4 }
      "Alt + Shift + 6" = { move_window_to_workspace = 5 }
      "Alt + Shift + 7" = { move_window_to_workspace = 6 }
      "Alt + Shift + 8" = { move_window_to_workspace = 7 }
      "Alt + Shift + 9" = { move_window_to_workspace = 8 }

      "Alt + Tab" = { exec = ["${riftCycleWindow}", "next"] }
      "Alt + Shift + Tab" = { exec = ["${riftCycleWindow}", "prev"] }
      "Alt + Backquote" = "show_mission_control_all"
      "Alt + Shift + Semicolon" = { binding_mode = "service" }

      [binding_modes.service]
      "Escape" = ["reload_config", { binding_mode = "default" }]
      "R" = ["balance", { binding_mode = "default" }]
      "F" = ["toggle_window_floating", { binding_mode = "default" }]
      "Z" = ["toggle_space_activated", { binding_mode = "default" }]
      "1" = [{ set_workspace_layout = { mode = "traditional" } }, { binding_mode = "default" }]
      "2" = [{ set_workspace_layout = { mode = "bsp" } }, { binding_mode = "default" }]
      "3" = [{ set_workspace_layout = { mode = "master_stack" } }, { binding_mode = "default" }]
      "4" = [{ set_workspace_layout = { mode = "scrolling" } }, { binding_mode = "default" }]
      "5" = [{ set_workspace_layout = { mode = "stack" } }, { binding_mode = "default" }]

      "Alt + Shift + H" = [{ join_window = "left" }, { binding_mode = "default" }]
      "Alt + Shift + J" = [{ join_window = "down" }, { binding_mode = "default" }]
      "Alt + Shift + K" = [{ join_window = "up" }, { binding_mode = "default" }]
      "Alt + Shift + L" = [{ join_window = "right" }, { binding_mode = "default" }]
    '';
  };
}
