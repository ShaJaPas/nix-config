{
  pkgs,
  userSettings,
  systemSettings,
  ...
}:

{
  # Home Manager needs a bit of information about you and the paths it should
  # manage.
  home = {
    stateVersion = "25.11"; # Please read the comment before changing.
    packages = with pkgs; [
      # Core
      fish
      ghostty
      starship
      git

      wireshark
      bloomrpc
      gnome-sound-recorder
      telegram-desktop
      htop
      pkgs.code-cursor
      openssl
      ffmpeg
      obsidian
      eog
      file-roller
      thunderbird
      ansible
    ];

    sessionVariables = {
      BSPWM_SOCKET = "/tmp/bspwm-${userSettings.username}.sock";
      EDITOR = userSettings.editor;
      SPAWNEDITOR = userSettings.spawnEditor;
      TERM = userSettings.term;
      BROWSER = userSettings.browser;
      FZF_DEFAULT_OPTS = "--ansi --preview-window 'right:60%' --preview 'bat --color=always --style=header,grid --line-range :300 {}' --bind 'enter:execute(micro {})'";
      # Force Qt applications to use GTK
      QT_QPA_PLATFORMTHEME = "gtk3";
      #TERM = "xterm-256color";
    };
  };

  programs = {
    home-manager.enable = true;

    craftapps = {
      enable = true;
      apps = {
        photocraft.enable = true;
        wordcraft.enable = true;
        pdfcraft.enable = true;
        gridcraft.enable = true;
        deckcraft.enable = true;
      };
    };

    java.enable = true;
  };

  imports = [
    (./. + "../../../modules/home/wm" + ("/" + systemSettings.wm + "/" + systemSettings.wm) + ".nix") # My window manager selected from flake
    ../../modules/home/shell/sh.nix # My fish and bash config
    ../../modules/home/shell/wezterm/wezterm.nix # My terminal config
    ../../modules/home/shell/ssh.nix # ssh config
    ../../modules/home/shell/cli-collection.nix # Useful CLI apps
    ../../modules/home/shell/starship.nix # Starship config
    ../../modules/home/app/git/git.nix # My git config
    ../../modules/home/app/vscode/vscode.nix # My vscode config
    ../../modules/home/app/obs-studio/obs.nix # My obs config
    ../../modules/home/app/virtualization/virtualization.nix # Virtual machines
    ../../modules/home/dev/cc.nix # C stuff
    ../../modules/home/dev/python.nix # Python stuff
    ../../modules/home/xdg/xdg.nix # XDG
  ];
}
