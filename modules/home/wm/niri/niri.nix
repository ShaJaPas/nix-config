{
  config,
  lib,
  userSettings,
  pkgs,
  ...
}:
let
  wallpaper = "${config.home.homeDirectory}/Pictures/Wallpapers/wallpaper.jpg";
  dms = lib.getExe config.programs.dank-material-shell.package;
  jq = lib.getExe pkgs.jq;
  # Scale built-in panels so the logical width is 1920px, i.e. the UI looks like on a Full HD laptop
  scaleInternalToFullHD = pkgs.writeShellScript "scale-internal-to-fullhd" ''
    niri msg --json outputs \
      | ${jq} -r 'to_entries[] | select(.key | startswith("eDP")) | select(.value.current_mode != null)
          | "\(.key) \(.value.modes[.value.current_mode].width)"' \
      | while read -r name width; do
          niri msg output "$name" scale "$(${lib.getExe pkgs.gawk} -v w="$width" 'BEGIN { s = w / 1920; printf "%.6f", (s < 1 ? 1 : s) }')"
        done
  '';
  niriConfig =
    builtins.replaceStrings
      [ "@TERM@" "@BROWSER@" "@EDITOR@" ]
      [ userSettings.term userSettings.browser userSettings.editor ]
      (builtins.readFile ./config.kdl);
in
{
  home = {
    pointerCursor = {
      enable = true;
      name = "Adwaita";
      package = pkgs.adwaita-icon-theme;
      size = 24;
    };

    packages = with pkgs; [
      nautilus
      mission-center
      networkmanagerapplet
      gtk3
      pavucontrol
      xwayland-satellite
      amdgpu_top
    ];

    file."Pictures/Wallpapers/wallpaper.jpg".source = ../wallpaper.jpg;

    activation.dmsWallpaper = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      session="${config.xdg.stateHome}/DankMaterialShell/session.json"
      current=$(${jq} -r '.wallpaperPath // empty' "$session" 2>/dev/null || true)
      if [[ ! -v DRY_RUN && ( -z "$current" || ! -e "$current" || "$current" == /nix/store/* ) ]]; then
        if [[ $(${dms} ipc call wallpaper set "${wallpaper}" 2>&1) != SUCCESS* ]]; then
          mkdir -p "$(dirname "$session")"
          [[ -s "$session" ]] || echo '{}' > "$session"
          ${jq} --arg p "${wallpaper}" '.wallpaperPath = $p' "$session" > "$session.tmp"
          mv "$session.tmp" "$session"
        fi
      fi
    '';
  };

  services.kanshi = {
    enable = true;

    settings = [
      {
        profile = {
          name = "undocked";
          outputs = [
            {
              criteria = "eDP-1";
              status = "enable";
            }
          ];
          exec = [ "${scaleInternalToFullHD}" ];
        };
      }
      {
        profile = {
          name = "home_office";
          outputs = [
            {
              criteria = "HDMI-A-1";
              position = "0,0";
            }
            {
              criteria = "eDP-1";
              status = "disable";
            }
          ];
        };
      }
    ];
  };

  programs.dank-material-shell = {
    enable = true;
    systemd.enable = true;
    # Core features
    enableSystemMonitoring = true; # System monitoring widgets (dgop)
    enableVPN = true; # VPN management widget
    enableDynamicTheming = true; # Wallpaper-based theming (matugen)
    enableAudioWavelength = true; # Audio visualizer (cava)
    enableCalendarEvents = true; # Calendar integration (khal)
    enableClipboardPaste = true; # Pasting from the clipboard history (wtype)
    settings = builtins.fromJSON (builtins.readFile ./dms-settings.json);
    managePluginSettings = true;
    plugins = {
      dockerManager = {
        enable = true;
        settings = {
          groupByCompose = false;
          terminalApp = userSettings.term;
        };
      };
      amdGpuMonitorRevive = {
        enable = true;
        settings = {
          popoutStyle = "dms";
          minimumWidth = false;
        };
      };
      powerUsagePlugin = {
        enable = true;
        settings.selectedPopout = "battery";
      };
      networkDownloadMonitor = {
        enable = true;
        src = ./plugins/networkDownloadMonitor;
      };
      singBoxManager = {
        enable = true;
        src = ./plugins/singBoxManager;
      };
      holidayCalendar = {
        enable = true;
        src = ./plugins/holidayCalendar;
      };
    };
  };

  dconf.settings = {
    "org/gnome/desktop/interface" = {
      color-scheme = "prefer-dark";
      gtk-theme = "adw-gtk3";
      icon-theme = "Tela-ubuntu-dark";
      cursor-theme = "Adwaita";
      cursor-size = 24;
      font-name = "Cantarell 11";
    };

    "org/gnome/desktop/wm/preferences" = {
      button-layout = "appmenu:";
      theme = "adw-gtk3";
    };
  };

  gtk = {
    enable = true;
    gtk3.bookmarks = [
      "file://${config.home.homeDirectory}/Documents Documents"
      "file://${config.home.homeDirectory}/Downloads Downloads"
      "file://${config.home.homeDirectory}/Media/Pictures Pictures"
      "file://${config.home.homeDirectory}/Projects Projects"
    ];
    font = {
      name = "Cantarell";
      package = pkgs.cantarell-fonts;
      size = 11;
    };
    theme = {
      name = "adw-gtk3";
      package = pkgs.adw-gtk3;
    };
    iconTheme = {
      name = "Tela-ubuntu-dark";
      package = pkgs.tela-icon-theme;
    };
    cursorTheme = {
      name = "Adwaita";
      package = pkgs.adwaita-icon-theme;
      size = 24;
    };
    gtk4.theme = config.gtk.theme;

    gtk3.extraConfig = {
      gtk-application-prefer-dark-theme = 1;
      gtk-decoration-layout = "appmenu:";
    };

    gtk4.extraConfig = {
      gtk-application-prefer-dark-theme = 1;
      gtk-decoration-layout = "appmenu:";
    };
  };

  xdg.configFile = {
    "niri/config.kdl".text = niriConfig;
  };
}
